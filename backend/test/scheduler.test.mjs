import { test } from 'node:test';
import assert from 'node:assert/strict';
import { runSchedulerTick } from '../src/scheduler.mjs';
import { createSyncStore } from '../src/syncStore.mjs';

function fixture(quoteCents) {
  const pushes = [];
  return {
    pushes,
    registry: { fliggy: { async getQuote() { return { priceCents: quoteCents }; } } },
    pushGateway: { async send(p) { pushes.push(p); } },
    syncStore: createSyncStore()
  };
}

test('tick collects active items, writes sync, and pushes on belowTarget', async () => {
  const f = fixture(43000);
  const watchItems = [
    { id: 'flight', title: '上海 → 大阪', isActive: true, targetPriceCents: 45000, currentPriceCents: 46000, providerRef: { provider: 'fliggy', externalID: 'SHA-KIX' } },
    { id: 'old', isActive: false, providerRef: { provider: 'fliggy', externalID: 'x' } }
  ];

  const result = await runSchedulerTick({ ...f, watchItems, now: 't1', previousPriceByWatch: {} });

  assert.equal(result.collected.length, 1, 'inactive item skipped');
  assert.equal(f.syncStore.getDelta(0).points.length, 1);
  assert.equal(result.pushes.length, 1);
  assert.equal(result.pushes[0].type, 'belowTarget');
  assert.equal(result.pushes[0].watchItemID, 'flight');
  assert.equal(result.previousPriceByWatch.flight, 43000);
});

test('tick does not push when price is unchanged and above target', async () => {
  const f = fixture(46000);
  const watchItems = [
    { id: 'flight', title: '上海 → 大阪', isActive: true, targetPriceCents: 40000, currentPriceCents: 46000, providerRef: { provider: 'fliggy', externalID: 'SHA-KIX' } }
  ];

  const result = await runSchedulerTick({ ...f, watchItems, now: 't2', previousPriceByWatch: { flight: 46000 } });

  assert.equal(result.collected.length, 1);
  assert.equal(result.pushes.length, 0);
});
