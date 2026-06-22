import Foundation
import Observation

public struct ProductV1PlanningOutput: Codable, Equatable, Sendable {
    public let trip: DomainTrip
    public let guideCards: [GuideCard]
    public let watchItems: [DomainWatchItem]
    public let tripNowProjection: TripNowTrip

    public init(trip: DomainTrip, guideCards: [GuideCard], watchItems: [DomainWatchItem], tripNowProjection: TripNowTrip) {
        self.trip = trip
        self.guideCards = guideCards
        self.watchItems = watchItems
        self.tripNowProjection = tripNowProjection
    }
}

public struct PathSolver: Codable, Equatable, Sendable {
    public init() {}

    public func optimize(_ stops: [DomainStop], waypoints: [String]) -> [DomainStop] {
        stops.sorted { left, right in
            let leftWaypointIndex = waypoints.firstIndex(of: left.place.name) ?? Int.max
            let rightWaypointIndex = waypoints.firstIndex(of: right.place.name) ?? Int.max
            if leftWaypointIndex != rightWaypointIndex {
                return leftWaypointIndex < rightWaypointIndex
            }
            return left.order < right.order
        }
        .enumerated()
        .map { offset, stop in
            DomainStop(
                id: stop.id,
                order: offset,
                kind: stop.kind,
                plannedStart: stop.plannedStart,
                plannedDurationMin: stop.plannedDurationMin,
                budgetCents: stop.budgetCents,
                place: stop.place
            )
        }
    }
}

public enum WatchItemExtractor {
    public static func extract(from trip: DomainTrip) -> [DomainWatchItem] {
        extract(from: trip, categories: [.transportation, .lodging, .tickets])
    }

    public static func extract(from trip: DomainTrip, categories: [WatchCategory]) -> [DomainWatchItem] {
        let selected = Set(categories)
        let scope = "\(trip.id)-\(trip.startDate)"
        var items: [DomainWatchItem] = [
            .init(
                id: "flight-\(scope)-\(trip.origin)-\(trip.destinations.first ?? "destination")",
                kind: .flight,
                title: "\(trip.origin) → \(trip.destinations.first ?? "目的地")",
                targetPriceCents: 45_000,
                currentPriceCents: 43_800,
                providerRef: .init(
                    provider: "flyai",
                    externalID: "\(trip.origin)-\(trip.destinations.first ?? "destination")-\(trip.startDate)",
                    kind: "flight",
                    query: [
                        "origin": trip.origin,
                        "destination": trip.destinations.first ?? "目的地",
                        "depDate": trip.startDate,
                        "sortType": "3"
                    ]
                ),
                isActive: true
            )
        ]

        if !selected.contains(.transportation) {
            items.removeAll { [.flight, .train, .coach, .carRental].contains($0.kind) }
        }

        if selected.contains(.lodging), let lodging = trip.days.flatMap(\.stops).first(where: { $0.kind == .lodging }) {
            items.append(.init(
                id: "lodging-\(scope)-\(lodging.place.id)",
                kind: .lodging,
                title: lodging.place.name,
                targetPriceCents: 180_000,
                currentPriceCents: 186_000,
                providerRef: .init(
                    provider: "flyai",
                    externalID: lodging.place.id,
                    kind: "lodging",
                    query: [
                        "destName": trip.destinations.first ?? lodging.place.name,
                        "keyWords": lodging.place.name,
                        "checkInDate": trip.startDate,
                        "checkOutDate": trip.endDate,
                        "sort": "price_asc"
                    ]
                ),
                isActive: true
            ))
        }

        if selected.contains(.tickets), let ticket = trip.days.flatMap(\.stops).first(where: { $0.budgetCents != nil && $0.kind == .attraction }) {
            let visitDate = trip.days.first(where: { day in
                day.stops.contains(where: { $0.id == ticket.id })
            })?.date ?? trip.startDate
            items.append(.init(
                id: "ticket-\(scope)-\(ticket.place.id)",
                kind: .ticket,
                title: "\(ticket.place.name)门票",
                targetPriceCents: ticket.budgetCents,
                currentPriceCents: ticket.budgetCents,
                providerRef: .init(
                    provider: "flyai",
                    externalID: ticket.place.id,
                    kind: "ticket",
                    query: [
                        "cityName": trip.destinations.first ?? ticket.place.name,
                        "keyword": ticket.place.name
                    ]
                ),
                isActive: true,
                reservationWindow: .init(
                    opensAt: reservationOpenTime(for: visitDate),
                    closesAt: nil,
                    bookableDates: [visitDate],
                    bookingChannels: ["飞猪", "官方预约渠道"],
                    source: "provider",
                    deepLink: "https://www.fliggy.com"
                )
            ))
        }

        return items
    }

    private static func reservationOpenTime(for visitDate: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: visitDate),
              let openDate = formatter.calendar.date(byAdding: .day, value: -7, to: date) else {
            return "\(visitDate)T20:00:00+08:00"
        }
        return "\(formatter.string(from: openDate))T20:00:00+08:00"
    }
}

public struct ProductV1PlanningEngine: Codable, Equatable, Sendable {
    public let pathSolver: PathSolver

    public init(pathSolver: PathSolver) {
        self.pathSolver = pathSolver
    }

    public func generateTrip(from request: PlanningRequest) -> ProductV1PlanningOutput {
        let destinations = request.destinations.isEmpty ? ["目的地"] : request.destinations
        let title = destinations.joined(separator: " · ")
        let dayCount = max(1, request.tripDayCount)
        let day0Stops = [
            DomainStop(
                id: "transport-\(request.origin)-\(destinations[0])",
                order: 0,
                kind: .transportation,
                plannedStart: "14:30",
                plannedDurationMin: 50,
                budgetCents: nil,
                place: .init(id: "transport-\(request.origin)-\(destinations[0])", name: "\(request.origin) → \(destinations[0])", category: "transport", lat: 0, lng: 0, sourceRefs: [.init(provider: "fliggy", externalID: "route")])
            ),
            DomainStop(
                id: "stay-\(destinations[0])",
                order: 1,
                kind: .lodging,
                plannedStart: "16:00",
                plannedDurationMin: 720,
                budgetCents: 186_000,
                place: .init(id: "stay-\(destinations[0])", name: "\(destinations[0]) · 设计旅宿", category: "lodging", lat: 0, lng: 0, sourceRefs: [.init(provider: "meituan", externalID: "stay")])
            )
        ]
        let city = destinations.count > 1 ? destinations[1] : destinations[0]
        let candidateStops = [
            DomainStop(
                id: "kiyomizu-v1",
                order: 0,
                kind: .attraction,
                plannedStart: "09:00",
                plannedDurationMin: 90,
                budgetCents: 4_000,
                place: .init(id: "kiyomizu", name: "清水寺", category: "attraction", lat: 34.9949, lng: 135.785, sourceRefs: [.init(provider: "official", externalID: "kiyomizu")])
            ),
            DomainStop(
                id: "fushimi-v1",
                order: 1,
                kind: .attraction,
                plannedStart: "16:30",
                plannedDurationMin: 120,
                budgetCents: nil,
                place: .init(id: "fushimi", name: "伏见稻荷大社", category: "attraction", lat: 34.9671, lng: 135.7727, sourceRefs: [.init(provider: "official", externalID: "fushimi")])
            ),
            DomainStop(
                id: "tofu-v1",
                order: 2,
                kind: .restaurant,
                plannedStart: "12:30",
                plannedDurationMin: 60,
                budgetCents: 6_000,
                place: .init(id: "tofu", name: "京豆庵 · 汤豆腐", category: "restaurant", lat: 35.0, lng: 135.78, sourceRefs: [.init(provider: "meituan", externalID: "tofu")])
            )
        ]
        let day1Stops = pathSolver.optimize(candidateStops, waypoints: request.waypoints)
        let generatedDays = (0..<dayCount).map { index in
            if index == 0 {
                return DomainDay(
                    id: "day-0",
                    index: 0,
                    date: dateString(from: request.startDate, addingDays: 0),
                    city: destinations[0],
                    theme: "抵达与入住",
                    stops: day0Stops
                )
            }

            if index == 1 {
                return DomainDay(
                    id: "day-1",
                    index: 1,
                    date: dateString(from: request.startDate, addingDays: 1),
                    city: city,
                    theme: "\(city)，慢走经典",
                    stops: day1Stops
                )
            }

            let extraCity = destinations[min(index % destinations.count, destinations.count - 1)]
            return DomainDay(
                id: "day-\(index)",
                index: index,
                date: dateString(from: request.startDate, addingDays: index),
                city: extraCity,
                theme: "\(extraCity)，自由探索",
                stops: extraDayStops(city: extraCity, index: index)
            )
        }
        let trip = DomainTrip(
            id: "trip-\(title)",
            title: title,
            subtitle: "\(request.origin) 出发 · \(request.styleTags.pace)",
            origin: request.origin,
            destinations: destinations,
            waypoints: request.waypoints,
            startDate: request.startDate,
            endDate: request.endDate,
            styleTags: request.styleTags,
            status: .confirmed,
            days: generatedDays
        )
        let guideCards = trip.days.flatMap(\.stops).map { stop in
            GuideCard(
                id: "guide-\(stop.place.id)",
                placeID: stop.place.id,
                tips: request.memorySnapshot.contains("不吃辣") && stop.kind == .restaurant ? "避开辛辣调味，选择清淡套餐。" : "优先参考官方信息，错峰前往。",
                bestTime: stop.kind == .attraction ? "清晨或日落前" : nil,
                mustTry: [stop.place.name],
                trustScore: 0.82,
                isVerified: true,
                styleMatch: request.styleTags.themes.isEmpty ? 0.7 : 0.86,
                source: stop.place.sourceRefs.first ?? .init(provider: "local", externalID: stop.place.id)
            )
        }
        return ProductV1PlanningOutput(
            trip: trip,
            guideCards: guideCards,
            watchItems: [],
            tripNowProjection: trip.tripNowProjection(albumThemeColorToken: .kansaiEarlySummerCover)
        )
    }

    private func dateString(from startDate: String, addingDays offset: Int) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: startDate),
              let shifted = formatter.calendar.date(byAdding: .day, value: offset, to: date) else {
            return startDate
        }
        return formatter.string(from: shifted)
    }

    private func extraDayStops(city: String, index: Int) -> [DomainStop] {
        [
            DomainStop(
                id: "walk-\(city)-\(index)",
                order: 0,
                kind: .attraction,
                plannedStart: "10:00",
                plannedDurationMin: 120,
                budgetCents: 3_000,
                place: .init(
                    id: "walk-\(city)-\(index)",
                    name: "\(city) · 城市漫步",
                    category: "attraction",
                    lat: 0,
                    lng: 0,
                    sourceRefs: [.init(provider: "local", externalID: "walk-\(index)")]
                )
            ),
            DomainStop(
                id: "meal-\(city)-\(index)",
                order: 1,
                kind: .restaurant,
                plannedStart: "12:30",
                plannedDurationMin: 60,
                budgetCents: 8_000,
                place: .init(
                    id: "meal-\(city)-\(index)",
                    name: "\(city) · 当地餐食",
                    category: "restaurant",
                    lat: 0,
                    lng: 0,
                    sourceRefs: [.init(provider: "local", externalID: "meal-\(index)")]
                )
            )
        ]
    }
}

extension DomainTrip {
    public func tripNowProjection(albumThemeColorToken: TripAlbumThemeColorToken) -> TripNowTrip {
        TripNowTrip(
            title: title,
            subtitle: subtitle,
            todayIndex: min(1, max(0, days.count - 1)),
            albumThemeColorToken: albumThemeColorToken,
            days: days.map { day in
                TripNowDay(
                    id: day.index,
                    city: day.city,
                    theme: day.theme,
                    tone: .terra,
                    stops: day.stops.map { stop in
                        TripNowStop(
                            id: stop.id,
                            time: stop.plannedStart,
                            kind: stop.kind,
                            name: stop.place.name,
                            duration: "\(stop.plannedDurationMin)m",
                            tone: stop.kind == .lodging ? .sand : .terra,
                            meta: stop.budgetCents.map { "预算 ¥\($0 / 100)" } ?? "已核实",
                            isWatched: false,
                            isVerified: true
                        )
                    }
                )
            }
        )
    }
}

public struct PricePoint: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let watchItemID: String
    public let timestamp: String
    public let priceCents: Int
    public let source: String
    public let collectionMethod: PriceCollectionMethod?
    public let deepLink: String?

    public init(
        id: String,
        watchItemID: String,
        timestamp: String,
        priceCents: Int,
        source: String,
        collectionMethod: PriceCollectionMethod? = nil,
        deepLink: String? = nil
    ) {
        self.id = id
        self.watchItemID = watchItemID
        self.timestamp = timestamp
        self.priceCents = priceCents
        self.source = source
        self.collectionMethod = collectionMethod
        self.deepLink = deepLink
    }
}

public enum PriceCollectionMethod: String, Codable, Equatable, Sendable {
    case history
    case scheduled
    case manualRefresh
}

/// History layer (episodic). Real product mirrors this into SQLite FTS5; the
/// in-memory substring search here is the same observable behaviour. See ADR-0003.
public struct HistoryEvent: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Equatable, Sendable {
        case planDiff
        case checkIn
        case watchBooking
    }

    public let id: String
    public let kind: Kind
    public let tripID: String?
    public let refID: String?
    public let text: String
    public let timestamp: String

    public init(id: String, kind: Kind, tripID: String?, refID: String?, text: String, timestamp: String) {
        self.id = id
        self.kind = kind
        self.tripID = tripID
        self.refID = refID
        self.text = text
        self.timestamp = timestamp
    }
}

public struct AuditEvent: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let toolName: String
    public let success: Bool
    public let message: String

    public init(id: String, toolName: String, success: Bool, message: String) {
        self.id = id
        self.toolName = toolName
        self.success = success
        self.message = message
    }
}


/// App-facing view model over the SwiftData repository (ADR-0001). Holds the
/// generated trips, the current TripNow projection the UI renders, and the
/// "生成行程" entry point. The heavy logic lives in the planning engine + repo;
/// this is thin glue the SwiftUI screens bind to.
public enum ProductStorePersistenceError: Error, Equatable, Sendable {
    case injectedFailure(String)

    public var displayMessage: String {
        switch self {
        case .injectedFailure(let message):
            "保存旅行专辑失败：\(message)"
        }
    }
}

@MainActor
@Observable
public final class ProductStore {
    public private(set) var trips: [DomainTrip] = []
    public private(set) var currentTripID: String?
    public private(set) var currentProjection: TripNowTrip
    public private(set) var watchItemsRevision: Int = 0

    private let repository: SwiftDataTripRepository
    private let albumToken: TripAlbumThemeColorToken
    private let fallbackProjection: TripNowTrip
    private let injectedIngestFailure: String?

    public init(
        repository: SwiftDataTripRepository,
        fallback: TripNowTrip = .kansai,
        albumToken: TripAlbumThemeColorToken = .kansaiEarlySummerCover,
        seedOnEmpty: Bool = false,
        injectedIngestFailure: String? = nil
    ) {
        self.repository = repository
        self.currentProjection = fallback
        self.fallbackProjection = fallback
        self.albumToken = albumToken
        self.injectedIngestFailure = injectedIngestFailure
        refresh()
        if seedOnEmpty, trips.isEmpty {
            generate(from: ProductStore.defaultRequest)
        }
    }

    public func refresh() {
        trips = (try? repository.allTrips()) ?? []
        if currentTripID == nil || !trips.contains(where: { $0.id == currentTripID }) {
            currentTripID = trips.last?.id
        }
        if let id = currentTripID,
           let projection = try? repository.tripNowProjection(id: id, albumThemeColorToken: albumToken) {
            currentProjection = projection
        } else {
            currentProjection = fallbackProjection
        }
    }

    @discardableResult
    public func generate(from request: PlanningRequest) -> TripNowTrip {
        let output = ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: request)
        return ingest(output)
    }

    /// Engine-driven 生成行程 (#25): runs the deep-research workflow through the
    /// on-device model, then persists. Per #101 a parse failure is NOT persisted —
    /// the store is left untouched and the current projection is returned.
    @discardableResult
    public func generate(from request: PlanningRequest, using engine: any LLMEngine, mode: PlanningMode = .deep) async -> TripNowTrip {
        let outcome = await DeepResearchPlanner().plan(request: request, engine: engine, mode: mode)
        if case .success(let output, _) = outcome {
            return ingest(output)
        }
        return currentProjection
    }

    @discardableResult
    public func ingest(_ output: ProductV1PlanningOutput) -> TripNowTrip {
        _ = try? commit(output)
        return currentProjection
    }

    @discardableResult
    public func commit(_ output: ProductV1PlanningOutput) throws -> TripNowTrip {
        if let injectedIngestFailure {
            throw ProductStorePersistenceError.injectedFailure(injectedIngestFailure)
        }
        try repository.ingest(output)
        currentTripID = output.trip.id
        refresh()
        return currentProjection
    }

    public func watchItems() -> [DomainWatchItem] {
        guard let id = currentTripID else { return [] }
        return (try? repository.watchItems(tripID: id)) ?? []
    }

    public func watchItems(forTripID id: String) -> [DomainWatchItem] {
        (try? repository.watchItems(tripID: id)) ?? []
    }

    public func setWatchItemsActive(forTripID id: String, enabled: Bool) {
        let existingItems = (try? repository.watchItems(tripID: id)) ?? []
        if existingItems.isEmpty && enabled, let trip = try? repository.loadTrip(id: id) {
            let draft = WatchPlanBuilder().enableWatch(for: trip, categories: Self.watchCategories(for: trip))
            let plan = WatchPlanBuilder().confirm(draft)
            for item in plan.items {
                try? repository.saveWatchItem(item, tripID: id)
            }
        } else if !existingItems.isEmpty {
            try? repository.setWatchItemsActive(tripID: id, enabled: enabled)
        }
        watchItemsRevision += 1
        refresh()
    }

    public func enableWatch(forTripID id: String, categories: [WatchCategory]) {
        guard let trip = try? repository.loadTrip(id: id) else { return }
        let normalizedCategories = categories.normalizedWatchCategories()
        let draft = WatchPlanBuilder().enableWatch(
            for: trip,
            categories: normalizedCategories.isEmpty ? Self.watchCategories(for: trip) : normalizedCategories
        )
        let plan = WatchPlanBuilder().confirm(draft)
        try? repository.setWatchItemsActive(tripID: id, enabled: false)
        for item in plan.items {
            try? repository.saveWatchItem(item, tripID: id)
        }
        watchItemsRevision += 1
        refresh()
    }

    public func domainTrip(forTripID id: String) -> DomainTrip? {
        try? repository.loadTrip(id: id)
    }

    public func suggestedWatchCategories(forTripID id: String) -> [WatchCategory] {
        guard let trip = try? repository.loadTrip(id: id) else {
            return [.transportation, .lodging, .tickets]
        }
        return Self.watchCategories(for: trip)
    }

    private static func watchCategories(for trip: DomainTrip) -> [WatchCategory] {
        var categories: [WatchCategory] = []
        if !trip.origin.isEmpty && !trip.destinations.isEmpty {
            categories.append(.transportation)
        }
        let stops = trip.days.flatMap(\.stops)
        if stops.contains(where: { $0.kind == .lodging }) {
            categories.append(.lodging)
        }
        if stops.contains(where: { $0.kind == .attraction && $0.budgetCents != nil }) {
            categories.append(.tickets)
        }
        return categories.isEmpty ? [.transportation] : categories
    }

    public func selectTrip(id: String) {
        currentTripID = id
        refresh()
    }

    public func deleteTrip(id: String) {
        try? repository.deleteTrip(id: id)
        if currentTripID == id {
            currentTripID = nil
        }
        refresh()
    }

    public func deleteTrips(ids: Set<String>) {
        for id in ids {
            try? repository.deleteTrip(id: id)
        }
        if let currentTripID, ids.contains(currentTripID) {
            self.currentTripID = nil
        }
        refresh()
    }

    public func homeContent(fallback: HomeContent, limit: Int = 3, now: Date = Date()) -> HomeContent {
        // #99: 即将出发 is derived only from real upcoming trips. No mock fallback —
        // when none qualifies, `upcoming` is nil and the section is hidden.
        let upcoming = upcomingTrip(now: now).map { trip in
            let watchItems = (try? repository.watchItems(tripID: trip.id)) ?? []
            return upcomingCard(for: trip, watchItems: watchItems, fallback: fallback.upcoming)
        }
        return HomeContent(
            dateWeatherText: fallback.dateWeatherText,
            greeting: homeGreeting(fallback: fallback.greeting, now: now),
            upcoming: upcoming,
            tripCountText: "全部 \(trips.count)",
            trips: tripSummaries(limit: limit)
        )
    }

    public func homeTripPhase(now: Date = Date()) -> HomeTripPhase? {
        if trips.contains(where: { isTripInProgress($0, now: now) }) {
            return .inProgress
        }
        if trips.contains(where: { isTripPendingDeparture($0, now: now) }) {
            return .pendingDeparture
        }
        if trips.contains(where: { isTripFinished($0, now: now) }) {
            return .finished
        }
        return nil
    }

    public func tripSummaries(limit: Int? = nil) -> [HomeTripSummary] {
        let orderedTrips = tripsForHomeCards()
        let source = if let limit {
            Array(orderedTrips.prefix(max(0, limit)))
        } else {
            orderedTrips
        }
        return source.map { tripSummary(for: $0) }
    }

    public func projection(forTripID id: String) -> TripNowTrip? {
        try? repository.tripNowProjection(id: id, albumThemeColorToken: albumToken)
    }

    // MARK: #97 / #99 — real-data derivation for the home bars

    private static let tripDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// #99 — the nearest trip that has not started yet (startDate strictly after
    /// `now`). Nil when no real upcoming trip exists.
    public func upcomingTrip(now: Date = Date()) -> DomainTrip? {
        trips
            .filter { trip in
                guard let start = Self.tripDateFormatter.date(from: trip.startDate) else { return false }
                return start > now
            }
            .min { lhs, rhs in
                Self.tripDateFormatter.date(from: lhs.startDate) ?? .distantFuture
                    < Self.tripDateFormatter.date(from: rhs.startDate) ?? .distantFuture
            }
    }

    /// #97 — 旅行中 events built only from real trips whose date window contains
    /// `now` (or that are explicitly `.inProgress`). Empty when none — the bar is
    /// hidden and never falls back to a bundled mock.
    public func inProgressEvents(now: Date = Date()) -> [InProgressEvent] {
        trips.compactMap { trip in
            guard isTripInProgress(trip, now: now) else { return nil }
            let total = max(trip.days.count, 1)
            let dayIndex = currentDayIndex(for: trip, now: now)
            let nextStop = trip.days.first(where: { $0.index == dayIndex })?.stops.first?.place.name
                ?? trip.days.first?.stops.first?.place.name
                ?? "进行中"
            let progress = Double(min(dayIndex + 1, total)) / Double(total)
            return InProgressEvent(
                kind: .trip,
                tag: "行程中",
                title: "\(trip.title) · 第 \(dayIndex + 1) 天",
                subtitle: "下一站 \(nextStop)",
                progress: progress
            )
        }
    }

    private func isTripInProgress(_ trip: DomainTrip, now: Date) -> Bool {
        if trip.status == .inProgress { return true }
        guard let start = Self.tripDateFormatter.date(from: trip.startDate),
              let end = Self.tripDateFormatter.date(from: trip.endDate) else { return false }
        // endDate is inclusive: a trip ending today is still 旅行中 today.
        let endInclusive = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1, to: startOfDay(end)) ?? end
        return now >= start && now < endInclusive
    }

    private func homeGreeting(fallback: String, now: Date) -> String {
        homeTripPhase(now: now)?.slogan ?? fallback
    }

    private func isTripPendingDeparture(_ trip: DomainTrip, now: Date) -> Bool {
        if trip.status == .inProgress || trip.status == .finished {
            return false
        }
        guard let start = Self.tripDateFormatter.date(from: trip.startDate) else {
            return trip.status == .draft || trip.status == .planning || trip.status == .confirmed
        }
        return start > now
    }

    private func isTripFinished(_ trip: DomainTrip, now: Date) -> Bool {
        if trip.status == .finished { return true }
        guard let end = Self.tripDateFormatter.date(from: trip.endDate) else { return false }
        let endInclusive = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1, to: startOfDay(end)) ?? end
        return now >= endInclusive
    }

    private func currentDayIndex(for trip: DomainTrip, now: Date) -> Int {
        let todayString = Self.tripDateFormatter.string(from: now)
        if let index = trip.days.firstIndex(where: { $0.date == todayString }) {
            return trip.days[index].index
        }
        // Today before the trip starts → day 0; today after → last day.
        if let start = Self.tripDateFormatter.date(from: trip.startDate), now < start {
            return 0
        }
        return max(0, trip.days.count - 1)
    }

    private func startOfDay(_ date: Date) -> Date {
        Calendar(identifier: .gregorian).startOfDay(for: date)
    }

    private func tripsForHomeCards() -> [DomainTrip] {
        let sorted = trips.sorted { lhs, rhs in
            let lhsDate = Self.tripDateFormatter.date(from: lhs.startDate) ?? .distantPast
            let rhsDate = Self.tripDateFormatter.date(from: rhs.startDate) ?? .distantPast
            if lhs.id == currentTripID { return true }
            if rhs.id == currentTripID { return false }
            if lhsDate != rhsDate { return lhsDate > rhsDate }
            return lhs.id > rhs.id
        }
        return sorted
    }

    private func tripSummary(for trip: DomainTrip) -> HomeTripSummary {
        HomeTripSummary(
            id: trip.id,
            title: trip.title,
            subtitle: trip.subtitle,
            note: "\(trip.days.count) 天 · \(trip.destinations.joined(separator: " · "))",
            badge: trip.status.rawValue,
            tone: .terra,
            badgeTone: .sage
        )
    }

    private func upcomingCard(for trip: DomainTrip, watchItems: [DomainWatchItem], fallback: HomeUpcomingTripCard?) -> HomeUpcomingTripCard {
        HomeUpcomingTripCard(
            title: trip.title,
            subtitle: trip.subtitle,
            badgeTitle: fallback?.badgeTitle ?? "即将出发",
            countdownNumber: "\(max(trip.days.count, 1))",
            countdownUnit: "天",
            watchTitle: watchItems.first?.title ?? "暂无盯盘",
            watchSubtitle: watchItems.first?.currentPriceCents.map { "当前 ¥\($0 / 100)" } ?? "—",
            themeColorToken: albumToken
        )
    }

    public static let defaultRequest = PlanningRequest(
        origin: "上海",
        destinations: ["大阪", "京都"],
        waypoints: ["伏见稻荷大社"],
        styleTags: .init(pace: "慢游", themes: ["历史古迹", "美食探店"], companions: "情侣", budget: "舒适"),
        freeText: "想保留日落时间，避开人多",
        startDate: "2026-06-24",
        endDate: "2026-06-29",
        memorySnapshot: "§ 不吃辣\n§ 每天步行不超过 2 万步"
    )
}


/// Output-side token budgets for the planning path (#100). The deep-research
/// workflow must return complete multi-day album JSON, so its output ceiling is
/// lifted ~10x over the engine default; quick assist and other turns keep the
/// default and are not enlarged.
public enum PlanningTokenBudget {
    /// The runtime's default output ceiling (MNNLLMEngine max_new_tokens default).
    public static let baseOutputLimit = 1_024
    /// Fast-planning search-task decomposition is structured JSON, not prose.
    public static let fastSearchTaskOutputLimit = 768
    /// Fast-planning guide summary is visible prose, but should stay compact.
    public static let fastGuideOutputLimit = 1_536
    /// #149/#151 — fast-planning album JSON needs enough output room for a
    /// complete multi-day album. The real device truncated 2-day albums at 4096,
    /// 8192, and 16384 tokens, so the floor is raised well above that. KV cache
    /// is reset per node (#150), so the larger output ceiling no longer drives
    /// excessive peak memory.
    public static func fastAlbumOutputLimit(dayCount: Int) -> Int {
        max(32768, dayCount * 4096 + 28672)
    }
    /// #153/#161 — the fast album node now asks for one host tool call; Swift
    /// builds the AlbumDraft and full TravelPlanAlbum. Keep this tightly bounded
    /// so malformed pseudo-tool prose cannot loop for thousands of tokens.
    public static func fastAlbumToolCallOutputLimit(dayCount: Int) -> Int {
        min(768, max(512, dayCount * 96 + 384))
    }

    /// Backwards-compatible name used by earlier tests for the same album node.
    public static func fastAlbumDraftOutputLimit(dayCount: Int) -> Int {
        fastAlbumToolCallOutputLimit(dayCount: dayCount)
    }
    /// Planning path output ceiling: ~10x the default, so album JSON / multi-day
    /// plans aren't truncated mid-stream and fall back to template data (#101).
    public static let deepOutputLimit = baseOutputLimit * 10
}

/// Why a planning turn did not yield a model-driven album (#101). The planner
/// never silently substitutes the deterministic template trip for a failed parse;
/// it surfaces one of these reasons so the conversation can show a retry state.
///
/// #123 — fast-planning stages carry their own stage-specific failure reasons so
/// an early-stage failure (search decomposition, search execution, guide summary)
/// is never mislabelled as a generic "专辑" failure.
public enum PlanningParseFailureReason: String, Equatable, Sendable {
    /// No ```json album block in the model output at all.
    case noAlbumFence
    /// A ```json marker opened but the fence never closed.
    case incompleteFence
    /// A closed fence wrapped JSON that could not decode.
    case truncatedJSON
    /// The album decoded but lacks the fields needed for a real plan (e.g. no days).
    case incompleteAlbum
    /// #123 — the first node failed to produce structured search tasks.
    case searchTaskDecompositionFailed
    /// #123 — the backend Search Skill Proxy failed for a task.
    case searchExecutionFailed
    /// #123 — the guide-summary node failed to produce readable guide text.
    case guideSummaryFailed
    /// #123 — the album-generation node ran but did not yield a usable album
    /// (distinct from the album-JSON parse reasons above, which still apply when
    /// JSON is present but malformed).
    case albumGenerationFailed
    /// #172 — the final-prose node violated the bounded fast-planning protocol.
    case finalProseFailed

    public var displayMessage: String {
        switch self {
        case .noAlbumFence: "模型未返回结构化规划专辑。"
        case .incompleteFence: "专辑输出被截断。"
        case .truncatedJSON: "专辑输出被截断。"
        case .incompleteAlbum: "模型返回的规划专辑缺少必要内容。"
        case .searchTaskDecompositionFailed: "搜索项拆解失败。"
        case .searchExecutionFailed: "搜索失败。"
        case .guideSummaryFailed: "攻略生成失败。"
        case .albumGenerationFailed: "专辑生成失败。"
        case .finalProseFailed: "最终说明生成失败。"
        }
    }
}

public enum PlanningAgentLoopStage: String, Codable, CaseIterable, Equatable, Sendable {
    case searchIntent = "search_intent"
    case itemPlan = "item_plan"
    case albumBuild = "album_build"
    case finalProse = "final_prose"

    /// Compatibility names kept for older tests/call sites while diagnostics and
    /// new UI consume the canonical stage vocabulary.
    case searchDecomposition
    case searchExecution
    case guideSummary
    case albumGeneration

    public var canonicalStage: PlanningAgentLoopStage {
        switch self {
        case .searchIntent, .searchDecomposition:
            .searchIntent
        case .searchExecution:
            .searchExecution
        case .itemPlan, .guideSummary:
            .itemPlan
        case .albumBuild, .albumGeneration:
            .albumBuild
        case .finalProse:
            .finalProse
        }
    }

    public var statusText: String {
        switch canonicalStage {
        case .searchIntent:
            "识别搜索意图"
        case .searchExecution:
            "执行搜索"
        case .itemPlan:
            "确定旅行项目"
        case .albumBuild:
            "生成专辑"
        case .finalProse:
            "整理说明"
        case .searchDecomposition, .guideSummary, .albumGeneration:
            fatalError("canonicalStage never returns legacy stages")
        }
    }

    /// ADR-0006 — the bubble status-line phrase shown while a stage is active.
    /// Distinct from `statusText` (a short internal label): these are the exact
    /// user-facing strings for quick-planning progress.
    public var statusLineText: String {
        switch canonicalStage {
        case .searchIntent: "正在规划搜索项"
        case .searchExecution: "正在搜索"
        case .itemPlan: "规划中"
        case .albumBuild: "生成专辑中"
        case .finalProse: "整理说明中"
        case .searchDecomposition, .guideSummary, .albumGeneration:
            fatalError("canonicalStage never returns legacy stages")
        }
    }
}

public struct PlanningAgentLoopProgress: Equatable, Sendable {
    public let stage: PlanningAgentLoopStage
    public let text: String

    public init(stage: PlanningAgentLoopStage, text: String) {
        self.stage = stage
        self.text = text
    }
}

public struct SearchSkillRequest: Codable, Equatable, Sendable {
    public let query: String
    public let destination: String?
    public let category: String
    public let limit: Int

    public init(query: String, destination: String? = nil, category: String = "guide", limit: Int = 5) {
        self.query = query
        self.destination = destination
        self.category = category
        self.limit = limit
    }

    public func withLimit(_ limit: Int) -> SearchSkillRequest {
        SearchSkillRequest(query: query, destination: destination, category: category, limit: limit)
    }

    private enum CodingKeys: String, CodingKey {
        case query
        case destination
        case category
        case limit
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        query = Self.sanitizeSearchText(try container.decode(String.self, forKey: .query))

        let decodedDestination = Self.sanitizeSearchText(try container.decodeIfPresent(String.self, forKey: .destination) ?? "")
        destination = if !decodedDestination.isEmpty {
            decodedDestination
        } else {
            nil
        }

        let decodedCategory = try container.decodeIfPresent(String.self, forKey: .category)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        category = if let decodedCategory, !decodedCategory.isEmpty {
            decodedCategory
        } else {
            "guide"
        }

        let decodedLimit = try container.decodeIfPresent(Int.self, forKey: .limit) ?? 5
        limit = decodedLimit > 0 ? decodedLimit : 5
    }

    /// Collapses all whitespace (including newlines/tabs/control chars) in a
    /// search query or destination into single spaces. The model sometimes emits
    /// a malformed multi-line "思考过程" around the search-task JSON; an embedded
    /// newline in the query breaks the backend FlyAI CLI invocation
    /// ("Command failed: flyai … --query …\n"). Sanitizing here keeps the
    /// in-app recorded query clean and the request body single-line.
    private static func sanitizeSearchText(_ text: String) -> String {
        text.replacingOccurrences(of: #"[^\S ]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(query, forKey: .query)
        try container.encodeIfPresent(destination, forKey: .destination)
        try container.encode(category, forKey: .category)
        try container.encode(limit, forKey: .limit)
    }
}

public struct SearchSkillResult: Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let url: String?
    public let snippet: String
    public let source: String
    public let price: SearchSkillPrice?
    public let location: SearchSkillLocation?
    public let rating: Double?
    public let rawProvenance: SearchSkillRawProvenance?

    public init(
        id: String,
        title: String,
        url: String? = nil,
        snippet: String,
        source: String,
        price: SearchSkillPrice? = nil,
        location: SearchSkillLocation? = nil,
        rating: Double? = nil,
        rawProvenance: SearchSkillRawProvenance? = nil
    ) {
        self.id = id
        self.title = title
        self.url = url
        self.snippet = snippet
        self.source = source
        self.price = price
        self.location = location
        self.rating = rating
        self.rawProvenance = rawProvenance
    }
}

public struct SearchSkillPrice: Codable, Equatable, Sendable {
    public let amount: Double
    public let currency: String?

    public init(amount: Double, currency: String? = nil) {
        self.amount = amount
        self.currency = currency
    }
}

public struct SearchSkillLocation: Codable, Equatable, Sendable {
    public let city: String?
    public let address: String?
    public let lat: Double?
    public let lng: Double?

    public init(city: String? = nil, address: String? = nil, lat: Double? = nil, lng: Double? = nil) {
        self.city = city
        self.address = address
        self.lat = lat
        self.lng = lng
    }
}

public struct SearchSkillRawProvenance: Codable, Equatable, Sendable {
    public let provider: String
    public let externalID: String

    public init(provider: String, externalID: String) {
        self.provider = provider
        self.externalID = externalID
    }
}

public struct SearchSkillFailureDetails: Codable, Equatable, Sendable {
    public let exitCode: Int?
    public let stderr: String?
    public let stdout: String?
    public let command: String?
    public let subcommand: String?
    public let category: String?
    public let query: String?

    public init(
        exitCode: Int? = nil,
        stderr: String? = nil,
        stdout: String? = nil,
        command: String? = nil,
        subcommand: String? = nil,
        category: String? = nil,
        query: String? = nil
    ) {
        self.exitCode = exitCode
        self.stderr = stderr
        self.stdout = stdout
        self.command = command
        self.subcommand = subcommand
        self.category = category
        self.query = query
    }

    public var diagnosticText: String {
        [
            exitCode.map { "exitCode=\($0)" },
            command.map { "command=\($0)" },
            subcommand.map { "subcommand=\($0)" },
            category.map { "category=\($0)" },
            query.map { "query=\($0)" },
            stderr.map { "stderr=\($0)" },
            stdout.map { "stdout=\($0)" }
        ].compactMap(\.self).joined(separator: "；")
    }
}

public enum SearchSkillProxyError: Error, Equatable, Sendable, CustomStringConvertible {
    case invalidRequest(String)
    case providerFailed(String, details: SearchSkillFailureDetails? = nil)

    public var description: String {
        switch self {
        case .invalidRequest(let message):
            return message
        case .providerFailed(let message, let details):
            let diagnosticText = details?.diagnosticText ?? ""
            return diagnosticText.isEmpty ? message : "\(message)（\(diagnosticText)）"
        }
    }
}

public protocol SearchSkillProxyClient: Sendable {
    func search(_ request: SearchSkillRequest) async throws -> [SearchSkillResult]
}

public protocol SearchSkillHTTPTransport: Sendable {
    func postJSON(_ body: Data, to url: URL) async throws -> (Data, Int)
}

public struct URLSessionSearchSkillHTTPTransport: SearchSkillHTTPTransport {
    public init() {}

    public func postJSON(_ body: Data, to url: URL) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return (data, status)
    }
}

public struct BackendSearchSkillProxyClient: SearchSkillProxyClient {
    public let baseURL: URL
    private let transport: any SearchSkillHTTPTransport

    public init(
        baseURL: URL = URL(string: "http://124.220.30.153:8787")!,
        transport: any SearchSkillHTTPTransport = URLSessionSearchSkillHTTPTransport()
    ) {
        self.baseURL = baseURL
        self.transport = transport
    }

    public func search(_ request: SearchSkillRequest) async throws -> [SearchSkillResult] {
        guard !request.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SearchSkillProxyError.invalidRequest("query is required")
        }
        let url = baseURL.appending(path: "search")
        let body = try JSONEncoder().encode(request)
        let (data, status) = try await transport.postJSON(body, to: url)
        let response = try JSONDecoder().decode(BackendSearchSkillResponse.self, from: data)
        if status == 200, let results = response.results {
            return results
        }
        throw response.errorForStatus(status)
    }

    private struct BackendSearchSkillResponse: Codable {
        let llmInference: Bool?
        let results: [SearchSkillResult]?
        let error: String?
        let message: String?
        let details: SearchSkillFailureDetails?

        func errorForStatus(_ status: Int) -> SearchSkillProxyError {
            let text = message ?? error ?? "search failed with HTTP \(status)"
            if error == "invalid_search_request" {
                return .invalidRequest(text)
            }
            return .providerFailed(text, details: details)
        }
    }
}

public struct StaticSearchSkillProxyClient: SearchSkillProxyClient {
    public let results: [SearchSkillResult]
    public let error: SearchSkillProxyError?

    public init(results: [SearchSkillResult] = [], error: SearchSkillProxyError? = nil) {
        self.results = results
        self.error = error
    }

    public func search(_ request: SearchSkillRequest) async throws -> [SearchSkillResult] {
        if request.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw SearchSkillProxyError.invalidRequest("query is required")
        }
        if let error { throw error }
        return results
    }
}

private final class PlanningStreamTextBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = ""

    func append(_ text: String) {
        lock.lock()
        storage += text
        lock.unlock()
    }

    var text: String {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

/// #110 — fast-mode tracer bullet for the Swift-owned planning Agent Loop. Later
/// slices replace the fake search/model internals behind this stable loop shape.
public struct FastPlanningAgentLoop: Sendable {
    public let failingStage: PlanningAgentLoopStage?
    private let searchClient: any SearchSkillProxyClient
    private static let maxSearchRetriesPerTask = 3

    public init(
        failingStage: PlanningAgentLoopStage? = nil,
        searchClient: any SearchSkillProxyClient = StaticSearchSkillProxyClient()
    ) {
        self.failingStage = failingStage
        self.searchClient = searchClient
    }

    public func run(
        request: PlanningRequest,
        engine: any LLMEngine,
        onProgress: (@Sendable (PlanningAgentLoopProgress) -> Void)? = nil,
        onGuideSummary: (@Sendable (String) -> Void)? = nil,
        onStage: (@Sendable (PlanningAgentLoopStage) -> Void)? = nil,
        onThinkingToken: (@Sendable (PlanningAgentLoopStage, String) -> Void)? = nil
    ) async -> PlanningOutcome {
        let request = Self.normalizedPlanningRequest(request)
        let decomposition = await enter(.searchIntent, onProgress: onProgress, onStage: onStage)
        if let failure = failureIfRequested(.searchIntent, text: decomposition) { return failure }

        // #124 — stream stage-1 (search-task) output token-by-token into the
        // folded detail, so the user sees progress arrive instead of a frozen
        // status line. Engines that ignore onToken fall back to the dump below.
        let searchTaskOnToken: (@Sendable (String) -> Void)?
        let streamedSearchTaskText = PlanningStreamTextBuffer()
        if let onThinkingToken {
            searchTaskOnToken = { chunk in
                streamedSearchTaskText.append(chunk)
                onThinkingToken(.searchIntent, chunk)
            }
        } else {
            searchTaskOnToken = nil
        }
        let taskResponse = await engine.generate(
            Prompt(system: Self.searchTaskPrompt(for: request), estimatedTokens: 96, maxOutputTokens: PlanningTokenBudget.fastSearchTaskOutputLimit),
            mode: .nonThinking,
            tools: [],
            onToken: searchTaskOnToken
        )
        if searchTaskOnToken == nil {
            let rawSearchTaskThinking = taskResponse.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !rawSearchTaskThinking.isEmpty {
                onProgress?(PlanningAgentLoopProgress(stage: .searchIntent, text: "\(rawSearchTaskThinking)\n"))
            }
        }
        let rawSearchTaskText = taskResponse.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let streamedSearchTaskRawText = streamedSearchTaskText.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let searchPlan = Self.searchPlan(from: rawSearchTaskText, request: request) ?? Self.searchPlan(from: streamedSearchTaskRawText, request: request),
              !searchPlan.tasks.isEmpty else {
            return .parseFailure(
                rawResearch: rawSearchTaskText.isEmpty ? streamedSearchTaskRawText : rawSearchTaskText,
                reason: .searchTaskDecompositionFailed,
                taskResponse.metrics
            )
        }
        let searchTasks = Self.pacedSearchTasks(searchPlan.tasks, for: request)

        let execution = await enter(.searchExecution, onProgress: onProgress, onStage: onStage)
        if let failure = failureIfRequested(.searchExecution, text: execution) { return failure }
        var searchResultSets: [SearchResultSet] = []
        do {
            for task in searchTasks {
                let resultSet = try await searchResultSet(for: task, onProgress: onProgress)
                searchResultSets.append(resultSet)
            }
        } catch {
            return .parseFailure(
                rawResearch: "执行搜索失败：\(error)",
                reason: .searchExecutionFailed,
                nil
            )
        }

        let guide = await enter(.itemPlan, onProgress: onProgress, onStage: onStage)
        if let failure = failureIfRequested(.itemPlan, text: guide) { return failure }
        let guideResponse = await engine.generate(
            Prompt(
                system: searchPlan.usesHostCompletedIntents
                    ? Self.itemSelectionPrompt(for: request, searchResultSets: searchResultSets)
                    : Self.guideSummaryPrompt(for: request, searchResultSets: searchResultSets),
                estimatedTokens: 512,
                maxOutputTokens: PlanningTokenBudget.fastGuideOutputLimit
            ),
            mode: .nonThinking,
            tools: [],
            onToken: searchPlan.usesHostCompletedIntents ? nil : onGuideSummary
        )

        if searchPlan.usesHostCompletedIntents,
           let itemPlan = Self.itemPlan(from: guideResponse.text)
                ?? Self.synthesizedItemPlan(for: request, searchResultSets: searchResultSets, modelText: guideResponse.text) {
            let albumBuild = await enter(.albumBuild, onProgress: onProgress, onStage: onStage)
            if let failure = failureIfRequested(.albumBuild, text: albumBuild) { return failure }
            guard let album = Self.album(from: itemPlan, request: request, searchResultSets: searchResultSets) else {
                return .parseFailure(
                    rawResearch: Self.safeItemPlanFailureText(from: guideResponse.text),
                    reason: .albumGenerationFailed,
                    guideResponse.metrics ?? taskResponse.metrics
                )
            }
            let finalProse = await enter(.finalProse, onProgress: onProgress, onStage: onStage)
            if let failure = failureIfRequested(.finalProse, text: finalProse) { return failure }
            let finalProseResponse = await engine.generate(
                Prompt(
                    system: Self.finalProsePrompt(
                        for: request,
                        album: album,
                        itemPlan: itemPlan,
                        searchResultSets: searchResultSets
                    ),
                    estimatedTokens: 384,
                    maxOutputTokens: 768
                ),
                mode: .nonThinking,
                tools: [],
                onToken: nil
            )
            let rawFinalProse = finalProseResponse.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let safeFinalProse = Self.safeFinalProseText(
                rawFinalProse,
                album: album,
                searchResultSets: searchResultSets
            ) else {
                return .parseFailure(
                    rawResearch: Self.safeFinalProseFailureText(from: rawFinalProse),
                    reason: .finalProseFailed,
                    finalProseResponse.metrics ?? guideResponse.metrics ?? taskResponse.metrics
                )
            }
            onGuideSummary?(safeFinalProse)
            return .success(album.planningOutput(request: request), finalProseResponse.metrics ?? guideResponse.metrics ?? taskResponse.metrics)
        }

        if searchPlan.usesHostCompletedIntents {
            return .parseFailure(
                rawResearch: Self.safeItemPlanFailureText(from: guideResponse.text),
                reason: .albumGenerationFailed,
                guideResponse.metrics ?? taskResponse.metrics
            )
        }

        let album = await enter(.albumBuild, onProgress: onProgress, onStage: onStage)
        if let failure = failureIfRequested(.albumBuild, text: album) { return failure }
        // #151/#153 — stream the album-generation output into the folded thinking
        // too, so truncation is observable in the UI (the draft itself is still
        // hidden from the body once parsed).
        let albumOnToken: (@Sendable (String) -> Void)?
        let streamedAlbumText = PlanningStreamTextBuffer()
        if let onThinkingToken {
            albumOnToken = { chunk in
                streamedAlbumText.append(chunk)
                onThinkingToken(.albumBuild, chunk)
            }
        } else {
            albumOnToken = nil
        }
        let albumResponse = await engine.generate(
            Prompt(
                system: Self.albumGenerationPrompt(
                    for: request,
                    guideSummary: guideResponse.text,
                    searchResultSets: searchResultSets
                ),
                estimatedTokens: 768,
                maxOutputTokens: PlanningTokenBudget.fastAlbumToolCallOutputLimit(dayCount: request.tripDayCount)
            ),
            mode: .nonThinking,
            tools: [ToolSpec(name: TravelAlbumToolDispatcher.toolName)],
            onToken: albumOnToken
        )

        let rawAlbumText = albumResponse.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let streamedAlbumRawText = streamedAlbumText.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let albumText = rawAlbumText.isEmpty ? streamedAlbumRawText : rawAlbumText

        if let album = TravelAlbumToolDispatcher.album(
            from: albumResponse,
            streamedText: streamedAlbumRawText,
            request: request,
            sourceCandidates: Self.albumToolSources(from: searchResultSets, minCount: Self.targetAlbumStopCount(for: request))
        ) {
            return .success(album.planningOutput(request: request), albumResponse.metrics ?? guideResponse.metrics ?? taskResponse.metrics)
        }

        if let album = TravelAlbumBuilder.album(from: albumText, request: request) {
            return .success(album.planningOutput(request: request), albumResponse.metrics ?? guideResponse.metrics ?? taskResponse.metrics)
        }

        if let album = Self.repairedAlbumFromSearchMaterial(
            albumText: albumText,
            request: request,
            searchResultSets: searchResultSets
        ) {
            return .success(album.planningOutput(request: request), albumResponse.metrics ?? guideResponse.metrics ?? taskResponse.metrics)
        }

        switch DeepResearchPlanner.outcome(from: albumText, request: request) {
        case .success(let output, _):
            return .success(output, albumResponse.metrics ?? guideResponse.metrics ?? taskResponse.metrics)
        case .parseFailure(_, let reason, _):
            return .parseFailure(
                rawResearch: guideResponse.text,
                reason: reason,
                albumResponse.metrics ?? guideResponse.metrics ?? taskResponse.metrics
            )
        }
    }

    private func searchResultSet(
        for task: SearchSkillRequest,
        onProgress: (@Sendable (PlanningAgentLoopProgress) -> Void)?
    ) async throws -> SearchResultSet {
        var lastError: Error?
        for retryIndex in 0...Self.maxSearchRetriesPerTask {
            let progressText = if retryIndex == 0 {
                "执行搜索：\(task.query)"
            } else {
                "执行搜索（重试 \(retryIndex)/\(Self.maxSearchRetriesPerTask)）：\(task.query)"
            }
            onProgress?(PlanningAgentLoopProgress(stage: .searchExecution, text: progressText))
            do {
                let results = try await searchClient.search(task)
                onProgress?(PlanningAgentLoopProgress(
                    stage: .searchExecution,
                    text: "搜索完成：category=\(task.category) query=\(task.query) results=\(results.count)"
                ))
                return SearchResultSet(task: task, results: results)
            } catch {
                lastError = error
                if retryIndex < Self.maxSearchRetriesPerTask {
                    onProgress?(PlanningAgentLoopProgress(
                        stage: .searchExecution,
                        text: "搜索失败，准备重试 \(retryIndex + 1)/\(Self.maxSearchRetriesPerTask)：\(task.query)｜\(error)"
                    ))
                }
            }
        }
        if let lastError {
            onProgress?(PlanningAgentLoopProgress(
                stage: .searchExecution,
                text: "retry_exhausted category=\(task.category) query=\(task.query) attempts=\(Self.maxSearchRetriesPerTask + 1) error=\(lastError)"
            ))
        }
        throw lastError ?? SearchSkillProxyError.providerFailed("search failed")
    }

    private func enter(
        _ stage: PlanningAgentLoopStage,
        onProgress: (@Sendable (PlanningAgentLoopProgress) -> Void)?,
        onStage: (@Sendable (PlanningAgentLoopStage) -> Void)?
    ) async -> String {
        // ADR-0006 — the stage status line is driven by onStage (a clean phrase),
        // separate from folded model reasoning. onProgress keeps carrying textual
        // detail (model reasoning, per-task search lines).
        onStage?(stage)
        let text = "\(stage.statusLineText)…"
        return text
    }

    private func failureIfRequested(_ stage: PlanningAgentLoopStage, text: String) -> PlanningOutcome? {
        guard failingStage?.canonicalStage == stage.canonicalStage else { return nil }
        return .parseFailure(
            rawResearch: "\(text)\n\(stage.statusText)失败，请重试。",
            reason: Self.failureReason(for: stage),
            nil
        )
    }

    private static func failureReason(for stage: PlanningAgentLoopStage) -> PlanningParseFailureReason {
        switch stage {
        case .searchIntent, .searchDecomposition: .searchTaskDecompositionFailed
        case .searchExecution: .searchExecutionFailed
        case .itemPlan, .guideSummary: .guideSummaryFailed
        case .albumBuild, .albumGeneration: .albumGenerationFailed
        case .finalProse: .finalProseFailed
        }
    }

    private static func normalizedPlanningRequest(_ request: PlanningRequest) -> PlanningRequest {
        guard request.destinations.isEmpty,
              let destination = inferredDestination(from: request.freeText)
        else { return request }
        return PlanningRequest(
            origin: request.origin,
            destinations: [destination],
            waypoints: request.waypoints,
            styleTags: request.styleTags,
            freeText: request.freeText,
            startDate: request.startDate,
            endDate: request.endDate,
            tripDayCount: request.tripDayCount,
            memorySnapshot: request.memorySnapshot
        )
    }

    private static func searchTaskPrompt(for request: PlanningRequest) -> String {
        let destination = request.destinations.joined(separator: "、")
        let themes = request.styleTags.themes.isEmpty ? "未指定" : request.styleTags.themes.joined(separator: "、")
        let minimumLimit = minimumSearchLimit(for: request)
        return """
        快速模式：请把生成规划页面的信息拆解成需要搜索的项目。
        目的地：\(destination)
        天数：\(request.tripDayCount)
        主题：\(themes)
        节奏强度：\(request.styleTags.pacePercent)%（越接近 100% 越偏特种兵）
        偏好：\(request.freeText)

        你不直接联网，不调用任何 API key、endpoint、工具函数或 flypig CLI；你只输出轻量搜索意图 searchIntents，Swift 会从创建表单补齐 destination、天数、节奏、limit、默认 category 后交给后端 flypig 搜索 skill 执行。禁止编造 API key、endpoint 或直接工具调用。

        flypig 搜索意图契约 —— 每个对象字段：
        - query：搜索词，结合目的地与偏好，尽量具体可被搜索引擎检索。
        - category：可选；只在非常明确时填写 "poi"、"guide"、"lodging"、"restaurant"、"transportation"。不确定时省略，Swift 会推断。
        - 不要输出 destination、limit、tripDayCount、pace；这些由 Swift 从表单补齐。本次 limit 至少 \(minimumLimit)。

        示例（请根据本次目的地与偏好改写 query，不要照抄）：
        poi：{"query":"西关美食漫步 老字号轻食","category":"restaurant"}
        poi：{"query":"情侣浪漫日落观景点 珠江傍晚","category":"poi"}
        guide：{"query":"两日美食与日落路线规划 情侣","category":"guide"}

        不要输出思考过程，直接输出一个完整、真实 JSON 对象：{"searchIntents":[{"query":"...","category":"poi"}]}。
        禁止输出顶层数组，禁止输出 searchTasks，禁止输出 request_buildTravelAlbum/buildTravelAlbum/Tool Call/请确认。
        不要把 JSON 包成字符串，不要转义双引号；禁止输出 {\"searchIntents\":...} 这种转义 JSON。
        """
    }

    private static func pacedSearchTasks(_ tasks: [SearchSkillRequest], for request: PlanningRequest) -> [SearchSkillRequest] {
        let minimumLimit = minimumSearchLimit(for: request)
        var seenQueries: Set<String> = []
        var paced = tasks.compactMap { task -> SearchSkillRequest? in
            let query = task.query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty, !seenQueries.contains(query) else { return nil }
            seenQueries.insert(query)
            return task.withLimit(max(task.limit, minimumLimit))
        }

        let minimumTaskCount = minimumSearchTaskCount(for: request)
        for task in supplementalSearchTasks(for: request) where paced.count < minimumTaskCount {
            guard !seenQueries.contains(task.query) else { continue }
            seenQueries.insert(task.query)
            paced.append(task.withLimit(max(task.limit, minimumLimit)))
        }
        return paced
    }

    private static func minimumSearchLimit(for request: PlanningRequest) -> Int {
        if request.styleTags.pacePercent >= 80 { return 6 }
        if request.styleTags.pacePercent >= 50 { return 4 }
        return 3
    }

    private static func minimumSearchTaskCount(for request: PlanningRequest) -> Int {
        guard request.styleTags.pacePercent >= 80 else { return 1 }
        return min(4, max(2, request.tripDayCount))
    }

    private static func supplementalSearchTasks(for request: PlanningRequest) -> [SearchSkillRequest] {
        let destination = request.destinations.first ?? request.destinations.joined(separator: "、")
        let themes = request.styleTags.themes.isEmpty ? "高强度行程" : request.styleTags.themes.joined(separator: " ")
        guard !destination.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        return [
            SearchSkillRequest(
                query: "\(destination) \(themes) \(request.tripDayCount)天 特种兵 景点 餐厅 夜间活动",
                destination: destination,
                category: "poi",
                limit: minimumSearchLimit(for: request)
            ),
            SearchSkillRequest(
                query: "\(destination) \(themes) \(request.tripDayCount)天 高强度 路线 交通 衔接",
                destination: destination,
                category: "guide",
                limit: minimumSearchLimit(for: request)
            )
        ]
    }

    private struct SearchTaskEnvelope: Codable {
        let searchTasks: [SearchSkillRequest]
    }

    private struct SearchIntentEnvelope: Codable {
        let searchIntents: [SearchIntent]
    }

    private struct SearchIntent: Codable {
        let query: String
        let category: String?
    }

    private struct SearchPlan {
        let tasks: [SearchSkillRequest]
        let usesHostCompletedIntents: Bool
    }

    private struct SearchResultSet: Codable {
        let task: SearchSkillRequest
        let results: [SearchSkillResult]
    }

    private struct TravelItemPlan: Decodable {
        let title: String
        let subtitle: String?
        let days: [TravelItemPlanDay]

        init(title: String, subtitle: String?, days: [TravelItemPlanDay]) {
            self.title = title
            self.subtitle = subtitle
            self.days = days
        }
    }

    private struct TravelItemPlanDay: Decodable {
        let theme: String?
        let hotelIds: [String]
        let lodgingIds: [String]
        let restaurantIds: [String]
        let attractionIds: [String]
        let activityIds: [String]
        let transportationIds: [String]

        init(
            theme: String?,
            hotelIds: [String] = [],
            lodgingIds: [String] = [],
            restaurantIds: [String] = [],
            attractionIds: [String] = [],
            activityIds: [String] = [],
            transportationIds: [String] = []
        ) {
            self.theme = theme
            self.hotelIds = hotelIds
            self.lodgingIds = lodgingIds
            self.restaurantIds = restaurantIds
            self.attractionIds = attractionIds
            self.activityIds = activityIds
            self.transportationIds = transportationIds
        }

        private enum CodingKeys: String, CodingKey {
            case theme
            case hotelIds
            case lodgingIds
            case restaurantIds
            case attractionIds
            case activityIds
            case transportationIds
            case transportIds
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            theme = try container.decodeIfPresent(String.self, forKey: .theme)
            hotelIds = try container.decodeIfPresent([String].self, forKey: .hotelIds) ?? []
            lodgingIds = try container.decodeIfPresent([String].self, forKey: .lodgingIds) ?? []
            restaurantIds = try container.decodeIfPresent([String].self, forKey: .restaurantIds) ?? []
            attractionIds = try container.decodeIfPresent([String].self, forKey: .attractionIds) ?? []
            activityIds = try container.decodeIfPresent([String].self, forKey: .activityIds) ?? []
            transportationIds = try container.decodeIfPresent([String].self, forKey: .transportationIds)
                ?? (try container.decodeIfPresent([String].self, forKey: .transportIds) ?? [])
        }
    }

    private static func guideSummaryPrompt(for request: PlanningRequest, searchResultSets: [SearchResultSet]) -> String {
        let destination = request.destinations.joined(separator: "、")
        let themes = request.styleTags.themes.isEmpty ? "未指定" : request.styleTags.themes.joined(separator: "、")
        let searchJSON: String
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(searchResultSets),
           let json = String(data: data, encoding: .utf8) {
            searchJSON = json
        } else {
            searchJSON = "[]"
        }

        return """
        快速模式：请阅读结构化搜索结果，生成用户可见的攻略正文摘要。
        目的地：\(destination)
        天数：\(request.tripDayCount)
        主题：\(themes)
        节奏：\(request.styleTags.pace)
        要求：
        - 用中文输出 1 段到 3 段自然语言攻略摘要。
        - 可以提到关键地点、时间建议、取舍理由。
        - 不要输出 JSON、Markdown 代码块或专辑字段。

        结构化搜索结果：
        \(searchJSON)
        """
    }

    private static func itemSelectionPrompt(for request: PlanningRequest, searchResultSets: [SearchResultSet]) -> String {
        let destination = request.destinations.joined(separator: "、")
        let themes = request.styleTags.themes.isEmpty ? "未指定" : request.styleTags.themes.joined(separator: "、")
        let candidates = albumToolSources(from: searchResultSets, minCount: targetAlbumStopCount(for: request)).prefix(max(10, targetAlbumStopCount(for: request))).map { candidate in
            "- id=\(candidate.id)｜category=\(candidate.category)｜\(candidate.title)：\(candidate.snippet)"
        }.joined(separator: "\n")

        return """
        快速模式 item plan 选择阶段。
        你只从候选资料里选择每天的旅行项目词语和候选 ID，不生成完整攻略段落，不询问用户确认，不输出 Plan A/Plan B，不声明将调用工具。

        PlanningRequest：
        - 目的地：\(destination)
        - 天数：\(request.tripDayCount)
        - 主题：\(themes)
        - 节奏：\(request.styleTags.pacePercent)% / \(request.styleTags.pace)
        - 偏好：\(request.freeText)

        候选搜索资料：
        \(candidates.isEmpty ? "（无）" : candidates)

        只输出 JSON：
        {
          "title": "旅行专辑标题",
          "subtitle": "一句短副标题",
          "days": [
            {
              "theme": "当天短主题",
              "hotelIds": ["候选住宿 id，可省略，Swift 会补齐至少一个酒店"],
              "restaurantIds": ["每天 1-2 个餐厅 id"],
              "attractionIds": ["景点/活动 id"],
              "transportationIds": ["交通 id，可省略"]
            }
          ]
        }
        days 必须按天数给出。所有 id 必须来自候选搜索资料。
        """
    }

    private static func finalProsePrompt(
        for request: PlanningRequest,
        album: TravelPlanAlbum,
        itemPlan: TravelItemPlan,
        searchResultSets: [SearchResultSet]
    ) -> String {
        let dayLines = album.trip.days.map { day in
            let stops = day.stops.map { "\($0.time) \($0.kind.rawValue) \($0.name)" }.joined(separator: "；")
            return "Day \(day.id + 1) \(day.city) \(day.theme)：\(stops)"
        }.joined(separator: "\n")
        let allowedNames = savedAlbumStopNames(for: album).sorted().joined(separator: "、")
        let unadoptedNames = unadoptedSearchResultTitles(album: album, searchResultSets: searchResultSets)
            .sorted()
            .joined(separator: "、")
        return """
        基于 canonical saved album 写简洁中文说明。
        专辑已由 Swift 构建并保存；不要修改项目，不要输出 JSON，不要输出工具参数，不要提 selectedResultIds。
        只能提及已保存专辑内的具体酒店、餐厅、景点、交通项目：\(allowedNames)
        禁止新增未保存的具体项目；这些搜索候选未被专辑采用，不能出现在正文中：\(unadoptedNames)
        禁止请求用户确认，禁止输出 Plan A/Plan B/Tool Call。
        用户偏好：\(request.freeText)
        item plan title：\(itemPlan.title)

        canonical saved album：
        \(album.title)
        \(dayLines)

        输出 1 段到 2 段，说明怎么玩、为什么这样排、必要提醒。保持简洁。
        """
    }

    private static func safeFinalProseText(
        _ text: String,
        album: TravelPlanAlbum,
        searchResultSets: [SearchResultSet]
    ) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if containsDecisionPrompt(trimmed) {
            return nil
        }
        if trimmed.isEmpty {
            return fallbackFinalProse(for: album)
        }
        let forbiddenNames = unadoptedSearchResultTitles(album: album, searchResultSets: searchResultSets)
        if forbiddenNames.contains(where: { forbiddenName in
            trimmed.localizedCaseInsensitiveContains(forbiddenName)
        }) {
            return fallbackFinalProse(for: album)
        }
        return trimmed
    }

    private static func safeFinalProseFailureText(from text: String) -> String {
        if containsDecisionPrompt(text) {
            return "final_prose 阶段输出了用户决策式文本，未生成可展示说明。"
        }
        return "final_prose 阶段未生成可展示说明。"
    }

    private static func fallbackFinalProse(for album: TravelPlanAlbum) -> String {
        let daySummaries = album.trip.days.map { day in
            let names = day.stops.map(\.name).joined(separator: "、")
            return "Day \(day.id + 1) \(day.city)：\(names)"
        }.joined(separator: "；")
        return "已按保存的专辑生成路线：\(daySummaries)。"
    }

    private static func savedAlbumStopNames(for album: TravelPlanAlbum) -> Set<String> {
        Set(album.trip.days.flatMap { day in
            day.stops.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
        }.filter { !$0.isEmpty })
    }

    private static func unadoptedSearchResultTitles(
        album: TravelPlanAlbum,
        searchResultSets: [SearchResultSet]
    ) -> Set<String> {
        let savedNames = savedAlbumStopNames(for: album)
        let candidates = searchResultSets.flatMap(\.results).map { result in
            result.title.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return Set(candidates.filter { title in
            !title.isEmpty && !savedNames.contains(title)
        })
    }

    private static func safeItemPlanFailureText(from text: String) -> String {
        if containsDecisionPrompt(text) {
            return "item plan 阶段输出了用户决策式文本，未生成可执行项目计划。"
        }
        return "item plan 阶段未生成可执行项目计划。"
    }

    private static func containsDecisionPrompt(_ text: String) -> Bool {
        let markers = ["请确认", "是否直接", "是否使用", "Plan A", "Plan B", "Tool Call", "我将调用", "以下参数"]
        return markers.contains { text.localizedCaseInsensitiveContains($0) }
    }

    private static func albumGenerationPrompt(
        for request: PlanningRequest,
        guideSummary: String,
        searchResultSets: [SearchResultSet]
    ) -> String {
        let destination = request.destinations.joined(separator: "、")
        let themes = request.styleTags.themes.isEmpty ? "未指定" : request.styleTags.themes.joined(separator: "、")
        // #149/#151/#153/#161 — keep the album prompt short and bounded. The
        // host exposes only candidate IDs, and if Search returns no concrete
        // rows we fall back to the already-decoded search tasks instead of
        // asking the model to hand-write days/stops JSON.
        let targetStopCount = targetAlbumStopCount(for: request)
        let candidates = albumToolSources(from: searchResultSets, minCount: targetStopCount).prefix(max(6, targetStopCount)).map { candidate in
            "- id=\(candidate.id)｜\(candidate.title)：\(candidate.snippet)"
        }.joined(separator: "\n")

        return """
        快速模式旅行专辑生成 Skill。
        你在端侧运行，根据本次 PlanningRequest、攻略正文摘要和候选搜索资料，只通过调用宿主工具 buildTravelAlbum 来生成旅行专辑。
        不要输出解释、不要输出 Markdown 正文、不要输出 JSON 围栏。Swift 会执行工具并根据你选择的 selectedResultIds 构建正式旅行专辑并保存。

        PlanningRequest：
        - 出发地：\(request.origin)
        - 目的地：\(destination)
        - 天数：\(request.tripDayCount)
        - 日期：\(request.startDate) 至 \(request.endDate)
        - 主题：\(themes)
        - 节奏：\(request.styleTags.pace)
        - 偏好：\(request.freeText)

        攻略正文摘要：
        \(guideSummary)

        候选搜索资料（仅 id/标题/摘要）：
        \(candidates.isEmpty ? "（无）" : candidates)

        可用宿主工具由 MNN tools 模板注入：buildTravelAlbum(title, subtitle, dayThemes, selectedResultIds)。
        最后只调用一次 buildTravelAlbum，不要直接输出 JSON 围栏。工具参数只允许 title、subtitle、dayThemes、selectedResultIds；其中 title、dayThemes、selectedResultIds 必须提供，subtitle 可省略。禁止输出或传入 draft、albumDraft、AlbumDraft、arguments、days、stops、sourceIds、resultIds 等任何其他参数。dayThemes 必须按天数给出每天短主题；selectedResultIds 必须来自上方候选搜索资料的 id，按行程顺序排列，数量至少 \(targetStopCount) 个。Swift 会根据 selectedResultIds 构建天数、停留点、类型、时间和专辑卡片并保存。
        """
    }

    private static func targetAlbumStopCount(for request: PlanningRequest) -> Int {
        let dayCount = max(1, request.tripDayCount)
        let stopsPerDay = if request.styleTags.pacePercent >= 80 {
            3
        } else if request.styleTags.pacePercent >= 50 {
            2
        } else {
            1
        }
        return dayCount * stopsPerDay
    }

    private static func albumToolSources(
        from searchResultSets: [SearchResultSet],
        minCount: Int = 1
    ) -> [TravelAlbumToolSourceCandidate] {
        var seenIDs: Set<String> = []
        var seenTitles: Set<String> = []
        var sources: [TravelAlbumToolSourceCandidate] = []

        func appendSource(id: String, title: String, category: String, snippet: String) {
            guard let title = present(title), !seenTitles.contains(title) else { return }
            seenTitles.insert(title)
            let baseID = present(id) ?? "source-\(sources.count + 1)"
            let uniqueID: String
            if !seenIDs.contains(baseID) {
                uniqueID = baseID
            } else {
                var suffix = 2
                var candidate = "\(baseID)-\(suffix)"
                while seenIDs.contains(candidate) {
                    suffix += 1
                    candidate = "\(baseID)-\(suffix)"
                }
                uniqueID = candidate
            }
            seenIDs.insert(uniqueID)
            let source = TravelAlbumToolSourceCandidate(
                id: uniqueID,
                title: title,
                category: category,
                snippet: snippet
            )
            guard source.isUsableAlbumStopSource else { return }
            sources.append(source)
        }

        for set in searchResultSets {
            for result in set.results {
                appendSource(
                    id: result.id,
                    title: result.title,
                    category: set.task.category,
                    snippet: result.snippet
                )
            }
        }

        if sources.count < max(1, minCount) {
            for (index, set) in searchResultSets.enumerated() {
                appendSource(
                    id: "search-task-\(index + 1)",
                    title: set.task.query,
                    category: set.task.category,
                    snippet: "搜索任务：\(set.task.query)"
                )
                if sources.count >= max(1, minCount) { break }
            }
        }

        return sources
    }

    private struct PartialAlbumHeader: Decodable {
        let title: String?
        let subtitle: String?
    }

    private struct AlbumRepairCandidate {
        let title: String
        let category: String
        let snippet: String
    }

    private static func repairedAlbumFromSearchMaterial(
        albumText: String,
        request: PlanningRequest,
        searchResultSets: [SearchResultSet]
    ) -> TravelPlanAlbum? {
        guard let header = partialAlbumHeader(from: albumText),
              let title = present(header.title),
              request.destinations.contains(where: { title.contains($0) })
        else { return nil }

        let dayCount = max(1, request.tripDayCount)
        let candidates = repairCandidates(from: searchResultSets, minCount: dayCount)
        guard candidates.count >= dayCount else { return nil }

        let chunkSize = max(1, Int(ceil(Double(candidates.count) / Double(dayCount))))
        let days = (0..<dayCount).compactMap { dayIndex -> AlbumDraft.Day? in
            let start = dayIndex * chunkSize
            guard start < candidates.count else { return nil }
            let end = min(start + chunkSize, candidates.count)
            let dayCandidates = Array(candidates[start..<end]).prefix(4)
            let stops = dayCandidates.enumerated().map { stopIndex, candidate in
                AlbumDraft.Stop(
                    name: candidate.title,
                    kind: repairKind(for: candidate),
                    timeHint: repairTimeHint(for: stopIndex),
                    durationHint: "90m"
                )
            }
            guard !stops.isEmpty else { return nil }
            return AlbumDraft.Day(
                city: request.destinations[min(dayIndex, max(0, request.destinations.count - 1))],
                theme: dayCandidates.map(\.title).joined(separator: "、"),
                stops: stops
            )
        }

        guard days.count == dayCount else { return nil }
        let draft = AlbumDraft(
            title: title,
            subtitle: present(header.subtitle) ?? "\(request.origin)出发・\(dayCount)天",
            destinations: request.destinations,
            days: days
        )
        return TravelAlbumBuilder.build(draft: draft, request: request)
    }

    private static func partialAlbumHeader(from text: String) -> PartialAlbumHeader? {
        guard let object = firstBalancedJSONObject(in: text),
              let data = object.data(using: .utf8)
        else { return nil }
        return try? JSONDecoder().decode(PartialAlbumHeader.self, from: data)
    }

    private static func firstBalancedJSONObject(in text: String) -> String? {
        var index = text.startIndex
        while index < text.endIndex {
            if text[index] == "{", let candidate = balancedJSONObjectCandidate(in: text, startingAt: index) {
                return candidate
            }
            text.formIndex(after: &index)
        }
        return nil
    }

    private static func repairCandidates(
        from searchResultSets: [SearchResultSet],
        minCount: Int
    ) -> [AlbumRepairCandidate] {
        albumToolSources(from: searchResultSets, minCount: minCount).map { source in
            AlbumRepairCandidate(title: source.title, category: source.category, snippet: source.snippet)
        }
    }

    private static func repairKind(for candidate: AlbumRepairCandidate) -> StopKind {
        let text = "\(candidate.category) \(candidate.title) \(candidate.snippet)"
        if text.contains("住") || text.contains("酒店") || text.localizedCaseInsensitiveContains("hotel") {
            return .lodging
        }
        if isRestaurantText(text) {
            return .restaurant
        }
        if text.contains("交通") || text.contains("机场") || text.contains("火车") {
            return .transportation
        }
        if text.contains("公园") || text.contains("自然") {
            return .nature
        }
        return .attraction
    }

    private static func repairTimeHint(for stopIndex: Int) -> String {
        ["09:00", "14:00", "18:00", "20:00"][min(stopIndex, 3)]
    }

    private static func album(
        from itemPlan: TravelItemPlan,
        request: PlanningRequest,
        searchResultSets: [SearchResultSet]
    ) -> TravelPlanAlbum? {
        let requestedDayCount = max(1, request.tripDayCount)
        guard !request.destinations.isEmpty else { return nil }
        var candidates = albumToolSources(from: searchResultSets, minCount: targetAlbumStopCount(for: request))
        if requiresIntercityTransport(for: request), !candidates.contains(where: { albumKind(for: $0) == .transportation }),
           let intercity = intercityTransportCandidate(for: request) {
            candidates.insert(intercity, at: 0)
        }
        guard !candidates.isEmpty else { return nil }
        let byID = Dictionary(uniqueKeysWithValues: candidates.map { ($0.id, $0) })
        let lodgingCandidates = candidates.filter { albumKind(for: $0) == .lodging }
        let restaurantCandidates = candidates.filter { albumKind(for: $0) == .restaurant }
        let transportationCandidates = candidates.filter { albumKind(for: $0) == .transportation }
        let needsIntercityTransport = requiresIntercityTransport(for: request)
        guard !lodgingCandidates.isEmpty,
              restaurantCandidates.count >= targetRestaurantStopCountPerDay(for: request),
              !needsIntercityTransport || !transportationCandidates.isEmpty else { return nil }

        var usedIDs: Set<String> = []
        var didUseLodging = false
        var didUseIntercityTransport = false

        func candidate(for id: String) -> TravelAlbumToolSourceCandidate? {
            guard let candidate = byID[id], !usedIDs.contains(candidate.id) else { return nil }
            return candidate
        }

        func takeFirst(kind: StopKind) -> TravelAlbumToolSourceCandidate? {
            guard let found = candidates.first(where: { albumKind(for: $0) == kind && !usedIDs.contains($0.id) }) else {
                return nil
            }
            usedIDs.insert(found.id)
            return found
        }

        func takeReusable(kind: StopKind, excluding excludedIDs: Set<String> = []) -> TravelAlbumToolSourceCandidate? {
            candidates.first { albumKind(for: $0) == kind && !excludedIDs.contains($0.id) }
                ?? candidates.first { albumKind(for: $0) == kind }
        }

        func takeFirstSupplementalNonMeal() -> TravelAlbumToolSourceCandidate? {
            guard let found = candidates.first(where: { candidate in
                guard !usedIDs.contains(candidate.id) else { return false }
                let kind = albumKind(for: candidate)
                guard kind != .restaurant else { return false }
                return kind != .lodging || !didUseLodging
            }) else {
                return nil
            }
            usedIDs.insert(found.id)
            if albumKind(for: found) == .lodging { didUseLodging = true }
            return found
        }

        func takeReusableSupplementalNonMeal(excluding excludedIDs: Set<String> = []) -> TravelAlbumToolSourceCandidate? {
            lodgingCandidates.first { !excludedIDs.contains($0.id) }
                ?? candidates.first { candidate in
                    let kind = albumKind(for: candidate)
                    return kind != .restaurant && kind != .transportation && !excludedIDs.contains(candidate.id)
                }
                ?? candidates.first { albumKind(for: $0) != .restaurant && !excludedIDs.contains($0.id) }
                ?? lodgingCandidates.first
                ?? candidates.first { albumKind(for: $0) != .restaurant }
        }

        let days = (0..<requestedDayCount).compactMap { dayIndex -> AlbumDraft.Day? in
            let planDay = itemPlan.days.indices.contains(dayIndex) ? itemPlan.days[dayIndex] : nil
            var dayCandidates: [TravelAlbumToolSourceCandidate] = []

            func appendIDs(_ ids: [String], matching kind: StopKind? = nil, limit: Int? = nil) {
                var appended = 0
                for id in ids {
                    guard limit.map({ appended < $0 }) ?? true,
                          let selected = candidate(for: id),
                          kind.map({ albumKind(for: selected) == $0 }) ?? true
                    else { continue }
                    usedIDs.insert(selected.id)
                    if albumKind(for: selected) == .lodging { didUseLodging = true }
                    if albumKind(for: selected) == .transportation { didUseIntercityTransport = true }
                    dayCandidates.append(selected)
                    appended += 1
                }
            }

            appendIDs(planDay?.transportationIds ?? [], matching: .transportation, limit: dayIndex == 0 ? 1 : 0)
            if needsIntercityTransport, dayIndex == 0, !didUseIntercityTransport {
                guard let transportation = takeFirst(kind: .transportation) else { return nil }
                didUseIntercityTransport = true
                dayCandidates.append(transportation)
            }
            appendIDs((planDay?.attractionIds ?? []) + (planDay?.activityIds ?? []))

            let targetRestaurantCount = targetRestaurantStopCountPerDay(for: request)
            let restaurantCountBefore = dayCandidates.filter { albumKind(for: $0) == .restaurant }.count
            appendIDs(planDay?.restaurantIds ?? [], matching: .restaurant, limit: max(0, targetRestaurantCount - restaurantCountBefore))
            while dayCandidates.filter({ albumKind(for: $0) == .restaurant }).count < targetRestaurantCount {
                let excludedIDs = Set(dayCandidates.map(\.id))
                guard let restaurant = takeFirst(kind: .restaurant) ?? takeReusable(kind: .restaurant, excluding: excludedIDs) else { return nil }
                dayCandidates.append(restaurant)
            }

            if !didUseLodging {
                let selectedLodgingIDs = (planDay?.hotelIds ?? []) + (planDay?.lodgingIds ?? [])
                appendIDs(selectedLodgingIDs, matching: .lodging, limit: 1)
                if !didUseLodging, dayIndex == 0 {
                    guard let lodging = takeFirst(kind: .lodging) else { return nil }
                    didUseLodging = true
                    dayCandidates.append(lodging)
                }
            }

            let targetNonMealCount = targetNonMealStopCountPerDay(for: request)
            while dayCandidates.filter({ albumKind(for: $0) != .restaurant }).count < targetNonMealCount {
                let excludedIDs = Set(dayCandidates.map(\.id))
                guard let supplemental = takeFirstSupplementalNonMeal() ?? takeReusableSupplementalNonMeal(excluding: excludedIDs) else { return nil }
                dayCandidates.append(supplemental)
            }

            let cappedCandidates = cappedRestaurants(in: dayCandidates)
            guard !cappedCandidates.isEmpty else { return nil }
            return AlbumDraft.Day(
                city: request.destinations[min(dayIndex, max(0, request.destinations.count - 1))],
                theme: present(planDay?.theme) ?? cappedCandidates.map(\.title).joined(separator: "、"),
                stops: cappedCandidates.enumerated().map { stopIndex, candidate in
                    AlbumDraft.Stop(
                        name: candidate.title,
                        kind: albumKind(for: candidate),
                        timeHint: repairTimeHint(for: stopIndex),
                        durationHint: "90m"
                    )
                }
            )
        }

        guard days.count == requestedDayCount,
              didUseLodging,
              !needsIntercityTransport || didUseIntercityTransport else { return nil }
        return TravelAlbumBuilder.build(
            draft: AlbumDraft(
                title: itemPlan.title,
                subtitle: itemPlan.subtitle ?? "\(request.origin)出发・\(requestedDayCount)天",
                destinations: request.destinations,
                days: days
            ),
            request: request
        )
    }

    private static func targetNonMealStopCountPerDay(for request: PlanningRequest) -> Int {
        if request.styleTags.pacePercent >= 80 { return 3 }
        if request.styleTags.pacePercent >= 50 { return 2 }
        return 1
    }

    private static func targetRestaurantStopCountPerDay(for request: PlanningRequest) -> Int {
        2
    }

    private static func intercityTransportCandidate(for request: PlanningRequest) -> TravelAlbumToolSourceCandidate? {
        guard let origin = present(request.origin),
              let destination = present(request.destinations.first),
              origin != destination else { return nil }
        return TravelAlbumToolSourceCandidate(
            id: "intercity-\(origin)-\(destination)",
            title: "\(origin) → \(destination)",
            category: "transportation",
            snippet: "跨市交通，来自创建表单。"
        )
    }

    private static func cappedRestaurants(in candidates: [TravelAlbumToolSourceCandidate]) -> [TravelAlbumToolSourceCandidate] {
        var restaurantCount = 0
        return candidates.filter { candidate in
            guard albumKind(for: candidate) == .restaurant else { return true }
            restaurantCount += 1
            return restaurantCount <= 2
        }
    }

    private static func albumKind(for candidate: TravelAlbumToolSourceCandidate) -> StopKind {
        let semanticText = "\(candidate.title) \(candidate.snippet)"
        if semanticText.contains("住") || semanticText.contains("酒店") || semanticText.localizedCaseInsensitiveContains("hotel") || semanticText.localizedCaseInsensitiveContains("lodging") {
            return .lodging
        }
        if isRestaurantText(semanticText) {
            return .restaurant
        }
        if semanticText.contains("交通") || semanticText.contains("机场") || semanticText.contains("火车") || semanticText.localizedCaseInsensitiveContains("transport") {
            return .transportation
        }
        if semanticText.contains("公园") || semanticText.contains("自然") {
            return .nature
        }
        if semanticText.contains("景点")
            || semanticText.contains("博物馆")
            || semanticText.contains("步行街")
            || semanticText.contains("夜游")
            || semanticText.contains("街区")
            || semanticText.contains("古迹") {
            return .attraction
        }

        let text = candidate.category
        if text.contains("住") || text.contains("酒店") || text.localizedCaseInsensitiveContains("hotel") || text.localizedCaseInsensitiveContains("lodging") {
            return .lodging
        }
        if text.contains("餐") || text.contains("饭") || text.contains("早餐") || text.contains("晚餐") || text.contains("火锅") || text.contains("美食") || text.localizedCaseInsensitiveContains("restaurant") || text.localizedCaseInsensitiveContains("food") {
            return .restaurant
        }
        if text.contains("交通") || text.contains("机场") || text.contains("火车") || text.localizedCaseInsensitiveContains("transport") {
            return .transportation
        }
        if text.contains("公园") || text.contains("自然") {
            return .nature
        }
        return .attraction
    }

    private static func present(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == false ? trimmed : nil
    }

    private static func searchPlan(from text: String, request: PlanningRequest) -> SearchPlan? {
        let decoder = JSONDecoder()
        for candidate in searchTaskJSONCandidates(in: text) {
            for payload in searchTaskJSONPayloads(from: candidate) {
                guard let data = payload.data(using: .utf8) else { continue }
                if let envelope = try? decoder.decode(SearchIntentEnvelope.self, from: data) {
                    return SearchPlan(
                        tasks: hostCompletedSearchTasks(from: envelope.searchIntents, request: request),
                        usesHostCompletedIntents: true
                    )
                }
            }
        }
        if let tasks = topLevelSearchTasks(from: text) {
            return SearchPlan(
                tasks: hostCompletedSearchTasks(fromLegacyTopLevelTasks: tasks, request: request),
                usesHostCompletedIntents: true
            )
        }
        guard let tasks = searchTasks(from: text) else { return nil }
        return SearchPlan(tasks: tasks, usesHostCompletedIntents: false)
    }

    private static func hostCompletedSearchTasks(from intents: [SearchIntent], request: PlanningRequest) -> [SearchSkillRequest] {
        let destination = present(request.destinations.first) ?? inferredDestination(from: request.freeText)
        let minimumLimit = minimumSearchLimit(for: request)
        var tasks = intents.compactMap { intent -> SearchSkillRequest? in
            guard let query = present(intent.query) else { return nil }
            let completedQuery = destination.map { query.contains($0) ? query : "\($0) \(query)" } ?? query
            return SearchSkillRequest(
                query: completedQuery,
                destination: destination,
                category: normalizedSearchCategory(intent.category, query: query),
                limit: minimumLimit
            )
        }
        tasks.append(contentsOf: requiredAlbumSupportSearchTasks(
            for: request,
            destination: destination,
            existingCategories: Set(tasks.map(\.category)),
            limit: minimumLimit
        ))
        return deduplicatedSearchTasks(tasks)
    }

    private static func hostCompletedSearchTasks(
        fromLegacyTopLevelTasks tasks: [SearchSkillRequest],
        request: PlanningRequest
    ) -> [SearchSkillRequest] {
        let formDestination = present(request.destinations.first) ?? inferredDestination(from: request.freeText)
        let minimumLimit = minimumSearchLimit(for: request)
        var completed = tasks.compactMap { task -> SearchSkillRequest? in
            guard let query = present(task.query) else { return nil }
            let destination = formDestination ?? present(task.destination) ?? inferredDestination(from: query)
            let completedQuery = destination.map { query.contains($0) ? query : "\($0) \(query)" } ?? query
            return SearchSkillRequest(
                query: completedQuery,
                destination: destination,
                category: normalizedSearchCategory(task.category, query: query),
                limit: minimumLimit
            )
        }
        let destination = formDestination ?? tasks.lazy.compactMap { present($0.destination) }.first
        completed.append(contentsOf: requiredAlbumSupportSearchTasks(
            for: request,
            destination: destination,
            existingCategories: Set(completed.map(\.category)),
            limit: minimumLimit
        ))
        return deduplicatedSearchTasks(completed)
    }

    private static func requiredAlbumSupportSearchTasks(
        for request: PlanningRequest,
        destination: String?,
        existingCategories: Set<String>,
        limit: Int
    ) -> [SearchSkillRequest] {
        guard let destination, !destination.isEmpty else { return [] }

        let themes = request.styleTags.themes.isEmpty
            ? request.freeText
            : request.styleTags.themes.joined(separator: " ")
        let themeText = present(themes) ?? request.styleTags.pace
        var tasks: [SearchSkillRequest] = []

        if !hasConcreteStopSearch(in: existingCategories) {
            tasks.append(SearchSkillRequest(
                query: "\(destination) \(themeText) \(request.tripDayCount)天 景点 活动 自然风光",
                destination: destination,
                category: "poi",
                limit: limit
            ))
        }
        if !hasLodgingSearch(in: existingCategories) {
            tasks.append(SearchSkillRequest(
                query: "\(destination) \(themeText) \(request.tripDayCount)天 住宿 酒店 交通便利",
                destination: destination,
                category: "lodging",
                limit: limit
            ))
        }
        if !hasRestaurantSearch(in: existingCategories) {
            tasks.append(SearchSkillRequest(
                query: "\(destination) \(themeText) \(request.tripDayCount)天 餐厅 早餐 晚餐",
                destination: destination,
                category: "restaurant",
                limit: max(limit, minimumRestaurantCandidateCount(for: request))
            ))
        }
        if requiresIntercityTransport(for: request), !hasTransportationSearch(in: existingCategories) {
            tasks.append(SearchSkillRequest(
                query: "\(request.origin) 到 \(destination) 跨市交通 机票 火车",
                destination: destination,
                category: "transportation",
                limit: max(1, limit)
            ))
        }

        return tasks
    }

    private static func hasConcreteStopSearch(in categories: Set<String>) -> Bool {
        categories.contains { category in
            ["poi", "scenic", "attraction", "activity", "venue", "natural"].contains(category)
        }
    }

    private static func hasLodgingSearch(in categories: Set<String>) -> Bool {
        categories.contains { category in
            ["lodging", "hotel", "住宿"].contains(category)
        }
    }

    private static func hasRestaurantSearch(in categories: Set<String>) -> Bool {
        categories.contains { category in
            ["restaurant", "food", "dining", "dining_plan", "food_restaurant", "餐厅"].contains(category)
        }
    }

    private static func hasTransportationSearch(in categories: Set<String>) -> Bool {
        categories.contains { category in
            ["transportation", "transport", "flight", "train", "traffic", "交通"].contains(category)
        }
    }

    private static func minimumRestaurantCandidateCount(for request: PlanningRequest) -> Int {
        max(1, request.tripDayCount) * targetRestaurantStopCountPerDay(for: request)
    }

    private static func requiresIntercityTransport(for request: PlanningRequest) -> Bool {
        guard let origin = present(request.origin),
              let destination = present(request.destinations.first)
        else { return false }
        return origin != destination
    }

    private static func deduplicatedSearchTasks(_ tasks: [SearchSkillRequest]) -> [SearchSkillRequest] {
        var seenKeys: Set<String> = []
        return tasks.compactMap { task in
            let query = task.query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty else { return nil }
            let key = "\(task.category)|\(query)"
            guard !seenKeys.contains(key) else { return nil }
            seenKeys.insert(key)
            return task
        }
    }

    private static func normalizedSearchCategory(_ category: String?, query: String) -> String {
        if let category = present(category) {
            return category
        }
        if query.contains("住") || query.contains("酒店") || query.localizedCaseInsensitiveContains("hotel") {
            return "lodging"
        }
        if isRestaurantText(query) {
            return "restaurant"
        }
        if query.contains("交通") || query.contains("机票") || query.contains("火车") {
            return "transportation"
        }
        return "poi"
    }

    private static func isRestaurantText(_ text: String) -> Bool {
        let keywords = [
            "餐", "饭", "早餐", "午餐", "晚餐", "夜宵", "宵夜", "轻食",
            "小吃", "菜馆", "餐厅", "馆子", "茶餐", "素食", "料理",
            "咖啡", "火锅", "美食", "面"
        ]
        return keywords.contains { text.contains($0) }
            || text.localizedCaseInsensitiveContains("restaurant")
            || text.localizedCaseInsensitiveContains("food")
            || text.localizedCaseInsensitiveContains("dining")
            || text.localizedCaseInsensitiveContains("cafe")
    }

    private static func inferredDestination(from text: String) -> String? {
        let knownCities = ["杭州", "北京", "上海", "广州", "深圳", "成都", "苏州", "南京", "厦门", "西安", "重庆", "东京", "大阪", "京都"]
        return knownCities.first { text.contains($0) }
    }

    private static func searchTasks(from text: String) -> [SearchSkillRequest]? {
        let decoder = JSONDecoder()
        for candidate in searchTaskJSONCandidates(in: text) {
            for payload in searchTaskJSONPayloads(from: candidate) {
                guard let data = payload.data(using: .utf8) else { continue }
                if let envelope = try? decoder.decode(SearchTaskEnvelope.self, from: data) {
                    return envelope.searchTasks
                }
                if let tasks = try? decoder.decode([SearchSkillRequest].self, from: data) {
                    return tasks
                }
            }
        }
        return nil
    }

    private static func topLevelSearchTasks(from text: String) -> [SearchSkillRequest]? {
        let decoder = JSONDecoder()
        for candidate in topLevelSearchTaskArrayCandidates(in: text) {
            for payload in searchTaskJSONPayloads(from: candidate) {
                guard let data = payload.data(using: .utf8),
                      let tasks = try? decoder.decode([SearchSkillRequest].self, from: data)
                else { continue }
                return tasks
            }
        }
        return nil
    }

    private static func topLevelSearchTaskArrayCandidates(in text: String) -> [String] {
        var candidates: [String] = []

        func appendTopLevelArray(from raw: String) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let first = trimmed.first, first == "[" else { return }
            candidates.append(trimmed)
            if let start = raw.firstIndex(where: { !$0.isWhitespace }),
               raw[start] == "[",
               let balanced = balancedJSONArrayCandidate(in: raw, startingAt: start) {
                candidates.append(balanced)
            }
        }

        if let fence = firstJSONFence(in: text) {
            appendTopLevelArray(from: fence)
        }
        appendTopLevelArray(from: text)

        let unescapedText = unescapeSearchTaskJSONQuotes(in: text)
        if unescapedText != text {
            appendTopLevelArray(from: unescapedText)
        }

        var seen: Set<String> = []
        return candidates.filter { candidate in
            guard candidate.contains("query"), !seen.contains(candidate) else { return false }
            seen.insert(candidate)
            return true
        }
    }

    private static func itemPlan(from text: String) -> TravelItemPlan? {
        let decoder = JSONDecoder()
        for candidate in genericJSONCandidates(in: text) {
            guard let data = candidate.data(using: .utf8),
                  let plan = try? decoder.decode(TravelItemPlan.self, from: data),
                  !plan.days.isEmpty
            else { continue }
            return plan
        }
        return nil
    }

    private static func synthesizedItemPlan(
        for request: PlanningRequest,
        searchResultSets: [SearchResultSet],
        modelText: String
    ) -> TravelItemPlan? {
        guard !containsDecisionPrompt(modelText) else { return nil }
        let dayCount = max(1, request.tripDayCount)
        let candidates = albumToolSources(from: searchResultSets, minCount: targetAlbumStopCount(for: request))
        guard !candidates.isEmpty else { return nil }

        let lodgingIDs = candidates.filter { albumKind(for: $0) == .lodging }.map(\.id)
        let transportationIDs = candidates.filter { albumKind(for: $0) == .transportation }.map(\.id)
        let restaurantIDs = candidates.filter { albumKind(for: $0) == .restaurant }.map(\.id)
        let nonMealIDs = candidates.filter { candidate in
            let kind = albumKind(for: candidate)
            return kind != .restaurant && kind != .lodging && kind != .transportation
        }.map(\.id)

        guard !restaurantIDs.isEmpty || !nonMealIDs.isEmpty || !lodgingIDs.isEmpty else { return nil }

        var restaurantCursor = 0
        var nonMealCursor = 0

        func takeRestaurants(count: Int) -> [String] {
            guard !restaurantIDs.isEmpty else { return [] }
            var ids: [String] = []
            for _ in 0..<count {
                let next = restaurantIDs[restaurantCursor % restaurantIDs.count]
                restaurantCursor += 1
                if !ids.contains(next) || restaurantIDs.count < count {
                    ids.append(next)
                } else if let alternate = restaurantIDs.first(where: { !ids.contains($0) }) {
                    ids.append(alternate)
                } else {
                    ids.append(next)
                }
            }
            return ids
        }

        func takeNonMealID() -> [String] {
            guard !nonMealIDs.isEmpty else { return [] }
            let next = nonMealIDs[nonMealCursor % nonMealIDs.count]
            nonMealCursor += 1
            return [next]
        }

        let themes = request.styleTags.themes.filter { present($0) != nil }
        let destination = present(request.destinations.first) ?? request.destinations.joined(separator: "、")
        let title = "\(destination) \(dayCount) 日\(themes.first ?? request.styleTags.pace)之旅"
        let days = (0..<dayCount).map { dayIndex in
            TravelItemPlanDay(
                theme: themes.isEmpty ? "Day \(dayIndex + 1)" : themes[dayIndex % themes.count],
                hotelIds: dayIndex == 0 ? Array(lodgingIDs.prefix(1)) : [],
                restaurantIds: takeRestaurants(count: targetRestaurantStopCountPerDay(for: request)),
                attractionIds: takeNonMealID(),
                transportationIds: dayIndex == 0 ? Array(transportationIDs.prefix(1)) : []
            )
        }

        return TravelItemPlan(
            title: title,
            subtitle: "\(request.origin)出发・\(dayCount)天",
            days: days
        )
    }

    private static func genericJSONCandidates(in text: String) -> [String] {
        var candidates: [String] = []
        if let fence = firstJSONFence(in: text) {
            candidates.append(fence)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            candidates.append(trimmed)
        }
        candidates.append(contentsOf: balancedJSONObjectCandidates(in: text))
        var seen: Set<String> = []
        return candidates.filter { candidate in
            guard !seen.contains(candidate) else { return false }
            seen.insert(candidate)
            return true
        }
    }

    private static func firstJSONFence(in text: String) -> String? {
        guard let start = text.range(of: "```json") ?? text.range(of: "```JSON") else { return nil }
        let bodyStart = start.upperBound
        guard let end = text[bodyStart...].range(of: "```") else { return nil }
        return String(text[bodyStart..<end.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func searchTaskJSONCandidates(in text: String) -> [String] {
        var candidates: [String] = []
        if let fence = firstJSONFence(in: text) {
            candidates.append(fence)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            candidates.append(trimmed)
        }
        candidates.append(contentsOf: balancedJSONObjectCandidates(in: text))
        candidates.append(contentsOf: balancedJSONArrayCandidates(in: text))
        let unescapedText = unescapeSearchTaskJSONQuotes(in: text)
        if unescapedText != text {
            let trimmedUnescaped = unescapedText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedUnescaped.isEmpty {
                candidates.append(trimmedUnescaped)
            }
            candidates.append(contentsOf: balancedJSONObjectCandidates(in: unescapedText))
            candidates.append(contentsOf: balancedJSONArrayCandidates(in: unescapedText))
        }

        var seen: Set<String> = []
        return candidates.filter { candidate in
            guard candidate.contains("query"), !seen.contains(candidate) else { return false }
            seen.insert(candidate)
            return true
        }
    }

    private static func searchTaskJSONPayloads(from candidate: String) -> [String] {
        var payloads = [candidate]
        if let data = candidate.data(using: .utf8),
           let stringified = try? JSONDecoder().decode(String.self, from: data) {
            payloads.append(stringified)
        }
        let unescaped = unescapeSearchTaskJSONQuotes(in: candidate)
        if unescaped != candidate {
            payloads.append(unescaped)
        }

        var seen: Set<String> = []
        return payloads.filter { payload in
            guard !seen.contains(payload) else { return false }
            seen.insert(payload)
            return true
        }
    }

    private static func unescapeSearchTaskJSONQuotes(in text: String) -> String {
        text.replacingOccurrences(of: #"\""#, with: #"""#)
    }

    private static func balancedJSONObjectCandidates(in text: String) -> [String] {
        var results: [String] = []
        var index = text.startIndex
        while index < text.endIndex {
            if text[index] == "{", let candidate = balancedJSONObjectCandidate(in: text, startingAt: index) {
                results.append(candidate)
            }
            text.formIndex(after: &index)
        }
        return results
    }

    private static func balancedJSONObjectCandidate(in text: String, startingAt start: String.Index) -> String? {
        balancedJSONCandidate(in: text, startingAt: start, opening: "{", closing: "}")
    }

    private static func balancedJSONArrayCandidates(in text: String) -> [String] {
        var results: [String] = []
        var index = text.startIndex
        while index < text.endIndex {
            if text[index] == "[", let candidate = balancedJSONArrayCandidate(in: text, startingAt: index) {
                results.append(candidate)
            }
            text.formIndex(after: &index)
        }
        return results
    }

    private static func balancedJSONArrayCandidate(in text: String, startingAt start: String.Index) -> String? {
        balancedJSONCandidate(in: text, startingAt: start, opening: "[", closing: "]")
    }

    private static func balancedJSONCandidate(
        in text: String,
        startingAt start: String.Index,
        opening: Character,
        closing: Character
    ) -> String? {
        var depth = 0
        var isInsideString = false
        var isEscaping = false
        var index = start

        while index < text.endIndex {
            let character = text[index]
            if isInsideString {
                if isEscaping {
                    isEscaping = false
                } else if character == "\\" {
                    isEscaping = true
                } else if character == "\"" {
                    isInsideString = false
                }
            } else if character == "\"" {
                isInsideString = true
            } else if character == opening {
                depth += 1
            } else if character == closing, depth > 0 {
                depth -= 1
                if depth == 0 {
                    return String(text[start...index])
                }
            }
            text.formIndex(after: &index)
        }

        return nil
    }
}

/// The outcome of a planning turn (#101). Only `.success` carries an output to
/// persist; `.parseFailure` keeps the model's raw text for the conversation and
/// forbids saving a fixed-template album as the result. Both carry the engine's
/// PP/TG metrics (#104) for the developer-mode footer.
public enum PlanningOutcome: Equatable, Sendable {
    case success(ProductV1PlanningOutput, LLMResponseMetrics?)
    case parseFailure(rawResearch: String, reason: PlanningParseFailureReason, LLMResponseMetrics?)
}

/// 生成行程 deep-research planner (#25, ADR-0004). Swift owns the control flow:
/// it builds the deterministic itinerary skeleton, runs the guide-collect workflow
/// through the engine (model at nodes), and folds the model's research back into
/// the guide cards. With a scripted/fake engine the skeleton still yields a valid
/// trip; on-device the model enriches it.
public struct DeepResearchPlanner: Sendable {
    public init() {}

    public func plan(
        request: PlanningRequest,
        engine: any LLMEngine,
        mode: PlanningMode = .deep,
        onToken: (@Sendable (String) -> Void)? = nil
    ) async -> PlanningOutcome {
        let paceSemantic = "节奏强度 \(request.styleTags.pacePercent)%（越接近100%越偏特种兵，越接近0%越偏休闲慢游）"
        let summary = "为 \(request.destinations.joined(separator: "、")) 规划 \(request.tripDayCount) 天行程，主题：\(request.styleTags.themes.joined(separator: "/"))；\(paceSemantic)；偏好：\(request.freeText)"
        var lastMetrics: LLMResponseMetrics? = nil
        let research: String
        switch mode {
        case .deep:
            let skill = Skill.guideCollect
            let tools = skill.allowedTools.map(ToolSpec.init(name:))
            let thinkMode = ModeSelector.mode(for: skill)
            let steps: [String]
            switch skill.controlFlow {
            case .workflow(let workflow):
                steps = workflow
            case .boundedReAct:
                steps = []
            }

            var responses: [String] = []
            for (index, step) in steps.enumerated() {
                let isLast = index == steps.count - 1
                let system: String
                if isLast {
                    // #102: the final node must ask the model for a structured
                    // album, otherwise a real engine returns prose and nothing is
                    // saved (the #92 regression). The fenced JSON is what
                    // AssistantReplyParser looks for.
                    system = "\(skill.systemPromptTemplate)\nstep=\(step)\ninput=\(summary)\n\n\(Self.albumOutputInstruction)"
                } else {
                    system = "\(skill.systemPromptTemplate)\nstep=\(step)\ninput=\(summary)"
                }
                let prompt = Prompt(
                    system: system,
                    estimatedTokens: 64,
                    maxOutputTokens: PlanningTokenBudget.deepOutputLimit
                )
                let response = await engine.generate(prompt, mode: thinkMode, tools: tools, onToken: isLast ? onToken : nil)
                responses.append(response.text)
                lastMetrics = response.metrics
            }
            research = responses.last ?? ""
        case .quick:
            // One non-thinking pass that also asks for a structured album (#102).
            let response = await engine.generate(
                Prompt(system: "快速规划要点：\(summary)\n\n\(Self.albumOutputInstruction)", estimatedTokens: 48, maxOutputTokens: PlanningTokenBudget.deepOutputLimit),
                mode: .nonThinking, tools: [], onToken: onToken
            )
            research = response.text
            lastMetrics = response.metrics
        }

        let plain = Self.outcome(from: research, request: request)
        switch plain {
        case .success(let output, _): return .success(output, lastMetrics)
        case .parseFailure(let rawResearch, let reason, _): return .parseFailure(rawResearch: rawResearch, reason: reason, lastMetrics)
        }
    }

    /// #102 — instructs the model to emit the structured travel album as a fenced
    /// `json` block. The field names match `TravelPlanAlbum`. Missing optional
    /// fields are filled by explainable degradation in `outcome(from:)`; the model
    /// only needs to provide the days/stops it can.
    /// #149 — slimmed album output contract: only the structurally-required
    /// fields are named. `keySuggestions` and stop optional fields (meta/bestTime/
    /// isWatched/isVerified) are NOT required (missing ones degrade explainably);
    /// each day is capped to a few stops so the JSON stays compact and isn't
    /// truncated by the output ceiling.
    static let albumOutputInstruction = """
    最后请用一段 ```json``` 围栏输出结构化旅行专辑（album）。只输出必要字段：title、destinations、dayCount、cover{title,subtitle,themeColorToken}、trip{title,subtitle,todayIndex,albumThemeColorToken,days[{id,city,theme,tone,stops[{id,time,kind,name,duration,tone}]}]}。所有必要字段必须是非空真实内容，禁止输出 null、空字符串或占位符。每天最多 4 个 stops，不要输出 keySuggestions，不要输出 meta/bestTime/isWatched/isVerified 等可选字段。专辑内容必须来自本次研究结果，不要套用固定模板。
    """

    /// Classifies the model's research text into a success (model-driven album)
    /// or an explicit parse failure. Never returns a fixed-template fallback (#101).
    static func outcome(from research: String, request: PlanningRequest) -> PlanningOutcome {
        let album = AssistantReplyParser.parse(research).album
        if let album, album.hasRequiredPlanningContent {
            return .success(album.planningOutput(request: request), nil)
        }
        if album != nil {
            return .parseFailure(rawResearch: research, reason: .incompleteAlbum, nil)
        }

        let hasMarker = research.contains("```json")
        // A closed fence leaves at least three "```"-delimited segments.
        let hasClosedFence = research.components(separatedBy: "```").count >= 3
        if hasMarker, hasClosedFence {
            if let payload = jsonFencePayload(in: research), isCompleteJSON(payload) {
                return .parseFailure(rawResearch: research, reason: .incompleteAlbum, nil)
            }
            return .parseFailure(rawResearch: research, reason: .truncatedJSON, nil)
        }
        if hasMarker {
            return .parseFailure(rawResearch: research, reason: .incompleteFence, nil)
        }
        return .parseFailure(rawResearch: research, reason: .noAlbumFence, nil)
    }

    private static func jsonFencePayload(in text: String) -> String? {
        let marker = "```json"
        guard let fenceStart = text.range(of: marker) ?? text.range(of: "```JSON") else { return nil }
        guard let contentStart = text[fenceStart.upperBound...].firstIndex(of: "\n") else { return nil }
        let jsonStart = text.index(after: contentStart)
        guard let fenceEnd = text[jsonStart...].range(of: "\n```") else { return nil }
        return String(text[jsonStart..<fenceEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isCompleteJSON(_ payload: String) -> Bool {
        guard let data = payload.data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data)) != nil
    }
}

/// 新建行程 form state (#27). 推荐 is pinned first in each group and is the
/// default selection; selections build the PlanningRequest. Deep, testable module
/// the SwiftUI screen binds to.
public enum CreateLocationPickerMode: String, Codable, Equatable, Identifiable, Sendable {
    case origin
    case destination

    public var id: String { rawValue }
}

public enum CreateLocationScope: String, Codable, CaseIterable, Equatable, Identifiable, Sendable {
    case domestic
    case international

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .domestic:
            return "国内"
        case .international:
            return "国外"
        }
    }
}

public struct CreateLocationPickerPresentation: Equatable, Sendable {
    public let mode: CreateLocationPickerMode
    public let title: String
    public let sheetHeightFraction: Double
    public let showsCurrentLocation: Bool

    public init(mode: CreateLocationPickerMode, title: String, sheetHeightFraction: Double, showsCurrentLocation: Bool) {
        self.mode = mode
        self.title = title
        self.sheetHeightFraction = sheetHeightFraction
        self.showsCurrentLocation = showsCurrentLocation
    }
}

public struct CreatePinyinLocationGroup: Equatable, Identifiable, Sendable {
    public let letter: String
    public let cities: [String]

    public var id: String { letter }

    public init(letter: String, cities: [String]) {
        self.letter = letter
        self.cities = cities
    }
}

public struct CreateLocationPickerContent: Equatable, Sendable {
    public let mode: CreateLocationPickerMode
    public let scope: CreateLocationScope
    public let hotLocations: [String]
    public let pinyinGroups: [CreatePinyinLocationGroup]

    public init(
        mode: CreateLocationPickerMode,
        scope: CreateLocationScope,
        hotLocations: [String],
        pinyinGroups: [CreatePinyinLocationGroup]
    ) {
        self.mode = mode
        self.scope = scope
        self.hotLocations = hotLocations
        self.pinyinGroups = pinyinGroups
    }
}

public struct CreatePlanningForm: Equatable, Sendable {
    public static let recommended = "推荐"
    public static let paceOptions = ["休闲", "适中", "特种兵"]
    public static let currentLocationName = "上海"
    private static let domesticHotLocations = ["北京", "上海", "杭州", "广州", "深圳", "成都", "重庆", "西安", "厦门", "三亚"]
    private static let internationalHotLocations = ["东京", "大阪", "京都", "首尔", "釜山", "曼谷", "清迈", "新加坡", "吉隆坡", "伦敦"]
    private static let domesticPinyinGroups: [CreatePinyinLocationGroup] = [
        .init(letter: "B", cities: ["北京"]),
        .init(letter: "C", cities: ["成都", "重庆", "长沙", "长春", "常州"]),
        .init(letter: "D", cities: ["大连", "东莞"]),
        .init(letter: "F", cities: ["福州", "佛山"]),
        .init(letter: "G", cities: ["广州", "桂林", "贵阳"]),
        .init(letter: "H", cities: ["杭州", "哈尔滨", "合肥", "海口", "呼和浩特", "黄山"]),
        .init(letter: "J", cities: ["济南", "嘉兴", "金华"]),
        .init(letter: "K", cities: ["昆明"]),
        .init(letter: "L", cities: ["兰州", "拉萨", "丽江"]),
        .init(letter: "N", cities: ["南京", "宁波", "南昌", "南宁"]),
        .init(letter: "Q", cities: ["青岛", "泉州"]),
        .init(letter: "S", cities: ["上海", "深圳", "三亚", "苏州", "沈阳", "石家庄"]),
        .init(letter: "T", cities: ["天津", "太原", "台州"]),
        .init(letter: "W", cities: ["武汉", "无锡", "乌鲁木齐", "温州"]),
        .init(letter: "X", cities: ["西安", "厦门", "西宁"]),
        .init(letter: "Y", cities: ["烟台", "扬州", "银川"]),
        .init(letter: "Z", cities: ["郑州", "珠海"])
    ]
    private static let internationalPinyinGroups: [CreatePinyinLocationGroup] = [
        .init(letter: "A", cities: ["爱丁堡"]),
        .init(letter: "B", cities: ["波士顿", "芭提雅"]),
        .init(letter: "C", cities: ["冲绳", "芝加哥"]),
        .init(letter: "D", cities: ["东京", "大阪"]),
        .init(letter: "F", cities: ["福冈", "釜山"]),
        .init(letter: "H", cities: ["华盛顿", "横滨"]),
        .init(letter: "J", cities: ["京都", "济州", "吉隆坡", "剑桥", "旧金山"]),
        .init(letter: "L", cities: ["伦敦", "洛杉矶", "拉斯维加斯", "兰卡威", "利物浦"]),
        .init(letter: "M", cities: ["曼谷", "名古屋", "曼彻斯特", "马六甲"]),
        .init(letter: "N", cities: ["纽约", "奈良", "牛津"]),
        .init(letter: "P", cities: ["普吉", "槟城"]),
        .init(letter: "Q", cities: ["清迈"]),
        .init(letter: "R", cities: ["仁川"]),
        .init(letter: "S", cities: ["首尔", "神户", "札幌", "苏梅岛", "西雅图"]),
        .init(letter: "X", cities: ["新加坡", "夏威夷"]),
        .init(letter: "Y", cities: ["亚庇"])
    ]

    public var origin: String
    public var destinations: [String]
    public var waypoints: [String]
    public var startDate: String
    public var endDate: String
    public var pacePercent: Int
    public var companions: String
    public var budget: String
    public var headcount: Int
    public var freeText: String

    public private(set) var themeOptions: [String]
    public private(set) var selectedThemes: Set<String>
    public private(set) var transportOptions: [String]
    public private(set) var selectedTransport: String
    public private(set) var stayOptions: [String]
    public private(set) var selectedStay: String

    public init(catalog: CreateFlowCatalog) {
        let request = catalog.planningRequest
        origin = request.origin
        destinations = request.destinations
        waypoints = request.waypoints
        startDate = request.startDate
        endDate = request.endDate
        pacePercent = request.styleTags.pacePercent
        companions = request.styleTags.companions
        budget = request.styleTags.budget
        headcount = 2
        freeText = request.freeText

        themeOptions = Self.pinRecommendedFirst(catalog.themes)
        transportOptions = Self.pinRecommendedFirst(catalog.transport.map(\.title))
        stayOptions = Self.pinRecommendedFirst(catalog.stay.map(\.title))

        selectedThemes = [Self.recommended]
        selectedTransport = Self.recommended
        selectedStay = Self.recommended
    }

    private static func pinRecommendedFirst(_ options: [String]) -> [String] {
        var rest = options.filter { $0 != recommended }
        rest.insert(recommended, at: 0)
        return rest
    }

    /// Replaces the theme options (e.g. destination-driven, #30), keeping 推荐 pinned
    /// first and selected, dropping any stale selections no longer offered.
    public mutating func setThemeOptions(_ themes: [String]) {
        themeOptions = Self.pinRecommendedFirst(themes)
        selectedThemes = selectedThemes.filter { themeOptions.contains($0) }
    }

    public mutating func toggleTheme(_ theme: String) {
        if theme == Self.recommended {
            selectedThemes = selectedThemes.contains(Self.recommended) ? [] : [Self.recommended]
            return
        }

        if selectedThemes.contains(theme) {
            selectedThemes.remove(theme)
        } else {
            selectedThemes.remove(Self.recommended)
            selectedThemes.insert(theme)
        }
    }

    public func isThemeSelected(_ theme: String) -> Bool { selectedThemes.contains(theme) }

    public mutating func selectTransport(_ option: String) { selectedTransport = option }
    public mutating func selectStay(_ option: String) { selectedStay = option }

    public var pace: String {
        StyleTags.descriptor(for: pacePercent)
    }

    public var paceIndex: Int {
        switch pacePercent {
        case ..<34: 0
        case 34..<67: 1
        default: 2
        }
    }

    public mutating func setPaceIndex(_ index: Int) {
        let safeIndex = min(max(index, 0), Self.paceOptions.count - 1)
        let percentByIndex = [0, 50, 100]
        pacePercent = percentByIndex[safeIndex]
    }

    public var paceProgress: Double {
        Double(pacePercent) / 100
    }

    public mutating func setPaceProgress(_ progress: Double) {
        let clamped = min(max(progress, 0), 1)
        pacePercent = Int((clamped * 100).rounded())
    }

    /// #98 — the day count is derived from the date range, not a stepper.
    public var tripDayCount: Int {
        Self.dayCount(from: startDate, to: endDate)
    }

    /// #98 — sets the departure/return date range. The return date is never allowed
    /// to fall before the departure date; an inverted range collapses to a single
    /// day. The day count is then re-derived from the range.
    public mutating func setDateRange(start: String, end: String) {
        let normalized = Self.normalizedRange(start: start, end: end)
        startDate = normalized.start
        endDate = normalized.end
    }

    private static func normalizedRange(start: String, end: String) -> (start: String, end: String) {
        let startDate = Self.date(from: start)
        let endDate = Self.date(from: end)
        guard let startDate, let endDate else {
            // Unparseable input: keep what was given but never invert.
            return (start, end)
        }
        if endDate < startDate {
            return (start, start)
        }
        return (start, end)
    }

    static func dayCount(from start: String, to end: String) -> Int {
        guard let startDate = date(from: start),
              let endDate = date(from: end) else { return 1 }
        let days = Calendar(identifier: .gregorian).dateComponents([.day], from: startDate, to: endDate).day ?? 0
        return max(1, days + 1)
    }

    private static let tripDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static func date(from string: String) -> Date? {
        tripDateFormatter.date(from: string)
    }

    public var originRouteText: String {
        origin == Self.currentLocationName ? "\(origin)（当前定位）" : origin
    }

    public var destinationRouteText: String {
        destinations.joined(separator: " · ")
    }

    public func locationPickerPresentation(for mode: CreateLocationPickerMode) -> CreateLocationPickerPresentation {
        CreateLocationPickerPresentation(
            mode: mode,
            title: mode == .origin ? "选择出发地" : "选择目的地",
            sheetHeightFraction: 0.85,
            showsCurrentLocation: mode == .origin
        )
    }

    public func currentLocationCandidate(for mode: CreateLocationPickerMode) -> String? {
        mode == .origin ? Self.currentLocationName : nil
    }

    public mutating func selectCurrentLocation(for mode: CreateLocationPickerMode) {
        guard let city = currentLocationCandidate(for: mode) else { return }
        selectLocation(city, for: mode)
    }

    public func hotLocationCandidates(for mode: CreateLocationPickerMode, scope: CreateLocationScope) -> [String] {
        switch scope {
        case .domestic:
            return Self.domesticHotLocations
        case .international:
            return Self.internationalHotLocations
        }
    }

    public func pinyinLocationGroups(for mode: CreateLocationPickerMode, scope: CreateLocationScope) -> [CreatePinyinLocationGroup] {
        switch scope {
        case .domestic:
            return Self.domesticPinyinGroups
        case .international:
            return Self.internationalPinyinGroups
        }
    }

    public func allLocationNames(scope: CreateLocationScope) -> [String] {
        pinyinLocationGroups(for: .destination, scope: scope).flatMap(\.cities)
    }

    public func searchLocationNames(_ query: String, scope: CreateLocationScope) -> [String] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return [] }
        return allLocationNames(scope: scope).filter { city in
            city.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    public func locationPickerContent(for mode: CreateLocationPickerMode, scope: CreateLocationScope) -> CreateLocationPickerContent {
        CreateLocationPickerContent(
            mode: mode,
            scope: scope,
            hotLocations: hotLocationCandidates(for: mode, scope: scope),
            pinyinGroups: pinyinLocationGroups(for: mode, scope: scope)
        )
    }

    public mutating func selectLocation(_ city: String, for mode: CreateLocationPickerMode) {
        switch mode {
        case .origin:
            origin = city
        case .destination:
            destinations = [city]
        }
    }

    /// The PlanningRequest reflecting the current live selections.
    public func planningRequest() -> PlanningRequest {
        let themes = themeOptions.filter { selectedThemes.contains($0) }
        return PlanningRequest(
            origin: origin,
            destinations: destinations,
            waypoints: waypoints,
            styleTags: .init(pace: pace, pacePercent: pacePercent, themes: themes, companions: companions, budget: budget),
            freeText: freeText,
            startDate: startDate,
            endDate: endDate,
            tripDayCount: tripDayCount,
            memorySnapshot: ""
        )
    }
}

public struct CreateThemeOptionsRefreshState: Equatable, Sendable {
    private var loadingDestinationKey: String?

    public init() {}

    public mutating func beginLoadingIfNeeded(for form: CreatePlanningForm) -> Bool {
        let destinationKey = form.destinations.joined(separator: "\u{1F}")
        guard loadingDestinationKey != destinationKey else { return false }
        loadingDestinationKey = destinationKey
        return true
    }
}

/// 快速 / 深度 planning mode (#31, PRD §5). Maps to the Qwen think mode.
public enum PlanningMode: String, Codable, Equatable, CaseIterable, Sendable {
    case quick
    case deep

    public var thinkMode: ThinkMode {
        switch self {
        case .deep: .thinking
        case .quick: .nonThinking
        }
    }
}

/// #109 — user-facing planning mode presentation. Fast mode is the default
/// planning entry while deep search stays available to code/tests for later work.
public struct PlanningModePresentation: Equatable, Sendable {
    public let defaultMode: PlanningMode
    public let visibleModes: [PlanningMode]

    public init(defaultMode: PlanningMode, visibleModes: [PlanningMode]) {
        self.defaultMode = defaultMode
        self.visibleModes = visibleModes
    }

    public var showsModeSwitcher: Bool { visibleModes.count > 1 }

    public static let fastDefault = PlanningModePresentation(
        defaultMode: .quick,
        visibleModes: [.quick]
    )
}

/// Destination-driven 主题 options (#30): asks the local model for `count` themes
/// for a destination. 推荐 is NOT included here — the form pins it first.
public struct ThemeOptionGenerator: Sendable {
    public init() {}

    private static let fallback = ["自然风光", "美食探店", "历史古迹", "摄影出片", "户外徒步", "人文艺术", "温泉康养"]
    private static let banned = Set(["推荐", "适合旅行", "热门", "经典", "随便逛逛"])

    public func themes(forDestination destination: String, engine: any LLMEngine, count: Int = 7) async -> [String] {
        let request = PlanningRequest(
            origin: "",
            destinations: [destination],
            waypoints: [],
            styleTags: .init(pace: "适中", pacePercent: 50, themes: [], companions: "未指定", budget: "未指定"),
            freeText: "",
            startDate: "",
            endDate: "",
            memorySnapshot: ""
        )
        return await themes(for: request, transport: "未指定", stay: "未指定", engine: engine, count: count)
    }

    public func themes(
        for request: PlanningRequest,
        transport: String,
        stay: String,
        engine: any LLMEngine,
        count: Int = 7
    ) async -> [String] {
        let destination = request.destinations.joined(separator: "、")
        let prompt = Prompt(  /// todo: polish the prompt
            system: """
            你是旅行产品里的主题标签生成器。请基于以下上下文，为用户生成 \(count) 个可直接多选的中文旅行主题标签。
            目的地「\(destination)」
            同行方式：\(request.styleTags.companions)
            预算偏好：\(request.styleTags.budget)
            交通偏好：\(transport)
            住宿偏好：\(stay)
            节奏强度 \(request.styleTags.pacePercent)%（越接近100%越偏特种兵，越接近0%越偏休闲慢游）
            其他偏好：\(request.freeText)

            要求：
            - 标签要像真实旅行主题，可直接用于后续生成行程
            - 优先输出和目的地、玩法强相关的主题
            - 避免“推荐”“适合旅行”“热门”这类空泛标签
            - 不要重复
            - 只输出标签本身，用逗号分隔
            - 每个主题不超过6个字
            """,
            estimatedTokens: 64
        )
        let response = await engine.generate(prompt, mode: .nonThinking, tools: [])
        return Self.parseThemes(from: response.text, count: count)
    }

    /// #104 — themes plus the engine's PP/TG metrics, for the developer-mode
    /// speed readout on the create page.
    public func themesWithMetrics(
        for request: PlanningRequest,
        transport: String,
        stay: String,
        engine: any LLMEngine,
        count: Int = 7
    ) async -> (themes: [String], metrics: LLMResponseMetrics?) {
        let destination = request.destinations.joined(separator: "、")
        let prompt = Prompt(
            system: """
            你是旅行产品里的主题标签生成器。请基于以下上下文，为用户生成 \(count) 个可直接多选的中文旅行主题标签。
            目的地「\(destination)」
            同行方式：\(request.styleTags.companions)
            预算偏好：\(request.styleTags.budget)
            交通偏好：\(transport)
            住宿偏好：\(stay)
            节奏强度 \(request.styleTags.pacePercent)%（越接近100%越偏特种兵，越接近0%越偏休闲慢游）
            其他偏好：\(request.freeText)

            要求：
            - 标签要像真实旅行主题，可直接用于后续生成行程
            - 优先输出和目的地、玩法强相关的主题
            - 避免“推荐”“适合旅行”“热门”这类空泛标签
            - 不要重复
            - 只输出标签本身，用逗号分隔
            - 每个主题不超过6个字
            """,
            estimatedTokens: 64
        )
        let response = await engine.generate(prompt, mode: .nonThinking, tools: [])
        return (Self.parseThemes(from: response.text, count: count), response.metrics)
    }

    private static func parseThemes(from text: String, count: Int) -> [String] {
        let parsed = text
            .split(whereSeparator: { ",，、\n".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.count <= 6 && $0 != CreatePlanningForm.recommended && !Self.banned.contains($0) }
        var deduped: [String] = []
        var seen = Set<String>()
        for theme in parsed where seen.insert(theme).inserted {
            deduped.append(theme)
        }
        for fallback in Self.fallback where deduped.count < count && seen.insert(fallback).inserted {
            deduped.append(fallback)
        }
        let themes = deduped.isEmpty ? Self.fallback : deduped
        return Array(themes.prefix(count))
    }
}
