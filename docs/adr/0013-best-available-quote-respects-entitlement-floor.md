# Best Available Quote Respects Entitlement Floor

BestAvailableQuote only considers ExactQuote values that satisfy the user's EntitlementFloor in the current ComparisonScope. This means a cheaper non-cancellable hotel, no-baggage flight, or wrong-date ticket can be recorded as an ineligible exact quote, but it must not drive the default lowest-price curve or total snapshot. The trade-off is fewer headline-low prices, in exchange for prices that match the user's usable booking constraints.
