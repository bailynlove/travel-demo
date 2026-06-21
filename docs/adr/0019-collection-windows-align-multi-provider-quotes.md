# Collection Windows Align Multi-Provider Quotes

ComparableSetMinTrend selects BestAvailableQuote from eligible, non-stale ExactQuote values in the same CollectionWindow, not from any provider quote that happens to arrive later. Late quotes may update the current BestAvailableQuote if they are still fresh and may become their own future trend point based on quotedAt, but they must not rewrite a closed historical window. This gives up retroactive completeness in exchange for an auditable curve that does not imply all provider prices were verified at the same moment.
