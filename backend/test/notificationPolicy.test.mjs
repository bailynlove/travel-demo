import { test } from 'node:test';
import assert from 'node:assert/strict';
import { decideNotification } from '../src/notificationPolicy.mjs';

test('deterministic price and availability events create safe notification payloads', async () => {
  const priceDecision = await decideNotification({
    event: {
      recordType: 'PriceEvent',
      eventType: 'belowTarget',
      watchItemID: 'flight',
      title: '上海 → 大阪',
      priceCents: 43_000,
      deltaCents: -2_000,
      deepLink: 'https://www.fliggy.com/flight'
    },
    policy: { significantDropPercent: 3 }
  });

  assert.equal(priceDecision.decision, 'notify');
  assert.equal(priceDecision.payload.watchItemID, 'flight');
  assert.equal(priceDecision.payload.deepLink, 'https://www.fliggy.com/flight');
  assert.doesNotMatch(priceDecision.payload.body, /保证|最低价|一定|必/);

  const availabilityDecision = await decideNotification({
    event: {
      recordType: 'AvailabilityEvent',
      eventType: 'becameAvailable',
      watchItemID: 'ticket',
      title: '故宫门票',
      bookingChannel: '故宫博物院官方小程序',
      deepLink: 'https://www.dpm.org.cn'
    },
    policy: { availabilityEscalation: true }
  });

  assert.equal(availabilityDecision.decision, 'notify');
  assert.match(availabilityDecision.payload.body, /可预约|可订/);
  assert.equal(availabilityDecision.payload.bookingChannel, '故宫博物院官方小程序');
  assert.equal(availabilityDecision.payload.deepLink, 'https://www.dpm.org.cn');
});

test('boundary events go through cloud model judgment with WatchPlan context', async () => {
  const calls = [];
  const decision = await decideNotification({
    event: {
      recordType: 'PriceEvent',
      eventType: 'drop',
      watchItemID: 'hotel',
      title: '杭州酒店',
      previousCents: 100_000,
      priceCents: 99_000,
      deltaCents: -1_000
    },
    policy: { significantDropPercent: 3 },
    watchPlan: { id: 'watch-plan-hangzhou', tripID: 'trip-hangzhou' },
    cloudJudge: async (input) => {
      calls.push(input);
      return { decision: 'suppress', reason: 'drop below threshold and trip is not imminent' };
    }
  });

  assert.equal(decision.decision, 'suppress');
  assert.equal(decision.reason, 'drop below threshold and trip is not imminent');
  assert.equal(calls[0].watchPlan.id, 'watch-plan-hangzhou');
  assert.equal(calls[0].event.watchItemID, 'hotel');
});
