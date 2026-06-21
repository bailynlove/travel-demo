/**
 * Pulls a quote for a watch item through the provider proxy (which holds the
 * official key — never the phone) and shapes it as a PricePoint. No LLM.
 *
 * @param {{ id: string, providerRef: { provider: string, externalID: string, kind?: string, query?: object } }} watchItem
 * @param {{ registry: Record<string, { getQuote(input: string | object): Promise<{ priceCents: number, deepLink?: string }> }>, now: string }} ctx
 * @returns {Promise<{ id: string, watchItemID: string, timestamp: string, priceCents: number, source: string, deepLink?: string }>}
 */
export async function collectPricePoint(watchItem, { registry, now }) {
  const { provider, quote } = await quoteForWatchItem(watchItem, { registry });
  return pricePointFromQuote(watchItem, quote, provider, now);
}

export async function collectWatchData(watchItem, { registry, now }) {
  try {
    const { provider, quote } = await quoteForWatchItem(watchItem, { registry });
    const pricePoint = pricePointFromQuote(watchItem, quote, provider, now);
    const availabilityPoints = quote.availabilityStatus ? [{
      id: `${watchItem.id}@${now}:availability`,
      watchItemID: watchItem.id,
      timestamp: now,
      status: quote.availabilityStatus,
      reservationOpensAt: quote.reservationOpensAt,
      bookableDate: quote.bookableDate,
      remainingInventory: quote.remainingInventory,
      demandLevel: quote.demandLevel,
      source: provider,
      bookingChannel: quote.bookingChannel,
      deepLink: quote.deepLink
    }] : [];
    return {
      pricePoints: [pricePoint],
      availabilityPoints,
      dataAvailability: [{
        watchItemID: watchItem.id,
        state: 'currentOnly',
        reason: null
      }]
    };
  } catch (error) {
    const provider = watchItem.providerRef?.provider ?? 'unknown';
    const reason = error instanceof Error ? error.message : String(error);
    return {
      pricePoints: [],
      availabilityPoints: [{
        id: `${watchItem.id}@${now}:provider-unavailable`,
        watchItemID: watchItem.id,
        timestamp: now,
        status: 'providerUnavailable',
        source: provider,
        reason
      }],
      dataAvailability: [{
        watchItemID: watchItem.id,
        state: 'providerUnavailable',
        reason
      }]
    };
  }
}

async function quoteForWatchItem(watchItem, { registry }) {
  const { provider, externalID } = watchItem.providerRef;
  const client = registry[provider];
  if (!client) {
    throw new Error(`unknown provider: ${provider}`);
  }
  const lookupRef = watchItem.providerRef.kind || watchItem.providerRef.query
    ? watchItem.providerRef
    : externalID;
  const quote = await client.getQuote(lookupRef);
  return { provider, quote };
}

function pricePointFromQuote(watchItem, quote, provider, now) {
  const point = {
    id: `${watchItem.id}@${now}`,
    watchItemID: watchItem.id,
    timestamp: now,
    priceCents: quote.priceCents,
    source: provider
  };
  if (quote.deepLink) point.deepLink = quote.deepLink;
  if (quote.bookingChannel) point.bookingChannel = quote.bookingChannel;
  return point;
}
