import Foundation

public struct ProductV1DomainStore: Codable, Equatable, Sendable {
    private var watchItemsByID: [String: DomainWatchItem]
    private var placesByID: [String: DomainPlace]
    private var tripsByID: [String: DomainTrip]
    private var guideCardsByID: [String: GuideCard]
    private var pricePointsByWatchID: [String: [PricePoint]]
    private var availabilityPointsByWatchID: [String: [AvailabilityPoint]]
    private var dataAvailabilityByWatchID: [String: PriceDataAvailability]
    public private(set) var auditEvents: [AuditEvent]

    public init(
        watchItems: [DomainWatchItem] = [],
        places: [DomainPlace] = [],
        trips: [DomainTrip] = [],
        guideCards: [GuideCard] = [],
        auditEvents: [AuditEvent] = []
    ) {
        self.watchItemsByID = Dictionary(uniqueKeysWithValues: watchItems.map { ($0.id, $0) })
        self.placesByID = Dictionary(uniqueKeysWithValues: places.map { ($0.id, $0) })
        self.tripsByID = Dictionary(uniqueKeysWithValues: trips.map { ($0.id, $0) })
        self.guideCardsByID = Dictionary(uniqueKeysWithValues: guideCards.map { ($0.id, $0) })
        self.pricePointsByWatchID = [:]
        self.availabilityPointsByWatchID = [:]
        self.dataAvailabilityByWatchID = [:]
        self.auditEvents = auditEvents
    }

    public var watchItems: [DomainWatchItem] {
        watchItemsByID.values.sorted { $0.id < $1.id }
    }

    public func watchItem(id: String) -> DomainWatchItem? {
        watchItemsByID[id]
    }

    public mutating func upsertWatchItem(_ item: DomainWatchItem) {
        watchItemsByID[item.id] = item
    }

    // MARK: Places

    public var places: [DomainPlace] {
        placesByID.values.sorted { $0.id < $1.id }
    }

    public func place(id: String) -> DomainPlace? {
        placesByID[id]
    }

    public mutating func upsertPlace(_ place: DomainPlace) {
        placesByID[place.id] = place
    }

    // MARK: Trips

    public var trips: [DomainTrip] {
        tripsByID.values.sorted { $0.id < $1.id }
    }

    public func trip(id: String) -> DomainTrip? {
        tripsByID[id]
    }

    public mutating func upsertTrip(_ trip: DomainTrip) {
        tripsByID[trip.id] = trip
    }

    public mutating func removeTrip(id: String) {
        tripsByID[id] = nil
    }

    // MARK: Guide cards

    public func guideCards(forPlace placeID: String) -> [GuideCard] {
        guideCardsByID.values.filter { $0.placeID == placeID }.sorted { $0.id < $1.id }
    }

    public mutating func writeGuideCard(_ card: GuideCard) {
        guideCardsByID[card.id] = card
    }

    // MARK: Price points (cascade with watch item)

    public func pricePoints(forWatch watchItemID: String) -> [PricePoint] {
        pricePointsByWatchID[watchItemID] ?? []
    }

    public mutating func appendPricePoint(_ point: PricePoint) {
        pricePointsByWatchID[point.watchItemID, default: []].append(point)
        if var item = watchItemsByID[point.watchItemID] {
            item.currentPriceCents = point.priceCents
            watchItemsByID[point.watchItemID] = item
        }
    }

    public mutating func removeWatchItem(id: String) {
        watchItemsByID[id] = nil
        pricePointsByWatchID[id] = nil
        availabilityPointsByWatchID[id] = nil
        dataAvailabilityByWatchID[id] = nil
    }

    public func availabilityPoints(forWatch watchItemID: String) -> [AvailabilityPoint] {
        availabilityPointsByWatchID[watchItemID] ?? []
    }

    public mutating func appendAvailabilityPoint(_ point: AvailabilityPoint) {
        availabilityPointsByWatchID[point.watchItemID, default: []].append(point)
    }

    public func priceDataAvailability(forWatch watchItemID: String) -> PriceDataAvailability? {
        dataAvailabilityByWatchID[watchItemID]
    }

    public mutating func upsertPriceDataAvailability(_ availability: PriceDataAvailability) {
        dataAvailabilityByWatchID[availability.watchItemID] = availability
    }

    public mutating func writePrediction(_ prediction: PricePrediction, watchItemID: String) -> PredictionValidationResult {
        let result = PredictionGuard.validate(prediction)
        switch result {
        case .success:
            guard var item = watchItemsByID[watchItemID] else {
                appendAudit(toolName: "writePrediction", success: false, message: "watchItemNotFound")
                return .failure(.missingRange)
            }
            item.prediction = prediction
            watchItemsByID[watchItemID] = item
            appendAudit(toolName: "writePrediction", success: true, message: "predictionWritten")
        case .failure(let error):
            appendAudit(toolName: "writePrediction", success: false, message: "predictionGuard:\(error.description)")
        }
        return result
    }

    public mutating func appendAudit(toolName: String, success: Bool, message: String) {
        auditEvents.append(.init(id: "\(auditEvents.count + 1)", toolName: toolName, success: success, message: message))
    }

    // MARK: History layer (episodic)

    public private(set) var historyEvents: [HistoryEvent] = []

    @discardableResult
    public mutating func recordPlanDiff(tripID: String, from: String, to: String, timestamp: String) -> HistoryEvent {
        appendHistory(kind: .planDiff, tripID: tripID, refID: nil, text: "把「\(from)」改为「\(to)」", timestamp: timestamp)
    }

    @discardableResult
    public mutating func recordCheckIn(stopID: String, note: String, timestamp: String) -> HistoryEvent {
        appendHistory(kind: .checkIn, tripID: nil, refID: stopID, text: note, timestamp: timestamp)
    }

    @discardableResult
    public mutating func recordBookingAction(
        tripID: String,
        watchItemID: String,
        title: String,
        followedRecommendation: Bool,
        actualPriceCents: Int?,
        timestamp: String
    ) -> HistoryEvent {
        let adoption = followedRecommendation ? "采纳建议" : "未采纳建议"
        let price = actualPriceCents.map { "实际成交价 ¥\($0 / 100)" } ?? "实际成交价未记录"
        return appendHistory(
            kind: .watchBooking,
            tripID: tripID,
            refID: watchItemID,
            text: "\(title)：\(adoption)，\(price)",
            timestamp: timestamp
        )
    }

    public func searchHistory(_ query: String) -> [HistoryEvent] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return historyEvents.filter { $0.text.localizedCaseInsensitiveContains(trimmed) }
    }

    private mutating func appendHistory(kind: HistoryEvent.Kind, tripID: String?, refID: String?, text: String, timestamp: String) -> HistoryEvent {
        let event = HistoryEvent(id: "h\(historyEvents.count + 1)", kind: kind, tripID: tripID, refID: refID, text: text, timestamp: timestamp)
        historyEvents.append(event)
        return event
    }
}

extension PredictionValidationError {
    public var description: String {
        switch self {
        case .missingRange:
            "missingRange"
        case .missingBuyWindow:
            "missingBuyWindow"
        case .missingConfidence:
            "missingConfidence"
        case .missingDisclaimer:
            "missingDisclaimer"
        case .bannedClaim(let claim):
            "bannedClaim(\(claim))"
        }
    }
}

public enum ToolExecutionResult: Codable, Equatable, Sendable {
    case success(String)
    case failure(String)
}

public enum ToolRouterError: Error, Equatable, Sendable {
    case invalidJSON
    case unsupportedTool(String)
}
