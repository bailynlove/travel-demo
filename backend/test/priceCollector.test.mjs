import { test } from 'node:test';
import assert from 'node:assert/strict';
import { collectPricePoint, collectWatchData } from '../src/priceCollector.mjs';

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

test('collectWatchData returns structured provider-unavailable state when provider fails', async () => {
  const watch = {
    id: 'ticket',
    kind: 'ticket',
    providerRef: { provider: 'flyai', externalID: 'ticket-ref' }
  };
  const registry = {
    flyai: {
      async getQuote() {
        throw new Error('flyai quota exceeded');
      }
    }
  };

  const batch = await collectWatchData(watch, { registry, now: '2026-06-19T00:00:00Z' });

  assert.deepEqual(batch.pricePoints, []);
  assert.equal(batch.availabilityPoints[0].watchItemID, 'ticket');
  assert.equal(batch.availabilityPoints[0].status, 'providerUnavailable');
  assert.equal(batch.dataAvailability[0].state, 'providerUnavailable');
  assert.match(batch.dataAvailability[0].reason, /quota exceeded/);
});

test('collectWatchData preserves ticket reservation metadata on availability points', async () => {
  const watch = {
    id: 'ticket-usj',
    kind: 'ticket',
    providerRef: { provider: 'flyai', externalID: 'USJ' }
  };
  const registry = {
    flyai: {
      async getQuote() {
        return {
          priceCents: 52_000,
          availabilityStatus: 'saleNotOpen',
          reservationOpensAt: '2026-06-22T20:00:00+08:00',
          bookableDate: '2026-06-29',
          remainingInventory: 12,
          demandLevel: 'extreme',
          bookingChannel: '飞猪',
          deepLink: 'https://www.fliggy.com/usj'
        };
      }
    }
  };

  const batch = await collectWatchData(watch, { registry, now: '2026-06-19T00:00:00Z' });

  assert.equal(batch.availabilityPoints[0].reservationOpensAt, '2026-06-22T20:00:00+08:00');
  assert.equal(batch.availabilityPoints[0].bookableDate, '2026-06-29');
  assert.equal(batch.availabilityPoints[0].remainingInventory, 12);
  assert.equal(batch.availabilityPoints[0].demandLevel, 'extreme');
  assert.equal(batch.availabilityPoints[0].bookingChannel, '飞猪');
});
