/**
 * Decide whether a new price warrants a push. No LLM — pure logic (ADR-0002).
 * belowTarget (reached the user's target) takes precedence over a plain drop.
 *
 * @param {{ previousCents: number, currentCents: number, targetCents: number|null }} input
 * @returns {{ type: 'belowTarget'|'drop'|'rise'|'none', deltaCents: number }}
 */
export function detectPriceEvent({ previousCents, currentCents, targetCents }) {
  const deltaCents = currentCents - previousCents;

  if (targetCents != null && currentCents <= targetCents) {
    return { type: 'belowTarget', deltaCents };
  }
  if (deltaCents < 0) {
    return { type: 'drop', deltaCents };
  }
  if (deltaCents > 0) {
    return { type: 'rise', deltaCents };
  }
  return { type: 'none', deltaCents: 0 };
}

/** Whether a detected event should trigger an APNs push. */
export function shouldPush(eventType) {
  return eventType === 'belowTarget' || eventType === 'drop';
}
