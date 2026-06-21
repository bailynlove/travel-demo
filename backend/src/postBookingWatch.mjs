export function createPostBookingWatch({ bookingConfirmation, enabledByUser }) {
  const terms = bookingConfirmation.flexibleBookingTerms;
  if (enabledByUser && !terms) {
    throw new Error('flexible booking terms required');
  }
  return {
    id: `${bookingConfirmation.id}:post-booking-watch`,
    bookingConfirmationID: bookingConfirmation.id,
    watchItemID: bookingConfirmation.watchItemID,
    enabled: enabledByUser === true,
    tone: 'weak',
    bookedAmountCents: bookingConfirmation.actualBookedPrice.amountCents,
    currency: bookingConfirmation.actualBookedPrice.currency ?? 'CNY',
    flexibleBookingTerms: terms ?? null,
    message: enabledByUser
      ? '已开启低频观察，仅在扣除退改成本后仍有明确节省空间时提醒'
      : '预订后普通盯盘已关闭'
  };
}

export function evaluatePostBookingOpportunity({ postBookingWatch, candidate }) {
  if (!postBookingWatch.enabled) {
    return { decision: 'ignore', reasonCode: 'postBookingWatchDisabled' };
  }
  if (!isExactQuoteCandidate(candidate)) {
    return { decision: 'ignore', reasonCode: 'notExactQuote' };
  }

  const terms = postBookingWatch.flexibleBookingTerms ?? {};
  const currentAmount = candidate.totalPayablePrice.amountCents;
  const changeCost = terms.changeCostCents ?? terms.cancelCostCents ?? 0;
  const netSavingsCents = postBookingWatch.bookedAmountCents - currentAmount - changeCost;
  const minNetSavings = terms.minNetSavingsCents ?? 0;
  if (netSavingsCents < minNetSavings) {
    return { decision: 'ignore', reasonCode: 'netSavingsBelowThreshold', netSavingsCents };
  }

  return {
    decision: 'postBookingOpportunity',
    reasonCode: 'netSavingsQualified',
    watchItemID: postBookingWatch.watchItemID,
    provider: candidate.provider,
    concreteOfferID: candidate.concreteOfferID,
    currentAmountCents: currentAmount,
    netSavingsCents,
    message: `发现一个可选的更低价机会，扣除退改成本后约可节省 ¥${Math.round(netSavingsCents / 100)}`
  };
}

function isExactQuoteCandidate(candidate) {
  return candidate?.sourceRecordType === 'PricePoint' &&
    Number.isInteger(candidate.totalPayablePrice?.amountCents) &&
    Boolean(candidate.concreteOfferID);
}
