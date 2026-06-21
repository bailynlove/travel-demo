# Stale Quotes Are History, Not Current Offers

ExactQuote must carry quotedAt and staleAfter. Once stale, it may remain in PriceTrend and WatchRunTrace as historical evidence, but it must not be used as the current BestAvailableQuote, a WatchPlanCostSnapshot unbooked-line total, or the default OfficialChannelAction price. This adds refresh friction before outbound booking links, but prevents Freego from presenting old provider prices as live offers.
