import Foundation
import SwiftData

public protocol ProductDataSource {
    func decode<T: Decodable>(_ type: T.Type, resource: String) throws -> T
}

public struct BundleProductDataSource: ProductDataSource {
    public let bundle: Bundle

    public init(bundle: Bundle) {
        self.bundle = bundle
    }

    public func decode<T: Decodable>(_ type: T.Type, resource: String) throws -> T {
        guard let url = bundle.url(forResource: resource, withExtension: "json") else {
            throw ProductDataStoreError.missingResource(resource)
        }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        return try decoder.decode(type, from: data)
    }
}

public enum ProductDataStoreError: Error, Equatable, Sendable {
    case missingResource(String)
}

public struct ProductDataStore: Equatable, Sendable {
    public let currentTrip: TripNowTrip
    public let home: HomeContent
    public let itineraryPlan: ItineraryPlan
    public let adjustment: TripAdjustment
    public let adjustmentMemory: [AdjustmentMemoryEvent]
    public let createCatalog: CreateFlowCatalog
    public let watch: WatchScreenContent
    public let priceChart: PriceChartData
    public let decision: DecisionAssistContent
    public let journal: JournalContent
    public let placeContentByStopID: [String: TripPlaceContent]

    public init(source: ProductDataSource) throws {
        currentTrip = try source.decode(TripNowTrip.self, resource: "trip-now-kansai")
        home = try source.decode(HomeContent.self, resource: "home")
        itineraryPlan = try source.decode(ItineraryPlan.self, resource: "itinerary-kansai-day3")
        adjustment = try source.decode(TripAdjustment.self, resource: "adjustment-preserve-fushimi-sunset")
        adjustmentMemory = try source.decode([AdjustmentMemoryEvent].self, resource: "adjustment-memory.sample")
        createCatalog = try source.decode(CreateFlowCatalog.self, resource: "create-catalog")
        watch = try source.decode(WatchScreenContent.self, resource: "watch")
        priceChart = try source.decode(PriceChartData.self, resource: "price-chart-kansai-flight")
        decision = try source.decode(DecisionAssistContent.self, resource: "decision-assist")
        journal = try source.decode(JournalContent.self, resource: "journal-day3")
        let placeContent = try source.decode([TripPlaceContent].self, resource: "place-sources")
        placeContentByStopID = Dictionary(uniqueKeysWithValues: placeContent.map { ($0.stopID, $0) })
    }

    public static let bundled: ProductDataStore = {
        do {
            return try ProductDataStore(source: BundleProductDataSource(bundle: .productData))
        } catch {
            fatalError("Failed to load bundled product data: \(error)")
        }
    }()
}

extension Bundle {
    static var productData: Bundle {
        #if SWIFT_PACKAGE
        Bundle.module
        #else
        Bundle.main
        #endif
    }
}

public struct HomeContent: Codable, Equatable, Sendable {
    public let dateWeatherText: String
    public let greeting: String
    /// #99 — nil when there is no real upcoming trip, so the 即将出发 section is
    /// hidden instead of falling back to a bundled mock card.
    public let upcoming: HomeUpcomingTripCard?
    public let tripCountText: String
    public let trips: [HomeTripSummary]

    public init(dateWeatherText: String, greeting: String, upcoming: HomeUpcomingTripCard?, tripCountText: String, trips: [HomeTripSummary]) {
        self.dateWeatherText = dateWeatherText
        self.greeting = greeting
        self.upcoming = upcoming
        self.tripCountText = tripCountText
        self.trips = trips
    }
}

public struct HomeUpcomingTripCard: Codable, Equatable, Sendable {
    public let title: String
    public let subtitle: String
    public let badgeTitle: String
    public let countdownNumber: String
    public let countdownUnit: String
    public let watchTitle: String
    public let watchSubtitle: String
    public let themeColorToken: TripAlbumThemeColorToken

    public init(title: String, subtitle: String, badgeTitle: String, countdownNumber: String, countdownUnit: String, watchTitle: String, watchSubtitle: String, themeColorToken: TripAlbumThemeColorToken) {
        self.title = title
        self.subtitle = subtitle
        self.badgeTitle = badgeTitle
        self.countdownNumber = countdownNumber
        self.countdownUnit = countdownUnit
        self.watchTitle = watchTitle
        self.watchSubtitle = watchSubtitle
        self.themeColorToken = themeColorToken
    }
}

public struct HomeTripSummary: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let note: String
    public let badge: String
    public let tone: StopTone
    public let badgeTone: StopTone

    public init(id: String, title: String, subtitle: String, note: String, badge: String, tone: StopTone, badgeTone: StopTone) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.note = note
        self.badge = badge
        self.tone = tone
        self.badgeTone = badgeTone
    }
}

public struct CreateFlowCatalog: Codable, Equatable, Sendable {
    public let themes: [String]
    public let activeThemes: [String]
    public let transport: [CatalogOption]
    public let selectedTransport: String
    public let stay: [CatalogOption]
    public let selectedStay: String
    public let planningRequest: PlanningRequest

    public init(themes: [String], activeThemes: [String], transport: [CatalogOption], selectedTransport: String, stay: [CatalogOption], selectedStay: String, planningRequest: PlanningRequest) {
        self.themes = themes
        self.activeThemes = activeThemes
        self.transport = transport
        self.selectedTransport = selectedTransport
        self.stay = stay
        self.selectedStay = selectedStay
        self.planningRequest = planningRequest
    }
}

public struct CatalogOption: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let systemImage: String

    public init(id: String, title: String, systemImage: String) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
    }
}

public struct WatchScreenContent: Codable, Equatable, Sendable {
    public let tripTitle: String
    public let summaryTitle: String
    public let summarySubtitle: String
    public let items: [WatchContentItem]

    public init(tripTitle: String, summaryTitle: String, summarySubtitle: String, items: [WatchContentItem]) {
        self.tripTitle = tripTitle
        self.summaryTitle = summaryTitle
        self.summarySubtitle = summarySubtitle
        self.items = items
    }
}

public struct WatchContentItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let icon: String
    public let title: String
    public let subtitle: String
    public let price: String
    public let delta: String
    public let tag: String
    public let tone: StopTone
    public let trend: [Double]

    public init(id: String, icon: String, title: String, subtitle: String, price: String, delta: String, tag: String, tone: StopTone, trend: [Double]) {
        self.id = id
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.price = price
        self.delta = delta
        self.tag = tag
        self.tone = tone
        self.trend = trend
    }
}

public struct PriceChartData: Codable, Equatable, Sendable {
    public let history: [Double]
    public let prediction: [Double]

    public init(history: [Double], prediction: [Double]) {
        self.history = history
        self.prediction = prediction
    }
}

public struct TripPlaceContent: Codable, Equatable, Sendable {
    public let stopID: String
    public let description: String
    public let sources: [TripPlaceSource]

    public init(stopID: String, description: String, sources: [TripPlaceSource]) {
        self.stopID = stopID
        self.description = description
        self.sources = sources
    }
}

public struct DecisionAssistContent: Codable, Equatable, Sendable {
    public let title: String
    public let subtitle: String
    public let modeLabel: String
    public let questionTitle: String
    public let question: String
    public let options: [DecisionOptionData]
    public let disclaimer: String

    public init(title: String, subtitle: String, modeLabel: String, questionTitle: String, question: String, options: [DecisionOptionData], disclaimer: String) {
        self.title = title
        self.subtitle = subtitle
        self.modeLabel = modeLabel
        self.questionTitle = questionTitle
        self.question = question
        self.options = options
        self.disclaimer = disclaimer
    }
}

public struct DecisionOptionData: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let recommended: Bool
    public let title: String
    public let saving: String
    public let points: [DecisionPoint]

    public init(id: String, recommended: Bool, title: String, saving: String, points: [DecisionPoint]) {
        self.id = id
        self.recommended = recommended
        self.title = title
        self.saving = saving
        self.points = points
    }
}

public struct DecisionPoint: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let systemImage: String
    public let text: String
    public let isPositive: Bool

    public init(id: String, systemImage: String, text: String, isPositive: Bool) {
        self.id = id
        self.systemImage = systemImage
        self.text = text
        self.isPositive = isPositive
    }
}

public struct JournalContent: Codable, Equatable, Sendable {
    public let title: String
    public let subtitle: String
    public let progressText: String
    public let stops: [JournalStopData]

    public init(title: String, subtitle: String, progressText: String, stops: [JournalStopData]) {
        self.title = title
        self.subtitle = subtitle
        self.progressText = progressText
        self.stops = stops
    }
}

public struct JournalStopData: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let time: String
    public let tone: StopTone
    public let done: Bool
    public let open: Bool
    public let note: String?
    public let photoTones: [StopTone]

    public init(id: String, name: String, time: String, tone: StopTone, done: Bool, open: Bool, note: String? = nil, photoTones: [StopTone] = []) {
        self.id = id
        self.name = name
        self.time = time
        self.tone = tone
        self.done = done
        self.open = open
        self.note = note
        self.photoTones = photoTones
    }
}


// SwiftData persistence adapter (ADR-0001: SwiftData is the UI truth source).
// The testable domain logic stays in ProductV1DomainStore / DomainTrip; this
// layer round-trips those structs through SwiftData and projects to view models.
// Queryable scalar fields back the home/list UI; a Codable payload guarantees a
// faithful projection of the full day/stop graph.

@Model
public final class SDConversationSession {
    @Attribute(.unique) public var id: UUID
    public var mode: String
    public var updatedAt: Date
    @Relationship(deleteRule: .cascade)
    public var messages: [SDConversationMessage]

    public init(id: UUID, mode: String, updatedAt: Date, messages: [SDConversationMessage] = []) {
        self.id = id
        self.mode = mode
        self.updatedAt = updatedAt
        self.messages = messages
    }
}

@Model
public final class SDConversationMessage {
    public var id: Int
    public var role: String
    public var text: String
    public var thinkingText: String
    public var isThinkingCollapsed: Bool
    public var firstTokenLatencyMilliseconds: Int?
    public var albumJSON: Data?

    public init(
        id: Int,
        role: String,
        text: String,
        thinkingText: String,
        isThinkingCollapsed: Bool,
        firstTokenLatencyMilliseconds: Int? = nil,
        albumJSON: Data? = nil
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.thinkingText = thinkingText
        self.isThinkingCollapsed = isThinkingCollapsed
        self.firstTokenLatencyMilliseconds = firstTokenLatencyMilliseconds
        self.albumJSON = albumJSON
    }
}

@Model
public final class SDTrip {
    @Attribute(.unique) public var id: String
    public var title: String
    public var subtitle: String
    public var status: String
    public var startDate: String
    public var endDate: String
    public var payload: Data

    public init(id: String, title: String, subtitle: String, status: String, startDate: String, endDate: String, payload: Data) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.status = status
        self.startDate = startDate
        self.endDate = endDate
        self.payload = payload
    }
}

@Model
public final class SDWatchItem {
    @Attribute(.unique) public var id: String
    public var tripID: String
    public var kind: String
    public var title: String
    public var targetPriceCents: Int?
    public var currentPriceCents: Int?
    public var payload: Data
    @Relationship(deleteRule: .cascade, inverse: \SDPricePoint.watch) public var pricePoints: [SDPricePoint]

    public init(id: String, tripID: String, kind: String, title: String, targetPriceCents: Int?, currentPriceCents: Int?, payload: Data) {
        self.id = id
        self.tripID = tripID
        self.kind = kind
        self.title = title
        self.targetPriceCents = targetPriceCents
        self.currentPriceCents = currentPriceCents
        self.payload = payload
        self.pricePoints = []
    }
}

@Model
public final class SDPricePoint {
    public var id: String
    public var watchItemID: String
    public var timestamp: String
    public var priceCents: Int
    public var source: String
    public var watch: SDWatchItem?

    public init(id: String, watchItemID: String, timestamp: String, priceCents: Int, source: String) {
        self.id = id
        self.watchItemID = watchItemID
        self.timestamp = timestamp
        self.priceCents = priceCents
        self.source = source
    }
}

@MainActor
public final class SwiftDataTripRepository {
    public let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(inMemory: Bool = false) throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        container = try ModelContainer(for: SDTrip.self, SDWatchItem.self, SDPricePoint.self, SDConversationSession.self, SDConversationMessage.self, configurations: config)
    }

    public init(container: ModelContainer) {
        self.container = container
    }

    // MARK: Trips

    public func save(_ trip: DomainTrip) throws {
        let payload = try encoder.encode(trip)
        if let existing = try fetchTrip(id: trip.id) {
            existing.title = trip.title
            existing.subtitle = trip.subtitle
            existing.status = trip.status.rawValue
            existing.startDate = trip.startDate
            existing.endDate = trip.endDate
            existing.payload = payload
        } else {
            context.insert(SDTrip(
                id: trip.id, title: trip.title, subtitle: trip.subtitle,
                status: trip.status.rawValue, startDate: trip.startDate, endDate: trip.endDate,
                payload: payload
            ))
        }
        try context.save()
    }

    public func loadTrip(id: String) throws -> DomainTrip? {
        guard let row = try fetchTrip(id: id) else { return nil }
        return try decoder.decode(DomainTrip.self, from: row.payload)
    }

    public func deleteTrip(id: String) throws {
        if let trip = try fetchTrip(id: id) {
            context.delete(trip)
        }
        for watch in try watchRows(tripID: id) {
            context.delete(watch)
        }
        try context.save()
    }

    public func allTrips() throws -> [DomainTrip] {
        let rows = try context.fetch(FetchDescriptor<SDTrip>(sortBy: [SortDescriptor(\.startDate)]))
        return try rows.map { try decoder.decode(DomainTrip.self, from: $0.payload) }
    }

    public func tripNowProjection(id: String, albumThemeColorToken: TripAlbumThemeColorToken) throws -> TripNowTrip? {
        try loadTrip(id: id)?.tripNowProjection(albumThemeColorToken: albumThemeColorToken)
    }

    private func fetchTrip(id: String) throws -> SDTrip? {
        var descriptor = FetchDescriptor<SDTrip>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    // MARK: Watch items + price points

    public func saveWatchItem(_ item: DomainWatchItem, tripID: String) throws {
        var stripped = item
        stripped.pricePoints = []
        let payload = try encoder.encode(stripped)
        if let existing = try fetchWatch(id: item.id) {
            existing.tripID = tripID
            existing.kind = item.kind.rawValue
            existing.title = item.title
            existing.targetPriceCents = item.targetPriceCents
            existing.currentPriceCents = item.currentPriceCents
            existing.payload = payload
        } else {
            context.insert(SDWatchItem(
                id: item.id, tripID: tripID, kind: item.kind.rawValue, title: item.title,
                targetPriceCents: item.targetPriceCents, currentPriceCents: item.currentPriceCents,
                payload: payload
            ))
        }
        try context.save()
    }

    public func appendPricePoint(_ point: PricePoint) throws {
        guard let watch = try fetchWatch(id: point.watchItemID) else { return }
        let row = SDPricePoint(id: point.id, watchItemID: point.watchItemID, timestamp: point.timestamp, priceCents: point.priceCents, source: point.source)
        row.watch = watch
        watch.pricePoints.append(row)
        watch.currentPriceCents = point.priceCents
        try context.save()
    }

    public func watchItems(tripID: String) throws -> [DomainWatchItem] {
        let rows = try watchRows(tripID: tripID)
        return try rows.sorted { $0.id < $1.id }.map { row in
            var item = try decoder.decode(DomainWatchItem.self, from: row.payload)
            item.currentPriceCents = row.currentPriceCents
            item.pricePoints = row.pricePoints
                .sorted { $0.timestamp < $1.timestamp }
                .map { PricePoint(id: $0.id, watchItemID: $0.watchItemID, timestamp: $0.timestamp, priceCents: $0.priceCents, source: $0.source) }
            return item
        }
    }

    private func watchRows(tripID: String) throws -> [SDWatchItem] {
        try context.fetch(FetchDescriptor<SDWatchItem>(predicate: #Predicate { $0.tripID == tripID }))
    }

    private func fetchWatch(id: String) throws -> SDWatchItem? {
        var descriptor = FetchDescriptor<SDWatchItem>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    // MARK: Conversation sessions

    public func saveConversationSessions(_ sessions: [ConversationSession]) throws {
        // Remove all existing sessions first
        let existing = try context.fetch(FetchDescriptor<SDConversationSession>())
        for row in existing {
            context.delete(row)
        }
        for session in sessions {
            let messages = session.messages.map { msg in
                SDConversationMessage(
                    id: msg.id,
                    role: msg.role == .user ? "user" : "assistant",
                    text: msg.text,
                    thinkingText: msg.thinkingText,
                    isThinkingCollapsed: msg.isThinkingCollapsed,
                    firstTokenLatencyMilliseconds: msg.firstTokenLatencyMilliseconds,
                    albumJSON: msg.album.flatMap { try? encoder.encode($0) }
                )
            }
            let row = SDConversationSession(
                id: session.id,
                mode: session.mode.rawValue,
                updatedAt: session.updatedAt,
                messages: messages
            )
            context.insert(row)
        }
        try context.save()
    }

    public func loadConversationSessions(engine: any LLMEngine) throws -> [ConversationSession] {
        let rows = try context.fetch(FetchDescriptor<SDConversationSession>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))
        return rows.map { row in
            let messages = row.messages.sorted { $0.id < $1.id }.map { msg -> ConversationSession.Message in
                let album: TravelPlanAlbum? = msg.albumJSON.flatMap { try? decoder.decode(TravelPlanAlbum.self, from: $0) }
                return ConversationSession.Message(
                    id: msg.id,
                    role: msg.role == "user" ? .user : .assistant,
                    text: msg.text,
                    thinkingText: msg.thinkingText,
                    isThinkingCollapsed: msg.isThinkingCollapsed,
                    firstTokenLatencyMilliseconds: msg.firstTokenLatencyMilliseconds,
                    album: album
                )
            }
            let session = ConversationSession(
                id: row.id,
                engine: engine,
                messages: messages,
                mode: PlanningMode(rawValue: row.mode) ?? .quick
            )
            return session
        }
    }

    // MARK: Ingestion

    /// Ingests a full planning output (trip + watch items) in one transaction.
    public func ingest(_ output: ProductV1PlanningOutput) throws {
        try save(output.trip)
        for item in output.watchItems {
            try saveWatchItem(item, tripID: output.trip.id)
        }
    }
}


/// On-device model tier (PRD §6.5). Picked by device memory; SME2 (A17 Pro+)
/// is enabled where available, otherwise the runtime falls back to i8mm.
public enum ModelTier: String, Codable, Equatable, Sendable, CaseIterable {
    case qwen4B
    case qwen2B
    case qwen0_8B

    /// Resolves the model directory name (matches the exported folder).
    public var directoryName: String {
        switch self {
        case .qwen4B: "Qwen3-5-4B"
        case .qwen2B: "Qwen3-5-2B"
        case .qwen0_8B: "Qwen3-5-0_8B"
        }
    }

    public static func select(memoryGB: Int) -> ModelTier {
        switch memoryGB {
        case 8...: .qwen4B
        case 6..<8: .qwen2B
        default: .qwen0_8B
        }
    }
}

/// Resolves a tier's model directory under a base location and checks whether the
/// weights are actually present (so the app knows to download vs load). #23.
public struct ModelLocator: Sendable {
    public let baseDirectory: URL

    public init(baseDirectory: URL) {
        self.baseDirectory = baseDirectory
    }

    public func directory(for tier: ModelTier) -> URL {
        baseDirectory.appendingPathComponent(tier.directoryName, isDirectory: true)
    }

    public func configPath(for tier: ModelTier) -> URL {
        directory(for: tier).appendingPathComponent("config.json")
    }

    public func isPresent(_ tier: ModelTier) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: configPath(for: tier).path)
            && fm.fileExists(atPath: directory(for: tier).appendingPathComponent("llm.mnn").path)
    }

    /// Resolves a bundled model config under either:
    /// 1) a nested folder reference: `<Resources>/<Tier>/config.json`
    /// 2) a flattened synced-resource copy: `<Resources>/config.json`
    /// The latter matches the current Xcode build output for the model folder.
    public static func bundledConfigPath(for tier: ModelTier, resourceRoot: URL) -> URL? {
        let fm = FileManager.default

        let nestedLocator = ModelLocator(baseDirectory: resourceRoot)
        let nestedConfig = nestedLocator.configPath(for: tier)
        if fm.fileExists(atPath: nestedConfig.path) {
            return nestedConfig
        }

        // Only fall back to a flat resource copy when the bundle appears to
        // contain exactly one exported model. Once multiple model references are
        // present (e.g. 2B + 4B), a flat copy is ambiguous and may silently load
        // the wrong tier.
        let knownModelDirectories = ModelTier.allCases
            .map { resourceRoot.appendingPathComponent($0.directoryName, isDirectory: true) }
            .filter { fm.fileExists(atPath: $0.path) }
        if !knownModelDirectories.isEmpty {
            return nil
        }

        let flatConfig = resourceRoot.appendingPathComponent("config.json")
        let flatWeights = resourceRoot.appendingPathComponent("llm.mnn")
        if fm.fileExists(atPath: flatConfig.path), fm.fileExists(atPath: flatWeights.path) {
            return flatConfig
        }

        return nil
    }

    public static func bundledConfigPath(for tier: ModelTier, in bundle: Bundle = .main) -> URL? {
        guard let root = bundle.resourceURL else { return nil }
        return bundledConfigPath(for: tier, resourceRoot: root)
    }
}
