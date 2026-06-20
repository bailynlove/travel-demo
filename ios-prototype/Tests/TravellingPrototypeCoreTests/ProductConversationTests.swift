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

    private func searchTasksJSON(query: String = "杭州 西湖 慢游", destination: String = "杭州") -> String {
        """
        ```json
        {
          "searchTasks": [
            { "query": "\(query)", "destination": "\(destination)", "category": "poi", "limit": 3 }
          ]
        }
        ```
        """
    }

    private func emptyDaysAlbumJSON(title: String = "空专辑") -> String {
        """
        {
          "title": "\(title)",
          "destinations": ["杭州"],
          "dayCount": 1,
          "cover": { "title": "\(title)", "subtitle": "杭州 1 天", "themeColorToken": "kansaiEarlySummerCover" },
          "keySuggestions": ["清晨慢走"],
          "trip": {
            "title": "\(title)",
            "subtitle": "杭州 1 天",
            "todayIndex": 0,
            "albumThemeColorToken": "kansaiEarlySummerCover",
            "days": []
          }
        }
        """
    }

    private func assertQuickAlbumFailure(
        albumResponse: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走，下午留白。"
        let engine = ScriptedLLMEngine(responses: [searchTasksJSON(), guideSummary, albumResponse])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(store.trips.count, 0, file: file, line: line)
        XCTAssertNil(session.messages[1].album, file: file, line: line)
        XCTAssertNotNil(session.messages[1].generationError, file: file, line: line)
        XCTAssertTrue(session.messages[1].text.contains(guideSummary), file: file, line: line)
        XCTAssertFalse(session.messages[1].text.contains("```json"), file: file, line: line)
        XCTAssertFalse(session.messages[1].text.contains("坏数据"), file: file, line: line)
    }

    private func assertStoppedQuickPlanningSavesNothing(
        session: ConversationSession,
        repository: SwiftDataTripRepository,
        generation: Task<Void, Never>,
        releaseBlockedWork: () async -> Void,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        XCTAssertTrue(session.isBusy, file: file, line: line)
        XCTAssertTrue(session.canStop, file: file, line: line)

        session.stop()

        XCTAssertFalse(session.isBusy, file: file, line: line)
        XCTAssertFalse(session.canStop, file: file, line: line)
        XCTAssertNotNil(session.messages[1].generationError, file: file, line: line)

        await releaseBlockedWork()
        await generation.value

        XCTAssertEqual(try repository.allTrips().count, 0, file: file, line: line)
        XCTAssertEqual(try repository.allPlaces().count, 0, file: file, line: line)
        XCTAssertNil(session.messages[1].album, file: file, line: line)
        XCTAssertNotNil(session.messages[1].generationError, file: file, line: line)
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

    /// #110/#114 — 快速模式 uses the Swift-owned planning Agent Loop: the
    /// assistant shows visible stage progress and completes with an album card
    /// without exposing raw JSON in the chat bubble.
    func testQuickPlanningShowsAgentLoopProgressAndPlaceholderAlbum() async throws {
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：西湖清晨慢走。",
            "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        ]))
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: ProductStore.defaultRequest, mode: .quick, store: store)

        let reply = session.messages[1]
        XCTAssertTrue(reply.thinkingText.contains("拆解搜索项目"))
        XCTAssertTrue(reply.thinkingText.contains("执行搜索"))
        XCTAssertTrue(reply.thinkingText.contains("整理攻略正文"))
        XCTAssertTrue(reply.thinkingText.contains("生成专辑"))
        XCTAssertFalse(reply.text.contains("```json"), "album JSON is internal, not chat text")
        XCTAssertNotNil(reply.album)
        XCTAssertEqual(store.trips.count, 1)
    }

    /// #110 — the planning Agent Loop skeleton can fail at a fake stage and leave
    /// the official Trip store untouched.
    func testQuickPlanningAgentLoopFailureSurfacesRetryWithoutSaving() async throws {
        let session = ConversationSession(
            engine: ScriptedLLMEngine(responses: [searchTasksJSON()]),
            fastPlanningLoop: FastPlanningAgentLoop(failingStage: .guideSummary)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: ProductStore.defaultRequest, mode: .quick, store: store)

        XCTAssertEqual(store.trips.count, 0)
        XCTAssertNil(session.messages[1].album)
        XCTAssertNotNil(session.messages[1].generationError)
        XCTAssertTrue(session.messages[1].text.contains("整理攻略正文"))
    }

    /// #112 — 快速模式 asks the on-device model for structured search tasks, then
    /// executes those tasks through the Search Skill Proxy seam.
    func testQuickPlanningDecomposesSearchTasksAndExecutesSearchProxy() async throws {
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：西湖清晨慢走。",
            "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        ])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "west-lake",
                title: "西湖",
                url: "https://example.test/west-lake",
                snippet: "杭州经典湖区，适合慢游。",
                source: "flyai"
            )
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let prompts = await engine.prompts
        let requests = await searchClient.requests
        XCTAssertEqual(prompts.count, 3, "fast-planning uses search-task, guide-summary, and album-generation model nodes")
        XCTAssertTrue(prompts[0].system.contains("杭州"))
        XCTAssertEqual(requests, [
            SearchSkillRequest(query: "杭州 西湖 慢游", destination: "杭州", category: "poi", limit: 3)
        ])
        XCTAssertTrue(session.messages[1].thinkingText.contains("执行搜索"))
        XCTAssertNil(session.messages[1].generationError)
    }

    /// #120 — runtime wiring passes the configured Search Skill Proxy client into
    /// new planning sessions; static clients remain a test/preview fixture.
    func testConversationStoreUsesInjectedSearchProxyClientForQuickPlanning() async throws {
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：西湖清晨慢走。",
            "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        ])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "west-lake",
                title: "西湖",
                snippet: "真实后端代理结果。",
                source: "fliggy"
            )
        ])
        let conversationStore = ConversationStore(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let productStore = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        _ = await conversationStore.generatePlan(
            request: planRequest(destinations: ["杭州"]),
            mode: .quick,
            store: productStore
        )

        let requests = await searchClient.requests
        XCTAssertEqual(requests, [
            SearchSkillRequest(query: "杭州 西湖 慢游", destination: "杭州", category: "poi", limit: 3)
        ])
    }

    /// #112 — malformed search-task JSON is a fast-planning failure, not a fixed
    /// template success.
    func testQuickPlanningSearchTaskParseFailureDoesNotPersistTrip() async throws {
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: ["不是 JSON"]))
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(store.trips.count, 0)
        XCTAssertNil(session.messages[1].album)
        XCTAssertNotNil(session.messages[1].generationError)
        XCTAssertTrue(session.messages[1].text.contains("不是 JSON"))
    }

    /// #112 — Search Skill Proxy failures surface retry state and leave the
    /// official trip store untouched.
    func testQuickPlanningSearchProxyFailureDoesNotPersistTrip() async throws {
        let searchClient = RecordingSearchSkillProxyClient(error: .providerFailed("timeout"))
        let session = ConversationSession(
            engine: ScriptedLLMEngine(responses: [searchTasksJSON()]),
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(store.trips.count, 0)
        XCTAssertNil(session.messages[1].album)
        XCTAssertNotNil(session.messages[1].generationError)
        XCTAssertTrue(session.messages[1].text.contains("执行搜索失败"))
    }

    /// #113 — 快速模式把结构化搜索结果交给第二个模型节点，生成可读攻略摘要；
    /// 阶段进度进入折叠思考，主气泡只显示人类可读内容，不暴露 JSON。
    func testQuickPlanningTurnsSearchResultsIntoVisibleGuideSummaryAndCollapsedThinking() async throws {
        let guideSummary = "攻略摘要：西湖适合清晨从断桥慢慢走到苏堤，午后安排湖滨咖啡休息。"
        let engine = ScriptedLLMEngine(responses: [searchTasksJSON(), guideSummary])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "west-lake",
                title: "西湖慢游",
                url: "https://example.test/west-lake",
                snippet: "清晨游人少，断桥到苏堤适合慢走。",
                source: "flyai"
            )
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let reply = session.messages[1]
        let prompts = await engine.prompts
        XCTAssertEqual(prompts.count, 3)
        if prompts.indices.contains(1) {
            XCTAssertTrue(prompts[1].system.contains("西湖慢游"))
            XCTAssertTrue(prompts[1].system.contains("断桥到苏堤"))
        }
        XCTAssertTrue(reply.thinkingText.contains("拆解搜索项目"))
        XCTAssertTrue(reply.thinkingText.contains("执行搜索"))
        XCTAssertTrue(reply.thinkingText.contains("整理攻略正文"))
        XCTAssertTrue(reply.isThinkingCollapsed)
        XCTAssertTrue(reply.text.contains(guideSummary))
        XCTAssertFalse(reply.text.contains("```json"))

        session.toggleThinking(forMessageID: reply.id)

        XCTAssertFalse(session.messages[1].isThinkingCollapsed)
    }

    /// #113 — 后续 album 阶段失败时，已经生成的攻略摘要不丢失，但不保存
    /// 半成品 Trip。
    func testQuickPlanningPreservesGuideSummaryWhenLaterAlbumStageFails() async throws {
        let guideSummary = "攻略摘要：优先西湖清晨慢走，下午留白休息。"
        let engine = ScriptedLLMEngine(responses: [searchTasksJSON(), guideSummary])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "west-lake",
                title: "西湖慢游",
                snippet: "适合清晨。",
                source: "flyai"
            )
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(failingStage: .albumGeneration, searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(store.trips.count, 0)
        XCTAssertNil(session.messages[1].album)
        XCTAssertNotNil(session.messages[1].generationError)
        XCTAssertTrue(session.messages[1].text.contains(guideSummary))
        XCTAssertFalse(session.messages[1].text.contains("```json"))
    }

    /// #114 — 快速模式第三个模型节点生成完整 album JSON；JSON 只作为内部
    /// artifact 解析成专辑卡片和 Trip，不出现在聊天正文。
    func testQuickPlanningGeneratesAlbumFromStructuredSkillAndHidesRawJSON() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走，下午去湖滨。"
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            guideSummary,
            "内部专辑：\n```json\n\(albumJSON(title: "杭州慢游"))\n```"
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let prompts = await engine.prompts
        XCTAssertEqual(prompts.count, 3)
        if prompts.indices.contains(2) {
            XCTAssertTrue(prompts[2].system.contains(guideSummary))
            XCTAssertTrue(prompts[2].system.contains("结构化旅行专辑"))
        }
        XCTAssertEqual(session.messages[1].album?.title, "杭州慢游")
        XCTAssertEqual(store.trips.first?.title, "杭州慢游")
        XCTAssertTrue(session.messages[1].text.contains(guideSummary))
        XCTAssertFalse(session.messages[1].text.contains("```json"))
        XCTAssertFalse(session.messages[1].text.contains("内部专辑"))
    }

    /// #121 — real provider fixtures ground both downstream model nodes: guide
    /// summary and album generation. Raw candidate JSON stays internal.
    func testQuickPlanningUsesRealSearchResultsForGuideAndAlbumWithoutShowingRawJSON() async throws {
        let guideSummary = "攻略摘要：采用飞猪实时资料，灵隐寺门票 88 元，上午先入寺再去法喜寺。"
        let albumFence = "```json\n\(albumJSON(title: "飞猪真实资料行程"))\n```"
        let searchTasks = searchTasksJSON(query: "杭州 灵隐寺 门票", destination: "杭州")
        let engine = PromptAwareLLMEngine { prompt, callIndex in
            switch callIndex {
            case 1:
                return searchTasks
            case 2:
                return prompt.system.contains("灵隐寺飞猪门票") && prompt.system.contains("飞猪实时票价 88 元")
                    ? guideSummary
                    : "缺少真实搜索资料"
            default:
                return prompt.system.contains(guideSummary) && prompt.system.contains("fliggy-lingyin-ticket")
                    ? albumFence
                    : "不是可解析专辑"
            }
        }
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "fliggy-lingyin-ticket",
                title: "灵隐寺飞猪门票",
                url: "https://fliggy.example.test/lingyin",
                snippet: "飞猪实时票价 88 元，上午库存更稳定。",
                source: "fliggy",
                price: SearchSkillPrice(amount: 88, currency: "CNY"),
                location: SearchSkillLocation(city: "杭州", address: "灵隐路"),
                rating: 4.7,
                rawProvenance: SearchSkillRawProvenance(provider: "fliggy", externalID: "fliggy-lingyin-ticket")
            )
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "飞猪真实资料行程")
        XCTAssertTrue(session.messages[1].text.contains(guideSummary))
        XCTAssertFalse(session.messages[1].text.contains("rawProvenance"))
        XCTAssertFalse(session.messages[1].text.contains("fliggy-lingyin-ticket"))
        XCTAssertFalse(session.messages[1].text.contains("demo"))
        XCTAssertEqual(store.trips.first?.title, "飞猪真实资料行程")
    }

    /// #115 — only adopted album material is committed. Search candidates that
    /// never appear in the final album are not promoted into the reusable guide
    /// library.
    func testQuickPlanningPersistsOnlyAdoptedAlbumMaterialNotSearchCandidates() async throws {
        let repo = try SwiftDataTripRepository(inMemory: true)
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：西湖清晨慢走。",
            "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        ])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "unadopted-search-candidate",
                title: "未采纳搜索候选",
                snippet: "这条资料不在最终 album stops 中。",
                source: "flyai"
            )
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: repo, seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let placeIDs = try repo.allPlaces().map(\.id)
        XCTAssertTrue(placeIDs.contains("kiyomizu"))
        XCTAssertFalse(placeIDs.contains("unadopted-search-candidate"))
        XCTAssertEqual(try repo.guideCards(forPlace: "kiyomizu").map(\.placeID), ["kiyomizu"])
    }

    /// #116 — stopping during search-task decomposition immediately returns the
    /// UI to input-ready state and saves no partial official data.
    func testStopDuringQuickPlanningSearchDecompositionSavesNothing() async throws {
        let repository = try SwiftDataTripRepository(inMemory: true)
        let engine = BlockingLLMEngine(
            responses: [searchTasksJSON(), "攻略摘要：西湖清晨慢走。", "```json\n\(albumJSON(title: "杭州慢游"))\n```"],
            blockedCallIndex: 1
        )
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: repository, seedOnEmpty: false)

        let generation = Task { await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store) }
        await engine.waitForBlockedCall()

        try await assertStoppedQuickPlanningSavesNothing(
            session: session,
            repository: repository,
            generation: generation,
            releaseBlockedWork: { await engine.releaseBlockedCall() }
        )
    }

    /// #116 — stopping during proxy search saves no Trip, Place, or GuideCard.
    func testStopDuringQuickPlanningProxySearchSavesNothing() async throws {
        let repository = try SwiftDataTripRepository(inMemory: true)
        let searchClient = BlockingSearchSkillProxyClient()
        let session = ConversationSession(
            engine: ScriptedLLMEngine(responses: [
                searchTasksJSON(),
                "攻略摘要：西湖清晨慢走。",
                "```json\n\(albumJSON(title: "杭州慢游"))\n```"
            ]),
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: repository, seedOnEmpty: false)

        let generation = Task { await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store) }
        await searchClient.waitForSearch()

        try await assertStoppedQuickPlanningSavesNothing(
            session: session,
            repository: repository,
            generation: generation,
            releaseBlockedWork: { await searchClient.releaseSearch() }
        )
    }

    /// #116 — stopping while the guide summary model node is running keeps any
    /// already-visible progress but saves no partial official data.
    func testStopDuringQuickPlanningGuideSummarySavesNothing() async throws {
        let repository = try SwiftDataTripRepository(inMemory: true)
        let engine = BlockingLLMEngine(
            responses: [searchTasksJSON(), "攻略摘要：西湖清晨慢走。", "```json\n\(albumJSON(title: "杭州慢游"))\n```"],
            blockedCallIndex: 2
        )
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: repository, seedOnEmpty: false)

        let generation = Task { await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store) }
        await engine.waitForBlockedCall()

        try await assertStoppedQuickPlanningSavesNothing(
            session: session,
            repository: repository,
            generation: generation,
            releaseBlockedWork: { await engine.releaseBlockedCall() }
        )
    }

    /// #116 — stopping while the album-generation model node is running saves
    /// no partial Trip even though the guide summary is already visible.
    func testStopDuringQuickPlanningAlbumGenerationSavesNothing() async throws {
        let repository = try SwiftDataTripRepository(inMemory: true)
        let engine = BlockingLLMEngine(
            responses: [searchTasksJSON(), "攻略摘要：西湖清晨慢走。", "```json\n\(albumJSON(title: "杭州慢游"))\n```"],
            blockedCallIndex: 3
        )
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: repository, seedOnEmpty: false)

        let generation = Task { await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store) }
        await engine.waitForBlockedCall()

        try await assertStoppedQuickPlanningSavesNothing(
            session: session,
            repository: repository,
            generation: generation,
            releaseBlockedWork: { await engine.releaseBlockedCall() }
        )
        XCTAssertFalse(session.messages[1].text.contains("```json"))
    }

    /// #116 — persistence failure is a retry state, not a displayed album card:
    /// readable guide content is preserved and raw JSON remains hidden.
    func testQuickPlanningPersistenceFailureShowsRetryAndSavesNoOfficialData() async throws {
        let repository = try SwiftDataTripRepository(inMemory: true)
        let guideSummary = "攻略摘要：西湖清晨慢走。"
        let session = ConversationSession(
            engine: ScriptedLLMEngine(responses: [
                searchTasksJSON(),
                guideSummary,
                "```json\n\(albumJSON(title: "杭州慢游"))\n```"
            ]),
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(
            repository: repository,
            seedOnEmpty: false,
            injectedIngestFailure: "disk full"
        )

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(try repository.allTrips().count, 0)
        XCTAssertEqual(try repository.allPlaces().count, 0)
        XCTAssertNil(session.messages[1].album)
        XCTAssertNotNil(session.messages[1].generationError)
        XCTAssertTrue(session.messages[1].generationError?.contains("保存") == true)
        XCTAssertTrue(session.messages[1].text.contains(guideSummary))
        XCTAssertFalse(session.messages[1].text.contains("```json"))
    }

    /// #114 — malformed album JSON fails safely: no card, no Trip, no raw JSON
    /// rendered in the assistant bubble.
    func testQuickPlanningMalformedAlbumJSONFailsSafelyAndHidesRawJSON() async throws {
        try await assertQuickAlbumFailure(albumResponse: "```json\n{\"title\":\"坏数据\"\n```")
    }

    /// #114 — an unclosed album JSON fence is a retryable failure and preserves
    /// the readable guide summary.
    func testQuickPlanningIncompleteAlbumJSONFenceFailsSafelyAndHidesRawJSON() async throws {
        try await assertQuickAlbumFailure(albumResponse: "```json\n{\"title\":\"坏数据\"")
    }

    /// #114 — decoded but invalid album JSON is not enough to show a card or
    /// save a partial Trip.
    func testQuickPlanningInvalidAlbumJSONFailsValidationAndSavesNothing() async throws {
        try await assertQuickAlbumFailure(albumResponse: "```json\n\(emptyDaysAlbumJSON(title: "坏数据"))\n```")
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

    // MARK: #103 — stop generation mid-flight

    /// #103 — stopping a deep generation cancels it: no album is saved, the bubble
    /// keeps the partial text, busy clears, and a retry state is surfaced.
    func testStopDuringDeepGenerationKeepsPartialTextAndSavesNothing() async throws {
        let engine = DelayedStreamingLLMEngine(
            warmupResponses: ["query", "extract"],
            delayedResponse: "思考：清晨先去清水寺，午后伏见稻荷。"
        )
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        let generation = Task {
            await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store)
        }
        await engine.waitForDelayedCall()

        XCTAssertTrue(session.isBusy, "generation is in flight")
        XCTAssertTrue(session.canStop)

        session.stop()
        XCTAssertFalse(session.isBusy, "stop clears busy immediately, before the engine returns")
        XCTAssertFalse(session.canStop, "stop button disappears immediately")
        XCTAssertNotNil(session.messages[1].generationError, "a retry/terminated state is surfaced immediately")

        await engine.releaseDelayedResponse()
        await generation.value

        XCTAssertFalse(session.isBusy, "stop clears busy")
        XCTAssertEqual(store.trips.count, 0, "no album is saved on stop")
        XCTAssertNil(session.messages[1].album, "no success album on stop")
        XCTAssertNotNil(session.messages[1].generationError, "a retry/terminated state is surfaced")
        XCTAssertFalse(session.messages[1].text.contains("已生成旅行计划专辑"), "stop must not claim success")
    }

    /// #103 — after stopping, the session can generate again (busy was reset).
    func testSessionCanRegenerateAfterStop() async throws {
        let engine = DelayedStreamingLLMEngine(
            warmupResponses: ["query", "extract"],
            delayedResponse: "思考：清晨清水寺。"
        )
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        let firstGen = Task { await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store) }
        await engine.waitForDelayedCall()
        session.stop()
        await engine.releaseDelayedResponse()
        await firstGen.value

        XCTAssertFalse(session.isBusy)
        XCTAssertFalse(session.canStop, "nothing to stop once idle")

        // A fresh, scripted generation completes normally after a stop.
        let scripted = ScriptedLLMEngine(responses: ["q", "e", "```json\n\(albumJSON(title: "金泽慢旅"))\n```"])
        let second = ConversationSession(engine: scripted)
        let store2 = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        await second.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store2)

        XCTAssertEqual(second.messages[1].album?.title, "金泽慢旅")
        XCTAssertEqual(store2.trips.count, 1)
    }

    /// #103 — stopping a quick (direct chat) generation also cancels and keeps partial text.
    func testStopDuringQuickChatKeepsPartialText() async throws {
        let engine = DelayedStreamingLLMEngine(warmupResponses: [], delayedResponse: "一段较长的快速回复内容")
        let session = ConversationSession(engine: engine)

        let generation = Task { await session.send("在吗") }
        await engine.waitForDelayedCall()

        XCTAssertTrue(session.isBusy)
        session.stop()
        XCTAssertFalse(session.isBusy, "quick stop clears busy immediately, before the engine returns")
        XCTAssertFalse(session.canStop, "quick stop button disappears immediately")

        await engine.releaseDelayedResponse()
        await generation.value

        XCTAssertFalse(session.isBusy)
        XCTAssertNil(session.messages[1].album)
        XCTAssertNotNil(session.messages[1].generationError)
    }

    // MARK: #104 — engine PP/TG metrics ride along on each assistant reply

    /// #104 — a deep generation carries the engine's PP/TG metrics onto the
    /// assistant message, for the developer-mode footer.
    func testDeepGenerationMessageCarriesEngineMetrics() async throws {
        let metrics = LLMResponseMetrics(prefillTokensPerSecond: 130, decodeTokensPerSecond: 42)
        let reply = "```json\n\(albumJSON(title: "金泽慢旅"))\n```"
        let engine = ScriptedLLMEngine(responses: ["q", "e", reply], metrics: metrics)
        let session = ConversationSession(engine: engine)
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: ProductStore.defaultRequest, mode: .deep, store: store)

        XCTAssertEqual(session.messages[1].metrics, metrics)
    }

    /// #104 — a quick chat reply also carries the engine's metrics.
    func testQuickChatMessageCarriesEngineMetrics() async {
        let metrics = LLMResponseMetrics(prefillTokensPerSecond: 100, decodeTokensPerSecond: 30)
        let engine = ScriptedLLMEngine(responses: ["你好"], metrics: metrics)
        let session = ConversationSession(engine: engine)

        await session.send("在吗")

        XCTAssertEqual(session.messages[1].metrics, metrics)
    }

    /// #104 — the developer-mode footer is hidden when the toggle is off and shows
    /// a stable PP/TG line when on.
    func testDeveloperSpeedFooterRespectsToggleAndFormatsStably() {
        let metrics = LLMResponseMetrics(prefillTokensPerSecond: 120.4, decodeTokensPerSecond: 40.0)

        XCTAssertNil(metrics.footerText(developerModeEnabled: false), "footer hidden when dev mode off")
        XCTAssertEqual(metrics.footerText(developerModeEnabled: true), "PP 120 · TG 40 tok/s")
    }
}
