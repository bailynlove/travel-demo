import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  buildFlyAIInvocation,
  createFlyAIClient,
  parseCnyToCents,
  quoteFromFlyAIResult
} from '../src/flyaiAdapter.mjs';

test('builds a FlyAI flight invocation from a watch provider ref', () => {
  const invocation = buildFlyAIInvocation({
    kind: 'flight',
    query: { origin: '上海', destination: '东京', depDate: '2026-07-01' }
  });

  assert.deepEqual(invocation, {
    command: 'search-flight',
    args: {
      origin: '上海',
      destination: '东京',
      depDate: '2026-07-01',
      backDate: undefined,
      journeyType: undefined,
      seatClassName: undefined,
      transportNo: undefined,
      maxPrice: undefined,
      sortType: 3
    }
  });
});

test('normalizes exact CNY strings but rejects fuzzy prices', () => {
  assert.equal(parseCnyToCents('¥1,294.00'), 129400);
  assert.equal(parseCnyToCents('1294'), 129400);
  assert.equal(parseCnyToCents('¥1xx'), null);
});

test('selects the cheapest exact flight quote and keeps its deep link', async () => {
  const client = createFlyAIClient({
    runFlyAI: async () => ({
      data: {
        itemList: [
          { ticketPrice: '1393.00', jumpUrl: 'https://a.feizhu.com/slow' },
          { ticketPrice: '1294.00', jumpUrl: 'https://a.feizhu.com/cheap' }
        ]
      },
      status: 0
    })
  });

  const quote = await client.getQuote({
    kind: 'flight',
    query: { origin: '上海', destination: '东京', depDate: '2026-07-01' }
  });

  assert.equal(quote.priceCents, 129400);
  assert.equal(quote.deepLink, 'https://a.feizhu.com/cheap');
});

test('rejects FlyAI hotel results when only fuzzy prices are returned', () => {
  assert.throws(
    () => quoteFromFlyAIResult({ data: { itemList: [{ price: '¥2xx', detailUrl: 'https://a.feizhu.com/hotel' }] } }, 'lodging'),
    /no exact lodging price/
  );
});

test('normalizes exact FlyAI ticket prices with deep link and booking channel', () => {
  const quote = quoteFromFlyAIResult({
    data: {
      itemList: [
        { name: '普通票', ticketInfo: { price: '¥80' }, jumpUrl: 'https://a.feizhu.com/ticket-80' },
        { name: '早鸟票', ticketInfo: { price: '¥60' }, jumpUrl: 'https://a.feizhu.com/ticket-60' }
      ]
    }
  }, 'ticket');

  assert.equal(quote.priceCents, 6000);
  assert.equal(quote.deepLink, 'https://a.feizhu.com/ticket-60');
  assert.equal(quote.bookingChannel, '飞猪');
  assert.equal(quote.availabilityStatus, 'available');
});
