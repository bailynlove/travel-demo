# Fast planning shows host step traces, not model token streams

Fast planning displays a step trace built from host events (recognized intent, search execution, retries, item planning, album build, final prose) rather than streaming raw model thoughts, JSON, or tool parameters to ordinary users. The execution order builds and saves the album before generating Final Prose so the prose has a canonical fact source, while the successful result display can show Final Prose before the album card as an introduction.

**Considered Options**

- Stream raw model thinking and JSON/tool output in the chat bubble.
- Hide all intermediate process details until success or failure.
- Show a productized host step trace, with raw model/search diagnostics available only in developer mode.

**Consequences**

The user sees stable, localized progress without malformed JSON or pseudo-tool calls leaking into the conversation. Developer mode remains useful for debugging provider failures, retries, and protocol deviations. UI tests and diagnostics should use the same fast-planning stage vocabulary as the Agent Loop. Legacy stage names such as guideSummary or albumGeneration may be kept temporarily as storage or enum compatibility shims, but new UI, logs, errors, and diagnostics should use the canonical stage names.
