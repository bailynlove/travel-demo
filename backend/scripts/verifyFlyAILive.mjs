import { existsSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { createFlyAIClient } from '../src/flyaiAdapter.mjs';

await loadEnvLocal();

if (!process.env.FLYAI_API_KEY) {
  console.error('FLYAI_API_KEY is not available. Export it in this shell or put it in backend/.env.local.');
  process.exit(2);
}

const client = createFlyAIClient();
const refs = [
  {
    label: 'flight',
    ref: {
      kind: 'flight',
      query: {
        origin: env('FLYAI_VERIFY_FLIGHT_ORIGIN', '上海'),
        destination: env('FLYAI_VERIFY_FLIGHT_DESTINATION', '北京'),
        depDate: env('FLYAI_VERIFY_FLIGHT_DEP_DATE', '2026-07-01'),
        sortType: 3
      }
    }
  },
  {
    label: 'lodging',
    ref: {
      kind: 'lodging',
      query: {
        destName: env('FLYAI_VERIFY_HOTEL_DEST', '上海'),
        keyWords: env('FLYAI_VERIFY_HOTEL_KEYWORDS', '人民广场'),
        checkInDate: env('FLYAI_VERIFY_HOTEL_CHECK_IN', '2026-07-01'),
        checkOutDate: env('FLYAI_VERIFY_HOTEL_CHECK_OUT', '2026-07-02'),
        sort: 'price_asc'
      }
    }
  },
  {
    label: 'ticket',
    ref: {
      kind: 'ticket',
      query: {
        cityName: env('FLYAI_VERIFY_TICKET_CITY', '上海'),
        keyword: env('FLYAI_VERIFY_TICKET_KEYWORD', '上海迪士尼'),
        category: env('FLYAI_VERIFY_TICKET_CATEGORY', '主题乐园')
      }
    }
  }
];

const results = [];
for (const { label, ref } of refs) {
  try {
    const quote = await client.getQuote(ref);
    results.push({
      kind: label,
      priceCents: quote.priceCents,
      hasDeepLink: Boolean(quote.deepLink),
      bookingChannel: quote.bookingChannel,
      availabilityStatus: quote.availabilityStatus
    });
  } catch (error) {
    console.error(`FlyAI live ${label} verification failed: ${error instanceof Error ? error.message : String(error)}`);
    process.exit(1);
  }
}

console.log(JSON.stringify({ ok: true, provider: 'flyai', results }, null, 2));

async function loadEnvLocal() {
  const path = new URL('../.env.local', import.meta.url);
  if (!existsSync(path)) return;

  const contents = await readFile(path, 'utf8');
  for (const line of contents.split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const index = trimmed.indexOf('=');
    if (index <= 0) continue;
    const key = trimmed.slice(0, index).trim();
    const value = trimmed.slice(index + 1).trim().replace(/^['"]|['"]$/g, '');
    if (!process.env[key]) process.env[key] = value;
  }
}

function env(name, fallback) {
  return process.env[name] || fallback;
}
