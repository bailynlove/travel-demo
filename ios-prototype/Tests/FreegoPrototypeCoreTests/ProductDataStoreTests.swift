import XCTest
@testable import FreegoPrototypeCore

final class ProductDataStoreTests: XCTestCase {
    func testBundledProductDataLoadsCurrentTripAlbumAndHomeContent() throws {
        let store = ProductDataStore.bundled

        XCTAssertEqual(store.currentTrip.title, "关西の初夏")
        XCTAssertEqual(store.currentTrip.days.count, 6)
        XCTAssertEqual(store.currentTrip.days[store.currentTrip.todayIndex].theme, "京都，慢走东山")
        XCTAssertEqual(TripNowTrip.kansai, store.currentTrip)
        XCTAssertEqual(TripNowMock.kansai, store.currentTrip)

        XCTAssertEqual(store.home.upcoming?.title, "关西の初夏")
        XCTAssertEqual(store.home.greeting, HomeTripPhase.pendingDeparture.slogan)
        XCTAssertEqual(store.home.trips.map(\.title), ["滇西环线", "周末·莫干山", "北海道·雪"])
    }

    func testBundledProductDataLoadsItineraryAndSeparateAdjustmentMemory() throws {
        var plan = ProductDataStore.bundled.itineraryPlan

        XCTAssertEqual(plan.tripTitle, "关西の初夏")
        XCTAssertEqual(plan.stopNames, ["清水寺", "二年坂 · 三年坂", "京豆庵 汤豆腐", "伏见稻荷大社"])
        XCTAssertEqual(ItineraryPlan.kansaiDay3, plan)

        let event = plan.accept(ProductDataStore.bundled.adjustment)

        XCTAssertEqual(plan.stopNames, ["清水寺", "京豆庵 汤豆腐", "伏见稻荷大社"])
        XCTAssertEqual(event, ProductDataStore.bundled.adjustmentMemory.first)
    }

    func testBundledProductDataLoadsCreateWatchAndChartCatalogs() throws {
        let store = ProductDataStore.bundled

        XCTAssertTrue(store.createCatalog.themes.contains("自然风光"))
        XCTAssertEqual(store.createCatalog.transport.map(\.title), ["飞机", "轨道", "水路", "公路", "推荐"])
        XCTAssertEqual(store.createCatalog.stay.map(\.title), ["酒店", "民宿", "推荐"])
        XCTAssertEqual(store.createCatalog.planningRequest.destinations, ["大阪", "京都"])

        XCTAssertEqual(store.watch.items.map(\.title), ["上海 → 大阪", "MIMARU 京都", "环球影城门票"])
        XCTAssertEqual(store.watch.items.first?.trend.last, 438)
        XCTAssertEqual(store.priceChart.history.last, 438)
        XCTAssertEqual(store.priceChart.prediction.first, 438)
        XCTAssertEqual(store.decision.options.count, 2)
        XCTAssertEqual(store.journal.stops.map(\.name), ["清水寺", "二年坂 · 三年坂", "京豆庵 汤豆腐", "伏见稻荷大社", "鸭川夜色"])
    }
}
