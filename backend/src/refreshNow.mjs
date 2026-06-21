import { collectWatchData } from './priceCollector.mjs';

export async function refreshNow({ watchItems, registry, now, syncStore }, { watchItemIDs }) {
  const selected = new Set(watchItemIDs ?? []);
  const targets = (watchItems ?? []).filter((item) => selected.size === 0 || selected.has(item.id));
  const pricePoints = [];
  const availabilityPoints = [];
  const dataAvailability = [];

  for (const item of targets) {
    const batch = await collectWatchData(item, { registry, now });
    for (const point of batch.pricePoints) {
      const manualPoint = { ...point, collectionMethod: 'manualRefresh' };
      pricePoints.push(manualPoint);
      syncStore?.appendRecord({ type: 'PricePoint', data: manualPoint });
    }
    for (const point of batch.availabilityPoints) {
      const manualPoint = { ...point, collectionMethod: 'manualRefresh' };
      availabilityPoints.push(manualPoint);
      syncStore?.appendRecord({ type: 'AvailabilityPoint', data: manualPoint });
    }
    for (const availability of batch.dataAvailability) {
      dataAvailability.push(availability);
      syncStore?.appendRecord({ type: 'PriceDataAvailability', data: availability });
    }
  }

  return {
    pricePoints,
    availabilityPoints,
    dataAvailability,
    cooldownRemainingSeconds: 60
  };
}
