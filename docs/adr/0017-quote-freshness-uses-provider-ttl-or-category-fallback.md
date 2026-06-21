# Quote Freshness Uses Provider TTL Or Category Fallback

ExactQuote.staleAfter is derived from the Provider's TTL or explicit expiration time when available; otherwise Freego uses a conservative category fallback. WatchFrequency remains the user's chosen polling cadence and must not be treated as a quote-validity window, so a quote can become stale before the next scheduled MonitorJob and require a refresh before an OfficialChannelAction. This adds some verification friction, but avoids presenting old provider prices as current offers.
