# Cold Start Prediction Does Not Drive Action Guidance

ForecastEngine may generate ColdStartPrediction from weak priors such as similar routes, nearby hotel areas, seasonality, and sparse recent signals, but DecisionGuidance must not turn that into "consider booking" or "observe" until PriceEvidenceSufficiency is met for the WatchItem category. This gives up some early decisiveness, but prevents a SOTA model from presenting low-evidence guesses as actionable booking advice.
