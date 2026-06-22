# Fast planning uses host-owned album construction

Fast planning uses a bounded flow where the model emits lightweight Search Intents, the host completes executable Search Tasks and bounded supplemental searches, the model selects an Item Plan from search results, and the host builds/saves the TravelPlanAlbum before asking the model for Final Prose. We choose this over asking the model to write AlbumDraft or TravelPlanAlbum JSON because album validity has hard product constraints (day count, lodging, daily restaurants, real candidate IDs, saved card display) that are cheaper and more reliable to enforce in host code than through local-model prompting.

**Considered Options**

- Ask the model to generate full AlbumDraft / TravelPlanAlbum JSON, with repair fallbacks.
- Ask the model to call a broad buildTravelAlbum tool with nested draft data.
- Keep structure in host code and let the model emit only Search Intents, Item Plan choices, and Final Prose.

**Consequences**

The model has less expressive freedom during album construction, but fast planning becomes easier to validate, retry, and debug. If the initial search results do not satisfy the Minimum Album Shape, the host supplements searches up to a bounded retry limit before failing the plan. Richer exploratory planning belongs in deep search mode, not the default fast-planning path.
