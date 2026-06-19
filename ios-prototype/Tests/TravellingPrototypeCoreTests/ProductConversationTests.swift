import XCTest
@testable import TravellingPrototypeCore

/// #28 — conversation session: user turn + streamed assistant reply in order.
@MainActor
final class ProductConversationTests: XCTestCase {
    private func albumJSON(title: String = "关西的初夏") -> String {
        """
        {
          "title": "\(title)",
          "destinations": ["大阪", "京都", "奈良"],
          "dayCount": 3,
          "cover": {
            "title": "\(title)",
            "subtitle": "大阪・京都・奈良 3 天",
            "themeColorToken": "kansaiEarlySummerCover"
          },
          "keySuggestions": ["清晨清水寺错峰", "黄昏伏见稻荷看日落"],
          "trip": {
            "title": "\(title)",
            "subtitle": "大阪・京都・奈良 3 天",
            "todayIndex": 1,
            "albumThemeColorToken": "kansaiEarlySummerCover",
            "days": [
              {
                "id": 0,
                "city": "大阪",
                "theme": "抵达与心斋桥",
                "tone": "terra",
                "stops": [
                  {
                    "id": "osaka-castle",
                    "time": "10:00",
                    "kind": "景点",
                    "name": "大阪城",
                    "duration": "90m",
                    "tone": "terra",
                    "meta": "建议上午到达",
                    "isWatched": false,
                    "isVerified": true
                  }
                ]
              },
              {
                "id": 1,
                "city": "京都",
                "theme": "东山慢走",
                "tone": "sand",
                "stops": [
                  {
                    "id": "kiyomizu",
                    "time": "08:30",
                    "kind": "景点",
                    "name": "清水寺",
                    "duration": "120m",
                    "tone": "sand",
                    "meta": "建议清晨避开人流",
                    "isWatched": true,
                    "isVerified": true
                  }
                ]
              },
              {
                "id": 2,
                "city": "奈良",
                "theme": "公园与博物馆",
                "tone": "sage",
                "stops": [
                  {
                    "id": "nara-park",
                    "time": "09:30",
                    "kind": "自然",
                    "name": "奈良公园",
                    "duration": "100m",
                    "tone": "sage",
                    "meta": "保留半日慢逛",
                    "isWatched": false,
                    "isVerified": true
                  }
                ]
              }
            ]
          }
        }
        """
    }

    func testSessionAppendsUserTurnAndStreamsAssistantReplyInOrder() async {
        let engine = ScriptedLLMEngine(responses: ["你好世界"])
        let session = ConversationSession(engine: engine)

        await session.send("在吗")

        XCTAssertEqual(session.messages.count, 2)
        XCTAssertEqual(session.messages[0].role, .user)
        XCTAssertEqual(session.messages[0].text, "在吗")
        XCTAssertEqual(session.messages[1].role, .assistant)
        XCTAssertEqual(session.messages[1].text, "你好世界", "assembled from in-order streamed tokens")
        XCTAssertFalse(session.isBusy)
    }

    func testEmptyInputIsIgnored() async {
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: ["x"]))
        await session.send("   ")
        XCTAssertTrue(session.messages.isEmpty)
    }

    func testMultipleTurnsAccumulate() async {
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: ["甲", "乙"]))
        await session.send("一")
        await session.send("二")
        XCTAssertEqual(session.messages.map(\.role), [.user, .assistant, .user, .assistant])
        XCTAssertEqual(session.messages[3].text, "乙")
    }

    func testSessionExtractsAlbumJSONFromAssistantReplyAndKeepsAdviceText() async {
        let reply = """
        ## 这次建议

        把京都东山放在第 2 天，清晨先去清水寺。

        ```json
        \(albumJSON())
        ```
        """
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: [reply]))

        await session.send("帮我规划关西")

        XCTAssertEqual(session.messages.count, 2)
        XCTAssertEqual(session.messages[1].role, .assistant)
        XCTAssertTrue(session.messages[1].text.contains("京都东山放在第 2 天"))
        XCTAssertFalse(session.messages[1].text.contains("```json"))
        XCTAssertEqual(session.messages[1].album?.title, "关西的初夏")
        XCTAssertEqual(session.messages[1].album?.trip.days.count, 3)
        XCTAssertEqual(session.messages[1].album?.cover.themeColorToken, .kansaiEarlySummerCover)
    }

    func testSessionKeepsOriginalReplyWhenAlbumJSONIsMalformed() async {
        let reply = """
        ## 这次建议

        ```json
        {"title":"坏数据"
        ```
        """
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: [reply]))

        await session.send("帮我规划")

        XCTAssertNil(session.messages[1].album)
        XCTAssertTrue(session.messages[1].text.contains("```json"), "invalid payload should remain visible instead of being dropped")
    }

    func testAssistantMarkdownBlocksPreserveParagraphListAndTableStructure() {
        let markdown = """
        第一天先错峰。

        - 清水寺
        - 伏见稻荷

        | 时间 | 安排 |
        | --- | --- |
        | 08:30 | 清水寺 |
        | 16:30 | 伏见稻荷 |
        """

        let blocks = AssistantMarkdownRenderer.blocks(from: markdown)

        XCTAssertEqual(blocks, [
            .paragraph("第一天先错峰。"),
            .list(["清水寺", "伏见稻荷"]),
            .table(headers: ["时间", "安排"], rows: [["08:30", "清水寺"], ["16:30", "伏见稻荷"]])
        ])
    }

    func testPlanningGenerationStreamsThroughPlannerAndPersistsTrip() async throws {
        let reply = """
        端侧研究：清晨先去清水寺，午后伏见稻荷。

        ```json
        \(albumJSON(title: "大阪 · 京都"))
        ```
        """
        let engine = ScriptedLLMEngine(responses: ["query", "extract", reply])
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store)

        XCTAssertEqual(session.messages.count, 2)
        XCTAssertEqual(session.messages.map(\.role), [.user, .assistant])
        XCTAssertTrue(session.messages[1].text.contains("端侧研究"))
        XCTAssertEqual(session.messages[1].album?.trip.title, "大阪 · 京都")
        XCTAssertEqual(session.messages[1].album?.cover.themeColorToken, .kansaiEarlySummerCover)
        XCTAssertEqual(store.trips.count, 1)
        XCTAssertEqual(store.currentProjection.title, "大阪 · 京都")
        let prompts = await engine.promptCount
        XCTAssertEqual(prompts, 3, "deep generation must use the planning workflow, not quick chat")
    }

    func testPlanningGenerationUsesModelAlbumPayloadInsteadOfFixedTemplate() async throws {
        let reply = """
        ## 金泽慢旅

        请按这份模型规划生成专辑。

        ```json
        \(albumJSON(title: "金泽慢旅"))
        ```
        """
        let engine = ScriptedLLMEngine(responses: ["query", "extract", reply])
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "金泽慢旅")
        XCTAssertEqual(store.trips.first?.title, "金泽慢旅")
        XCTAssertEqual(store.currentProjection.days[0].stops[0].name, "大阪城")
        XCTAssertEqual(store.currentProjection.days.count, 3)
    }

    func testPlanningGenerationKeepsStreamedThinkingSeparateAndCollapsible() async throws {
        // #101: prose with no album is a parse failure, but the streamed thinking
        // is still retained in its own collapsible field.
        let thinking = "思考：先按清晨错峰，再把伏见稻荷放到黄昏。"
        let engine = ScriptedLLMEngine(responses: ["query", "extract", thinking])
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store)

        XCTAssertEqual(session.messages[1].thinkingText, thinking)
        XCTAssertTrue(session.messages[1].isThinkingCollapsed)
        XCTAssertNotNil(session.messages[1].generationError)
        XCTAssertFalse(session.messages[1].text.contains("已生成旅行计划专辑"))

        session.toggleThinking(forMessageID: session.messages[1].id)

        XCTAssertFalse(session.messages[1].isThinkingCollapsed)
    }

    func testPlanningGenerationDoesNotExposeEnglishThinkingToUser() async throws {
        let englishThinking = "We need to plan Osaka and Kyoto by balancing crowd levels, sunset timing, and transport distance."
        let engine = ScriptedLLMEngine(responses: ["query", "extract", englishThinking])
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store)

        XCTAssertFalse(session.messages[1].thinkingText.contains("We need to plan"))
        XCTAssertTrue(session.messages[1].thinkingText.contains("正在用中文整理"))
        XCTAssertNotNil(session.messages[1].generationError, "no album → parse failure, not a success claim")
        XCTAssertFalse(session.messages[1].text.contains("已生成旅行计划专辑"))
    }

    func testPlanningGenerationShowsImmediateChineseStatusBeforeFirstTokenAndRecordsLatency() async throws {
        let engine = DelayedStreamingLLMEngine(
            warmupResponses: ["query", "extract"],
            delayedResponse: "思考：先整理上下文，再输出行程。"
        )
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        let generation = Task {
            await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store)
        }
        await engine.waitForDelayedCall()

        XCTAssertEqual(session.messages[1].thinkingText, "正在准备上下文，马上开始中文研究。")
        XCTAssertNil(session.messages[1].firstTokenLatencyMilliseconds)

        await engine.releaseDelayedResponse()
        await generation.value

        XCTAssertEqual(session.messages[1].thinkingText, "思考：先整理上下文，再输出行程。")
        XCTAssertNotNil(session.messages[1].firstTokenLatencyMilliseconds)
    }

    func testPlanningGenerationPromptsRequireChineseThinkingAndAnswer() async throws {
        let engine = ScriptedLLMEngine(responses: ["query", "extract", "思考：先错峰，再按日落排伏见稻荷。"])
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store)

        let prompts = await engine.prompts
        XCTAssertFalse(prompts.isEmpty)
        XCTAssertTrue(prompts.allSatisfy { $0.system.contains("请用中文输出思考过程和最终答复") })
    }

    func testPlanningGenerationPromptCarriesTravelDuration() async throws {
        let request = PlanningRequest(
            origin: "上海",
            destinations: ["杭州"],
            waypoints: [],
            styleTags: .init(pace: "慢游", themes: ["自然风光"], companions: "朋友", budget: "舒适"),
            freeText: "",
            startDate: "2026-06-24",
            endDate: "2026-06-28",
            tripDayCount: 5,
            memorySnapshot: ""
        )
        let engine = ScriptedLLMEngine(responses: ["query", "extract", "思考：安排五天。"])
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: request, mode: .deep, store: store)

        XCTAssertTrue(session.messages[0].text.contains("5 天"))
        let prompts = await engine.prompts
        XCTAssertTrue(prompts.allSatisfy { $0.system.contains("5 天") })
    }

    // MARK: #101 — parse failure keeps the model text and surfaces a retry state, no save

    /// #101 — when the model album fails to parse, the conversation keeps the
    /// model's generated text, surfaces an explicit failure/retry state, does NOT
    /// show a success album, and does NOT persist a template trip.
    func testPlanningParseFailureKeepsModelTextAndSurfacesRetryWithoutSaving() async throws {
        let truncated = "研究：清晨先去清水寺，午后伏见稻荷。\n```json\n{\"title\":\"关西\""
        let engine = ScriptedLLMEngine(responses: ["query", "extract", truncated])
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store)

        XCTAssertEqual(store.trips.count, 0, "no template trip is persisted on parse failure")
        XCTAssertNil(session.messages[1].album, "no success album is shown on parse failure")
        XCTAssertNotNil(session.messages[1].generationError, "an explicit failure/retry state is surfaced")
        XCTAssertTrue(session.messages[1].text.contains("清水寺"), "the model's generated text is retained")
        XCTAssertFalse(session.messages[1].text.contains("已生成旅行计划专辑"), "parse failure must not claim success")
    }

    /// #101 — on a successful model album, no failure state is surfaced and the
    /// saved album is fully model-driven.
    func testPlanningSuccessSurfacesNoFailureAndSavesModelAlbum() async throws {
        let reply = """
        ## 金泽慢旅

        ```json
        \(albumJSON(title: "金泽慢旅"))
        ```
        """
        let engine = ScriptedLLMEngine(responses: ["query", "extract", reply])
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store)

        XCTAssertNil(session.messages[1].generationError)
        XCTAssertEqual(session.messages[1].album?.title, "金泽慢旅")
        XCTAssertEqual(store.trips.first?.title, "金泽慢旅")
        XCTAssertTrue(session.messages[1].text.contains("已生成旅行计划专辑"))
    }

    func testConversationStoreRestoresLatestSessionWithMessagesAlbumAndMode() async throws {
        let reply = """
        ```json
        \(albumJSON(title: "关西的初夏"))
        ```
        """
        let engine = ScriptedLLMEngine(responses: ["query", "extract", reply])
        let store = ConversationStore(engine: engine)
        let productStore = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        let session = store.resumeLatestOrCreate()
        await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: productStore)

        let restored = store.resumeLatestOrCreate()

        XCTAssertTrue(session === restored, "reopen should restore the most recent session instead of creating a blank one")
        XCTAssertEqual(restored.mode, .deep)
        XCTAssertEqual(restored.messages.count, 2)
        XCTAssertNotNil(restored.messages[1].album)
    }

    func testConversationStoreCreatesInitialSessionWhenHistoryIsEmpty() {
        let store = ConversationStore(engine: ScriptedLLMEngine(responses: []))

        let session = store.resumeLatestOrCreate()

        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertTrue(store.currentSession === session)
        XCTAssertTrue(session.messages.isEmpty)
    }

    // MARK: #96 — 生成规划 always opens a new conversation, isolated from prior plans

    private func planRequest(destinations: [String]) -> PlanningRequest {
        PlanningRequest(
            origin: "上海",
            destinations: destinations,
            waypoints: [],
            styleTags: .init(pace: "慢游", themes: ["自然风光"], companions: "情侣", budget: "舒适"),
            freeText: "",
            startDate: "2026-06-24",
            endDate: "2026-06-26",
            tripDayCount: 3,
            memorySnapshot: ""
        )
    }

    /// #96 — each 生成规划 starts a brand-new session; the second plan's prompt
    /// and messages do not contain the first plan's content, and history is kept.
    func testGeneratePlanStartsNewIsolatedSessionEachTime() async throws {
        let albumA = "```json\n\(albumJSON(title: "大阪之旅"))\n```"
        let albumB = "```json\n\(albumJSON(title: "北海道之旅"))\n```"
        let engine = ScriptedLLMEngine(responses: ["q", "e", albumA, "q", "e", albumB])
        let store = ConversationStore(engine: engine)
        let productStore = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        let sessionA = await store.generatePlan(request: planRequest(destinations: ["大阪"]), mode: .deep, store: productStore)
        let sessionB = await store.generatePlan(request: planRequest(destinations: ["北海道"]), mode: .deep, store: productStore)

        XCTAssertNotEqual(sessionA.id, sessionB.id, "each plan opens a new session")
        XCTAssertEqual(store.sessions.count, 2)
        XCTAssertTrue(store.currentSession === sessionB, "the latest plan's session is current")

        // New session contains this plan's request and model response.
        XCTAssertEqual(sessionB.messages.count, 2)
        XCTAssertEqual(sessionB.messages.map(\.role), [.user, .assistant])
        XCTAssertEqual(sessionB.messages[1].album?.title, "北海道之旅")

        // The second session does NOT inherit the first plan's user prompt/context.
        let bCombined = sessionB.messages.map(\.text).joined()
        XCTAssertFalse(bCombined.contains("帮我规划大阪"), "the second plan must not carry the first plan's prompt")
        XCTAssertTrue(bCombined.contains("帮我规划北海道"))

        // History is retained and still viewable.
        XCTAssertTrue(store.sessions.contains(where: { $0.id == sessionA.id }))
        XCTAssertEqual(sessionA.messages[1].album?.title, "大阪之旅")
    }

    /// #96 — even when a prior session exists, 生成规划 does not reuse it.
    func testGeneratePlanDoesNotReuseExistingSession() async throws {
        let album = "```json\n\(albumJSON(title: "金泽慢旅"))\n```"
        let engine = ScriptedLLMEngine(responses: ["闲聊回复", "q", "e", album])
        let store = ConversationStore(engine: engine)

        let existing = store.resumeLatestOrCreate()
        await existing.send("先聊两句")

        let productStore = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let planned = await store.generatePlan(request: planRequest(destinations: ["金泽"]), mode: .deep, store: productStore)

        XCTAssertNotEqual(planned.id, existing.id, "planning must not reuse the existing chat session")
        XCTAssertEqual(store.sessions.count, 2)
        XCTAssertTrue(store.currentSession === planned)
        XCTAssertEqual(planned.messages.count, 2, "the planning session starts fresh, no carried-over chat messages")
        XCTAssertFalse(planned.messages.contains(where: { $0.text.contains("先聊两句") }))
    }
}
