import { collectWatchData } from './priceCollector.mjs';

export async function openOfficialChannelAction({ watchItems, registry, now, syncStore }, { watchItemID, provider }) {
  const item = (watchItems ?? []).find((candidate) => candidate.id === watchItemID);
  if (!item) return { status: 404, body: { error: 'watch_item_not_found' } };

  const providerRef = providerRefFor(item, provider);
  if (!providerRef) return { status: 404, body: { error: 'provider_ref_not_found' } };

  const batch = await collectWatchData({ ...item, providerRef }, { registry, now });
  const point = batch.pricePoints[0];
  const action = point
    ? actionFromPoint(point, { now, refreshed: true })
    : fallbackAction({ item, providerRef, now, batch });

  syncStore?.appendRecord({ type: 'OfficialChannelAction', data: action });
  return { status: 200, body: { action } };
}

function providerRefFor(item, provider) {
  const refs = item.providerRefs ?? (item.providerRef ? [item.providerRef] : []);
  return refs.find((ref) => !provider || ref.provider === provider);
}

function actionFromPoint(point, { now, refreshed }) {
  return {
    id: `${point.watchItemID}@${now}:official-channel:${point.provider}`,
    watchItemID: point.watchItemID,
    provider: point.provider,
    concreteOfferID: point.concreteOfferID,
    exactQuoteID: point.exactQuoteID,
    totalPayablePrice: point.totalPayablePrice,
    quotedAt: point.quotedAt,
    staleAfter: point.staleAfter,
    quoteEntitlementSummary: point.quoteEntitlementSummary,
    deepLink: point.deepLink,
    openedAt: now,
    refreshed,
    needsRealtimeVerification: false
  };
}

function fallbackAction({ item, providerRef, now, batch }) {
  const availability = batch.dataAvailability?.[0];
  return {
    id: `${item.id}@${now}:official-channel:${providerRef.provider}`,
    watchItemID: item.id,
    provider: providerRef.provider,
    openedAt: now,
    refreshed: false,
    needsRealtimeVerification: true,
    verificationReason: availability?.reason ?? 'Could not refresh the provider quote'
  };
}
