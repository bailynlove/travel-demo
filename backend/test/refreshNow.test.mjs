import { test } from 'node:test';
import assert from 'node:assert/strict';
import { refreshNow } from '../src/refreshNow.mjs';
import { createSyncStore } from '../src/syncStore.mjs';

test('refreshNow fetches selected WatchItems and appends manualRefresh records to sync store', async () => {
  const syncStore = createSyncStore();
  const watchItems = [
    {
      id: 'flight-sha-kix',
      title: '上海 → 大阪',
      kind: 'flight',
      providerRef: { provider: 'flyai', externalID: 'SHA-KIX' }
    },
    {
      id: 'ticket-usj',
      title: '环球影城门票',
      kind: 'ticket',
      providerRef: { provider: 'flyai', externalID: 'USJ' }
    }
  ];
  const registry = {
    flyai: {
      async getQuote(ref) {
        if (ref === 'USJ') {
          return {
            priceCents: 52_000,
            availabilityStatus: 'available',
            reservationOpensAt: '2026-06-22T20:00:00+08:00',
            bookableDate: '2026-06-29',
            demandLevel: 'extreme',
            bookingChannel: '飞猪',
            deepLink: 'https://www.fliggy.com/usj'
          };
        }
        return { priceCents: 43_200, deepLink: 'https://www.fliggy.com/flight' };
      }
    }
  };

  const batch = await refreshNow({
    watchItems,
    registry,
    now: '2026-06-19T09:00:00Z',
    syncStore
  }, {
    watchItemIDs: ['ticket-usj']
  });

  assert.equal(batch.pricePoints.length, 1);
  assert.equal(batch.availabilityPoints.length, 1);
  assert.equal(batch.pricePoints[0].watchItemID, 'ticket-usj');
  assert.equal(batch.pricePoints[0].collectionMethod, 'manualRefresh');
  assert.equal(batch.availabilityPoints[0].collectionMethod, 'manualRefresh');
  assert.equal(batch.availabilityPoints[0].reservationOpensAt, '2026-06-22T20:00:00+08:00');
  assert.equal(batch.availabilityPoints[0].bookableDate, '2026-06-29');
  assert.equal(batch.availabilityPoints[0].demandLevel, 'extreme');
  assert.equal(batch.cooldownRemainingSeconds, 60);

  const delta = syncStore.getDelta(0);
  assert.deepEqual(delta.records.map((record) => record.type), [
    'PricePoint',
    'AvailabilityPoint',
    'PriceDataAvailability'
  ]);
  assert.ok(delta.records.every((record) => record.type === 'PriceDataAvailability' || record.data.collectionMethod === 'manualRefresh'));
});
