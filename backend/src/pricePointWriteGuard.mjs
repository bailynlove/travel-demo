const CATEGORY_FRESHNESS_MINUTES = {
  flight: 20,
  lodging: 30,
  ticket: 6 * 60
};

/**
 * Turns a provider quote into a PricePoint only when it is an exact, usable
 * offer. Rejected quotes stay explainable but never pollute the price series.
 */
export function evaluateQuoteForPricePoint({ watchItem, quote, provider, now }) {
  const timestamp = now ?? new Date().toISOString();
  const quotedAt = quote?.quotedAt ?? quote?.capturedAt ?? timestamp;
  const staleAfter = quote?.staleAfter ?? quote?.expiresAt ?? fallbackStaleAfter(quotedAt, watchItem?.kind);
  const priceCents = totalPayableCents(quote);
  const concreteOfferID = concreteOfferIdentity(watchItem, quote);
  const currency = quote?.currency ?? quote?.totalPayablePrice?.currency ?? 'CNY';
  const quoteEntitlementSummary = quoteEntitlementSummaryFor(watchItem, quote);

  const rejection = rejectionReason({ quote, priceCents, concreteOfferID, quotedAt, staleAfter, now: timestamp, quoteEntitlementSummary });
  if (rejection) {
    return rejectedDecision({ watchItem, provider, quote, now: timestamp, reasonCode: rejection.code, reason: rejection.message });
  }

  const entitlementFailure = entitlementFailureReason(watchItem, quote);
  if (entitlementFailure) {
    return {
      decision: 'ineligible',
      ineligibleExactQuote: {
        id: exactQuoteID(watchItem, provider, concreteOfferID, quotedAt),
        watchItemID: watchItem.id,
        provider,
        concreteOfferID,
        totalPayablePrice: { amountCents: priceCents, currency },
        priceCents,
        currency,
        quotedAt,
        staleAfter,
        quoteEntitlementSummary,
        reasonCode: entitlementFailure.code,
        reason: entitlementFailure.message,
        deepLink: quote.deepLink
      },
      dataAvailability: dataAvailability(watchItem, provider, timestamp, 'ineligibleExactQuote', entitlementFailure.message),
      providerFallbackGuidance: fallbackGuidance(watchItem, provider, timestamp, entitlementFailure.code, entitlementFailure.message)
    };
  }

  const exactQuote = {
    id: exactQuoteID(watchItem, provider, concreteOfferID, quotedAt),
    watchItemID: watchItem.id,
    provider,
    concreteOfferID,
    totalPayablePrice: { amountCents: priceCents, currency },
    priceCents,
    currency,
    priceBasis: quote.priceBasis ?? quote.totalPayablePrice?.basis ?? 'totalPayable',
    priceComponents: priceComponentsFor(quote),
    quotedAt,
    staleAfter,
    quoteEntitlementSummary,
    deepLink: quote.deepLink,
    bookingChannel: quote.bookingChannel,
    rawTraceID: quote.rawTraceID ?? quote.rawTraceId
  };

  return {
    decision: 'accepted',
    exactQuote,
    pricePoint: pricePointFromExactQuote({ watchItem, exactQuote, now: timestamp }),
    dataAvailability: dataAvailability(watchItem, provider, timestamp, 'currentOnly', null)
  };
}

export function pricePointFromExactQuote({ watchItem, exactQuote, now }) {
  const point = {
    id: `${watchItem.id}@${now}`,
    watchItemID: watchItem.id,
    timestamp: now,
    priceCents: exactQuote.priceCents,
    totalPayablePrice: exactQuote.totalPayablePrice,
    currency: exactQuote.currency,
    source: exactQuote.provider,
    provider: exactQuote.provider,
    concreteOfferID: exactQuote.concreteOfferID,
    exactQuoteID: exactQuote.id,
    quotedAt: exactQuote.quotedAt,
    staleAfter: exactQuote.staleAfter,
    quoteEntitlementSummary: exactQuote.quoteEntitlementSummary
  };
  if (exactQuote.deepLink) point.deepLink = exactQuote.deepLink;
  if (exactQuote.bookingChannel) point.bookingChannel = exactQuote.bookingChannel;
  if (exactQuote.rawTraceID) point.rawTraceID = exactQuote.rawTraceID;
  if (exactQuote.priceBasis) point.priceBasis = exactQuote.priceBasis;
  if (exactQuote.priceComponents?.length) point.priceComponents = exactQuote.priceComponents;
  if (watchItem.collectionWindow) point.collectionWindow = watchItem.collectionWindow;
  return point;
}

export function classifyQuoteError(error) {
  const reason = error instanceof Error ? error.message : String(error);
  if (/unknown provider/i.test(reason)) {
    return { state: 'providerUnavailable', reasonCode: 'unknownProvider', reason };
  }
  if (/no exact|fuzzy|vague|ambiguous|起价|模糊|price/i.test(reason)) {
    return {
      state: 'quoteRejected',
      reasonCode: 'noExactPrice',
      reason: 'Provider did not return an exact TotalPayablePrice'
    };
  }
  return {
    state: 'providerUnavailable',
    reasonCode: 'providerUnavailable',
    reason: 'Provider is temporarily unavailable; Freego will retry later'
  };
}

function rejectionReason({ quote, priceCents, concreteOfferID, quotedAt, staleAfter, now, quoteEntitlementSummary }) {
  if (!quote || typeof quote !== 'object') return { code: 'missingQuote', message: 'Provider did not return a quote object' };
  if (quote.available === false || quote.availabilityStatus === 'unavailable') return { code: 'noInventory', message: 'Provider returned no available inventory' };
  if (isNonExactPriceSignal(quote.priceKind)) return { code: 'nonExactPriceSignal', message: 'Provider returned a non-exact price signal, not a current payable quote' };
  if (quote.priceKind === 'fuzzy' || quote.isFuzzyPrice === true || hasFuzzyPriceText(quote)) return { code: 'fuzzyPrice', message: 'Provider returned a fuzzy price instead of an exact TotalPayablePrice' };
  if (!Number.isInteger(priceCents) || priceCents <= 0) return { code: 'missingTotalPayablePrice', message: 'Provider quote is missing an exact TotalPayablePrice' };
  if (!concreteOfferID) return { code: 'missingConcreteOffer', message: 'Provider quote is missing a ConcreteOffer identity' };
  if (!quotedAt) return { code: 'missingQuotedAt', message: 'Provider quote is missing quotedAt' };
  if (!staleAfter) return { code: 'missingStaleAfter', message: 'Provider quote is missing staleAfter' };
  if (new Date(staleAfter).getTime() <= new Date(now).getTime()) return { code: 'staleQuote', message: 'Provider quote is already stale' };
  if (!quoteEntitlementSummary || typeof quoteEntitlementSummary !== 'object') return { code: 'missingEntitlementSummary', message: 'Provider quote is missing QuoteEntitlementSummary' };
  return null;
}

function entitlementFailureReason(watchItem, quote) {
  if (quote?.satisfiesEntitlementFloor === false || quote?.entitlementFloorSatisfied === false) {
    return { code: 'belowEntitlementFloor', message: 'Quote is exact but below the WatchItem EntitlementFloor' };
  }
  const floor = watchItem?.entitlementFloor ?? watchItem?.comparisonScope?.entitlementFloor;
  if (!floor) return null;
  const summary = quoteEntitlementSummaryFor(watchItem, quote) ?? {};
  if (floor.requiresCancelable && summary.cancelable !== true) return { code: 'belowEntitlementFloor', message: 'Quote does not satisfy required cancellation policy' };
  if (floor.requiresBreakfastIncluded && summary.breakfastIncluded !== true) return { code: 'belowEntitlementFloor', message: 'Quote does not satisfy required breakfast entitlement' };
  if (floor.requiresPrivateBathroom && summary.privateBathroom !== true) return { code: 'belowEntitlementFloor', message: 'Quote does not satisfy required private bathroom entitlement' };
  if (floor.requiresBaggageIncluded && summary.baggageIncluded !== true) return { code: 'belowEntitlementFloor', message: 'Quote does not satisfy required baggage entitlement' };
  return null;
}

function rejectedDecision({ watchItem, provider, quote, now, reasonCode, reason }) {
  return {
    decision: 'rejected',
    quoteCandidate: {
      id: `${watchItem.id}@${now}:quote-candidate`,
      watchItemID: watchItem.id,
      provider,
      reasonCode,
      reason,
      rawPriceText: quote?.priceText ?? quote?.displayPrice ?? quote?.price,
      deepLink: quote?.deepLink
    },
    dataAvailability: dataAvailability(watchItem, provider, now, 'quoteRejected', reason),
    providerFallbackGuidance: fallbackGuidance(watchItem, provider, now, reasonCode, reason)
  };
}

function dataAvailability(watchItem, provider, timestamp, state, reason) {
  return {
    watchItemID: watchItem.id,
    provider,
    timestamp,
    state,
    reason
  };
}

function fallbackGuidance(watchItem, provider, timestamp, reasonCode, reason) {
  return {
    id: `${watchItem.id}@${timestamp}:fallback:${reasonCode}`,
    watchItemID: watchItem.id,
    provider,
    timestamp,
    reasonCode,
    message: reason
  };
}

function totalPayableCents(quote) {
  if (!quote || typeof quote !== 'object') return null;
  if (Number.isInteger(quote.totalPayablePrice?.amountCents)) return quote.totalPayablePrice.amountCents;
  if (Number.isInteger(quote.totalPayablePriceCents)) return quote.totalPayablePriceCents;
  if (Number.isInteger(quote.priceCents)) return quote.priceCents;
  return parseCnyToCents(quote.totalPayablePrice?.amount ?? quote.priceText ?? quote.displayPrice);
}

function priceComponentsFor(quote) {
  const components = quote?.priceComponents ?? quote?.totalPayablePrice?.components ?? [];
  if (!Array.isArray(components)) return [];
  return components
    .filter((component) => component && Number.isInteger(component.amountCents))
    .map((component) => ({
      label: component.label ?? component.type ?? 'component',
      amountCents: component.amountCents,
      currency: component.currency ?? quote?.currency ?? quote?.totalPayablePrice?.currency ?? 'CNY'
    }));
}

function concreteOfferIdentity(watchItem, quote) {
  return String(
    quote?.concreteOfferID ??
    quote?.concreteOffer?.id ??
    quote?.offerID ??
    quote?.raw?.id ??
    watchItem?.providerRef?.externalID ??
    ''
  );
}

function quoteEntitlementSummaryFor(watchItem, quote) {
  if (quote?.quoteEntitlementSummary === null) return null;
  return quote?.quoteEntitlementSummary ?? quote?.entitlementSummary ?? quote?.entitlements;
}

function fallbackStaleAfter(quotedAt, kind) {
  const minutes = CATEGORY_FRESHNESS_MINUTES[kind] ?? 30;
  const date = new Date(quotedAt);
  if (Number.isNaN(date.getTime())) return null;
  return new Date(date.getTime() + minutes * 60 * 1000).toISOString();
}

function exactQuoteID(watchItem, provider, concreteOfferID, quotedAt) {
  return `${watchItem.id}:${provider}:${concreteOfferID}:${quotedAt}`;
}

function hasFuzzyPriceText(quote) {
  const text = [quote.priceText, quote.displayPrice, quote.price, quote.totalPayablePrice?.amount]
    .filter((value) => typeof value === 'string')
    .join(' ');
  return /[xX]/.test(text) || /起|from/i.test(text);
}

function isNonExactPriceSignal(kind) {
  return ['predicted', 'prediction', 'historical', 'historicalReference', 'average', 'platformAverage', 'searchAverage'].includes(kind);
}

function parseCnyToCents(value) {
  if (typeof value === 'number' && Number.isFinite(value)) return Math.round(value * 100);
  if (typeof value !== 'string') return null;
  if (/[xX]/.test(value)) return null;
  const normalized = value.replace(/[￥¥,\s]/g, '');
  if (!/^\d+(\.\d+)?$/.test(normalized)) return null;
  return Math.round(Number(normalized) * 100);
}
