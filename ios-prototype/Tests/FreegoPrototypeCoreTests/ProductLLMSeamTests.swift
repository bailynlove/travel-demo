import XCTest
@testable import FreegoPrototypeCore

/// #21 — the async/streaming LLMEngine seam contract.
final class ProductLLMSeamTests: XCTestCase {
    func testEngineStreamsPartialTokensInOrderAndConcatenatesToFinalText() async {
        let engine = ScriptedLLMEngine(responses: ["你好世界"])
        let collector = TokenCollector()

        let response = await engine.generate(
            Prompt(system: "s", estimatedTokens: 1),
            mode: .nonThinking,
            tools: [],
            onToken: { collector.add($0) }
        )

        XCTAssertEqual(collector.chunks, ["你", "好", "世", "界"], "partial tokens arrive in order")
        XCTAssertEqual(collector.chunks.joined(), response.text, "tokens concatenate to the final text")
        XCTAssertEqual(response.text, "你好世界")
    }

    func testNonStreamingConvenienceReturnsFullTextWithoutCallback() async {
        let engine = ScriptedLLMEngine(responses: ["完整回复"])

        let response = await engine.generate(Prompt(system: "s", estimatedTokens: 1), mode: .thinking, tools: [])

        XCTAssertEqual(response.text, "完整回复")
    }

    func testModeSelectorMapsDeepResearchToThinkingAndQuickToNonThinking() {
        XCTAssertEqual(ModeSelector.mode(for: .guideCollect), .thinking)
        XCTAssertEqual(ModeSelector.mode(for: .quickAssist(maxSteps: 3)), .nonThinking)
    }

    /// #150 — a ResettingLLMEngine invokes a reset hook before and after every
    /// generate call, so the Agent Loop's independent nodes don't accumulate KV
    /// cache. The reset seam lives in core so it's testable; the real MNN bridge
    /// is plugged in at the app layer.
    func testResettingEngineInvokesResetAroundEachGenerate() async {
        let resetCount = ResetCounter()
        let base = ScriptedLLMEngine(responses: ["甲", "乙"])
        let engine = ResettingLLMEngine(wrapping: base, reset: { resetCount.tick() })

        _ = await engine.generate(Prompt(system: "s", estimatedTokens: 1), mode: .thinking, tools: [])
        _ = await engine.generate(Prompt(system: "s", estimatedTokens: 1), mode: .thinking, tools: [])

        XCTAssertEqual(resetCount.value, 4, "reset fires before+after each of 2 calls")
    }

    func testResettingEngineForwardsPromptModeTokensAndMetrics() async {
        let base = ScriptedLLMEngine(responses: ["回复"])
        let engine = ResettingLLMEngine(wrapping: base, reset: {})

        let response = await engine.generate(
            Prompt(system: "s", estimatedTokens: 1),
            mode: .nonThinking,
            tools: [ToolSpec(name: "t")]
        )

        XCTAssertEqual(response.text, "回复")
        let prompts = await base.prompts
        XCTAssertEqual(prompts.count, 1)
        XCTAssertEqual(prompts[0].system, "s")
        // metrics pass through unchanged.
        XCTAssertNotNil(response.metrics)
    }

    /// Memory-leak fix: the app must resolve the on-device engine exactly once,
    /// even if its root view is re-initialized (which happens on scene
    /// rebuilds). A `LazySingleton` caches the first constructed engine and
    /// returns the same instance on every later call, so the create page
    /// (theme generation) and the conversation never end up holding two
    /// separately-loaded model copies.
    func testLazySingletonReturnsSameEngineInstanceAcrossCalls() {
        let cache = EngineCache()
        var constructions = 0
        let first = cache.engine {
            constructions += 1
            return ScriptedLLMEngine(responses: ["a"]) as any LLMEngine
        }
        let second = cache.engine {
            constructions += 1
            return ScriptedLLMEngine(responses: ["b"]) as any LLMEngine
        }

        XCTAssertTrue((first as AnyObject) === (second as AnyObject), "the engine is constructed once and shared")
        XCTAssertEqual(constructions, 1, "the factory runs only on the first access")
    }

    func testMNNNativeToolChatTemplateBuildsMessagesAndToolContext() throws {
        let prompt = Prompt(system: "生成专辑", estimatedTokens: 10)
        let tools = [ToolSpec(name: TravelAlbumToolDispatcher.toolName)]

        let messages = MNNNativeToolChatTemplate.messages(for: prompt, tools: tools)
        XCTAssertEqual(messages.map(\.role), ["system", "user"])
        XCTAssertEqual(messages.first?.content, "生成专辑")

        let configJSON = MNNNativeToolChatTemplate.configJSON(
            thinking: false,
            maxNewTokens: 321,
            tools: tools
        )
        let data = try XCTUnwrap(configJSON.data(using: .utf8))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["max_new_tokens"] as? Int, 321)
        let jinja = try XCTUnwrap(object["jinja"] as? [String: Any])
        let context = try XCTUnwrap(jinja["context"] as? [String: Any])
        XCTAssertEqual(context["enable_thinking"] as? Bool, false)
        let toolSchemas = try XCTUnwrap(context["tools"] as? [[String: Any]])
        let firstFunction = try XCTUnwrap(toolSchemas.first?["function"] as? [String: Any])
        XCTAssertEqual(firstFunction["name"] as? String, "buildTravelAlbum")
        let parameters = try XCTUnwrap(firstFunction["parameters"] as? [String: Any])
        let properties = try XCTUnwrap(parameters["properties"] as? [String: Any])
        XCTAssertEqual(parameters["additionalProperties"] as? Bool, false)
        XCTAssertEqual(Set(try XCTUnwrap(parameters["required"] as? [String])), ["title", "dayThemes", "selectedResultIds"])
        XCTAssertNotNil(properties["selectedResultIds"])
        XCTAssertNotNil(properties["dayThemes"])
        XCTAssertNotNil(properties["title"])
        XCTAssertNotNil(properties["subtitle"])
        XCTAssertNil(properties["draft"])
        XCTAssertNil(properties["albumDraft"])
        XCTAssertNil(properties["days"])
        XCTAssertNil(properties["stops"])
        XCTAssertNil(properties["sourceIds"])
        XCTAssertNil(properties["resultIds"])
    }
}

private final class ResetCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = 0
    func tick() { lock.lock(); storage += 1; lock.unlock() }
    var value: Int { lock.lock(); defer { lock.unlock() }; return storage }
}
