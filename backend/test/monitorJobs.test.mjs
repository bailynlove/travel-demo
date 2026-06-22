import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createMonitorJobs, frequencyMinutesForTier, transitionMonitorJob, runMonitorJobTick } from '../src/monitorJobs.mjs';
import { createSyncStore } from '../src/syncStore.mjs';

test('creates one MonitorJob per WatchItem and clamps frequency by ProviderQuota', () => {
  const watchPlan = {
    id: 'watch-plan-trip-osaka',
    tripID: 'trip-osaka',
    items: [
      { id: 'flight-sha-kix', kind: 'flight', providerRef: { provider: 'flyai', externalID: 'SHA-KIX' } },
      { id: 'ticket-usj', kind: 'ticket', providerRef: { provider: 'flyai', externalID: 'USJ' } }
    ]
  };

  const jobs = createMonitorJobs({
    watchPlan,
    provider: 'flyai',
    dateWindow: { startDate: '2026-06-19', endDate: '2026-06-29' },
    frequencyTier: 'every3h',
    providerQuota: { minIntervalMinutes: 240 },
    notificationPolicy: { targetDropPercent: 3, availabilityEscalation: true }
  });

  assert.equal(jobs.length, 2);
  assert.deepEqual(jobs.map((job) => job.watchItemID), ['flight-sha-kix', 'ticket-usj']);
  assert.equal(new Set(jobs.map((job) => job.id)).size, 2);
  assert.equal(jobs[0].requestedFrequencyMinutes, 180);
  assert.equal(jobs[0].effectiveFrequencyMinutes, 240);
  assert.deepEqual(jobs[0].dateWindow, { startDate: '2026-06-19', endDate: '2026-06-29' });
  assert.deepEqual(jobs[0].notificationPolicy, { targetDropPercent: 3, availabilityEscalation: true });
});

test('supports user-selected 12h, 6h, and 3h monitor frequencies', () => {
  assert.equal(frequencyMinutesForTier('every12h'), 720);
  assert.equal(frequencyMinutesForTier('every6h'), 360);
  assert.equal(frequencyMinutesForTier('every3h'), 180);
  assert.equal(frequencyMinutesForTier('every1h'), 60);

  assert.equal(frequencyMinutesForTier('low'), 720);
  assert.equal(frequencyMinutesForTier('standard'), 360);
  assert.equal(frequencyMinutesForTier('high'), 180);
});

test('monitor tick appends typed WatchDataFile records that can be pulled incrementally', async () => {
  const [job] = createMonitorJobs({
    watchPlan: {
      id: 'watch-plan-trip-osaka',
      tripID: 'trip-osaka',
      items: [
        {
          id: 'ticket-usj',
          title: '环球影城门票',
          kind: 'ticket',
          targetPriceCents: 45_000,
          currentPriceCents: 50_000,
          providerRef: { provider: 'flyai', externalID: 'USJ' }
        }
      ]
    },
    provider: 'flyai',
    dateWindow: { startDate: '2026-06-19', endDate: '2026-06-29' },
    frequencyTier: 'every6h'
  });
  const syncStore = createSyncStore();
  const registry = {
    flyai: {
      async getQuote() {
        return {
          priceCents: 43_000,
          availabilityStatus: 'available',
          bookingChannel: '飞猪',
          deepLink: 'https://www.fliggy.com/usj'
        };
      }
    }
  };

  await runMonitorJobTick({
    job,
    registry,
    now: '2026-06-19T08:00:00Z',
    syncStore,
    previousState: { priceCents: 50_000, availabilityStatus: 'unavailable' }
  });

  const delta = syncStore.getDelta(0);

  assert.deepEqual(delta.records.map((record) => record.type), [
    'PricePoint',
    'AvailabilityPoint',
    'PriceEvent',
    'AvailabilityEvent',
    'NotificationDecision'
  ]);
  assert.equal(delta.records[0].data.collectionMethod, 'scheduled');
  assert.equal(delta.records[0].data.frequencyTier, 'every6h');
  assert.equal(delta.records[0].data.scheduledFrequencyMinutes, 360);
  assert.equal(delta.records[1].data.collectionMethod, 'scheduled');
  assert.equal(delta.records[1].data.frequencyTier, 'every6h');
  assert.equal(delta.records[1].data.scheduledFrequencyMinutes, 360);
  assert.equal(delta.records[2].data.eventType, 'belowTarget');
  assert.equal(delta.records[3].data.eventType, 'becameAvailable');
  assert.equal(delta.records[4].data.decision, 'notify');
});

test('records every scheduled refresh even when price and availability do not trigger events', async () => {
  const [job] = createMonitorJobs({
    watchPlan: {
      id: 'watch-plan-trip-osaka',
      tripID: 'trip-osaka',
      items: [
        {
          id: 'hotel-kyoto',
          title: '京都酒店',
          kind: 'lodging',
          targetPriceCents: 150_000,
          currentPriceCents: 180_000,
          providerRef: { provider: 'flyai', externalID: 'HOTEL' }
        }
      ]
    },
    provider: 'flyai',
    dateWindow: { startDate: '2026-06-19', endDate: '2026-06-29' },
    frequencyTier: 'every12h'
  });
  const syncStore = createSyncStore();
  const registry = {
    flyai: {
      async getQuote() {
        return {
          priceCents: 180_000,
          availabilityStatus: 'available',
          bookingChannel: '飞猪'
        };
      }
    }
  };

  await runMonitorJobTick({
    job,
    registry,
    now: '2026-06-19T08:00:00Z',
    syncStore,
    previousState: { priceCents: 180_000, availabilityStatus: 'available' }
  });
  await runMonitorJobTick({
    job,
    registry,
    now: '2026-06-19T20:00:00Z',
    syncStore,
    previousState: { priceCents: 180_000, availabilityStatus: 'available' }
  });

  const delta = syncStore.getDelta(0);

  assert.deepEqual(delta.records.map((record) => record.type), [
    'PricePoint',
    'AvailabilityPoint',
    'PricePoint',
    'AvailabilityPoint'
  ]);
  assert.deepEqual(delta.records.map((record) => record.data.timestamp), [
    '2026-06-19T08:00:00Z',
    '2026-06-19T08:00:00Z',
    '2026-06-19T20:00:00Z',
    '2026-06-19T20:00:00Z'
  ]);
  assert.ok(delta.records.every((record) => record.data.collectionMethod === 'scheduled'));
  assert.ok(delta.records.every((record) => record.data.frequencyTier === 'every12h'));
  assert.ok(delta.records.every((record) => record.data.scheduledFrequencyMinutes === 720));
});

test('MonitorJob stops after date window or user lifecycle actions', () => {
  const job = {
    id: 'watch-plan-trip-osaka:flight-sha-kix',
    watchItemID: 'flight-sha-kix',
    status: 'scheduled',
    dateWindow: { startDate: '2026-06-19', endDate: '2026-06-20' }
  };

  assert.deepEqual(
    transitionMonitorJob(job, { type: 'autoCheck', now: '2026-06-21T00:00:00Z' }),
    { ...job, status: 'stopped', stoppedReason: 'dateWindowPassed', stoppedAt: '2026-06-21T00:00:00Z' }
  );
  assert.equal(transitionMonitorJob(job, { type: 'pause', now: '2026-06-19T12:00:00Z' }).status, 'paused');
  assert.equal(transitionMonitorJob(job, { type: 'end', now: '2026-06-19T12:00:00Z' }).stoppedReason, 'userEnded');
  assert.equal(transitionMonitorJob(job, { type: 'markBooked', now: '2026-06-19T12:00:00Z' }).stoppedReason, 'booked');
});
