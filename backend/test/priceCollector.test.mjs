import { test } from 'node:test';
import assert from 'node:assert/strict';
import { collectPricePoint } from '../src/priceCollector.mjs';

test('collects a quote from the provider proxy into a price point', async () => {
  const registry = {
    fliggy: { async getQuote(externalID) { assert.equal(externalID, 'SHA-KIX'); return { priceCents: 43200 }; } }
  };
  const watch = { id: 'flight', providerRef: { provider: 'fliggy', externalID: 'SHA-KIX' } };

  const point = await collectPricePoint(watch, { registry, now: '2026-06-06T00:00:00Z' });

  assert.deepEqual(point, {
    id: 'flight@2026-06-06T00:00:00Z',
    watchItemID: 'flight',
    timestamp: '2026-06-06T00:00:00Z',
    priceCents: 43200,
    source: 'fliggy'
  });
});

test('rejects on unknown provider (key not held by proxy)', async () => {
  await assert.rejects(
    () => collectPricePoint({ id: 'x', providerRef: { provider: 'unknown', externalID: 'y' } }, { registry: {}, now: 't' }),
    /unknown provider/
  );
});
