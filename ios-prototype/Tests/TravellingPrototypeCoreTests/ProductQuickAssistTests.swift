import XCTest
@testable import TravellingPrototypeCore

/// #26 — 直接对话 quick mode: consume the user's input, run quick-assist
/// (non-thinking) through the engine, stream the reply.
final class ProductQuickAssistTests: XCTestCase {
    func testQuickAssistConsumesInputAndStreamsReply() async {
        let engine = ScriptedLLMEngine(responses: ["建议保留故宫，舍弃景山，省 1.5h。"])
        let collector = TokenCollector()

        let reply = await QuickAssistConversation().reply(to: "时间不够怎么选", engine: engine) { collector.add($0) }

        XCTAssertEqual(reply.text, "建议保留故宫，舍弃景山，省 1.5h。")
        XCTAssertEqual(collector.chunks.joined(), reply.text, "reply streamed token by token")

        let prompts = await engine.prompts
        XCTAssertEqual(prompts.count, 1, "quick reply is a single bounded call")
        XCTAssertTrue(prompts.first?.system.contains("时间不够怎么选") == true, "user input reaches the model")
    }
}
