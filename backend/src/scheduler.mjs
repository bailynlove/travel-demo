import { collectPricePoint } from './priceCollector.mjs';
import { detectPriceEvent, shouldPush } from './priceEventDetector.mjs';

/**
 * One scheduler pass over all active watch items (the 定时盯盘 采集段, ADR-0002):
 * collect quote → append to sync store → detect price event → push if warranted.
 * No LLM anywhere; the phone does prediction separately.
 *
 * @param {{
 *   watchItems: Array<object>,
 *   registry: object,
 *   now: string,
 *   syncStore: { append: Function },
 *   pushGateway: { send: Function },
 *   previousPriceByWatch: Record<string, number>
 * }} ctx
 */
export async function runSchedulerTick({ watchItems, registry, now, syncStore, pushGateway, previousPriceByWatch }) {
  const collected = [];
  const pushes = [];
  const nextPrev = { ...previousPriceByWatch };

  for (const watch of watchItems) {
    if (!watch.isActive) continue;

    const point = await collectPricePoint(watch, { registry, now });
    collected.push(point);
    syncStore.append(point);

    const previousCents = nextPrev[watch.id] ?? watch.currentPriceCents ?? point.priceCents;
    const event = detectPriceEvent({
      previousCents,
      currentCents: point.priceCents,
      targetCents: watch.targetPriceCents ?? null
    });

    if (shouldPush(event.type)) {
      const push = {
        watchItemID: watch.id,
        title: watch.title ?? watch.id,
        type: event.type,
        deltaCents: event.deltaCents,
        priceCents: point.priceCents
      };
      await pushGateway.send(push);
      pushes.push(push);
    }

    nextPrev[watch.id] = point.priceCents;
  }

  return { collected, pushes, previousPriceByWatch: nextPrev };
}
