import { spawn } from 'node:child_process';
import { existsSync } from 'node:fs';
import { mkdtemp, mkdir, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const FLYAI_TIMEOUT_MS = 180_000;

export function createFlyAIClient({ runFlyAI = runFlyAICommand } = {}) {
  return {
    async getQuote(ref) {
      const invocation = buildFlyAIInvocation(ref);
      const result = await runFlyAI(invocation);
      return quoteFromFlyAIResult(result, ref.kind);
    }
  };
}

export function createFlyAIQuoteFetcher(options = {}) {
  const client = createFlyAIClient(options);
  return async (provider, externalID, _key, ref) => {
    if (provider !== 'flyai') {
      throw new Error(`provider ${provider}: real fetcher not implemented`);
    }
    return client.getQuote(ref ?? externalID);
  };
}

export function buildFlyAIInvocation(ref) {
  if (!ref || typeof ref !== 'object') {
    throw new Error('flyai providerRef must be an object with kind and query');
  }
  const query = ref.query ?? {};
  switch (ref.kind) {
    case 'flight':
      return {
        command: 'search-flight',
        args: {
          origin: required(query.origin, 'origin'),
          destination: required(query.destination, 'destination'),
          depDate: required(query.depDate, 'depDate'),
          backDate: query.backDate,
          journeyType: query.journeyType,
          seatClassName: query.seatClassName,
          transportNo: query.transportNo,
          maxPrice: query.maxPrice,
          sortType: query.sortType ?? 3
        }
      };
    case 'lodging':
      return {
        command: 'search-hotel',
        args: {
          destName: required(query.destName, 'destName'),
          keyWords: query.keyWords,
          poiName: query.poiName,
          hotelTypes: query.hotelTypes,
          sort: query.sort ?? 'price_asc',
          checkInDate: required(query.checkInDate, 'checkInDate'),
          checkOutDate: required(query.checkOutDate, 'checkOutDate'),
          hotelStars: query.hotelStars,
          hotelBedTypes: query.hotelBedTypes,
          maxPrice: query.maxPrice
        }
      };
    case 'ticket':
      return {
        command: 'search-poi',
        args: {
          cityName: required(query.cityName, 'cityName'),
          keyword: required(query.keyword, 'keyword'),
          category: query.category,
          poiLevel: query.poiLevel
        }
      };
    default:
      throw new Error(`flyai unsupported kind: ${ref.kind}`);
  }
}

export function quoteFromFlyAIResult(result, kind) {
  const items = result?.data?.itemList;
  if (!Array.isArray(items) || items.length === 0) {
    throw new Error('flyai returned no items');
  }

  const candidates = items
    .map((item) => ({ item, priceCents: priceForItem(item, kind) }))
    .filter((candidate) => Number.isInteger(candidate.priceCents));

  if (candidates.length === 0) {
    throw new Error(`flyai returned no exact ${kind} price`);
  }

  candidates.sort((a, b) => a.priceCents - b.priceCents);
  const chosen = candidates[0].item;
  return {
    priceCents: candidates[0].priceCents,
    availabilityStatus: 'available',
    bookingChannel: '飞猪',
    deepLink: chosen.jumpUrl ?? chosen.detailUrl ?? chosen.info?.jumpUrl,
    raw: {
      name: chosen.name ?? chosen.info?.title,
      id: chosen.shId ?? chosen.id,
      systemMessage: result.systemMessage
    }
  };
}

export function parseCnyToCents(value) {
  if (typeof value === 'number' && Number.isFinite(value)) {
    return Math.round(value * 100);
  }
  if (typeof value !== 'string') return null;
  if (/[xX]/.test(value)) return null;
  const normalized = value.replace(/[￥¥,\s]/g, '');
  if (!/^\d+(\.\d+)?$/.test(normalized)) return null;
  return Math.round(Number(normalized) * 100);
}

export async function runFlyAICommand(invocation, { env = process.env, bin = defaultFlyAIBin(), timeoutMs = FLYAI_TIMEOUT_MS } = {}) {
  let tempHome;
  const childEnv = { ...process.env, ...env };
  if (env.FLYAI_API_KEY) {
    tempHome = await mkdtemp(join(tmpdir(), 'freego-flyai-'));
    await mkdir(join(tempHome, '.flyai'), { recursive: true });
    await writeFile(
      join(tempHome, '.flyai', 'config.json'),
      JSON.stringify({ FLYAI_API_KEY: env.FLYAI_API_KEY }, null, 2)
    );
    childEnv.HOME = tempHome;
  }

  try {
    const stdout = await spawnCollect(bin, [invocation.command, ...toCliArgs(invocation.args)], {
      env: childEnv,
      timeoutMs
    });
    return JSON.parse(stdout.trim());
  } finally {
    if (tempHome) await rm(tempHome, { recursive: true, force: true });
  }
}

function priceForItem(item, kind) {
  if (kind === 'flight') return parseCnyToCents(item.ticketPrice ?? item.adultPrice);
  if (kind === 'lodging') return parseCnyToCents(item.price);
  if (kind === 'ticket') return parseCnyToCents(item.ticketInfo?.price ?? item.info?.price);
  return null;
}

function required(value, name) {
  if (value === undefined || value === null || value === '') {
    throw new Error(`flyai query missing required ${name}`);
  }
  return value;
}

function toCliArgs(args) {
  const out = [];
  for (const [key, value] of Object.entries(args)) {
    if (value === undefined || value === null || value === '') continue;
    out.push(`--${toKebab(key)}`, String(value));
  }
  return out;
}

function toKebab(key) {
  return key.replace(/[A-Z]/g, (match) => `-${match.toLowerCase()}`);
}

function defaultFlyAIBin() {
  if (process.env.FLYAI_BIN) return process.env.FLYAI_BIN;
  const localBin = join(dirname(fileURLToPath(import.meta.url)), '..', 'node_modules', '.bin', process.platform === 'win32' ? 'flyai.cmd' : 'flyai');
  return existsSync(localBin) ? localBin : 'flyai';
}

function spawnCollect(bin, args, { env, timeoutMs }) {
  return new Promise((resolve, reject) => {
    const child = spawn(bin, args, { env, stdio: ['ignore', 'pipe', 'pipe'] });
    let stdout = '';
    let stderr = '';
    const timer = setTimeout(() => {
      child.kill('SIGTERM');
      reject(new Error(`flyai command timed out after ${timeoutMs}ms`));
    }, timeoutMs);

    child.stdout.on('data', (chunk) => { stdout += chunk; });
    child.stderr.on('data', (chunk) => { stderr += chunk; });
    child.on('error', (err) => {
      clearTimeout(timer);
      reject(err);
    });
    child.on('close', (code) => {
      clearTimeout(timer);
      if (code === 0) return resolve(stdout);
      reject(new Error(`flyai exited ${code}: ${stderr.trim()}`));
    });
  });
}
