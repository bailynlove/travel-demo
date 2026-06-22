import XCTest
import SwiftData
@testable import FreegoPrototypeCore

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

    private func request(destinations: [String], startDate: String, endDate: String? = nil, tripDayCount: Int = 2) -> PlanningRequest {
        PlanningRequest(
            origin: "上海",
            destinations: destinations,
            waypoints: [],
            styleTags: .init(pace: "慢游", themes: ["历史古迹"], companions: "情侣", budget: "舒适"),
            freeText: "",
            startDate: startDate,
            endDate: endDate ?? startDate,
            tripDayCount: tripDayCount,
            memorySnapshot: ""
        )
    }

    private func date(_ yyyy_mm_dd: String) -> Date {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: yyyy_mm_dd)!
    }

    /// The default store (production init) no longer seeds a Kansai trip when
    /// empty — the app starts with no trips until the user generates one.
    func testDefaultProductStoreDoesNotSeedAKansaiTripWhenEmpty() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true))

        XCTAssertTrue(store.trips.isEmpty, "no default album is seeded on an empty store")
        XCTAssertNil(store.currentTripID)
    }

    func testProductStoreCanQueryWatchItemsByTripID() throws {
        let repository = try SwiftDataTripRepository(inMemory: true)
        let store = ProductStore(repository: repository, seedOnEmpty: false)

        let output1 = ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: request(destinations: ["杭州"], startDate: "2026-06-24"))
        let output2 = ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: request(destinations: ["苏州"], startDate: "2026-06-25"))
        _ = store.ingest(output1)
        _ = store.ingest(output2)
        let builder = WatchPlanBuilder()
        let plan1 = builder.confirm(builder.enableWatch(for: output1.trip, categories: [.transportation, .lodging, .tickets]))
        let plan2 = builder.confirm(builder.enableWatch(for: output2.trip, categories: [.transportation, .lodging, .tickets]))
        for item in plan1.items {
            try repository.saveWatchItem(item, tripID: output1.trip.id)
        }
        for item in plan2.items {
            try repository.saveWatchItem(item, tripID: output2.trip.id)
        }

        let itemsForFirst = store.watchItems(forTripID: output1.trip.id)
        let itemsForSecond = store.watchItems(forTripID: output2.trip.id)

        XCTAssertFalse(itemsForFirst.isEmpty)
        XCTAssertFalse(itemsForSecond.isEmpty)
        XCTAssertNotEqual(itemsForFirst.map(\.id), itemsForSecond.map(\.id))
    }

    func testProductStoreCanToggleTripWatchItemsActiveState() throws {
        let repository = try SwiftDataTripRepository(inMemory: true)
        let store = ProductStore(repository: repository, seedOnEmpty: false)
        let output = ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: request(destinations: ["大阪", "京都"], startDate: "2026-06-24"))
        _ = store.ingest(output)
        let plan = WatchPlanBuilder().confirm(
            WatchPlanBuilder().enableWatch(for: output.trip, categories: [.transportation, .lodging, .tickets])
        )
        for item in plan.items {
            try repository.saveWatchItem(item, tripID: output.trip.id)
        }

        store.setWatchItemsActive(forTripID: output.trip.id, enabled: false)

        XCTAssertTrue(store.watchItems(forTripID: output.trip.id).allSatisfy { !$0.isActive })

        store.setWatchItemsActive(forTripID: output.trip.id, enabled: true)

        XCTAssertTrue(store.watchItems(forTripID: output.trip.id).allSatisfy(\.isActive))
    }

    func testProductStoreCreatesWatchItemsWhenEnablingTripWithoutExistingWatchItems() throws {
        let repository = try SwiftDataTripRepository(inMemory: true)
        let store = ProductStore(repository: repository, seedOnEmpty: false)
        let output = ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: request(destinations: ["大阪", "京都"], startDate: "2026-06-24"))
        _ = store.ingest(output)

        XCTAssertTrue(store.watchItems(forTripID: output.trip.id).isEmpty)

        store.setWatchItemsActive(forTripID: output.trip.id, enabled: true)

        let items = store.watchItems(forTripID: output.trip.id)
        XCTAssertEqual(items.map(\.kind), [.flight, .lodging, .ticket])
        XCTAssertTrue(items.allSatisfy(\.isActive))
    }

    func testProductStoreEnableWatchCreatesOnlySelectedCategoryItems() throws {
        let repository = try SwiftDataTripRepository(inMemory: true)
        let store = ProductStore(repository: repository, seedOnEmpty: false)
        let output = ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: request(destinations: ["成都"], startDate: "2026-06-24"))
        _ = store.ingest(output)

        store.enableWatch(forTripID: output.trip.id, categories: [.transportation])

        let items = store.watchItems(forTripID: output.trip.id)
        XCTAssertEqual(items.map(\.kind), [.flight])
        XCTAssertTrue(items.allSatisfy(\.isActive))
    }

    func testProductStoreEnableWatchOnlyReactivatesSelectedCategoriesFromExistingCandidates() throws {
        let repository = try SwiftDataTripRepository(inMemory: true)
        let store = ProductStore(repository: repository, seedOnEmpty: false)
        let output = ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: request(destinations: ["大阪", "京都"], startDate: "2026-06-24"))
        _ = store.ingest(output)
        let allCategoryPlan = WatchPlanBuilder().confirm(
            WatchPlanBuilder().enableWatch(for: output.trip, categories: [.transportation, .lodging, .tickets])
        )
        for item in allCategoryPlan.items {
            try repository.saveWatchItem(item, tripID: output.trip.id)
        }
        try repository.setWatchItemsActive(tripID: output.trip.id, enabled: false)

        store.enableWatch(forTripID: output.trip.id, categories: [.transportation])

        let items = store.watchItems(forTripID: output.trip.id)
        XCTAssertEqual(items.filter(\.isActive).map(\.kind), [.flight])
        XCTAssertTrue(items.filter { $0.kind != .flight }.allSatisfy { !$0.isActive })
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
        XCTAssertTrue(try repo.watchItems(tripID: output.trip.id).isEmpty)
    }

    /// #115 — a complete album submission commits the Trip and its adopted
    /// Place/GuideCard material together so future trips can reuse the guide data.
    func testRepositoryIngestsAdoptedPlacesAndGuideCardsWithTrip() throws {
        let repo = try SwiftDataTripRepository(inMemory: true)
        let output = ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(
            from: request(destinations: ["杭州"], startDate: "2026-06-24")
        )
        let adoptedStop = try XCTUnwrap(output.trip.days.flatMap(\.stops).first(where: { $0.kind == .attraction }))

        try repo.ingest(output)

        XCTAssertEqual(try repo.place(id: adoptedStop.place.id)?.name, adoptedStop.place.name)
        XCTAssertEqual(try repo.guideCards(forPlace: adoptedStop.place.id).map(\.placeID), [adoptedStop.place.id])
    }

    func testProductStoreGeneratesTripAndExposesProjection() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        XCTAssertTrue(store.trips.isEmpty)

        let projection = store.generate(from: ProductStore.defaultRequest)

        XCTAssertEqual(projection.title, "大阪 · 京都")
        XCTAssertEqual(store.currentProjection.title, "大阪 · 京都")
        XCTAssertEqual(store.trips.count, 1)
        XCTAssertTrue(store.watchItems().isEmpty)
    }

    func testGeneratedTripProvidesWatchItemContractForWatchTaskBreakdown() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        _ = store.generate(from: ProductStore.defaultRequest)
        let trip = try XCTUnwrap(store.trips.first)
        let draft = WatchPlanBuilder().enableWatch(for: trip, categories: [.transportation, .lodging, .tickets])
        let items: [DomainWatchItem] = draft.candidates

        XCTAssertEqual(items.map(\.kind), [WatchKind.flight, .lodging, .ticket])
        XCTAssertTrue(items.allSatisfy { !$0.title.isEmpty })
        XCTAssertTrue(items.allSatisfy { !$0.providerRef.provider.isEmpty && !$0.providerRef.externalID.isEmpty })
        XCTAssertTrue(items.allSatisfy(\.isActive))
        XCTAssertTrue(items.allSatisfy { $0.targetPriceCents != nil || $0.currentPriceCents != nil })
    }

    func testGeneratedTripHonorsRequestedTravelDuration() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)

        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-06-24", tripDayCount: 4))

        XCTAssertEqual(store.trips.first?.days.count, 4)
        XCTAssertEqual(store.currentProjection.days.count, 4)
        XCTAssertEqual(store.homeContent(fallback: ProductDataStore.bundled.home).trips.first?.note, "4 天 · 杭州")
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

        XCTAssertEqual(home.trips.map(\.title), ["苏州", "杭州"])
        XCTAssertEqual(home.tripCountText, "全部 2")
    }

    func testHomeTripsStayEmptyAfterDeletingAllRealTripsInsteadOfFallingBackToMockAlbums() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-06-24"))
        let id = try XCTUnwrap(store.trips.first?.id)

        store.deleteTrip(id: id)
        let home = store.homeContent(fallback: ProductDataStore.bundled.home, now: date("2026-06-19"))

        XCTAssertTrue(home.trips.isEmpty)
        XCTAssertEqual(home.tripCountText, "全部 0")
        XCTAssertNil(home.upcoming, "#99: no mock 即将出发 card after all real trips are deleted")
    }

    // MARK: #99 — 即将出发 derives from real upcoming trips, no mock fallback

    func testHomeUpcomingCardDerivedFromRealUpcomingTrip() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let now = date("2026-06-19")
        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-07-01", endDate: "2026-07-03", tripDayCount: 3))

        let home = store.homeContent(fallback: ProductDataStore.bundled.home, now: now)

        XCTAssertEqual(home.upcoming?.title, "杭州", "即将出发 comes from the real upcoming trip")
    }

    func testHomeUpcomingHiddenWhenNoUpcomingTrip() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let now = date("2026-06-19")

        let home = store.homeContent(fallback: ProductDataStore.bundled.home, now: now)

        XCTAssertNil(home.upcoming, "no mock 即将出发 card when no real upcoming trip exists")
    }

    func testHomeUpcomingHiddenWhenOnlyTripIsAlreadyInProgress() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let now = date("2026-06-19")
        // Trip already underway (06-18 → 06-20) is 旅行中, not 即将出发.
        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-06-18", endDate: "2026-06-20", tripDayCount: 3))

        let home = store.homeContent(fallback: ProductDataStore.bundled.home, now: now)

        XCTAssertNil(home.upcoming, "an in-progress trip is not 即将出发")
    }

    func testHomeGreetingUsesPendingDepartureSloganForUpcomingTrips() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let now = date("2026-06-19")
        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-07-01", endDate: "2026-07-03", tripDayCount: 3))

        let home = store.homeContent(fallback: ProductDataStore.bundled.home, now: now)

        XCTAssertEqual(store.homeTripPhase(now: now), .pendingDeparture)
        XCTAssertEqual(home.greeting, HomeTripPhase.pendingDeparture.slogan)
    }

    func testHomeGreetingUsesInProgressSloganForActiveTrips() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let now = date("2026-06-19")
        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-06-18", endDate: "2026-06-20", tripDayCount: 3))

        let home = store.homeContent(fallback: ProductDataStore.bundled.home, now: now)

        XCTAssertEqual(store.homeTripPhase(now: now), .inProgress)
        XCTAssertEqual(home.greeting, HomeTripPhase.inProgress.slogan)
    }

    func testHomeGreetingUsesFinishedSloganAfterTripsEnd() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let now = date("2026-06-19")
        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-06-15", endDate: "2026-06-18", tripDayCount: 4))

        let home = store.homeContent(fallback: ProductDataStore.bundled.home, now: now)

        XCTAssertEqual(store.homeTripPhase(now: now), .finished)
        XCTAssertEqual(home.greeting, HomeTripPhase.finished.slogan)
    }

    func testHomeGreetingPrefersInProgressWhenMultipleTripPhasesExist() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let now = date("2026-06-19")
        _ = store.generate(from: request(destinations: ["已结束"], startDate: "2026-06-10", endDate: "2026-06-12", tripDayCount: 3))
        _ = store.generate(from: request(destinations: ["待出发"], startDate: "2026-07-01", endDate: "2026-07-03", tripDayCount: 3))
        _ = store.generate(from: request(destinations: ["行程中"], startDate: "2026-06-18", endDate: "2026-06-20", tripDayCount: 3))

        let home = store.homeContent(fallback: ProductDataStore.bundled.home, now: now)

        XCTAssertEqual(store.homeTripPhase(now: now), .inProgress)
        XCTAssertEqual(home.greeting, HomeTripPhase.inProgress.slogan)
    }

    // MARK: #97 — 旅行中 bar derives from real in-progress trips, no mock fallback

    func testInProgressEventsDerivedFromRealInProgressTrip() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let now = date("2026-06-19")
        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-06-18", endDate: "2026-06-20", tripDayCount: 3))

        let events = store.inProgressEvents(now: now)

        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.kind, .trip)
        XCTAssertEqual(events.first?.tag, "行程中")
        XCTAssertTrue(events.first?.title.contains("杭州") == true)
        XCTAssertEqual(events.first?.progress ?? 0, 2.0 / 3.0, accuracy: 0.001, "day 2 of 3")
    }

    func testInProgressEventsEmptyWhenNoInProgressTrip() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let now = date("2026-06-19")
        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-07-01", endDate: "2026-07-03", tripDayCount: 3))

        XCTAssertTrue(store.inProgressEvents(now: now).isEmpty, "future trip is not 旅行中")
    }

    func testInProgressEventsEmptyAfterDeleteWithNoMockFallback() throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let now = date("2026-06-19")
        _ = store.generate(from: request(destinations: ["杭州"], startDate: "2026-06-18", endDate: "2026-06-20", tripDayCount: 3))
        let id = try XCTUnwrap(store.trips.first?.id)

        store.deleteTrip(id: id)

        XCTAssertTrue(store.inProgressEvents(now: now).isEmpty, "#97: deleting the in-progress trip must not fall back to a mock 旅行中 bar")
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
