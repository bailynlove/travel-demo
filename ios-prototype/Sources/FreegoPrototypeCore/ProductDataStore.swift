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

public enum HomeTripPhase: String, Codable, Equatable, Sendable {
    case pendingDeparture
    case inProgress
    case finished

    public var slogan: String {
        switch self {
        case .pendingDeparture:
            "下一站在等你"
        case .inProgress:
            "正在路上"
        case .finished:
            "旅程已成章"
        }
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

public struct WatchPlanFileContent: Codable, Equatable, Sendable {
    public let fileName: String
    public let json: String
    public let markdown: String

    public init(fileName: String, json: String, markdown: String) {
        self.fileName = fileName
        self.json = json
        self.markdown = markdown
    }
}

public struct WatchRunStepContent: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let status: String

    public init(id: String, title: String, detail: String, status: String) {
        self.id = id
        self.title = title
        self.detail = detail
        self.status = status
    }
}

public struct WatchScreenContent: Codable, Equatable, Sendable {
    public let tripTitle: String
    public let summaryTitle: String
    public let summarySubtitle: String
    public let items: [WatchContentItem]
    public let planFile: WatchPlanFileContent?
    public let runSteps: [WatchRunStepContent]

    private enum CodingKeys: String, CodingKey {
        case tripTitle
        case summaryTitle
        case summarySubtitle
        case items
        case planFile
        case runSteps
    }

    public init(
        tripTitle: String,
        summaryTitle: String,
        summarySubtitle: String,
        items: [WatchContentItem],
        planFile: WatchPlanFileContent? = nil,
        runSteps: [WatchRunStepContent] = []
    ) {
        self.tripTitle = tripTitle
        self.summaryTitle = summaryTitle
        self.summarySubtitle = summarySubtitle
        self.items = items
        self.planFile = planFile
        self.runSteps = runSteps
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tripTitle = try container.decode(String.self, forKey: .tripTitle)
        summaryTitle = try container.decode(String.self, forKey: .summaryTitle)
        summarySubtitle = try container.decode(String.self, forKey: .summarySubtitle)
        items = try container.decode([WatchContentItem].self, forKey: .items)
        planFile = try container.decodeIfPresent(WatchPlanFileContent.self, forKey: .planFile)
        runSteps = try container.decodeIfPresent([WatchRunStepContent].self, forKey: .runSteps) ?? []
    }
}

public struct WatchDashboardContent: Codable, Equatable, Sendable {
    public let folders: [WatchPlanFolderContent]

    public init(folders: [WatchPlanFolderContent]) {
        self.folders = folders
    }
}

public struct WatchPlanFolderContent: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let tripID: String
    public let title: String
    public let subtitle: String
    public let statusText: String
    public let itemCount: Int
    public let highlight: String?
    public let tone: StopTone

    public init(
        id: String,
        tripID: String,
        title: String,
        subtitle: String,
        statusText: String,
        itemCount: Int,
        highlight: String?,
        tone: StopTone
    ) {
        self.id = id
        self.tripID = tripID
        self.title = title
        self.subtitle = subtitle
        self.statusText = statusText
        self.itemCount = itemCount
        self.highlight = highlight
        self.tone = tone
    }
}

public struct WatchReservationContent: Codable, Equatable, Sendable {
    public let saleStatusText: String
    public let opensAtText: String?
    public let availableDatesText: String
    public let demandText: String?
    public let bookingChannel: String?
    public let deepLink: String?

    public init(
        saleStatusText: String,
        opensAtText: String?,
        availableDatesText: String,
        demandText: String?,
        bookingChannel: String?,
        deepLink: String?
    ) {
        self.saleStatusText = saleStatusText
        self.opensAtText = opensAtText
        self.availableDatesText = availableDatesText
        self.demandText = demandText
        self.bookingChannel = bookingChannel
        self.deepLink = deepLink
    }
}

public struct WatchTrendPoint: Codable, Equatable, Sendable {
    public let timestamp: String
    public let price: Double

    public init(timestamp: String, price: Double) {
        self.timestamp = timestamp
        self.price = price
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
    public let trendPoints: [WatchTrendPoint]
    public let kind: WatchKind?
    public let provider: String?
    public let predictionText: String?
    public let reservation: WatchReservationContent?
    public let updatedAt: String?
    public let collectionMethod: PriceCollectionMethod?

    private enum CodingKeys: String, CodingKey {
        case id
        case icon
        case title
        case subtitle
        case price
        case delta
        case tag
        case tone
        case trend
        case trendPoints
        case kind
        case provider
        case predictionText
        case reservation
        case updatedAt
        case collectionMethod
    }

    public init(
        id: String,
        icon: String,
        title: String,
        subtitle: String,
        price: String,
        delta: String,
        tag: String,
        tone: StopTone,
        trend: [Double],
        trendPoints: [WatchTrendPoint] = [],
        kind: WatchKind? = nil,
        provider: String? = nil,
        predictionText: String? = nil,
        reservation: WatchReservationContent? = nil,
        updatedAt: String? = nil,
        collectionMethod: PriceCollectionMethod? = nil
    ) {
        self.id = id
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.price = price
        self.delta = delta
        self.tag = tag
        self.tone = tone
        self.trend = trend
        self.trendPoints = trendPoints
        self.kind = kind
        self.provider = provider
        self.predictionText = predictionText
        self.reservation = reservation
        self.updatedAt = updatedAt
        self.collectionMethod = collectionMethod
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.icon = try container.decode(String.self, forKey: .icon)
        self.title = try container.decode(String.self, forKey: .title)
        self.subtitle = try container.decode(String.self, forKey: .subtitle)
        self.price = try container.decode(String.self, forKey: .price)
        self.delta = try container.decode(String.self, forKey: .delta)
        self.tag = try container.decode(String.self, forKey: .tag)
        self.tone = try container.decode(StopTone.self, forKey: .tone)
        self.trend = try container.decode([Double].self, forKey: .trend)
        self.trendPoints = try container.decodeIfPresent([WatchTrendPoint].self, forKey: .trendPoints) ?? []
        self.kind = try container.decodeIfPresent(WatchKind.self, forKey: .kind)
        self.provider = try container.decodeIfPresent(String.self, forKey: .provider)
        self.predictionText = try container.decodeIfPresent(String.self, forKey: .predictionText)
        self.reservation = try container.decodeIfPresent(WatchReservationContent.self, forKey: .reservation)
        self.updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
        self.collectionMethod = try container.decodeIfPresent(PriceCollectionMethod.self, forKey: .collectionMethod)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(icon, forKey: .icon)
        try container.encode(title, forKey: .title)
        try container.encode(subtitle, forKey: .subtitle)
        try container.encode(price, forKey: .price)
        try container.encode(delta, forKey: .delta)
        try container.encode(tag, forKey: .tag)
        try container.encode(tone, forKey: .tone)
        try container.encode(trend, forKey: .trend)
        try container.encode(trendPoints, forKey: .trendPoints)
        try container.encodeIfPresent(kind, forKey: .kind)
        try container.encodeIfPresent(provider, forKey: .provider)
        try container.encodeIfPresent(predictionText, forKey: .predictionText)
        try container.encodeIfPresent(reservation, forKey: .reservation)
        try container.encodeIfPresent(updatedAt, forKey: .updatedAt)
        try container.encodeIfPresent(collectionMethod, forKey: .collectionMethod)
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
    public var generationError: String?
    public var statusText: String?
    public var planningStagesJSON: Data?
    public var failedPlanningStage: String?

    public init(
        id: Int,
        role: String,
        text: String,
        thinkingText: String,
        isThinkingCollapsed: Bool,
        firstTokenLatencyMilliseconds: Int? = nil,
        albumJSON: Data? = nil,
        generationError: String? = nil,
        statusText: String? = nil,
        planningStagesJSON: Data? = nil,
        failedPlanningStage: String? = nil
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.thinkingText = thinkingText
        self.isThinkingCollapsed = isThinkingCollapsed
        self.firstTokenLatencyMilliseconds = firstTokenLatencyMilliseconds
        self.albumJSON = albumJSON
        self.generationError = generationError
        self.statusText = statusText
        self.planningStagesJSON = planningStagesJSON
        self.failedPlanningStage = failedPlanningStage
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
public final class SDPlace {
    @Attribute(.unique) public var id: String
    public var name: String
    public var category: String
    public var payload: Data

    public init(id: String, name: String, category: String, payload: Data) {
        self.id = id
        self.name = name
        self.category = category
        self.payload = payload
    }
}

@Model
public final class SDGuideCard {
    @Attribute(.unique) public var id: String
    public var placeID: String
    public var tips: String
    public var payload: Data

    public init(id: String, placeID: String, tips: String, payload: Data) {
        self.id = id
        self.placeID = placeID
        self.tips = tips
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
        container = try ModelContainer(
            for: SDTrip.self,
            SDPlace.self,
            SDGuideCard.self,
            SDWatchItem.self,
            SDPricePoint.self,
            SDConversationSession.self,
            SDConversationMessage.self,
            configurations: config
        )
    }

    public init(container: ModelContainer) {
        self.container = container
    }

    // MARK: Trips

    public func save(_ trip: DomainTrip) throws {
        let payload = try encoder.encode(trip)
        try upsertTrip(trip, payload: payload)
        try context.save()
    }

    private func upsertTrip(_ trip: DomainTrip, payload: Data) throws {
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

    // MARK: Adopted places + guide cards

    public func savePlace(_ place: DomainPlace) throws {
        let payload = try encoder.encode(place)
        try upsertPlace(place, payload: payload)
        try context.save()
    }

    public func place(id: String) throws -> DomainPlace? {
        guard let row = try fetchPlace(id: id) else { return nil }
        return try decoder.decode(DomainPlace.self, from: row.payload)
    }

    public func allPlaces() throws -> [DomainPlace] {
        let rows = try context.fetch(FetchDescriptor<SDPlace>(sortBy: [SortDescriptor(\.id)]))
        return try rows.map { try decoder.decode(DomainPlace.self, from: $0.payload) }
    }

    public func saveGuideCard(_ card: GuideCard) throws {
        let payload = try encoder.encode(card)
        try upsertGuideCard(card, payload: payload)
        try context.save()
    }

    public func guideCards(forPlace placeID: String) throws -> [GuideCard] {
        let rows = try context.fetch(FetchDescriptor<SDGuideCard>(predicate: #Predicate { $0.placeID == placeID }))
        return try rows.sorted { $0.id < $1.id }.map { try decoder.decode(GuideCard.self, from: $0.payload) }
    }

    private func upsertPlace(_ place: DomainPlace, payload: Data) throws {
        if let existing = try fetchPlace(id: place.id) {
            existing.name = place.name
            existing.category = place.category
            existing.payload = payload
        } else {
            context.insert(SDPlace(id: place.id, name: place.name, category: place.category, payload: payload))
        }
    }

    private func upsertGuideCard(_ card: GuideCard, payload: Data) throws {
        if let existing = try fetchGuideCard(id: card.id) {
            existing.placeID = card.placeID
            existing.tips = card.tips
            existing.payload = payload
        } else {
            context.insert(SDGuideCard(id: card.id, placeID: card.placeID, tips: card.tips, payload: payload))
        }
    }

    private func fetchPlace(id: String) throws -> SDPlace? {
        var descriptor = FetchDescriptor<SDPlace>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func fetchGuideCard(id: String) throws -> SDGuideCard? {
        var descriptor = FetchDescriptor<SDGuideCard>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    // MARK: Watch items + price points

    public func saveWatchItem(_ item: DomainWatchItem, tripID: String) throws {
        var stripped = item
        stripped.pricePoints = []
        let payload = try encoder.encode(stripped)
        try upsertWatchItem(stripped, tripID: tripID, payload: payload)
        try context.save()
    }

    public func setWatchItemsActive(tripID: String, enabled: Bool) throws {
        for row in try watchRows(tripID: tripID) {
            var item = try decoder.decode(DomainWatchItem.self, from: row.payload)
            item.isActive = enabled
            item.pricePoints = []
            row.payload = try encoder.encode(item)
        }
        try context.save()
    }

    private func upsertWatchItem(_ item: DomainWatchItem, tripID: String, payload: Data) throws {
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
                    albumJSON: msg.album.flatMap { try? encoder.encode($0) },
                    generationError: msg.generationError,
                    statusText: msg.statusText,
                    planningStagesJSON: try? encoder.encode(msg.planningStages.map(\.rawValue)),
                    failedPlanningStage: msg.failedPlanningStage?.rawValue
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
                let planningStages = (msg.planningStagesJSON.flatMap { try? decoder.decode([String].self, from: $0) } ?? [])
                    .compactMap(PlanningAgentLoopStage.init(rawValue:))
                return ConversationSession.Message(
                    id: msg.id,
                    role: msg.role == "user" ? .user : .assistant,
                    text: msg.text,
                    thinkingText: msg.thinkingText,
                    isThinkingCollapsed: msg.isThinkingCollapsed,
                    firstTokenLatencyMilliseconds: msg.firstTokenLatencyMilliseconds,
                    album: album,
                    generationError: msg.generationError,
                    statusText: msg.statusText,
                    planningStages: planningStages,
                    failedPlanningStage: msg.failedPlanningStage.flatMap(PlanningAgentLoopStage.init(rawValue:))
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
        let tripPayload = try encoder.encode(output.trip)
        let watchPayloads = try output.watchItems.map { item -> (DomainWatchItem, Data) in
            var stripped = item
            stripped.pricePoints = []
            return (stripped, try encoder.encode(stripped))
        }
        let adoptedPlaces = Dictionary(
            output.trip.days.flatMap(\.stops).map { ($0.place.id, $0.place) },
            uniquingKeysWith: { first, _ in first }
        )
        .values
        .sorted { $0.id < $1.id }
        let placePayloads = try adoptedPlaces.map { ($0, try encoder.encode($0)) }
        let guidePayloads = try output.guideCards.map { ($0, try encoder.encode($0)) }

        try upsertTrip(output.trip, payload: tripPayload)
        for (place, payload) in placePayloads {
            try upsertPlace(place, payload: payload)
        }
        for (card, payload) in guidePayloads {
            try upsertGuideCard(card, payload: payload)
        }
        for (item, payload) in watchPayloads {
            try upsertWatchItem(item, tripID: output.trip.id, payload: payload)
        }
        try context.save()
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
