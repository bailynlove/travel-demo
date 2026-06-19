import XCTest
import SwiftData
@testable import TravellingPrototypeCore

@MainActor
final class ProductSwiftDataTests: XCTestCase {
    private func sampleTrip() -> DomainTrip {
        let request = PlanningRequest(
            origin: "上海",
            destinations: ["大阪", "京都"],
            waypoints: ["伏见稻荷大社"],
            styleTags: .init(pace: "慢游", themes: ["历史古迹"], companions: "情侣", budget: "舒适"),
            freeText: "想保留日落",
            startDate: "2026-06-24",
            endDate: "2026-06-29",
            memorySnapshot: "§ 不吃辣"
        )
        return ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: request).trip
    }

    private func request(destinations: [String], startDate: String) -> PlanningRequest {
        PlanningRequest(
            origin: "上海",
            destinations: destinations,
            waypoints: [],
            styleTags: .init(pace: "慢游", themes: ["历史古迹"], companions: "情侣", budget: "舒适"),
            freeText: "",
            startDate: startDate,
            endDate: startDate,
            memorySnapshot: ""
        )
    }

    func testRepositorySavesAndLoadsTripRoundTrip() throws {
        let repo = try SwiftDataTripRepository(inMemory: true)
        let trip = sampleTrip()

        try repo.save(trip)
        let loaded = try repo.loadTrip(id: trip.id)

        XCTAssertEqual(loaded, trip)
    }

    func testRepositoryIngestsPlanningOutputAndProjectsToTripNow() throws {
        let repo = try SwiftDataTripRepository(inMemory: true)
        let request = PlanningRequest(
            origin: "上海", destinations: ["大阪", "京都"], waypoints: ["伏见稻荷大社"],
            styleTags: .init(pace: "慢游", themes: ["历史古迹"], companions: "情侣", budget: "舒适"),
            freeText: "", startDate: "2026-06-24", endDate: "2026-06-29", memorySnapshot: ""
        )
        let output = ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: request)

        try repo.ingest(output)

        XCTAssertEqual(try repo.allTrips().map(\.id), [output.trip.id])
        let projection = try repo.tripNowProjection(id: output.trip.id, albumThemeColorToken: .kansaiEarlySummerCover)
        XCTAssertEqual(projection?.title, "大阪 · 京都")
        XCTAssertEqual(try repo.watchItems(tripID: output.trip.id).map(\.kind), [.flight, .lodging, .ticket])
    }

    func testProductStoreGeneratesTripAndExposesProjection() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        XCTAssertTrue(store.trips.isEmpty)

        let projection = store.generate(from: ProductStore.defaultRequest)

        XCTAssertEqual(projection.title, "大阪 · 京都")
        XCTAssertEqual(store.currentProjection.title, "大阪 · 京都")
        XCTAssertEqual(store.trips.count, 1)
        XCTAssertEqual(store.watchItems().map(\.kind), [.flight, .lodging, .ticket])
    }

    func testGeneratedTripProvidesWatchItemContractForWatchTaskBreakdown() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        _ = store.generate(from: ProductStore.defaultRequest)
        let items = store.watchItems()

        XCTAssertEqual(items.map(\.kind), [.flight, .lodging, .ticket])
        XCTAssertTrue(items.allSatisfy { !$0.title.isEmpty })
        XCTAssertTrue(items.allSatisfy { !$0.providerRef.provider.isEmpty && !$0.providerRef.externalID.isEmpty })
        XCTAssertTrue(items.allSatisfy(\.isActive))
        XCTAssertTrue(items.allSatisfy { $0.targetPriceCents != nil || $0.currentPriceCents != nil })
    }

    func testProductStoreHomeContentShowsGeneratedTrips() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        _ = store.generate(from: ProductStore.defaultRequest)
        let home = store.homeContent(fallback: ProductDataStore.bundled.home)

        XCTAssertEqual(home.trips.first?.title, "大阪 · 京都")
        XCTAssertEqual(home.tripCountText, "全部 1")
    }

    func testDeletingAHomeTripBackfillsFromRemainingTrips() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-06-24"))
        _ = store.generate(from: request(destinations: ["苏州"], startDate: "2026-06-25"))
        _ = store.generate(from: request(destinations: ["南京"], startDate: "2026-06-26"))
        let firstVisibleID = store.homeContent(fallback: ProductDataStore.bundled.home, limit: 2).trips[0].id

        store.deleteTrip(id: firstVisibleID)
        let home = store.homeContent(fallback: ProductDataStore.bundled.home, limit: 2)

        XCTAssertEqual(home.trips.map(\.title), ["苏州", "南京"])
        XCTAssertEqual(home.tripCountText, "全部 2")
    }

    func testProductStoreDeletesMultipleTripsForTripLibrarySelection() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-06-24"))
        _ = store.generate(from: request(destinations: ["苏州"], startDate: "2026-06-25"))
        _ = store.generate(from: request(destinations: ["南京"], startDate: "2026-06-26"))
        let idsToDelete = Set(store.trips.prefix(2).map(\.id))

        store.deleteTrips(ids: idsToDelete)

        XCTAssertEqual(store.trips.map(\.title), ["南京"])
        XCTAssertEqual(store.homeContent(fallback: ProductDataStore.bundled.home).tripCountText, "全部 1")
    }

    func testRepositoryAppendsPricePointsAndUpdatesCurrentPrice() throws {
        let repo = try SwiftDataTripRepository(inMemory: true)
        let trip = sampleTrip()
        try repo.save(trip)
        try repo.saveWatchItem(.init(id: "flight", kind: .flight, title: "上海 → 大阪", targetPriceCents: 45_000, currentPriceCents: 46_000, providerRef: .init(provider: "fliggy", externalID: "x"), isActive: true), tripID: trip.id)

        try repo.appendPricePoint(.init(id: "p1", watchItemID: "flight", timestamp: "2026-06-06T00:00:00Z", priceCents: 43_800, source: "fliggy"))
        try repo.appendPricePoint(.init(id: "p2", watchItemID: "flight", timestamp: "2026-06-06T06:00:00Z", priceCents: 43_200, source: "fliggy"))

        let items = try repo.watchItems(tripID: trip.id)
        XCTAssertEqual(items.first?.currentPriceCents, 43_200)
        XCTAssertEqual(items.first?.pricePoints.map(\.priceCents), [43_800, 43_200])
    }
}
