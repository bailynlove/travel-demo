/**
 * Pulls a quote for a watch item through the provider proxy (which holds the
 * official key — never the phone) and shapes it as a PricePoint. No LLM.
 *
 * @param {{ id: string, providerRef: { provider: string, externalID: string } }} watchItem
 * @param {{ registry: Record<string, { getQuote(externalID: string): Promise<{ priceCents: number }> }>, now: string }} ctx
 * @returns {Promise<{ id: string, watchItemID: string, timestamp: string, priceCents: number, source: string }>}
 */
export async function collectPricePoint(watchItem, { registry, now }) {
  const { provider, externalID } = watchItem.providerRef;
  const client = registry[provider];
  if (!client) {
    throw new Error(`unknown provider: ${provider}`);
  }
  const quote = await client.getQuote(externalID);
  return {
    id: `${watchItem.id}@${now}`,
    watchItemID: watchItem.id,
    timestamp: now,
    priceCents: quote.priceCents,
    source: provider
  };
}
