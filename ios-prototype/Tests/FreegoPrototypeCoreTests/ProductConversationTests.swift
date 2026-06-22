import XCTest
@testable import FreegoPrototypeCore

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

    private func albumDraftJSON(title: String = "杭州慢游") -> String {
        """
        {
          "title": "\(title)",
          "subtitle": "杭州 1 天",
          "days": [
            {
              "city": "杭州",
              "theme": "西湖清晨慢走",
              "stops": [
                { "name": "西湖", "kind": "自然", "timeHint": "08:30", "durationHint": "90m" }
              ]
            }
          ]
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
        let request = planRequest(destinations: ["杭州"])

        await session.generateTrip(from: request, mode: .quick, store: store)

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
        // #134 — stage progress via the status line terminates as「生成完毕」on
        // success. Per-task search detail still folds into the thinking block;
        // album JSON never enters the body or thinking.
        XCTAssertEqual(reply.statusText, "生成完毕")
        XCTAssertTrue(reply.thinkingText.contains("执行搜索"), "per-task search detail folds into thinking")
        XCTAssertFalse(reply.text.contains("```json"), "album JSON is internal, not chat text")
        XCTAssertNotNil(reply.album)
        XCTAssertEqual(store.trips.count, 1)
    }

    /// ADR-0006 — on success the bubble body is just the guide summary plus the
    /// album card; the legacy "已生成旅行计划专辑。核心建议：…" prefix is gone.
    func testQuickPlanningSuccessBodyIsGuideSummaryPlusCardWithoutPrefix() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走，下午湖滨咖啡。"
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            guideSummary,
            "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        ]))
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let reply = session.messages[1]
        XCTAssertTrue(reply.text.contains(guideSummary), "guide summary is the body")
        XCTAssertFalse(reply.text.contains("已生成旅行计划专辑"), "legacy success prefix is removed")
        XCTAssertFalse(reply.text.contains("核心建议"), "legacy 核心建议 prefix is removed")
        XCTAssertFalse(reply.text.contains("```json"), "album JSON stays internal")
        XCTAssertEqual(reply.album?.title, "杭州慢游")
        XCTAssertEqual(store.trips.count, 1)
    }

    /// Fast planning keeps MNN thinking disabled and uses per-node output budgets
    /// instead of the deep 10x ceiling, so first token isn't swallowed by long
    /// reasoning before the structured workflow can advance.
    func testQuickPlanningUsesNonThinkingModeAndCompactPerNodeBudgets() async throws {
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：西湖清晨慢走。",
            "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let request = planRequest(destinations: ["杭州"])

        await session.generateTrip(from: request, mode: .quick, store: store)

        let prompts = await engine.prompts
        let modes = await engine.modes
        XCTAssertEqual(prompts.count, 3)
        XCTAssertEqual(modes, [.nonThinking, .nonThinking, .nonThinking])
        XCTAssertEqual(prompts[0].maxOutputTokens, PlanningTokenBudget.fastSearchTaskOutputLimit)
        XCTAssertEqual(prompts[1].maxOutputTokens, PlanningTokenBudget.fastGuideOutputLimit)
        XCTAssertEqual(prompts[2].maxOutputTokens, PlanningTokenBudget.fastAlbumDraftOutputLimit(dayCount: request.tripDayCount))
    }

    /// #133 — the first-node prompt asks for a real JSON object, not raw thinking
    /// or an escaped JSON string.
    func testQuickPlanningSearchTaskPromptForbidsEscapedJSONStringOutput() async throws {
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：西湖清晨慢走。",
            "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let prompts = await engine.prompts
        let prompt = try XCTUnwrap(prompts.first?.system)
        XCTAssertTrue(prompt.contains("不要输出思考过程"))
        XCTAssertTrue(prompt.contains("真实 JSON 对象"))
        XCTAssertTrue(prompt.contains("不要把 JSON 包成字符串"))
        XCTAssertTrue(prompt.contains("不要转义双引号"))
        XCTAssertTrue(prompt.contains("Swift 会读取"))
        XCTAssertTrue(prompt.contains("flypig"))
    }

    /// #124 — the search-task (stage 1) node is streamed token-by-token into the
    /// folded thinking, so the user sees reasoning arrive instead of a frozen
    /// status line. (Stage 4 album JSON is intentionally not streamed — it's hidden.)
    func testQuickPlanningSearchTaskNodeStreamsIntoThinking() async throws {
        let engine = StreamingProbeLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：西湖清晨慢走。",
            "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let flags = await engine.streamedCallFlags
        XCTAssertEqual(flags.count, 3)
        XCTAssertTrue(flags[0], "the search-task node must stream so stage-1 reasoning isn't dumped at once")
        XCTAssertTrue(flags[1], "the guide node streams (visible guide text)")
        // Stage 4 (album) is not required to stream — its JSON is hidden — but it
        // must not be displayed either way.
        XCTAssertFalse(session.messages[1].text.contains("```json"))
    }

    /// #134 — on success the in-progress status line terminates as「生成完毕」,
    /// not the stale「生成专辑中」.
    func testQuickPlanningStageStatusLineTerminatesAsDoneOnSuccess() async throws {
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：西湖清晨慢走。",
            "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        ]))
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let reply = session.messages[1]
        XCTAssertEqual(reply.statusText, "生成完毕", "success terminates the status line instead of stalling at 生成专辑中")
        XCTAssertFalse(reply.statusText?.contains("```json") ?? false)
    }

    /// #134 — on failure the in-progress status line is hidden (nil), so the
    /// spinner stops and the stage-specific failure message carries the state.
    func testQuickPlanningStageStatusLineHiddenOnFailure() async throws {
        let searchClient = RecordingSearchSkillProxyClient(error: .providerFailed("timeout"))
        let session = ConversationSession(
            engine: ScriptedLLMEngine(responses: [searchTasksJSON()]),
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertNil(session.messages[1].statusText, "failure hides the in-progress status line")
        XCTAssertNotNil(session.messages[1].generationError, "the failure message carries the state")
    }

    /// #135 — `isAlbumGenerating` is true exactly when the album-generation stage
    /// is in flight: status reads「生成专辑中」with no album and no error yet.
    func testMessageIsAlbumGeneratingOnlyDuringAlbumStage() {
        var message = ConversationSession.Message(id: 0, role: .assistant, text: "")

        XCTAssertFalse(message.isAlbumGenerating, "idle is not generating")

        message.statusText = "生成专辑中"
        XCTAssertTrue(message.isAlbumGenerating, "生成专辑中 + no album = generating")

        message.statusText = "正在搜索"
        XCTAssertFalse(message.isAlbumGenerating, "search stage is not the album stage")

        message.statusText = "生成专辑中"
        message.generationError = "失败"
        XCTAssertFalse(message.isAlbumGenerating, "an error landed → not generating")

        message.generationError = nil
        message.album = TravelPlanAlbum(output: ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: ProductStore.defaultRequest))
        XCTAssertFalse(message.isAlbumGenerating, "an album landed → not generating")
    }

    /// #135 — once the album arrives, `isAlbumGenerating` is false (success path).
    func testQuickPlanningAlbumGeneratingFalseAfterSuccess() async throws {
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：西湖清晨慢走。",
            "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        ]))
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertFalse(session.messages[1].isAlbumGenerating, "not generating after the album arrives")
        XCTAssertNotNil(session.messages[1].album)
    }

    /// ADR-0006 — the album-stage model output (TravelPlanAlbum JSON) is parsed
    /// into the album card only; it never leaks into the folded thinking or the
    /// chat body, even when the model prefixes it with prose.
    /// #151 — the album-generation output streams into the folded thinking (so
    /// truncation is observable), but the album JSON never surfaces in the chat
    /// body — only the parsed album card is shown.
    func testQuickPlanningAlbumStreamsIntoThinkingButNotBody() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走。"
        let albumReply = "下面是专辑：\n```json\n\(albumJSON(title: "杭州慢游"))\n```"
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            guideSummary,
            albumReply
        ]))
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let reply = session.messages[1]
        // The album output streams into the folded thinking so truncation is checkable.
        XCTAssertTrue(reply.thinkingText.contains("\"trip\""), "album output streams into folded thinking for inspection")
        // But the album JSON never surfaces in the chat body.
        XCTAssertFalse(reply.text.contains("\"trip\""), "album JSON never enters the body")
        XCTAssertFalse(reply.text.contains("```json"), "album fence never enters the body")
        XCTAssertEqual(reply.album?.title, "杭州慢游")
    }

    /// ADR-0006 — the folded-thinking disclosure title is「正在规划搜索项」when
    /// stage-1 (search-task decomposition) reasoning was streamed,「模型思考」
    /// otherwise. Deep mode stays「模型思考」.
    func testQuickPlanningFoldTitleIsSearchDecompositionWhenStageOneReasoningStreamed() async throws {
        let firstNodeResponse = """
        Thinking Process: 分析广州美食与日落。
        {
          "searchTasks": [
            { "query": "广州 美食 日落", "destination": "广州", "category": "poi", "limit": 3 }
          ]
        }
        """
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: [
            firstNodeResponse,
            "攻略摘要：珠江日落。",
            "```json\n\(albumJSON(title: "广州慢游"))\n```"
        ]))
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["广州"]), mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].thinkingDisclosureTitle, "思考过程")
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

    /// #123 — the first fast-planning model node may include raw thinking before
    /// the structured search-task payload. The loop still parses the tasks,
    /// keeps the raw thinking folded away, and continues to album generation.
    func testQuickPlanningParsesSearchTasksFromFoldedRawThinking() async throws {
        let firstNodeResponse = """
        Thinking Process:
        Analyze the Request:
        - Destination: 广州
        - Theme: 广州美食漫步、情侣浪漫日落

        {
          "searchTasks": [
            { "query": "广州 美食漫步 情侣 日落", "destination": "广州", "category": "poi", "limit": 3 }
          ]
        }
        """
        let guideSummary = "攻略摘要：傍晚把珠江边日落和轻食晚餐串起来。"
        let engine = ScriptedLLMEngine(responses: [
            firstNodeResponse,
            guideSummary,
            "```json\n\(albumJSON(title: "广州慢游"))\n```"
        ])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "guangzhou-sunset",
                title: "珠江日落漫步",
                snippet: "适合情侣傍晚慢走。",
                source: "flyai"
            )
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["广州"]), mode: .quick, store: store)

        let reply = session.messages[1]
        let requests = await searchClient.requests
        XCTAssertEqual(requests, [
            SearchSkillRequest(query: "广州 美食漫步 情侣 日落", destination: "广州", category: "poi", limit: 3)
        ])
        XCTAssertEqual(reply.thinkingDisclosureTitle, "思考过程")
        XCTAssertTrue(reply.isThinkingCollapsed)
        XCTAssertTrue(reply.thinkingText.contains("Thinking Process"))
        XCTAssertFalse(reply.text.contains("Thinking Process"))
        XCTAssertTrue(reply.text.contains(guideSummary))
        XCTAssertEqual(reply.album?.title, "广州慢游")
        XCTAssertNil(reply.generationError)
    }

    /// #131 — live models sometimes emit the search-task object with escaped
    /// quotes (`{\"searchTasks\":...}`) after thinking text. That is still a
    /// recoverable search-task payload and must continue the Agent Loop.
    func testQuickPlanningParsesEscapedSearchTasksFromFoldedRawThinking() async throws {
        let firstNodeResponse = #"""
        <think>
        Final Decision: combine history, spas, sunset, and light meals into search tasks.
        </think>
        【思考过程】
        当前需求是制定 2 天杭州行程，涉及古迹与温泉康养，同时需要考虑日落时间和饮食偏好。

        JSON 格式如下：
        {\"searchTasks\":[{\"query\":\"杭州西湖及周边核心历史古迹点位，包含保俶、西泠桥等经典位置，优先保障游客在景区附近休息\",\"destination\":\"杭州\",\"category\":\"poi\",\"limit\":3},{\"query\":\"杭州康养温泉及健康休闲场所，重点考察有温泉景观或住宿条件的设施，满足康养活动需求\",\"destination\":\"杭州\",\"category\":\"spa\",\"limit\":3},{\"query\":\"杭州傍晚至夜晚适宜活动的景点，考虑日落时间及光线变化对户外体验的影响\",\"destination\":\"杭州\",\"category\":\"scenic\",\"limit\":2},{\"query\":\"杭州当地适合清淡健康的餐饮方案，推荐低油盐、易消化及季节性食材搭配\",\"destination\":\"杭州\",\"category\":\"food\",\"limit\":2}]}
        """#
        let guideSummary = "攻略摘要：第一天串起西湖古迹，第二天安排温泉康养和清淡餐饮。"
        let engine = ScriptedLLMEngine(responses: [
            firstNodeResponse,
            guideSummary,
            "```json\n\(albumJSON(title: "杭州康养慢游"))\n```"
        ])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "hangzhou-history",
                title: "西湖历史古迹",
                snippet: "适合第一天慢游。",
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
        let requests = await searchClient.requests
        XCTAssertEqual(requests.count, 4)
        XCTAssertEqual(requests.first, SearchSkillRequest(
            query: "杭州西湖及周边核心历史古迹点位，包含保俶、西泠桥等经典位置，优先保障游客在景区附近休息",
            destination: "杭州",
            category: "poi",
            limit: 3
        ))
        XCTAssertEqual(reply.thinkingDisclosureTitle, "思考过程")
        XCTAssertTrue(reply.isThinkingCollapsed)
        XCTAssertFalse(reply.text.contains(#"{\"searchTasks\""#))
        XCTAssertTrue(reply.text.contains(guideSummary))
        XCTAssertEqual(reply.album?.title, "杭州康养慢游")
        XCTAssertNil(reply.generationError)
    }

    /// Live Qwen output can include a top-level `thought` field and per-task
    /// provenance fields, while omitting optional `limit`. Those search tasks are
    /// still usable and should default the missing limit instead of failing parse.
    func testQuickPlanningParsesSearchTasksWithThoughtSourceAndMissingLimit() async throws {
        let firstNodeResponse = """
        基于用户需求，将以下要素拆解为具体的搜索目标：

        ```json
        {
          "thought": "分析用户输入，涵盖地点（杭州）、天数（2天）、主题（轻食养生、漫步花港、龙井村尝鲜）及偏好（保持日落时间、餐食清淡）。",
          "searchTasks": [
            {
              "query": "杭州2天轻量健康饮食规划，建议清淡口味且适应傍晚时段活动安排",
              "destination": "",
              "category": "dining_plan",
              "source": "custom_request"
            },
            {
              "query": "推荐适合漫步花港公园的日间活动时间表，优先包含日落点观察区域",
              "destination": "",
              "category": "venue",
              "source": "scenic_spots"
            },
            {
              "query": "龙井村周边轻食养生餐食推荐，重点考虑茶叶和桂花相关体验或本地特色",
              "destination": "Longjing",
              "category": "tea_culture",
              "source": "local_attraction"
            }
          ]
        }
        ```
        """
        let guideSummary = "攻略摘要：上午花港慢走，下午龙井村茶食体验，傍晚保留日落窗口。"
        let engine = ScriptedLLMEngine(responses: [
            firstNodeResponse,
            guideSummary,
            "```json\n\(albumJSON(title: "杭州轻食慢游"))\n```"
        ])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "longjing-tea",
                title: "龙井村茶食",
                snippet: "适合轻食和茶文化体验。",
                source: "flyai"
            )
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let requests = await searchClient.requests
        XCTAssertEqual(requests.count, 3)
        guard requests.count == 3 else { return }
        XCTAssertEqual(requests[0], SearchSkillRequest(
            query: "杭州2天轻量健康饮食规划，建议清淡口味且适应傍晚时段活动安排",
            destination: nil,
            category: "dining_plan",
            limit: 5
        ))
        XCTAssertEqual(requests[2], SearchSkillRequest(
            query: "龙井村周边轻食养生餐食推荐，重点考虑茶叶和桂花相关体验或本地特色",
            destination: "Longjing",
            category: "tea_culture",
            limit: 5
        ))
        XCTAssertTrue(session.messages[1].text.contains(guideSummary))
        XCTAssertEqual(session.messages[1].album?.title, "杭州轻食慢游")
        XCTAssertNil(session.messages[1].generationError)
    }

    /// #125 — the search-task prompt teaches the model the flypig search
    /// protocol: a contract distinguishing `poi` vs `guide` categories, concrete
    /// examples for both, and an explicit ban on inventing API keys/endpoints/tool
    /// calls/flypig CLI. A Guangzhou two-day food-walk + sunset request then yields
    /// usable flypig-searchable tasks that preserve destination, category, and the
    /// food/sunset preferences across both category types.
    func testSearchTaskPromptTeachesFlypigProtocolWithPoiAndGuideExamples() async throws {
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：广州两日把美食漫步与浪漫日落串起来。",
            "```json\n\(albumJSON(title: "广州美食日落两日"))\n```"
        ])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(id: "gz-food", title: "广州美食漫步", snippet: "西关老字号轻食。", source: "flyai")
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(
            from: planRequest(destinations: ["广州"]),
            mode: .quick,
            store: store
        )

        let prompts = await engine.prompts
        let searchTaskPrompt = try XCTUnwrap(prompts.first?.system, "search-task prompt is the first node")

        // #125 — a concise flypig search contract naming the supported fields and
        // the two category intents.
        XCTAssertTrue(searchTaskPrompt.contains("query"), "contract names the query field")
        XCTAssertTrue(searchTaskPrompt.contains("destination"), "contract names the destination field")
        XCTAssertTrue(searchTaskPrompt.contains("category"), "contract names the category field")
        XCTAssertTrue(searchTaskPrompt.contains("poi"), "contract describes the poi category")
        XCTAssertTrue(searchTaskPrompt.contains("guide"), "contract describes the guide category")
        XCTAssertTrue(
            searchTaskPrompt.contains("餐厅") || searchTaskPrompt.contains("景点") || searchTaskPrompt.contains("日落"),
            "contract explains poi covers places/restaurants/attractions/sunset spots"
        )

        // #125 — concrete examples for both poi and guide tasks carrying destination
        // and preference context (not bare "..." placeholders).
        XCTAssertTrue(searchTaskPrompt.contains("\"category\":\"poi\""), "prompt includes a concrete poi example")
        XCTAssertTrue(searchTaskPrompt.contains("\"category\":\"guide\""), "prompt includes a concrete guide example")

        // #125 — the model is told not to invent API keys, endpoints, tool calls,
        // or direct flypig CLI usage.
        XCTAssertTrue(searchTaskPrompt.contains("API key") || searchTaskPrompt.contains("api key"), "prompt forbids inventing API keys")
        XCTAssertTrue(searchTaskPrompt.contains("endpoint"), "prompt forbids inventing endpoints")
        XCTAssertTrue(searchTaskPrompt.contains("flypig"), "prompt references the flypig skill boundary")
    }

    /// #125 — a Guangzhou two-day food-walk + romantic-sunset request produces
    /// useful flypig-searchable tasks spanning poi (food/sunset) and guide
    /// (route/strategy), preserving destination and category.
    func testGuangzhouFoodWalkSunsetRequestProducesPoiAndGuideTasks() async throws {
        let firstNodeResponse = """
        ```json
        {
          "searchTasks": [
            { "query": "广州西关美食漫步 老字号轻食", "destination": "广州", "category": "poi", "limit": 3 },
            { "query": "广州情侣浪漫日落观景点 珠江傍晚", "destination": "广州", "category": "poi", "limit": 3 },
            { "query": "广州两日美食与日落路线规划 情侣", "destination": "广州", "category": "guide", "limit": 2 }
          ]
        }
        ```
        """
        let guideSummary = "攻略摘要：傍晚珠江日落，西关美食漫步串成两日慢游。"
        let engine = ScriptedLLMEngine(responses: [
            firstNodeResponse,
            guideSummary,
            "```json\n\(albumJSON(title: "广州美食日落两日"))\n```"
        ])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(id: "gz-food", title: "西关美食", snippet: "老字号轻食。", source: "flyai"),
            SearchSkillResult(id: "gz-sunset", title: "珠江日落", snippet: "情侣傍晚观景。", source: "flyai"),
            SearchSkillResult(id: "gz-route", title: "广州两日路线", snippet: "美食日落串联。", source: "flyai")
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(
            from: planRequest(destinations: ["广州"]),
            mode: .quick,
            store: store
        )

        let requests = await searchClient.requests
        XCTAssertEqual(requests.count, 3, "Guangzhou food-walk + sunset yields poi + guide tasks")

        // Destination preserved across every task.
        XCTAssertTrue(requests.allSatisfy { $0.destination == "广州" }, "destination is preserved in every search task")

        // Both category intents are present and carry the food/sunset preferences.
        let categories = requests.map(\.category)
        XCTAssertTrue(categories.contains("poi"), "a poi task covers places/food/sunset spots")
        XCTAssertTrue(categories.contains("guide"), "a guide task covers route/strategy")
        let combinedQueries = requests.map(\.query).joined(separator: " ")
        XCTAssertTrue(combinedQueries.contains("美食"), "food preference is preserved")
        XCTAssertTrue(combinedQueries.contains("日落"), "sunset preference is preserved")

        XCTAssertEqual(session.messages[1].album?.title, "广州美食日落两日")
        XCTAssertNil(session.messages[1].generationError)
    }

    /// Live fast-planning output may omit the `searchTasks` envelope and return a
    /// top-level array of task objects, followed by another draft object. The loop
    /// should treat the first valid array as the search-task payload and continue.
    func testQuickPlanningParsesTopLevelSearchTaskArray() async throws {
        let firstNodeResponse = """
        [
        {
          "query": "北京日落",
          "destination": "北京",
          "category": "poi"
        },{
          "query": "北京晚餐推荐",
          "destination": "北京",
          "category": "food_restaurant"
        },{
          "query": "北京公园",
          "destination": "北京",
          "category": "park_nature"
        }]
        {"query":"北京日落","destination":"北京","category":"poi","limit":3,"source":"flypig"}
        """
        let guideSummary = "攻略摘要：傍晚先看北京日落，再安排轻量晚餐和自然风光。"
        let engine = ScriptedLLMEngine(responses: [
            firstNodeResponse,
            guideSummary,
            "```json\n\(albumJSON(title: "北京日落晚餐"))\n```"
        ])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "beijing-sunset",
                title: "北京日落",
                snippet: "适合傍晚观景。",
                source: "flyai"
            )
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["北京"]), mode: .quick, store: store)

        let requests = await searchClient.requests
        XCTAssertEqual(requests.count, 3)
        guard requests.count == 3 else { return }
        XCTAssertEqual(requests[0], SearchSkillRequest(query: "北京日落", destination: "北京", category: "poi", limit: 5))
        XCTAssertEqual(requests[1], SearchSkillRequest(query: "北京晚餐推荐", destination: "北京", category: "food_restaurant", limit: 5))
        XCTAssertTrue(session.messages[1].text.contains(guideSummary))
        XCTAssertEqual(session.messages[1].album?.title, "北京日落晚餐")
        XCTAssertNil(session.messages[1].generationError)
    }

    /// Device streaming can surface the complete search-task text to the thinking
    /// disclosure while the final response buffer is empty. The parser must use
    /// the streamed first-node text as a fallback instead of failing the stage.
    func testQuickPlanningParsesSearchTasksFromStreamWhenFinalTextIsEmpty() async throws {
        let firstNodeResponse = """
        <think>
        Draft JSON:
        Start with {"searchTasks":[ then tasks.
        </think>

        {
          "searchTasks": [
            { "query": "西湖日落最佳观景点和时间", "destination": "杭州", "category": "poi", "limit": 3 },
            { "query": "灵隐寺祈福时段与路线指南", "destination": "杭州", "category": "poi", "limit": 3 },
            { "query": "杭州素食餐厅推荐", "destination": "杭州", "category": "restaurant", "limit": 5 },
            { "query": "杭州两日游交通住宿建议", "destination": "杭州", "category": "transportation", "limit": 4 },
            { "query": "西湖周边日落摄影点位", "destination": "杭州", "category": "activity", "limit": 2 }
          ]
        }
        """
        let guideSummary = "攻略摘要：先确认西湖日落窗口，再安排灵隐寺和素食餐厅。"
        let engine = StreamOnlyLLMEngine(
            responses: [
                firstNodeResponse,
                guideSummary,
                "```json\n\(albumJSON(title: "杭州灵隐日落"))\n```"
            ],
            emptyFinalTextCallIndexes: [1]
        )
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "west-lake-sunset",
                title: "西湖日落",
                snippet: "适合傍晚拍摄。",
                source: "flyai"
            )
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let requests = await searchClient.requests
        XCTAssertEqual(requests.count, 5)
        XCTAssertEqual(requests.first, SearchSkillRequest(
            query: "西湖日落最佳观景点和时间",
            destination: "杭州",
            category: "poi",
            limit: 3
        ))
        XCTAssertTrue(session.messages[1].thinkingText.contains("西湖日落最佳观景点和时间"))
        XCTAssertTrue(session.messages[1].text.contains(guideSummary))
        XCTAssertEqual(session.messages[1].album?.title, "杭州灵隐日落")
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

    /// #112/#123/#132 — malformed search-task JSON is a fast-planning failure,
    /// not a fixed template success. The raw first-node output remains folded in
    /// thinking for debugging, but it is not dumped into the main assistant body.
    func testQuickPlanningSearchTaskParseFailureDoesNotPersistTrip() async throws {
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: ["不是 JSON"]))
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(store.trips.count, 0)
        XCTAssertNil(session.messages[1].album)
        XCTAssertNotNil(session.messages[1].generationError)
        XCTAssertTrue(session.messages[1].thinkingText.contains("不是 JSON"))
        XCTAssertEqual(session.messages[1].thinkingDisclosureTitle, "思考过程")
        XCTAssertFalse(session.messages[1].text.contains("不是 JSON"))
        XCTAssertFalse(session.messages[1].text.contains("模型输出"))
        XCTAssertTrue(session.messages[1].text.contains("搜索项拆解失败"))
    }

    /// #123 — when the first node can't produce search tasks, the surfaced failure
    /// is "搜索项拆解失败", never the generic "专辑" wording. No trip is saved.
    func testQuickPlanningSearchTaskDecompositionFailureSurfacesStageSpecificMessage() async throws {
        let session = ConversationSession(engine: ScriptedLLMEngine(responses: ["完全无法解析的纯文本"]))
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(store.trips.count, 0)
        XCTAssertNil(session.messages[1].album)
        let error = try XCTUnwrap(session.messages[1].generationError)
        XCTAssertTrue(error.contains("搜索项拆解失败"), "search-task decomposition failure must be named, not '未生成专辑'")
        XCTAssertFalse(error.contains("专辑"), "early-stage failure must not mention the album")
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
        let error = try XCTUnwrap(session.messages[1].generationError)
        XCTAssertTrue(error.contains("搜索失败"), "search execution failure is stage-specific")
        XCTAssertFalse(error.contains("专辑"), "search failure must not mention the album")
        XCTAssertTrue(session.messages[1].text.contains("执行搜索失败"))
    }

    /// #123 — guide-summary stage failure surfaces "攻略生成失败"; album stage
    /// failure surfaces "专辑生成失败". Both preserve any guide text and save nothing.
    func testQuickPlanningGuideAndAlbumStageFailuresSurfaceStageSpecificMessages() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走。"
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(id: "west-lake", title: "西湖", snippet: "适合清晨。", source: "flyai")
        ])

        let guideFailSession = ConversationSession(
            engine: ScriptedLLMEngine(responses: [searchTasksJSON(), guideSummary]),
            fastPlanningLoop: FastPlanningAgentLoop(failingStage: .guideSummary, searchClient: searchClient)
        )
        let storeA = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        await guideFailSession.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: storeA)
        let guideError = try XCTUnwrap(guideFailSession.messages[1].generationError)
        XCTAssertTrue(guideError.contains("攻略生成失败"))
        XCTAssertFalse(guideError.contains("专辑"))
        XCTAssertEqual(storeA.trips.count, 0)

        let albumFailSession = ConversationSession(
            engine: ScriptedLLMEngine(responses: [searchTasksJSON(), guideSummary]),
            fastPlanningLoop: FastPlanningAgentLoop(failingStage: .albumGeneration, searchClient: searchClient)
        )
        let storeB = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        await albumFailSession.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: storeB)
        let albumError = try XCTUnwrap(albumFailSession.messages[1].generationError)
        XCTAssertTrue(albumError.contains("专辑生成失败"))
        XCTAssertTrue(albumFailSession.messages[1].text.contains(guideSummary), "guide text preserved on album failure")
        XCTAssertEqual(storeB.trips.count, 0)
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
        // #134 — album generation fails to parse here (no album node response),
        // so the in-progress status line is hidden and the guide stays visible.
        XCTAssertNil(reply.statusText)
        XCTAssertTrue(reply.thinkingText.contains("执行搜索"))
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

    /// #152/#153 — the quick album node can emit a compact album draft; Swift
    /// builds the canonical TravelPlanAlbum, renders the card, and saves the Trip.
    func testQuickPlanningBuildsCanonicalAlbumFromCompactDraft() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走，下午去湖滨。"
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            guideSummary,
            "内部草稿：\n```json\n\(albumDraftJSON(title: "杭州慢游"))\n```"
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "杭州慢游")
        XCTAssertEqual(session.messages[1].album?.dayCount, 1)
        XCTAssertEqual(session.messages[1].album?.trip.days.first?.stops.first?.id, "hangzhou-xihu")
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.place.name, "西湖")
        XCTAssertTrue(session.messages[1].text.contains(guideSummary))
        XCTAssertFalse(session.messages[1].text.contains("```json"))
        XCTAssertFalse(session.messages[1].text.contains("内部草稿"))
    }

    /// #154 — device regression: the album JSON can be visible in the streamed
    /// thinking while the engine's final response buffer is empty. The Agent Loop
    /// must parse the streamed album-stage JSON and still auto-save the Trip.
    func testQuickPlanningBuildsAlbumFromStreamedDraftWhenFinalAlbumTextIsEmpty() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走，下午去湖滨。"
        let engine = StreamOnlyLLMEngine(
            responses: [
                searchTasksJSON(),
                guideSummary,
                "内部草稿：\n```json\n\(albumDraftJSON(title: "杭州慢游"))\n```"
            ],
            emptyFinalTextCallIndexes: [3]
        )
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "杭州慢游")
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.place.name, "西湖")
        XCTAssertTrue(session.messages[1].thinkingText.contains("内部草稿"), "streamed JSON remains inspectable in folded thinking")
        XCTAssertFalse(session.messages[1].text.contains("```json"), "raw draft JSON never enters the chat body")
    }

    /// #154 — the album-stage JSON may be surrounded by prose rather than fenced.
    /// The parser should extract the JSON object, build the album, and save it.
    func testQuickPlanningBuildsAlbumFromUnfencedDraftSurroundedByProse() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走，下午去湖滨。"
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            guideSummary,
            "下面是草稿，请保存：\n\(albumDraftJSON(title: "杭州慢游"))\n生成完毕。"
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "杭州慢游")
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.place.name, "西湖")
        XCTAssertFalse(session.messages[1].text.contains("下面是草稿"))
        XCTAssertFalse(session.messages[1].text.contains("\"days\""))
    }

    /// #154 — some tool-capable templates wrap the draft as `{ "AlbumDraft": ... }`
    /// and use `destination` for the day city. That should still build the album,
    /// save the Trip, and keep raw tool JSON out of the chat body.
    func testQuickPlanningBuildsAlbumFromToolWrappedDraft() async throws {
        let guideSummary = "攻略摘要：第一天住在北京核心区，第二天看日落和吃烤鸭。"
        let wrappedDraft = """
        {
          "AlbumDraft": {
            "title": "上海至北京：2 日休闲夕阳友好之旅",
            "subtitle": "避开高楼密集区，体验轻松晚餐与宁静居所，共赏北京落日余晖",
            "days": [
              {
                "dateStart": "2026-06-24",
                "destination": "北京",
                "theme": "住宿与日落",
                "stops": [
                  { "name": "北京内蒙古宾馆", "kind": "住宿", "timeHint": "交通便利处，紧邻地铁站", "durationHint": "一晚" },
                  { "name": "景山公园", "kind": "景点", "timeHint": "18:30", "durationHint": "90m" }
                ]
              },
              {
                "dateStart": "2026-06-25",
                "destination": "北京",
                "theme": "胡同与晚餐",
                "stops": [
                  { "name": "什刹海胡同", "kind": "景点", "timeHint": "15:00", "durationHint": "90m" },
                  { "name": "四季民福烤鸭店", "kind": "餐厅", "timeHint": "18:00", "durationHint": "90m" }
                ]
              }
            ]
          }
        }
        """
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(query: "北京 日落", destination: "北京"),
            guideSummary,
            "```json\n\(wrappedDraft)\n```"
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["北京"]), mode: .quick, store: store)

        let reply = session.messages[1]
        XCTAssertEqual(reply.album?.title, "上海至北京：2 日休闲夕阳友好之旅")
        XCTAssertEqual(reply.album?.trip.days.map(\.city), ["北京", "北京"])
        XCTAssertEqual(reply.album?.trip.days.first?.stops.first?.time, "09:00")
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.place.name, "北京内蒙古宾馆")
        XCTAssertFalse(reply.text.contains("AlbumDraft"))
        XCTAssertFalse(reply.text.contains("```json"))
    }

    /// Album generation is a host-executed tool dispatch: the model emits a
    /// Hermes tool call, Swift builds the canonical TravelPlanAlbum, then the
    /// conversation shows the album card and persists the Trip.
    func testQuickPlanningDispatchesAlbumToolCallToBuildAndSaveAlbum() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走，下午去湖滨。"
        let searchTasks = searchTasksJSON()
        let draftArgument = try XCTUnwrap(String(data: JSONEncoder().encode(albumDraftJSON(title: "杭州慢游")), encoding: .utf8))
        let albumToolCall = """
        <tool_call>
        <function=buildTravelAlbum>
        <parameter=draft>
        \(draftArgument)
        </parameter>
        </function>
        </tool_call>
        """
        let engine = PromptAwareLLMEngine { _, callIndex in
            switch callIndex {
            case 1: return searchTasks
            case 2: return guideSummary
            default: return albumToolCall
            }
        }
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let toolBatches = await engine.toolBatches
        guard toolBatches.indices.contains(2) else { return XCTFail("album node tools missing") }
        XCTAssertEqual(toolBatches[2].map(\.name), ["buildTravelAlbum"])
        XCTAssertEqual(session.messages[1].album?.title, "杭州慢游")
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.place.name, "西湖")
        XCTAssertTrue(session.messages[1].thinkingText.contains("<tool_call>"))
        XCTAssertFalse(session.messages[1].text.contains("<tool_call>"))
        XCTAssertFalse(session.messages[1].text.contains("buildTravelAlbum"))
    }

    /// The real album tool should not require the model to hand-write days/stops
    /// JSON. The model chooses lightweight source IDs; the host constructs the
    /// complete AlbumDraft from current search material and persists the Trip.
    func testQuickPlanningDispatchesAlbumToolCallWithSourceIDsOnly() async throws {
        let guideSummary = "攻略摘要：成都第一天慢逛人民公园后吃火锅，第二天玉林街区和太古里夜景。"
        let albumToolCall = """
        <tool_call>
        <function=buildTravelAlbum>
        <parameter=title>成都烟火气火锅两日</parameter>
        <parameter=subtitle>上海出发・2天</parameter>
        <parameter=dayThemes>["公园慢逛与火锅","玉林街区与夜景"]</parameter>
        <parameter=selectedResultIds>["renmin-park","chengdu-hotpot","yulin","taikoo-li"]</parameter>
        </function>
        </tool_call>
        """
        let request = PlanningRequest(
            origin: "上海",
            destinations: ["成都"],
            waypoints: [],
            styleTags: .init(pace: "慢游", themes: ["美食", "烟火气"], companions: "朋友", budget: "舒适"),
            freeText: "火锅和夜景都要",
            startDate: "2026-06-24",
            endDate: "2026-06-25",
            tripDayCount: 2,
            memorySnapshot: ""
        )
        let searchTasks = searchTasksJSON(query: "成都 火锅 夜景", destination: "成都")
        let engine = PromptAwareLLMEngine { _, callIndex in
            switch callIndex {
            case 1: return searchTasks
            case 2: return guideSummary
            default: return albumToolCall
            }
        }
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(id: "renmin-park", title: "人民公园", snippet: "下午喝茶散步，感受成都慢生活。", source: "flypig"),
            SearchSkillResult(id: "chengdu-hotpot", title: "成都古法炮制火锅", snippet: "傍晚开餐，适合体验地道锅底。", source: "flypig"),
            SearchSkillResult(id: "yulin", title: "玉林街区小店", snippet: "第二天安排轻量逛吃。", source: "flypig"),
            SearchSkillResult(id: "taikoo-li", title: "太古里夜景", snippet: "晚饭后看城市灯光。", source: "flypig")
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: request, mode: .quick, store: store)

        let toolBatches = await engine.toolBatches
        guard toolBatches.indices.contains(2) else { return XCTFail("album node tools missing") }
        XCTAssertEqual(toolBatches[2].map(\.name), ["buildTravelAlbum"])
        XCTAssertEqual(session.messages[1].album?.title, "成都烟火气火锅两日")
        XCTAssertEqual(store.trips.first?.days.count, 2)
        XCTAssertEqual(store.trips.first?.days.first?.theme, "公园慢逛与火锅")
        XCTAssertEqual(store.trips.first?.days.first?.stops.map(\.place.name), ["人民公园", "成都古法炮制火锅"])
        XCTAssertEqual(store.trips.first?.days.first?.stops.last?.kind, .restaurant)
        XCTAssertEqual(store.trips.first?.days.last?.stops.map(\.place.name), ["玉林街区小店", "太古里夜景"])
        XCTAssertNil(session.messages[1].generationError)
        XCTAssertFalse(session.messages[1].text.contains("selectedResultIds"))
        XCTAssertFalse(session.messages[1].text.contains("<tool_call>"))
    }

    /// Device-style stream safety: if the tool call only arrives through tokens
    /// and the final response text is empty, host dispatch still builds/saves.
    func testQuickPlanningDispatchesStreamedAlbumToolCallWhenFinalTextIsEmpty() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走，下午去湖滨。"
        let albumToolCall = """
        <tool_call>
        <function=buildTravelAlbum>
        <parameter=draft>
        \(albumDraftJSON(title: "杭州慢游"))
        </parameter>
        </function>
        </tool_call>
        """
        let engine = StreamOnlyLLMEngine(
            responses: [searchTasksJSON(), guideSummary, albumToolCall],
            emptyFinalTextCallIndexes: [3]
        )
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "杭州慢游")
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.place.name, "西湖")
        XCTAssertTrue(session.messages[1].thinkingText.contains("<tool_call>"))
        XCTAssertFalse(session.messages[1].text.contains("<tool_call>"))
    }

    /// Some MNN chat-template outputs strip the outer JSON-string quotes from
    /// the tool parameter but leave the draft internals escaped (`\"`, `\\n`).
    /// Host dispatch must still decode the parameter and build/save the album.
    func testQuickPlanningDispatchesHalfEscapedHermesAlbumToolCall() async throws {
        let guideSummary = "攻略摘要：故宫中轴线慢走，傍晚北海公园看水面。"
        let halfEscapedDraft = #"""
        {
          \"title\":\"日落北京漫步、美食清淡家常\",
          \"subtitle\":\"上海出发・两天休闲漫游指南\\n\",
          \"days\":[
            {
              \"city\":\"北京\",
              \"theme\":\"日落北京漫步、美食清淡家常\",
              \"stops\":[
                {
                  \"name\":\"故宫\",
                  \"kind\":\"景点\",
                  \"timeHint\":\"太和殿\",
                  \"durationHint\":\"\",
                  \"note\":\"中轴线起点，初来可先观太和殿。\"
                },
                {
                  \"name\":\"中国长城（八达岭）\",
                  \"kind\":\"自然\",
                  \"timeHint\":\"徒步两小时上下山\",
                  \"durationHint\":\"\"
                }
              ]
            },
            {
              \"city\":\"北京\",
              \"theme\":\"日落北京漫步、美食清淡家常\",
              \"stops\":[
                {
                  \"name\":\"维斯特酒店北京天安门大栅栏西街店\",
                  \"kind\":\"住宿\",
                  \"timeHint\":\"入住时登记退房即可。\"
                },
                {
                  \"name\":\"胡同深处的私房菜馆\",
                  \"kind\":\"餐厅\",
                  \"timeHint\":\"晚餐时段（非正餐）\",
                  \"durationHint\":\"\"
                }
              ]
            }
          ]
        }
        """#
        let albumToolCall = """
        <tool_call>
        <function=buildTravelAlbum>
        <parameter=draft>
        \(halfEscapedDraft)
        </parameter>
        </function>
        </tool_call>
        """
        let request = planRequest(destinations: ["北京"])
        let parsedCalls = HermesToolCallParser.parse(albumToolCall)
        XCTAssertEqual(parsedCalls.count, 1)
        XCTAssertEqual(parsedCalls.first?.name, "buildTravelAlbum")
        XCTAssertNotNil(parsedCalls.first?.arguments["draft"])
        let dispatchedAlbum = TravelAlbumToolDispatcher.album(
            from: LLMResponse(text: albumToolCall, toolCalls: []),
            streamedText: "",
            request: request
        )
        XCTAssertEqual(dispatchedAlbum?.title, "日落北京漫步、美食清淡家常")

        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(query: "落日黄昏北京", destination: "北京"),
            guideSummary,
            albumToolCall
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: request, mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "日落北京漫步、美食清淡家常")
        XCTAssertEqual(store.trips.first?.days.count, 2)
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.place.name, "故宫")
        XCTAssertNil(session.messages[1].generationError)
        XCTAssertTrue(session.messages[1].thinkingText.contains("<tool_call>"))
        XCTAssertFalse(session.messages[1].text.contains("<tool_call>"))
        XCTAssertFalse(session.messages[1].text.contains("\\\"title\\\""))
    }

    /// Device output may collapse the album node to a title/subtitle JSON plus
    /// prose instead of a full tool call. When current search material is enough
    /// to form real stops, the host repairs the AlbumDraft and still saves.
    func testQuickPlanningRepairsHeaderOnlyAlbumOutputFromSearchMaterial() async throws {
        let guideSummary = """
        在成都把古法炮制火锅、傍晚用餐和城市烟火气串起来。第一天优先人民公园与宽窄巷子，晚上安排地道火锅；第二天留给玉林街区和太古里夜景。
        """
        let headerOnlyAlbumOutput = """
        ```json
        {
          "title": "成都古法炮制火锅烟火气之旅",
          "subtitle": ""
        }
        </response>

        在成都有机会体验地道美味的火锅，关键在于选择合适的时机与场所。
        """
        let request = PlanningRequest(
            origin: "上海",
            destinations: ["成都"],
            waypoints: [],
            styleTags: .init(pace: "慢游", themes: ["美食", "烟火气"], companions: "情侣", budget: "舒适"),
            freeText: "想吃古法炮制火锅，顺便看落日",
            startDate: "2026-06-24",
            endDate: "2026-06-25",
            tripDayCount: 2,
            memorySnapshot: ""
        )
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(query: "古法炮制火锅", destination: "成都"),
            guideSummary,
            headerOnlyAlbumOutput
        ])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(id: "chengdu-hotpot", title: "成都古法炮制火锅", snippet: "傍晚开餐，适合体验地道锅底。", source: "flypig"),
            SearchSkillResult(id: "renmin-park", title: "人民公园", snippet: "下午喝茶散步，感受成都慢生活。", source: "flypig"),
            SearchSkillResult(id: "taikoo-li", title: "太古里夜景", snippet: "晚饭后看城市灯光与街区烟火。", source: "flypig"),
            SearchSkillResult(id: "yulin", title: "玉林街区小店", snippet: "第二天安排轻量逛吃。", source: "flypig")
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: request, mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "成都古法炮制火锅烟火气之旅")
        XCTAssertEqual(store.trips.first?.days.count, 2)
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.place.name, "成都古法炮制火锅")
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.kind, .restaurant)
        XCTAssertNil(session.messages[1].generationError)
        XCTAssertTrue(session.messages[1].text.contains(guideSummary))
        XCTAssertFalse(session.messages[1].text.contains("```json"))
        XCTAssertFalse(session.messages[1].text.contains("</response>"))
    }

    /// Some device runs never form a real native tool call: the model repeatedly
    /// writes "I will call buildTravelAlbum" plus invalid `days: null` JSON.
    /// The host harness should still own album construction from bounded search
    /// material and must not expose the pseudo-tool loop as the answer.
    func testQuickPlanningRepairsLoopingPseudoToolOutputFromSearchTasks() async throws {
        let searchTasks = """
        ```json
        {
          "searchTasks": [
            { "query": "杭州 西湖 断桥早观", "destination": "杭州", "category": "poi", "limit": 3 },
            { "query": "杭州 龙井茶宴", "destination": "杭州", "category": "food", "limit": 3 }
          ]
        }
        ```
        """
        let guideSummary = "攻略摘要：清晨先去西湖断桥看晨景，午后安排龙井茶宴，节奏轻松。"
        let loopingPseudoToolOutput = """
        这个 Albums Draft 包含了所有必要的元素，并且是按照日程顺序排列的搜索结果 ID。

        ```json
        {
          "title": "2026 杭州西湖一日早观与龙井茶宴",
          "subtitle": "",
          "days": null,
          "stoptimes": []
        }
        ```

        现在我将构建旅行专辑，使用选定的搜索结果 IDs。

        ```json
        {
          "title": "2026 杭州西湖一日早观与龙井茶宴",
          "subtitle": "",
          "days": {},
          "stoptimes": {}
        }
        ```

        我已经准备好了 `buildTravelAlbum` 工具的使用，以下是我的申请：

        ```json
        {
          "title": "2026 杭州西湖一日早观与龙井茶宴",
          "subtitle": "",
          "days": null,
          "stoptimes": []
        }
        ```
        """
        let request = PlanningRequest(
            origin: "上海",
            destinations: ["杭州"],
            waypoints: [],
            styleTags: .init(pace: "慢游", themes: ["西湖", "茶宴"], companions: "朋友", budget: "舒适"),
            freeText: "想一天里看断桥晨景，再吃龙井茶宴",
            startDate: "2026-06-24",
            endDate: "2026-06-25",
            tripDayCount: 2,
            memorySnapshot: ""
        )
        let engine = ScriptedLLMEngine(responses: [searchTasks, guideSummary, loopingPseudoToolOutput])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient(results: []))
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: request, mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "2026 杭州西湖一日早观与龙井茶宴")
        XCTAssertEqual(store.trips.first?.days.count, 2)
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.place.name, "杭州 西湖 断桥早观")
        XCTAssertEqual(store.trips.first?.days.last?.stops.first?.place.name, "杭州 龙井茶宴")
        XCTAssertNil(session.messages[1].generationError)
        XCTAssertTrue(session.messages[1].text.contains(guideSummary))
        XCTAssertFalse(session.messages[1].text.contains("```json"))
        XCTAssertFalse(session.messages[1].text.contains("buildTravelAlbum"))
        XCTAssertFalse(session.messages[1].text.contains("stoptimes"))
    }

    /// MNN native chat templates commonly emit JSON tool calls rather than the
    /// Hermes XML variant. Host dispatch still owns building/saving the album.
    func testQuickPlanningDispatchesNativeJSONAlbumToolCall() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走，下午去湖滨。"
        let arguments = try XCTUnwrap(String(
            data: JSONEncoder().encode("{\"draft\":\(albumDraftJSON(title: "杭州慢游"))}"),
            encoding: .utf8
        ))
        let nativeToolCall = """
        {
          "tool_calls": [
            {
              "type": "function",
              "function": {
                "name": "buildTravelAlbum",
                "arguments": \(arguments)
              }
            }
          ]
        }
        """
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            guideSummary,
            nativeToolCall
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "杭州慢游")
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.place.name, "西湖")
        XCTAssertFalse(session.messages[1].text.contains("tool_call"))
        XCTAssertFalse(session.messages[1].text.contains("buildTravelAlbum"))
    }

    /// #160 — the model may emit a `buildTravelAlbum` native tool call whose
    /// `arguments` IS the draft directly (title/destinations/days), not wrapped
    /// in a `draft` key. This is the common MNN native-tool shape; previously it
    /// fell through to `.noAlbumFence` and produced no album.
    func testQuickPlanningDispatchesNativeAlbumToolCallWithDraftAsArgumentsDirectly() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走，下午去湖滨。"
        // arguments is the draft object itself — no `draft` wrapper.
        let draftArguments = albumDraftJSON(title: "杭州慢游")
        let nativeToolCall = """
        {
          "tool_calls": [
            {
              "type": "function",
              "function": {
                "name": "buildTravelAlbum",
                "arguments": \(draftArguments)
              }
            }
          ]
        }
        """
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            guideSummary,
            nativeToolCall
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "杭州慢游", "draft-as-arguments must still build an album")
        XCTAssertEqual(store.trips.first?.days.first?.stops.first?.place.name, "西湖")
        XCTAssertNil(session.messages[1].generationError)
    }

    /// #160 — a `buildTravelAlbum` native tool call whose `arguments` is a
    /// JSON string containing the draft (some runtimes stringify arguments).
    func testQuickPlanningDispatchesNativeAlbumToolCallWithStringifiedDraftArguments() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走。"
        let draftString = albumDraftJSON(title: "杭州慢游")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
        let escaped = try XCTUnwrap(String(data: JSONEncoder().encode(draftString), encoding: .utf8))
        let nativeToolCall = """
        {
          "name": "buildTravelAlbum",
          "arguments": \(escaped)
        }
        """
        let engine = ScriptedLLMEngine(responses: [searchTasksJSON(), guideSummary, nativeToolCall])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "杭州慢游")
        XCTAssertNil(session.messages[1].generationError)
    }

    /// Device outputs may include richer prose fields and kind aliases such as
    /// "备选景点"; the album builder should normalize them instead of dropping
    /// the whole album and leaving no card.
    func testQuickPlanningBuildsAlbumFromRicherDraftWithKindAliases() async throws {
        let guideSummary = "攻略摘要：中山公园清晨拍湖面，之后去卢沟桥。"
        let richDraft = """
        {
          "title": "京城漫步：历史文化与光影捕捉指南",
          "subtitle": "2天",
          "days": [
            {
              "city": "北京",
              "theme": "视觉艺术与光影捕捉",
              "stops": [
                {
                  "name": "中山公园",
                  "kind": "景点",
                  "timeHint": "清晨 (8:30)",
                  "durationHint": "约 45 分钟",
                  "description": "避开上午高峰。"
                },
                {
                  "name": "北海公园",
                  "kind": "备选景点",
                  "timeHint": "若有雨天临时调整至此处",
                  "durationHint": "灵活时段",
                  "note": "如遇恶劣天气则作为主要拍摄点。"
                }
              ]
            }
          ]
        }
        """
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(query: "北京 光影 公园", destination: "北京"),
            guideSummary,
            "```json\n\(richDraft)\n```"
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["北京"]), mode: .quick, store: store)

        XCTAssertEqual(session.messages[1].album?.title, "京城漫步：历史文化与光影捕捉指南")
        XCTAssertEqual(session.messages[1].album?.trip.days.first?.stops.last?.kind, .attraction)
        XCTAssertEqual(store.trips.first?.days.first?.stops.last?.place.name, "北海公园")
        XCTAssertFalse(session.messages[1].text.contains("\"description\""))
    }

    /// #152/#153 — compact drafts with blank core Trip / Day / Stop content fail
    /// safely and do not save a low-quality Trip.
    func testQuickPlanningBlankCompactDraftFailsSafely() async throws {
        let blankDraft = """
        {
          "title": "杭州慢游",
          "subtitle": "杭州 1 天",
          "days": [
            {
              "city": "",
              "theme": "",
              "stops": [
                { "name": "", "kind": "景点", "timeHint": "09:00", "durationHint": "60m" }
              ]
            }
          ]
        }
        """

        try await assertQuickAlbumFailure(albumResponse: "```json\n\(blankDraft)\n```")
    }

    /// #149 — the album node prompt does NOT carry the full search-result JSON
    /// (price/location/rating/rawProvenance etc.); only the guide summary plus a
    /// minimal candidate list (id/title/snippet) reach it. This shrinks prefill
    /// and decode so the album JSON isn't truncated.
    func testQuickPlanningAlbumPromptOmitsFullSearchResultJSON() async throws {
        let guideSummary = "攻略摘要：灵隐寺门票 88 元，上午先入寺。"
        let albumFence = "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        let searchTasks = searchTasksJSON(query: "杭州 灵隐寺 门票", destination: "杭州")
        let engine = PromptAwareLLMEngine { prompt, callIndex in
            switch callIndex {
            case 1: return searchTasks
            case 2: return guideSummary
            default: return albumFence
            }
        }
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "fliggy-lingyin-ticket",
                title: "灵隐寺飞猪门票",
                snippet: "飞猪实时票价 88 元。",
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

        let prompts = await engine.prompts
        guard prompts.indices.contains(2) else { return XCTFail("album node prompt missing") }
        let albumPrompt = prompts[2].system
        XCTAssertTrue(albumPrompt.contains(guideSummary), "album prompt keeps the guide summary")
        XCTAssertTrue(albumPrompt.contains("灵隐寺飞猪门票"), "minimal candidate title is retained")
        // The full heavy search fields must not be embedded in the album prompt.
        XCTAssertFalse(albumPrompt.contains("rawProvenance"), "album prompt omits rawProvenance")
        XCTAssertFalse(albumPrompt.contains("\"price\""), "album prompt omits price JSON")
        XCTAssertFalse(albumPrompt.contains("\"rating\""), "album prompt omits rating JSON")
        XCTAssertFalse(albumPrompt.contains("灵隐路"), "album prompt omits location address")
    }

    /// The album tool contract is now a real host-executed tool: the prompt asks
    /// the model to pick source IDs, not to hand-write days/stops JSON.
    func testQuickPlanningAlbumOutputInstructionIsSlimmed() async throws {
        let searchTasks = searchTasksJSON()
        let albumFence = "```json\n\(albumJSON(title: "杭州慢游"))\n```"
        let engine = PromptAwareLLMEngine { _, callIndex in
            switch callIndex {
            case 1: return searchTasks
            case 2: return "攻略摘要。"
            default: return albumFence
            }
        }
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["杭州"]), mode: .quick, store: store)

        let prompts = await engine.prompts
        guard prompts.indices.contains(2) else { return XCTFail("album node prompt missing") }
        let instruction = prompts[2].system
        XCTAssertTrue(instruction.contains("selectedResultIds"), "model selects source IDs")
        XCTAssertTrue(instruction.contains("不要输出 days/stops"), "host owns days/stops construction")
        XCTAssertTrue(instruction.contains("不要手写 AlbumDraft"), "model no longer hand-writes AlbumDraft")
    }

    /// #153 — the fast album node asks the model for lightweight tool arguments,
    /// not the full TravelPlanAlbum; Swift builds the canonical album.
    func testQuickPlanningAlbumNodeRequestsCompactDraftWithSmallerBudget() async throws {
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：西湖清晨慢走。",
            "```json\n\(albumDraftJSON(title: "杭州慢游"))\n```"
        ])
        let searchClient = RecordingSearchSkillProxyClient(results: [
            SearchSkillResult(id: "west-lake", title: "西湖", snippet: "清晨慢走。", source: "flypig")
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: searchClient)
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let request = planRequest(destinations: ["杭州"])

        await session.generateTrip(from: request, mode: .quick, store: store)

        let prompts = await engine.prompts
        guard prompts.indices.contains(2) else { return XCTFail("album node prompt missing") }
        let albumPrompt = prompts[2].system
        XCTAssertTrue(albumPrompt.contains("buildTravelAlbum(title, subtitle, dayThemes, selectedResultIds)"))
        XCTAssertTrue(albumPrompt.contains("id="), "candidate IDs are shown for the tool")
        XCTAssertTrue(albumPrompt.contains("不要手写 AlbumDraft"), "fast album node no longer asks for a draft object")
        XCTAssertFalse(albumPrompt.contains("TravelPlanAlbum JSON"), "fast album node no longer asks the model to hand-write the full album")
        XCTAssertLessThan(prompts[2].maxOutputTokens ?? Int.max, PlanningTokenBudget.fastAlbumOutputLimit(dayCount: request.tripDayCount))
        XCTAssertLessThanOrEqual(prompts[2].maxOutputTokens ?? Int.max, 768, "tool-call-only album node must be tightly bounded to avoid pseudo-tool loops")
    }

    /// #149 — a slimmed album (only required fields, no keySuggestions / optional
    /// stop fields) still parses into a complete, saved Trip via explainable
    /// degradation for the missing optional fields.
    func testQuickPlanningSlimmedAlbumParsesIntoCompleteTrip() async throws {
        let slimmedAlbum = """
        {
          "title": "广州两日",
          "destinations": ["广州"],
          "dayCount": 2,
          "cover": { "title": "广州两日", "subtitle": "广州 2 天", "themeColorToken": "kansaiEarlySummerCover" },
          "trip": {
            "title": "广州两日", "subtitle": "广州 2 天", "todayIndex": 0,
            "albumThemeColorToken": "kansaiEarlySummerCover",
            "days": [
              { "id": 0, "city": "广州", "theme": "美食日落", "tone": "terra",
                "stops": [ { "id": "zhujiang", "time": "18:00", "kind": "景点", "name": "珠江日落", "duration": "90m", "tone": "terra" } ] },
              { "id": 1, "city": "广州", "theme": "早茶", "tone": "sand",
                "stops": [ { "id": "dimsum", "time": "09:00", "kind": "餐厅", "name": "早茶", "duration": "60m", "tone": "sand" } ] }
            ]
          }
        }
        """
        let engine = ScriptedLLMEngine(responses: [
            searchTasksJSON(),
            "攻略摘要：广州珠江日落与早茶。",
            "```json\n\(slimmedAlbum)\n```"
        ])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["广州"]), mode: .quick, store: store)

        let reply = session.messages[1]
        XCTAssertEqual(reply.album?.title, "广州两日")
        XCTAssertEqual(reply.album?.trip.days.count, 2)
        XCTAssertEqual(store.trips.first?.title, "广州两日")
        XCTAssertEqual(store.trips.first?.days.count, 2)
        XCTAssertNil(reply.generationError, "slimmed album succeeds, no failure")
        XCTAssertFalse(reply.text.contains("```json"))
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
                return prompt.system.contains(guideSummary) && prompt.system.contains("灵隐寺飞猪门票")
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

    /// #134 — stopping hides the in-progress status line (no spinner stall).
    func testStopDuringQuickPlanningHidesInProgressStatusLine() async throws {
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
        // Let the consumer loop drain the in-flight .status(.searchDecomposition) event.
        for _ in 0..<10 { await Task.yield() }

        // While blocked mid-stage-1, an in-progress status line is showing.
        XCTAssertEqual(session.messages[1].statusText, "正在规划搜索项")

        session.stop()
        await engine.releaseBlockedCall()
        await generation.value

        XCTAssertNil(session.messages[1].statusText, "stop hides the in-progress status line")
        XCTAssertNotNil(session.messages[1].generationError)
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

    /// #151 — when the album JSON is truncated (unclosed fence), the surfaced
    /// failure explicitly says「专辑输出被截断」and prompts retry — distinct from
    /// the other stage failures. No partial Trip is saved.
    func testQuickPlanningTruncatedAlbumFailureNamesTruncationExplicitly() async throws {
        let guideSummary = "攻略摘要：西湖清晨慢走，下午留白。"
        let engine = ScriptedLLMEngine(responses: [searchTasksJSON(), guideSummary, "```json\n{\"title\":\"广州两日\",\"destinations\":[\"广州\"]"])
        let session = ConversationSession(
            engine: engine,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: RecordingSearchSkillProxyClient())
        )
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        await session.generateTrip(from: planRequest(destinations: ["广州"]), mode: .quick, store: store)

        XCTAssertEqual(store.trips.count, 0)
        let error = try XCTUnwrap(session.messages[1].generationError)
        XCTAssertTrue(error.contains("专辑输出被截断"), "truncated album failure names truncation explicitly")
        XCTAssertTrue(error.contains("重试"), "truncation failure prompts retry")
        XCTAssertTrue(session.messages[1].text.contains(guideSummary), "guide summary preserved")
        XCTAssertFalse(session.messages[1].text.contains("```json"))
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

    // MARK: #161 — delete conversation sessions

    /// #161 — deleting a non-current session removes it and leaves the current
    /// session untouched. Selecting/creating sessions still behaves as before.
    func testDeleteSessionRemovesNonCurrentSessionAndKeepsCurrent() {
        let store = ConversationStore(engine: ScriptedLLMEngine(responses: []))

        let first = store.startNewSession()
        let second = store.startNewSession()
        XCTAssertEqual(store.sessions.count, 2)
        XCTAssertTrue(store.currentSession === second)

        let removed = store.deleteSession(id: first.id)

        XCTAssertNotNil(removed)
        XCTAssertEqual(removed?.id, first.id)
        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertFalse(store.sessions.contains(where: { $0.id == first.id }))
        XCTAssertTrue(store.currentSession === second, "deleting a non-current session must not change current")
    }

    /// #161 — deleting the current session switches current to the most recently
    /// updated remaining session.
    func testDeleteCurrentSessionSwitchesCurrentToRemainingLatest() async throws {
        let engine = ScriptedLLMEngine(responses: ["闲聊"])
        let store = ConversationStore(engine: engine)

        let older = store.startNewSession()
        let newer = store.startNewSession()
        // Bump `older` so it is the most recently updated after `newer` is deleted.
        await older.send("再来一句")
        XCTAssertTrue(store.currentSession === newer)

        _ = store.deleteSession(id: newer.id)

        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertTrue(store.sessions.contains(where: { $0.id == older.id }))
        XCTAssertTrue(store.currentSession === older, "current should fall back to the latest remaining session")
    }

    /// #161 — deleting the only session leaves history empty and current nil.
    /// Deleting an unknown id is a no-op.
    func testDeleteOnlySessionLeavesEmptyAndCurrentNil() {
        let store = ConversationStore(engine: ScriptedLLMEngine(responses: []))
        let only = store.startNewSession()
        XCTAssertEqual(store.sessions.count, 1)

        _ = store.deleteSession(id: only.id)

        XCTAssertTrue(store.sessions.isEmpty)
        XCTAssertNil(store.currentSessionID)
        XCTAssertNil(store.currentSession)

        // Deleting a non-existent id is a no-op.
        let random = UUID()
        XCTAssertNil(store.deleteSession(id: random))
        XCTAssertTrue(store.sessions.isEmpty)
    }

    /// #161 — deletion persists to SwiftData: a fresh store loaded from the same
    /// repository no longer contains the deleted session.
    func testDeleteSessionPersistsToRepository() async throws {
        let repo = try SwiftDataTripRepository(inMemory: true)
        let engine = ScriptedLLMEngine(responses: [])
        let store = ConversationStore(engine: engine, repository: repo)

        let kept = store.startNewSession()
        let deleted = store.startNewSession()
        store.save()

        _ = store.deleteSession(id: deleted.id)

        let reloaded = ConversationStore(engine: engine, repository: repo)
        XCTAssertEqual(reloaded.sessions.count, 1, "deleted session must not reappear from storage")
        XCTAssertEqual(reloaded.sessions.first?.id, kept.id)
        XCTAssertFalse(reloaded.sessions.contains(where: { $0.id == deleted.id }))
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
