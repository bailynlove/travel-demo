import XCTest
@testable import TravellingPrototypeCore

/// Behaviors for the full product (issue #20): expanded domain store, full tool
/// surface, history layer, and reflect skill. v1 architecture tests stay green.
final class ProductV2AgentToolsTests: XCTestCase {
    func testDomainStoreUpsertsAndQueriesPlaces() {
        var store = ProductV1DomainStore()
        let place = DomainPlace(id: "kiyomizu", name: "清水寺", category: "attraction", lat: 34.99, lng: 135.78, sourceRefs: [])

        store.upsertPlace(place)

        XCTAssertEqual(store.place(id: "kiyomizu")?.name, "清水寺")
        XCTAssertEqual(store.places.count, 1)
    }

    func testDomainStoreUpsertsTripsAndWritesGuideCardsByPlace() {
        var store = ProductV1DomainStore()
        let trip = sampleTrip()
        store.upsertTrip(trip)

        let card = GuideCard(id: "g1", placeID: "kiyomizu", tips: "错峰前往", bestTime: "清晨", mustTry: ["音羽瀑布"], trustScore: 0.82, isVerified: true, styleMatch: 0.86, source: .init(provider: "official", externalID: "kiyomizu"))
        store.writeGuideCard(card)

        XCTAssertEqual(store.trip(id: trip.id)?.title, "京都")
        XCTAssertEqual(store.guideCards(forPlace: "kiyomizu").map(\.id), ["g1"])
    }

    func testDomainStoreAppendsPricePointsAndCascadesOnWatchRemoval() {
        var store = ProductV1DomainStore()
        store.upsertWatchItem(.init(id: "flight", kind: .flight, title: "上海 → 大阪", providerRef: .init(provider: "fliggy", externalID: "x"), isActive: true))

        store.appendPricePoint(.init(id: "p1", watchItemID: "flight", timestamp: "2026-06-06T00:00:00Z", priceCents: 43_800, source: "fliggy"))
        store.appendPricePoint(.init(id: "p2", watchItemID: "flight", timestamp: "2026-06-06T06:00:00Z", priceCents: 43_200, source: "fliggy"))

        XCTAssertEqual(store.pricePoints(forWatch: "flight").map(\.priceCents), [43_800, 43_200])
        XCTAssertEqual(store.watchItem(id: "flight")?.currentPriceCents, 43_200, "latest price point updates currentPrice")

        store.removeWatchItem(id: "flight")
        XCTAssertNil(store.watchItem(id: "flight"))
        XCTAssertTrue(store.pricePoints(forWatch: "flight").isEmpty, "cascade removes price points")
    }

    func testToolRouterDispatchesWriteToolsAndAudits() throws {
        var router = ToolRouter(store: ProductV1DomainStore(), memory: MemoryStore())

        let placeJSON = #"{"name":"upsertPlace","arguments":{"id":"kiyomizu","name":"清水寺","category":"attraction","lat":34.99,"lng":135.78,"sourceRefs":[]}}"#
        XCTAssertEqual(try router.execute(json: placeJSON), .success("placeUpserted"))
        XCTAssertEqual(router.store.place(id: "kiyomizu")?.name, "清水寺")

        let guideJSON = #"{"name":"writeGuideCard","arguments":{"id":"g1","placeID":"kiyomizu","tips":"错峰","bestTime":"清晨","mustTry":["音羽瀑布"],"trustScore":0.82,"isVerified":true,"styleMatch":0.86,"source":{"provider":"official","externalID":"kiyomizu"}}}"#
        XCTAssertEqual(try router.execute(json: guideJSON), .success("guideCardWritten"))
        XCTAssertEqual(router.store.guideCards(forPlace: "kiyomizu").count, 1)

        let memJSON = #"{"name":"memory","arguments":{"action":"add","target":"user","text":"不吃辣"}}"#
        XCTAssertEqual(try router.execute(json: memJSON), .success("memoryAdded"))
        XCTAssertTrue(router.memory.preferenceFile.contains("不吃辣"))

        XCTAssertThrowsError(try router.execute(json: #"{"name":"bogus","arguments":{}}"#))
        XCTAssertEqual(router.store.auditEvents.map(\.toolName), ["upsertPlace", "writeGuideCard", "memory"])
    }

    func testToolRouterCreatesWatchItemAndAppendsPricePoint() throws {
        var router = ToolRouter(store: ProductV1DomainStore(), memory: MemoryStore())

        let watchJSON = #"{"name":"createWatchItem","arguments":{"id":"flight","kind":"flight","title":"上海 → 大阪","targetPriceCents":45000,"providerRef":{"provider":"fliggy","externalID":"SHA-KIX"},"isActive":true}}"#
        XCTAssertEqual(try router.execute(json: watchJSON), .success("watchItemCreated"))

        let priceJSON = #"{"name":"appendPricePoint","arguments":{"id":"p1","watchItemID":"flight","timestamp":"2026-06-06T00:00:00Z","priceCents":43200,"source":"fliggy"}}"#
        XCTAssertEqual(try router.execute(json: priceJSON), .success("pricePointAppended"))
        XCTAssertEqual(router.store.watchItem(id: "flight")?.currentPriceCents, 43_200)
        XCTAssertEqual(router.store.pricePoints(forWatch: "flight").count, 1)
    }

    func testHistoryLayerRecordsPlanDiffAndCheckInAndSearches() {
        var store = ProductV1DomainStore()

        store.recordPlanDiff(tripID: "t1", from: "清水寺", to: "伏见稻荷大社", timestamp: "2026-06-26T10:00:00Z")
        store.recordCheckIn(stopID: "s1", note: "黄昏的鸟居很美", timestamp: "2026-06-26T17:30:00Z")

        XCTAssertEqual(store.historyEvents.count, 2)
        XCTAssertEqual(store.searchHistory("伏见稻荷").count, 1)
        XCTAssertEqual(store.searchHistory("鸟居").first?.kind, .checkIn)
        XCTAssertTrue(store.searchHistory("不存在").isEmpty)
    }

    func testToolRouterRecordsHistoryThroughTools() throws {
        var router = ToolRouter(store: ProductV1DomainStore())

        let diffJSON = #"{"name":"recordPlanDiff","arguments":{"tripID":"t1","from":"清水寺","to":"伏见稻荷大社","timestamp":"2026-06-26T10:00:00Z"}}"#
        XCTAssertEqual(try router.execute(json: diffJSON), .success("planDiffRecorded"))

        let checkJSON = #"{"name":"recordCheckIn","arguments":{"stopID":"s1","note":"黄昏的鸟居很美","timestamp":"2026-06-26T17:30:00Z"}}"#
        XCTAssertEqual(try router.execute(json: checkJSON), .success("checkInRecorded"))

        XCTAssertEqual(router.store.searchHistory("鸟居").count, 1)
        XCTAssertEqual(router.store.auditEvents.map(\.toolName), ["recordPlanDiff", "recordCheckIn"])
    }

    func testReflectPromotesRecurringSignalsIntoPreferencesAndAppliesThem() {
        var store = ProductV1DomainStore()
        store.recordCheckIn(stopID: "s1", note: "避开人多的网红点，选了小众，很满意", timestamp: "2026-06-26T18:00:00Z")
        store.recordCheckIn(stopID: "s2", note: "又一次避开人多，体验更好", timestamp: "2026-06-27T18:00:00Z")
        store.recordCheckIn(stopID: "s3", note: "吃到很棒的拉面", timestamp: "2026-06-28T12:00:00Z")

        let rules = [
            ReflectRule(keyword: "避开人多", preference: "偏好避开人多的网红点"),
            ReflectRule(keyword: "亲子", preference: "亲子友好")
        ]

        let commands = ReflectEngine.distill(history: store.historyEvents, rules: rules, minOccurrences: 2)
        XCTAssertEqual(commands, [.add(target: .user, text: "偏好避开人多的网红点")])

        var memory = MemoryStore()
        let applied = ReflectEngine.apply(commands, to: &memory)
        XCTAssertEqual(applied, 1)
        XCTAssertTrue(memory.preferenceFile.contains("偏好避开人多的网红点"))
        XCTAssertFalse(memory.preferenceFile.contains("亲子友好"))
    }

    // MARK: helpers

    private func sampleTrip() -> DomainTrip {
        let place = DomainPlace(id: "kiyomizu", name: "清水寺", category: "attraction", lat: 34.99, lng: 135.78, sourceRefs: [])
        let stop = DomainStop(id: "s1", order: 0, kind: .attraction, plannedStart: "09:00", plannedDurationMin: 90, budgetCents: 4_000, place: place)
        let day = DomainDay(id: "d0", index: 0, date: "2026-06-26", city: "京都", theme: "东山", stops: [stop])
        return DomainTrip(id: "trip-kyoto", title: "京都", subtitle: "慢走", origin: "上海", destinations: ["京都"], waypoints: [], startDate: "2026-06-26", endDate: "2026-06-26", styleTags: .init(pace: "慢游", themes: [], companions: "情侣", budget: "舒适"), status: .confirmed, days: [day])
    }
}
