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

    func testPlanningGenerationStreamsThroughPlannerAndPersistsTrip() async throws {
        let engine = ScriptedLLMEngine(responses: ["query", "extract", "端侧研究：清晨先去清水寺，午后伏见稻荷。"])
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

    func testPlanningGenerationKeepsStreamedThinkingSeparateAndCollapsible() async throws {
        let thinking = "思考：先按清晨错峰，再把伏见稻荷放到黄昏。"
        let engine = ScriptedLLMEngine(responses: ["query", "extract", thinking])
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store)

        XCTAssertEqual(session.messages[1].thinkingText, thinking)
        XCTAssertTrue(session.messages[1].isThinkingCollapsed)
        XCTAssertTrue(session.messages[1].text.contains("已生成旅行计划专辑"))
        XCTAssertFalse(session.messages[1].text.contains("```json"))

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
        XCTAssertTrue(session.messages[1].text.contains("已生成旅行计划专辑"))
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

    func testConversationStoreRestoresLatestSessionWithMessagesAlbumAndMode() async throws {
        let engine = ScriptedLLMEngine(responses: ["query", "extract", "端侧研究：清晨先去清水寺，午后伏见稻荷。"])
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

    func testConversationStoreCanSwitchHistoryAndStartNewSession() async {
        let store = ConversationStore(engine: ScriptedLLMEngine(responses: ["甲", "乙"]))

        let first = store.resumeLatestOrCreate()
        await first.send("第一段")

        let second = store.startNewSession()
        await second.send("第二段")

        XCTAssertEqual(store.summaries.count, 2)
        XCTAssertEqual(store.summaries.first?.id, second.id)
        XCTAssertTrue(store.summaries.first?.isCurrent == true)

        store.selectSession(id: first.id)
        XCTAssertTrue(store.currentSession === first)
        XCTAssertEqual(store.currentSession?.messages.first?.text, "第一段")

        let third = store.startNewSession()
        XCTAssertEqual(store.sessions.count, 3)
        XCTAssertTrue(store.currentSession === third)
        XCTAssertTrue(third.messages.isEmpty)
    }
}
