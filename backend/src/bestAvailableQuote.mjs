import { collectWatchData } from './priceCollector.mjs';

export async function getBestAvailableQuotes({ watchItems, registry, now }, { watchItemIDs } = {}) {
  const selectedIDs = new Set(watchItemIDs ?? []);
  const targets = (watchItems ?? []).filter((item) => selectedIDs.size === 0 || selectedIDs.has(item.id));
  const results = [];

  for (const item of targets) {
    const providerRefs = item.providerRefs ?? (item.providerRef ? [item.providerRef] : []);
    const quotePoints = [];
    const rejected = [];

    for (const providerRef of providerRefs) {
      const batch = await collectWatchData({ ...item, providerRef }, { registry, now });
      quotePoints.push(...batch.pricePoints);
      rejected.push(...(batch.quoteCandidates ?? []), ...(batch.ineligibleExactQuotes ?? []));
    }

    quotePoints.sort((a, b) => a.totalPayablePrice.amountCents - b.totalPayablePrice.amountCents);
    const best = quotePoints[0] ? bestAvailableQuoteFromPoint(quotePoints[0], item) : null;

    results.push({
      watchItemID: item.id,
      bestAvailableQuote: best,
      officialChannelActions: quotePoints.map((point) => officialChannelActionFromPoint(point, item)),
      rejectedQuotes: rejected
    });
  }

  return { results };
}

function bestAvailableQuoteFromPoint(point, item) {
  return {
    watchItemID: point.watchItemID,
    provider: point.provider,
    concreteOfferID: point.concreteOfferID,
    exactQuoteID: point.exactQuoteID,
    totalPayablePrice: point.totalPayablePrice,
    quotedAt: point.quotedAt,
    staleAfter: point.staleAfter,
    quoteEntitlementSummary: point.quoteEntitlementSummary,
    deepLink: point.deepLink,
    collectionWindow: item.collectionWindow
  };
}

function officialChannelActionFromPoint(point, item) {
  return {
    watchItemID: point.watchItemID,
    provider: point.provider,
    concreteOfferID: point.concreteOfferID,
    totalPayablePrice: point.totalPayablePrice,
    quotedAt: point.quotedAt,
    staleAfter: point.staleAfter,
    quoteEntitlementSummary: point.quoteEntitlementSummary,
    deepLink: point.deepLink,
    collectionWindow: item.collectionWindow
  };
}
