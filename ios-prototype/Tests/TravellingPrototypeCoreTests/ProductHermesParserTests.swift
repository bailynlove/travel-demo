import XCTest
@testable import TravellingPrototypeCore

/// Bridges what Qwen3.5-4B actually emits (Hermes-XML tool calls, per its chat
/// template) to our ToolRouter. Needed for quick-mode tool use (#24/#26).
final class ProductHermesParserTests: XCTestCase {
    func testParsesSingleToolCallWithParameters() {
        let text = """
        好的，我来查一下。
        <tool_call>
        <function=searchGuide>
        <parameter=query>
        京都 美食
        </parameter>
        <parameter=domain>
        restaurant
        </parameter>
        </function>
        </tool_call>
        """

        let calls = HermesToolCallParser.parse(text)

        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls.first?.name, "searchGuide")
        XCTAssertEqual(calls.first?.arguments, ["query": "京都 美食", "domain": "restaurant"])
    }

    func testPlainAssistantReplyYieldsNoToolCalls() {
        XCTAssertEqual(HermesToolCallParser.parse("方案 A 更省时间，建议保留故宫。").count, 0)
    }

    func testParsesMultipleToolCallsInOrder() {
        let text = """
        <tool_call>
        <function=recall>
        <parameter=query>
        预算偏好
        </parameter>
        </function>
        </tool_call>
        <tool_call>
        <function=search_history>
        <parameter=query>
        清水寺
        </parameter>
        </function>
        </tool_call>
        """

        let calls = HermesToolCallParser.parse(text)

        XCTAssertEqual(calls.map(\.name), ["recall", "search_history"])
        XCTAssertEqual(calls.last?.arguments["query"], "清水寺")
    }
}
