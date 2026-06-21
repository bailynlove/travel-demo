import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createPostBookingWatch, evaluatePostBookingOpportunity } from '../src/postBookingWatch.mjs';

test('PostBookingWatch is opt-in and requires flexible booking terms', () => {
  const booking = bookingConfirmation();

  assert.equal(createPostBookingWatch({ bookingConfirmation: booking, enabledByUser: false }).enabled, false);
  assert.throws(
    () => createPostBookingWatch({ bookingConfirmation: { ...booking, flexibleBookingTerms: null }, enabledByUser: true }),
    /flexible booking terms required/
  );

  const watch = createPostBookingWatch({ bookingConfirmation: booking, enabledByUser: true });

  assert.equal(watch.enabled, true);
  assert.equal(watch.tone, 'weak');
  assert.doesNotMatch(watch.message, /后悔|亏了|错过|马上/);
});

test('PostBookingOpportunity requires an exact quote and positive net savings after change costs', () => {
  const booking = bookingConfirmation();
  const watch = createPostBookingWatch({ bookingConfirmation: booking, enabledByUser: true });

  const fromPrediction = evaluatePostBookingOpportunity({
    postBookingWatch: watch,
    candidate: {
      sourceRecordType: 'Prediction',
      priceCents: 38_000
    }
  });
  const belowThreshold = evaluatePostBookingOpportunity({
    postBookingWatch: watch,
    candidate: {
      sourceRecordType: 'PricePoint',
      totalPayablePrice: { amountCents: 42_800, currency: 'CNY' },
      provider: 'meituan',
      concreteOfferID: 'MU515/economy'
    }
  });
  const opportunity = evaluatePostBookingOpportunity({
    postBookingWatch: watch,
    candidate: {
      sourceRecordType: 'PricePoint',
      totalPayablePrice: { amountCents: 40_000, currency: 'CNY' },
      provider: 'meituan',
      concreteOfferID: 'MU515/economy'
    }
  });

  assert.equal(fromPrediction.decision, 'ignore');
  assert.equal(fromPrediction.reasonCode, 'notExactQuote');
  assert.equal(belowThreshold.decision, 'ignore');
  assert.equal(belowThreshold.reasonCode, 'netSavingsBelowThreshold');
  assert.equal(opportunity.decision, 'postBookingOpportunity');
  assert.equal(opportunity.netSavingsCents, 2_600);
  assert.doesNotMatch(opportunity.message, /后悔|亏了|错过|马上/);
});

function bookingConfirmation() {
  return {
    id: 'booking-flight',
    watchItemID: 'flight',
    provider: 'fliggy',
    concreteOfferID: 'MU515/economy',
    actualBookedPrice: { amountCents: 43_600, currency: 'CNY' },
    flexibleBookingTerms: {
      changeCostCents: 1_000,
      minNetSavingsCents: 2_000,
      refundableUntil: '2026-06-24T12:00:00Z'
    }
  };
}
