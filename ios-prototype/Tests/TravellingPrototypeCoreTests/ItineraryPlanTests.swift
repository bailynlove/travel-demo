import XCTest
@testable import TravellingPrototypeCore

final class ItineraryPlanTests: XCTestCase {
    func testRemovingAStopAlsoRemovesAdjacentTransitRow() throws {
        var plan = ItineraryPlan.kansaiDay3

        try plan.removeStop(id: "ninenzaka")

        XCTAssertEqual(plan.stopNames, ["清水寺", "京豆庵 汤豆腐", "伏见稻荷大社"])
        XCTAssertFalse(plan.transitTexts.contains("步行 12 分 · 800m"))
    }

    func testAcceptingSunsetAdjustmentUpdatesItinerary() {
        var plan = ItineraryPlan.kansaiDay3

        let event = plan.accept(.preserveFushimiInariSunset)

        XCTAssertEqual(plan.stopNames, ["清水寺", "京豆庵 汤豆腐", "伏见稻荷大社"])
        XCTAssertTrue(plan.stopSummaries.contains("京豆庵 汤豆腐 · 30m · 建议打包带走"))
        XCTAssertTrue(plan.stopSummaries.contains("伏见稻荷大社 · 17:00 · 能赶上日落"))
        XCTAssertEqual(event.userReason, "多逛了约 1 小时，现在 14:20，还想去伏见稻荷追日落")
        XCTAssertTrue(event.preferenceSignals.contains("time_short_remove_lower_priority_wandering"))
        XCTAssertTrue(event.preferenceSignals.contains("compress_meal_to_preserve_sunset_anchor"))
    }
}
