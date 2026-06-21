import { test } from 'node:test';
import assert from 'node:assert/strict';
import { buildForecastAndGuidance } from '../src/forecastEngine.mjs';

test('cold start references do not produce actionable booking guidance', () => {
  const result = buildForecastAndGuidance({
    watchItem: {
      id: 'flight-sha-kix',
      kind: 'flight',
      title: '上海 → 大阪',
      targetPriceCents: 45_000
    },
    priceTrend: {
      watchItemID: 'flight-sha-kix',
      mode: 'comparableSetMin',
      points: []
    },
    bestAvailableQuote: {
      watchItemID: 'flight-sha-kix',
      provider: 'fliggy',
      totalPayablePrice: { amountCents: 43_800, currency: 'CNY' },
      quotedAt: '2026-06-21T08:00:00Z',
      staleAfter: '2026-06-21T08:20:00Z'
    },
    historicalReferences: [
      {
        id: 'avg-14d',
        label: '平台近 14 天搜索均价',
        priceCents: 48_000
      }
    ],
    coldStartPrior: [
      { signal: 'similarRouteSeasonality', direction: 'up' }
    ],
    now: '2026-06-21T08:05:00Z'
  });

  assert.equal(result.priceEvidenceSufficiency.sufficient, false);
  assert.equal(result.decisionGuidance.tier, '设置提醒');
  assert.equal(result.prediction.confidence, 'low');
  assert.deepEqual(result.prediction.primarySeries, []);
  assert.equal(result.decisionGuidance.evidenceStack.some((entry) => entry.type === 'HistoricalReference'), true);
  assert.doesNotMatch(JSON.stringify(result), /可考虑预订|建议观察|恐再涨|马上抢|错过|Chronos|Moirai|TimesFM/);
});

test('manual refresh points do not satisfy trend evidence by themselves', () => {
  const points = [
    point('p1', '2026-06-21T08:00:00Z', 46_000, 'manualRefresh'),
    point('p2', '2026-06-21T08:02:00Z', 45_000, 'manualRefresh'),
    point('p3', '2026-06-21T08:04:00Z', 43_800, 'manualRefresh')
  ];

  const result = buildForecastAndGuidance({
    watchItem: {
      id: 'flight-sha-kix',
      kind: 'flight',
      title: '上海 → 大阪',
      targetPriceCents: 45_000
    },
    priceTrend: {
      watchItemID: 'flight-sha-kix',
      mode: 'comparableSetMin',
      points
    },
    bestAvailableQuote: {
      watchItemID: 'flight-sha-kix',
      provider: 'fliggy',
      totalPayablePrice: { amountCents: 43_800, currency: 'CNY' },
      quotedAt: '2026-06-21T08:04:00Z',
      staleAfter: '2026-06-21T08:24:00Z'
    },
    now: '2026-06-21T08:05:00Z'
  });

  assert.equal(result.priceEvidenceSufficiency.reasonCode, 'insufficientScheduledTrend');
  assert.equal(result.decisionGuidance.tier, '设置提醒');
  assert.equal(result.prediction.primarySeries.length, 3);
});

test('sufficient scheduled trend allows consider-booking or observe guidance with evidence', () => {
  const baseInput = {
    watchItem: {
      id: 'flight-sha-kix',
      kind: 'flight',
      title: '上海 → 大阪',
      targetPriceCents: 45_000
    },
    priceTrend: {
      watchItemID: 'flight-sha-kix',
      mode: 'comparableSetMin',
      points: [
        point('p1', '2026-06-18T08:00:00Z', 46_000, 'scheduled'),
        point('p2', '2026-06-19T08:00:00Z', 45_000, 'scheduled'),
        point('p3', '2026-06-20T08:00:00Z', 43_800, 'scheduled')
      ]
    },
    historicalReferences: [{ id: 'hist', label: '去年同周参考', priceCents: 47_000 }],
    now: '2026-06-21T08:05:00Z'
  };

  const consider = buildForecastAndGuidance({
    ...baseInput,
    bestAvailableQuote: {
      watchItemID: 'flight-sha-kix',
      provider: 'fliggy',
      totalPayablePrice: { amountCents: 43_800, currency: 'CNY' },
      quotedAt: '2026-06-21T08:00:00Z',
      staleAfter: '2026-06-21T08:20:00Z'
    }
  });
  const observe = buildForecastAndGuidance({
    ...baseInput,
    watchItem: { ...baseInput.watchItem, targetPriceCents: 40_000 },
    bestAvailableQuote: {
      watchItemID: 'flight-sha-kix',
      provider: 'fliggy',
      totalPayablePrice: { amountCents: 46_000, currency: 'CNY' },
      quotedAt: '2026-06-21T08:00:00Z',
      staleAfter: '2026-06-21T08:20:00Z'
    }
  });
  const insufficient = buildForecastAndGuidance({
    ...baseInput,
    bestAvailableQuote: null
  });

  assert.equal(consider.priceEvidenceSufficiency.sufficient, true);
  assert.equal(consider.decisionGuidance.tier, '可考虑预订');
  assert.equal(observe.decisionGuidance.tier, '建议观察');
  assert.equal(insufficient.decisionGuidance.tier, '数据不足');
  assert.equal(consider.decisionGuidance.evidenceStack.some((entry) => entry.type === 'BestAvailableQuote'), true);
  assert.equal(consider.decisionGuidance.evidenceStack.filter((entry) => entry.type === 'PricePoint').length, 3);
  assert.equal(consider.decisionGuidance.evidenceStack.some((entry) => entry.type === 'HistoricalReference'), true);
  assert.doesNotMatch(JSON.stringify(consider), /恐再涨|马上抢|错过|Chronos|Moirai|TimesFM/);
});

function point(id, timestamp, priceCents, collectionMethod) {
  return {
    id,
    watchItemID: 'flight-sha-kix',
    timestamp,
    priceCents,
    provider: 'fliggy',
    concreteOfferID: `offer-${id}`,
    collectionMethod,
    sourceRecordType: 'PricePoint'
  };
}
