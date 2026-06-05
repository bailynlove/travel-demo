import XCTest
@testable import TravellingPrototypeCore

final class AdjustmentMemoryTests: XCTestCase {
    func testSampleAdjustmentMemoryFixtureIsReadableByFutureAgents() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "adjustment-memory.sample", withExtension: "json"))
        let data = try Data(contentsOf: url)
        let events = try JSONDecoder().decode([AdjustmentMemoryEvent].self, from: data)

        XCTAssertEqual(events.first?.tripTitle, "关西の初夏")
        XCTAssertEqual(events.first?.dayTitle, "第 3 天 · 京都东山")
        XCTAssertTrue(events.first?.preferenceSignals.contains("compress_meal_to_preserve_sunset_anchor") == true)
    }
}
