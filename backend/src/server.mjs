import http from 'node:http';
import { pathToFileURL } from 'node:url';
import { createSyncStore } from './syncStore.mjs';
import { createProviderRegistry } from './providers.mjs';
import { createApnsGateway } from './apns.mjs';
import { runSchedulerTick } from './scheduler.mjs';
import { handleSyncRequest } from './syncApi.mjs';
import { createFlyAIQuoteFetcher } from './flyaiAdapter.mjs';
import { refreshNow } from './refreshNow.mjs';
import { createConfiguredSearchProvider, handleSearchSkillRequest } from './searchSkillProxy.mjs';

/**
 * Composition root for the thin no-LLM backend (ADR-0002). Wires the proxy
 * registry, sync store, APNs gateway and scheduler behind a tiny HTTP surface.
 * Demo `fetchQuote` drifts the price down each tick so the loop is observable.
 */
export function createServer({
  watchItems = defaultWatchItems(),
  keys = defaultProviderKeys(),
  fetchQuote = defaultFetchQuote(),
  searchEnv = process.env,
  runFlyAI,
  searchProvider = createConfiguredSearchProvider({ env: searchEnv, runFlyAI }),
  sender = async (payload) => console.log('[APNs]', JSON.stringify(payload.aps.alert)),
  clock = () => new Date().toISOString()
} = {}) {
  const syncStore = createSyncStore();
  const registry = createProviderRegistry({ keys, fetchQuote });
  const pushGateway = createApnsGateway({ sender });
  let previousPriceByWatch = {};

  async function tick() {
    const result = await runSchedulerTick({
      watchItems, registry, now: clock(), syncStore, pushGateway, previousPriceByWatch
    });
    previousPriceByWatch = result.previousPriceByWatch;
    return result;
  }

  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url, 'http://localhost');
    try {
      if (req.method === 'GET' && url.pathname === '/health') {
        return json(res, 200, { ok: true });
      }
      if (req.method === 'GET' && url.pathname === '/sync') {
        const out = handleSyncRequest({ syncStore }, { cursor: url.searchParams.get('cursor') });
        return json(res, out.status, out.body);
      }
      if (req.method === 'POST' && url.pathname === '/tick') {
        const result = await tick();
        return json(res, 200, { collected: result.collected.length, pushes: result.pushes });
      }
      if (req.method === 'POST' && url.pathname === '/watch/refresh-now') {
        const body = await readJSON(req);
        const result = await refreshNow({
          watchItems: body.watchItems ?? watchItems,
          registry,
          now: clock(),
          syncStore
        }, {
          watchItemIDs: body.watchItemIDs
        });
        return json(res, 200, result);
      }
      if (req.method === 'POST' && url.pathname === '/search') {
        const out = await handleSearchSkillRequest({ provider: searchProvider }, await readJSON(req));
        return json(res, out.status, out.body);
      }
      json(res, 404, { error: 'not found' });
    } catch (err) {
      json(res, 500, { error: String(err?.message ?? err) });
    }
  });

  return { server, tick, syncStore };
}

function defaultProviderKeys() {
  return {
    fliggy: 'DEMO',
    qunar: 'DEMO',
    meituan: 'DEMO',
    flyai: process.env.FLYAI_API_KEY ?? 'CLI_CONFIG'
  };
}

function defaultFetchQuote() {
  if (process.env.PROVIDER_MODE === 'flyai') return createFlyAIQuoteFetcher();
  return demoFetchQuote();
}

function defaultWatchItems() {
  if (process.env.PROVIDER_MODE === 'flyai') return flyAIDemoWatchItems();
  return demoWatchItems();
}

function json(res, status, body) {
  res.writeHead(status, { 'content-type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(body));
}

async function readJSON(req) {
  const chunks = [];
  for await (const chunk of req) {
    chunks.push(chunk);
  }
  const raw = Buffer.concat(chunks).toString('utf8').trim();
  return raw ? JSON.parse(raw) : {};
}

function flyAIDemoWatchItems() {
  return [
    {
      id: 'flight-sha-tyo',
      title: '上海 → 东京',
      isActive: true,
      targetPriceCents: 130000,
      providerRef: {
        provider: 'flyai',
        externalID: 'SHA-TYO-20260701',
        kind: 'flight',
        query: {
          origin: '上海',
          destination: '东京',
          depDate: '2026-07-01',
          sortType: 3
        }
      }
    }
  ];
}

function demoWatchItems() {
  return [
    { id: 'flight-sha-kix', title: '上海 → 大阪', isActive: true, targetPriceCents: 44000, currentPriceCents: 46000, providerRef: { provider: 'fliggy', externalID: 'SHA-KIX-20260624' } },
    { id: 'hotel-mimaru', title: 'MIMARU 京都', isActive: true, targetPriceCents: 180000, currentPriceCents: 186000, providerRef: { provider: 'meituan', externalID: 'mimaru-kyoto' } },
    {
      id: 'ticket-usj',
      title: '环球影城门票',
      isActive: true,
      targetPriceCents: 52000,
      currentPriceCents: 52000,
      providerRef: { provider: 'flyai', externalID: 'USJ-20260628', kind: 'ticket' }
    }
  ];
}

function demoFetchQuote() {
  const ticks = {};
  return async (provider, externalID) => {
    ticks[externalID] = (ticks[externalID] ?? 0) + 1;
    if (String(externalID).startsWith('USJ')) {
      return {
        priceCents: 52000,
        availabilityStatus: ticks[externalID] > 1 ? 'available' : 'saleNotOpen',
        reservationOpensAt: '2026-06-22T20:00:00+08:00',
        bookableDate: '2026-06-28',
        demandLevel: ticks[externalID] > 1 ? 'high' : 'extreme',
        bookingChannel: '飞猪',
        deepLink: 'https://www.fliggy.com/usj'
      };
    }
    const base = provider === 'fliggy' ? 46000 : 186000;
    return { priceCents: base - ticks[externalID] * 800 };
  };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const port = Number(process.env.PORT ?? 8787);
  const host = process.env.HOST ?? '0.0.0.0';
  const intervalMs = Number(process.env.TICK_MS ?? 0);
  const { server, tick } = createServer();
  server.listen(port, host, () => console.log(`Freego backend on ${host}:${port} (GET /sync, POST /tick, POST /watch/refresh-now, POST /search, GET /health)`));
  if (intervalMs > 0) setInterval(() => tick().catch((e) => console.error('tick error', e)), intervalMs);
}
