import { collectWatchData } from './priceCollector.mjs';
import { detectPriceEvent, shouldPush } from './priceEventDetector.mjs';

const FREQUENCY_MINUTES = {
  every12h: 12 * 60,
  every6h: 6 * 60,
  every3h: 3 * 60,
  // Backward-compatible aliases for older ToolManifest calls.
  low: 12 * 60,
  standard: 6 * 60,
  high: 3 * 60,
  every1h: 60
};

export function createMonitorJobs({
  watchPlan,
  provider,
  dateWindow,
  frequencyTier = 'every6h',
  providerQuota = {},
  notificationPolicy = {}
}) {
  const requestedFrequencyMinutes = frequencyMinutesForTier(frequencyTier);
  const effectiveFrequencyMinutes = Math.max(
    requestedFrequencyMinutes,
    providerQuota.minIntervalMinutes ?? 0
  );

  return (watchPlan.items ?? []).map((item) => ({
    id: `${watchPlan.id}:${item.id}`,
    watchPlanID: watchPlan.id,
    tripID: watchPlan.tripID,
    watchItemID: item.id,
    watchItem: item,
    provider: provider ?? item.providerRef?.provider,
    status: 'scheduled',
    frequencyTier,
    requestedFrequencyMinutes,
    effectiveFrequencyMinutes,
    dateWindow,
    notificationPolicy
  }));
}

export function frequencyMinutesForTier(tier) {
  if (!Object.hasOwn(FREQUENCY_MINUTES, tier)) {
    throw new Error(`unknown monitor frequency tier: ${tier}`);
  }
  return FREQUENCY_MINUTES[tier];
}

export function transitionMonitorJob(job, action) {
  switch (action.type) {
    case 'autoCheck':
      if (datePart(action.now) > job.dateWindow?.endDate) {
        return { ...job, status: 'stopped', stoppedReason: 'dateWindowPassed', stoppedAt: action.now };
      }
      return job;
    case 'pause':
      return { ...job, status: 'paused', pausedAt: action.now };
    case 'end':
      return { ...job, status: 'stopped', stoppedReason: 'userEnded', stoppedAt: action.now };
    case 'markBooked':
      return { ...job, status: 'stopped', stoppedReason: 'booked', stoppedAt: action.now };
    default:
      throw new Error(`unknown monitor job action: ${action.type}`);
  }
}

export async function runMonitorJobTick({ job, registry, now, syncStore, previousState = {} }) {
  const batch = await collectWatchData(job.watchItem, { registry, now });
  const priceEvents = [];
  const availabilityEvents = [];

  for (const point of batch.pricePoints) {
    const scheduledPoint = {
      ...point,
      collectionMethod: 'scheduled',
      frequencyTier: job.frequencyTier,
      scheduledFrequencyMinutes: job.effectiveFrequencyMinutes
    };
    syncStore.appendRecord({ type: 'PricePoint', data: scheduledPoint });

    const previousCents = previousState.priceCents ?? job.watchItem.currentPriceCents ?? point.priceCents;
    const event = detectPriceEvent({
      previousCents,
      currentCents: point.priceCents,
      targetCents: job.watchItem.targetPriceCents ?? null
    });
    if (event.type !== 'none') {
      const priceEvent = {
        watchItemID: job.watchItemID,
        eventType: event.type,
        deltaCents: event.deltaCents,
        priceCents: point.priceCents,
        timestamp: now,
        deepLink: point.deepLink,
        bookingChannel: point.bookingChannel
      };
      priceEvents.push(priceEvent);
    }
  }

  for (const point of batch.availabilityPoints) {
    const scheduledPoint = {
      ...point,
      collectionMethod: 'scheduled',
      frequencyTier: job.frequencyTier,
      scheduledFrequencyMinutes: job.effectiveFrequencyMinutes
    };
    syncStore.appendRecord({ type: 'AvailabilityPoint', data: scheduledPoint });
    if (previousState.availabilityStatus && previousState.availabilityStatus !== 'available' && point.status === 'available') {
      const availabilityEvent = {
        watchItemID: job.watchItemID,
        eventType: 'becameAvailable',
        previousStatus: previousState.availabilityStatus,
        status: point.status,
        timestamp: now,
        deepLink: point.deepLink,
        bookingChannel: point.bookingChannel
      };
      availabilityEvents.push(availabilityEvent);
    }
  }

  for (const event of priceEvents) {
    syncStore.appendRecord({ type: 'PriceEvent', data: event });
  }
  for (const event of availabilityEvents) {
    syncStore.appendRecord({ type: 'AvailabilityEvent', data: event });
  }

  const emittedEvents = [...priceEvents, ...availabilityEvents];
  const eligible = emittedEvents.filter((event) => event.eventType === 'becameAvailable' || shouldPush(event.eventType));
  let notificationDecision = null;
  if (eligible.length > 0) {
    notificationDecision = {
      watchItemID: job.watchItemID,
      decision: 'notify',
      eventTypes: eligible.map((event) => event.eventType),
      reason: 'deterministicPolicy',
      timestamp: now
    };
    syncStore.appendRecord({ type: 'NotificationDecision', data: notificationDecision });
  }

  return { batch, events: emittedEvents, notificationDecision };
}

function datePart(value) {
  return String(value ?? '').slice(0, 10);
}
