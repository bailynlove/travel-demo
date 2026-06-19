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
        var items: [DomainWatchItem] = [
            .init(
                id: "flight-\(trip.origin)-\(trip.destinations.first ?? "destination")",
                kind: .flight,
                title: "\(trip.origin) → \(trip.destinations.first ?? "目的地")",
                targetPriceCents: 45_000,
                currentPriceCents: 43_800,
                providerRef: .init(provider: "fliggy", externalID: "\(trip.origin)-\(trip.destinations.first ?? "destination")-\(trip.startDate)"),
                isActive: true
            )
        ]

        if let lodging = trip.days.flatMap(\.stops).first(where: { $0.kind == .lodging }) {
            items.append(.init(
                id: "lodging-\(lodging.place.id)",
                kind: .lodging,
                title: lodging.place.name,
                targetPriceCents: 180_000,
                currentPriceCents: 186_000,
                providerRef: .init(provider: "meituan", externalID: lodging.place.id),
                isActive: true
            ))
        }

        if let ticket = trip.days.flatMap(\.stops).first(where: { $0.budgetCents != nil && $0.kind == .attraction }) {
            items.append(.init(
                id: "ticket-\(ticket.place.id)",
                kind: .ticket,
                title: "\(ticket.place.name)门票",
                targetPriceCents: ticket.budgetCents,
                currentPriceCents: ticket.budgetCents,
                providerRef: .init(provider: "meituan", externalID: ticket.place.id),
                isActive: true
            ))
        }

        return items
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
        let watchItems = WatchItemExtractor.extract(from: trip)
        return ProductV1PlanningOutput(
            trip: trip,
            guideCards: guideCards,
            watchItems: watchItems,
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
                            isWatched: stop.budgetCents != nil,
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

    public init(id: String, watchItemID: String, timestamp: String, priceCents: Int, source: String) {
        self.id = id
        self.watchItemID = watchItemID
        self.timestamp = timestamp
        self.priceCents = priceCents
        self.source = source
    }
}

/// History layer (episodic). Real product mirrors this into SQLite FTS5; the
/// in-memory substring search here is the same observable behaviour. See ADR-0003.
public struct HistoryEvent: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Equatable, Sendable {
        case planDiff
        case checkIn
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
@MainActor
@Observable
public final class ProductStore {
    public private(set) var trips: [DomainTrip] = []
    public private(set) var currentTripID: String?
    public private(set) var currentProjection: TripNowTrip

    private let repository: SwiftDataTripRepository
    private let albumToken: TripAlbumThemeColorToken
    private let fallbackProjection: TripNowTrip

    public init(
        repository: SwiftDataTripRepository,
        fallback: TripNowTrip = .kansai,
        albumToken: TripAlbumThemeColorToken = .kansaiEarlySummerCover,
        seedOnEmpty: Bool = true
    ) {
        self.repository = repository
        self.currentProjection = fallback
        self.fallbackProjection = fallback
        self.albumToken = albumToken
        refresh()
        if seedOnEmpty, trips.isEmpty {
            generate(from: ProductStore.defaultRequest)
        }
    }

    public func refresh() {
        trips = (try? repository.allTrips()) ?? []
        if currentTripID == nil || !trips.contains(where: { $0.id == currentTripID }) {
            currentTripID = trips.first?.id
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
        try? repository.ingest(output)
        currentTripID = output.trip.id
        refresh()
        return currentProjection
    }

    /// Engine-driven 生成行程 (#25): runs the deep-research workflow through the
    /// on-device model, then persists. Per #101 a parse failure is NOT persisted —
    /// the store is left untouched and the current projection is returned.
    @discardableResult
    public func generate(from request: PlanningRequest, using engine: any LLMEngine, mode: PlanningMode = .deep) async -> TripNowTrip {
        let outcome = await DeepResearchPlanner().plan(request: request, engine: engine, mode: mode)
        if case .success(let output) = outcome {
            return ingest(output)
        }
        return currentProjection
    }

    @discardableResult
    public func ingest(_ output: ProductV1PlanningOutput) -> TripNowTrip {
        try? repository.ingest(output)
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
            greeting: fallback.greeting,
            upcoming: upcoming,
            tripCountText: "全部 \(trips.count)",
            trips: tripSummaries(limit: limit)
        )
    }

    public func tripSummaries(limit: Int? = nil) -> [HomeTripSummary] {
        let source = if let limit {
            Array(trips.prefix(max(0, limit)))
        } else {
            trips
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
    /// Planning path output ceiling: ~10x the default, so album JSON / multi-day
    /// plans aren't truncated mid-stream and fall back to template data (#101).
    public static let deepOutputLimit = baseOutputLimit * 10
}

/// Why a planning turn did not yield a model-driven album (#101). The planner
/// never silently substitutes the deterministic template trip for a failed parse;
/// it surfaces one of these reasons so the conversation can show a retry state.
public enum PlanningParseFailureReason: String, Equatable, Sendable {
    /// No ```json album block in the model output at all.
    case noAlbumFence
    /// A ```json marker opened but the fence never closed.
    case incompleteFence
    /// A closed fence wrapped JSON that could not decode.
    case truncatedJSON
    /// The album decoded but lacks the fields needed for a real plan (e.g. no days).
    case incompleteAlbum

    public var displayMessage: String {
        switch self {
        case .noAlbumFence: "模型未返回结构化规划专辑。"
        case .incompleteFence: "模型返回的规划专辑格式不完整。"
        case .truncatedJSON: "模型输出被截断，规划专辑解析失败。"
        case .incompleteAlbum: "模型返回的规划专辑缺少必要内容。"
        }
    }
}

/// The outcome of a planning turn (#101). Only `.success` carries an output to
/// persist; `.parseFailure` keeps the model's raw text for the conversation and
/// forbids saving a fixed-template album as the result.
public enum PlanningOutcome: Equatable, Sendable {
    case success(ProductV1PlanningOutput)
    case parseFailure(rawResearch: String, reason: PlanningParseFailureReason)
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
                let prompt = Prompt(
                    system: "\(skill.systemPromptTemplate)\nstep=\(step)\ninput=\(summary)",
                    estimatedTokens: 64,
                    maxOutputTokens: PlanningTokenBudget.deepOutputLimit
                )
                let isLast = index == steps.count - 1
                let response = await engine.generate(prompt, mode: thinkMode, tools: tools, onToken: isLast ? onToken : nil)
                responses.append(response.text)
            }
            research = responses.last ?? ""
        case .quick:
            // One non-thinking pass over the deterministic skeleton.
            research = await engine.generate(
                Prompt(system: "快速规划要点：\(summary)", estimatedTokens: 48, maxOutputTokens: PlanningTokenBudget.deepOutputLimit),
                mode: .nonThinking, tools: [], onToken: onToken
            ).text
        }

        return Self.outcome(from: research, request: request)
    }

    /// Classifies the model's research text into a success (model-driven album)
    /// or an explicit parse failure. Never returns a fixed-template fallback (#101).
    static func outcome(from research: String, request: PlanningRequest) -> PlanningOutcome {
        let album = AssistantReplyParser.parse(research).album
        if let album, !album.trip.days.isEmpty, !album.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .success(album.planningOutput(request: request))
        }
        if album != nil {
            return .parseFailure(rawResearch: research, reason: .incompleteAlbum)
        }

        let hasMarker = research.contains("```json")
        // A closed fence leaves at least three "```"-delimited segments.
        let hasClosedFence = research.components(separatedBy: "```").count >= 3
        if hasMarker, hasClosedFence {
            return .parseFailure(rawResearch: research, reason: .truncatedJSON)
        }
        if hasMarker {
            return .parseFailure(rawResearch: research, reason: .incompleteFence)
        }
        return .parseFailure(rawResearch: research, reason: .noAlbumFence)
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
public enum PlanningMode: String, Codable, Equatable, Sendable {
    case quick
    case deep

    public var thinkMode: ThinkMode {
        switch self {
        case .deep: .thinking
        case .quick: .nonThinking
        }
    }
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
        let parsed = response.text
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
