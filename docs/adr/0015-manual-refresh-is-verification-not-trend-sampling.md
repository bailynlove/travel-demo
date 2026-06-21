# Manual Refresh Is Verification, Not Trend Sampling

ManualPriceRefresh may update the current BestAvailableQuote and count as one recent successful verification, but it must not satisfy the historical trend requirement for PriceEvidenceSufficiency. Trend evidence should come primarily from spaced scheduled collection, because dense user-triggered refreshes can create a misleading price series and make ForecastEngine overstate confidence.
