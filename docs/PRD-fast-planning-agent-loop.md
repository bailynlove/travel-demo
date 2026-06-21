# PRD: 快速模式规划 Agent Loop

## Problem Statement

旅人助手当前在生成规划时，快速模式和深度搜索模式都会让用户长时间停留在 `...` 状态，首个可见输出 token 太慢，几乎无法完成生成。用户无法判断系统是在加载模型、搜索资料、整理攻略，还是生成专辑 JSON；终止和失败也容易让人担心是否保存了半成品。

同时，现有「快速模式 = 非思考、受限 ReAct」的语义已经不适合默认生成规划入口。用户现在期望快速模式也能思考、能搜索、能整理攻略，并最终生成可保存的旅行专辑，但完整 album JSON 不应该作为聊天正文暴露给用户。

## Solution

将快速模式改为默认的 Swift 驱动规划 Agent Loop。用户从生成规划页面进入旅人助手后，系统默认使用快速模式，隐藏深度搜索模式切换入口。快速模式会展示可折叠思考、阶段进度、攻略正文摘要和最终专辑卡片。

规划 Agent Loop 由 Swift 拥有控制流：

1. 端侧 Qwen 根据生成规划页面信息拆解搜索项目。
2. 薄后端的搜索 Skill Proxy 执行 FlyAI 等搜索 skill，只返回结构化搜索结果，不运行 LLM。
3. 端侧 Qwen 阅读搜索结果，生成用户可见的攻略正文摘要。
4. 端侧内置的结构化专辑生成 Skill 读取 PlanningRequest、攻略正文摘要和采纳攻略资料，生成 compact AlbumDraft；Swift 构建完整 TravelPlanAlbum。
5. 草稿 / 专辑 JSON 不展示为聊天正文，只用于专辑卡片和 Trip 数据。
6. 只有完整专辑成功构建并通过校验后，才保存 Trip 与被采用的 Place / GuideCard。

深度搜索模式暂时隐藏，未来可作为更自由、更长链路的 agent loop 重新设计。

## User Stories

1. As a trip planner, I want 快速模式 to be the default generation path, so that I can start planning without choosing between confusing modes.
2. As a trip planner, I want the deep search toggle hidden, so that I am not exposed to an unfinished or slow planning mode.
3. As a trip planner, I want 快速模式 to think, so that generated plans can use multi-step reasoning instead of a shallow instant reply.
4. As a trip planner, I want the assistant to show progress immediately, so that I know the app is actively working instead of frozen at `...`.
5. As a trip planner, I want to see a collapsible thinking section, so that I can inspect the model's reasoning without cluttering the conversation.
6. As a trip planner, I want thinking collapsed by default, so that the main conversation remains readable.
7. As a trip planner, I want the assistant to search for relevant travel information, so that the plan is grounded in current POI and guide data.
8. As a trip planner, I want search to run through a reliable backend proxy, so that phone battery, package size, network retries, and API key handling do not make the app fragile.
9. As a trip planner, I want search results to be summarized into readable guide text, so that I can understand the recommendation before seeing the final album.
10. As a trip planner, I want the guide text to appear in the assistant bubble, so that the wait produces useful visible content.
11. As a trip planner, I want the assistant to generate a dedicated album card, so that I can open the generated Trip from the conversation.
12. As a trip planner, I do not want raw album JSON displayed, so that the conversation stays human-readable.
13. As a trip planner, I want incomplete album JSON to fail safely, so that no broken trip is saved.
14. As a trip planner, I want stopping generation to avoid saving partial results, so that my official trip records remain clean.
15. As a trip planner, I want the assistant to preserve the readable guide summary on failure, so that useful work is not lost when the album step fails.
16. As a trip planner, I want only adopted guide material saved, so that my reusable Place and GuideCard library is not polluted by every search candidate.
17. As a trip planner, I want saved Place and GuideCard data to be reusable across trips, so that the app gets better over time.
18. As a trip planner, I want the final Trip and adopted guide material committed together, so that the app never shows a trip without its supporting guide context.
19. As a trip planner, I want fast first visible progress, so that the planning experience feels alive even if final album generation takes longer.
20. As a developer, I want stage-level timing metrics, so that I can tell whether slowness is model loading, search, prefill, guide writing, or album generation.
21. As a developer, I want tests around the whole planning session behavior, so that refactors do not accidentally re-expose raw JSON or save partial trips.
22. As a developer, I want the backend search proxy tested as a pure data boundary, so that no cloud LLM behavior enters the architecture.
23. As a developer, I want fake engines and fake search results to drive deterministic tests, so that the agent loop is testable without real network or model calls.
24. As a developer, I want deep search code preserved but not reachable from UI, so that future exploration can continue without blocking this default path.
25. As a developer, I want the PRD to respect the updated domain language, so that issue titles and implementation names do not revive the old fast/non-thinking ambiguity.

## Implementation Decisions

- Fast mode is redefined as the default planning Agent Loop. It may use Qwen thinking and should not be interpreted as non-thinking mode.
- Deep search mode is hidden from the product UI for now. Existing deep search implementation can remain in code and tests, but new user-facing generation defaults to fast mode.
- Swift owns the planning Agent Loop control flow. The model is called at fixed nodes rather than being allowed to freely choose the next step.
- The first model node turns the PlanningRequest into structured search tasks.
- Search execution happens through a Search Skill Proxy on the thin backend. The proxy can adapt FlyAI search skills or similar providers, but it must remain pure data I/O and must not run LLM inference.
- The second model node reads structured search results and produces a user-visible guide summary.
- The third model node is the structured album generation Skill. It is an app-internal prompt skill running on the device model, not an external agent skill and not a backend LLM.
- The third model node outputs compact AlbumDraft; Swift builds the canonical TravelPlanAlbum and validates it before persistence.
- AlbumDraft / TravelPlanAlbum JSON is an internal artifact. It must not be rendered as assistant chat text.
- The conversation should render visible progress across stages, including search decomposition, search execution, guide summary generation, and album generation.
- The conversation should render collapsible thinking for fast mode.
- The conversation should render the guide summary as readable assistant content.
- The conversation should render a final album card only after album JSON parses and validates.
- Adopted search material is saved as Place / GuideCard only when the final album is successfully committed.
- Search candidates that are not adopted by the final album are not saved to the long-term data layer.
- Trip, adopted Place, and adopted GuideCard records should be committed together as a complete album submission.
- Stop, cancellation, parse failure, search failure, and validation failure must not save a partial Trip.
- Failure states may keep readable assistant text and guide summary in the conversation.
- Developer-mode metrics should expose stage timing and first visible progress timing, not only final PP/TG throughput.
- Existing endpoint and repository boundaries should be reused where possible; new interfaces should be introduced at the highest seam that can cover the whole feature.
- ADR 0005 is the guiding architecture decision for this feature.

## Testing Decisions

- Tests should verify external behavior through public seams: conversation session behavior, planning outcome behavior, backend search proxy behavior, and persistence behavior.
- Tests should avoid asserting private helper names or implementation ordering except where the public state machine stages are themselves user-visible behavior.
- The highest-value seam is the conversation session generation flow with a fake LLM engine and fake search proxy. This should verify progress visibility, thinking visibility, guide summary rendering, hidden JSON, album card rendering, cancellation, and persistence.
- Planning tests should cover successful album JSON generation, malformed JSON, incomplete JSON, and validation failure.
- Backend tests should cover the Search Skill Proxy as pure data I/O: request shape, result shape, provider failure, timeout, and no LLM execution.
- Persistence tests should cover complete album submission: Trip and adopted Place / GuideCard are saved together, while failed or stopped generations save nothing.
- UI/presentation tests should cover deep search toggle hidden, fast mode default, thinking collapsible, guide summary visible, raw JSON hidden, and album card visible only on success.
- Performance tests or deterministic timing harnesses should cover first visible progress and stage timing budgets. They can use fake delays to verify the UI reports progress before final album generation.
- Existing prior art includes conversation generation tests, planning parse-failure tests, stop-generation tests, SwiftData persistence tests, and backend API tests.

## Out of Scope

- Implementing the future deep search mode as a free agent loop.
- Deleting existing deep search code.
- Running any LLM inference on the backend.
- Showing raw AlbumDraft / TravelPlanAlbum JSON in the conversation.
- Persisting unadopted search candidates.
- Building full provider coverage for every FlyAI search capability in the first slice.
- Optimizing final model quality beyond the new loop shape, schema, and safe persistence behavior.
- Reworking the memory system beyond saving adopted Place / GuideCard data.

## Further Notes

- The backend server is available and may be used for public network requests and provider integration.
- The backend remains thin: it can hold network credentials, perform HTTP requests, normalize provider responses, cache, retry, and timeout, but it must not perform model reasoning.
- Fast mode keeps its product name, but the domain meaning has changed. It is now the default planning Agent Loop and can use thinking.
- Deep search mode remains a future product surface and may later own a freer, longer-running agent loop.
- This PRD should be broken into tracer-bullet implementation issues after acceptance.
