import XCTest
@testable import TravellingPrototypeCore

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
}
