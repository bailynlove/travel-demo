import Foundation

public enum Confidence: String, Codable, Equatable, Sendable {
    case low
    case medium
    case high
}

public struct SourceRef: Codable, Equatable, Sendable {
    public let provider: String
    public let externalID: String
    public let kind: String?
    public let query: [String: String]?

    public init(provider: String, externalID: String, kind: String? = nil, query: [String: String]? = nil) {
        self.provider = provider
        self.externalID = externalID
        self.kind = kind
        self.query = query
    }
}

public struct StyleTags: Codable, Equatable, Sendable {
    public let pace: String
    public let pacePercent: Int
    public let themes: [String]
    public let companions: String
    public let budget: String

    public init(pace: String, pacePercent: Int? = nil, themes: [String], companions: String, budget: String) {
        self.pace = pace
        self.pacePercent = pacePercent ?? Self.defaultPercent(for: pace)
        self.themes = themes
        self.companions = companions
        self.budget = budget
    }

    public static func descriptor(for pacePercent: Int) -> String {
        switch pacePercent {
        case ..<34: "休闲"
        case 34..<67: "适中"
        default: "特种兵"
        }
    }

    public static func defaultPercent(for pace: String) -> Int {
        switch pace {
        case "休闲", "慢游": 0
        case "适中", "均衡": 50
        case "特种兵", "紧凑": 100
        default: 50
        }
    }

    enum CodingKeys: String, CodingKey {
        case pace
        case pacePercent
        case themes
        case companions
        case budget
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let pace = try container.decode(String.self, forKey: .pace)
        let pacePercent = try container.decodeIfPresent(Int.self, forKey: .pacePercent)
        let themes = try container.decode([String].self, forKey: .themes)
        let companions = try container.decode(String.self, forKey: .companions)
        let budget = try container.decode(String.self, forKey: .budget)
        self.init(pace: pace, pacePercent: pacePercent, themes: themes, companions: companions, budget: budget)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(pace, forKey: .pace)
        try container.encode(pacePercent, forKey: .pacePercent)
        try container.encode(themes, forKey: .themes)
        try container.encode(companions, forKey: .companions)
        try container.encode(budget, forKey: .budget)
    }
}

public struct PlanningRequest: Codable, Equatable, Sendable {
    public let origin: String
    public let destinations: [String]
    public let waypoints: [String]
    public let styleTags: StyleTags
    public let freeText: String
    public let startDate: String
    public let endDate: String
    public let tripDayCount: Int
    public let memorySnapshot: String

    public init(
        origin: String,
        destinations: [String],
        waypoints: [String],
        styleTags: StyleTags,
        freeText: String,
        startDate: String,
        endDate: String,
        tripDayCount: Int = 2,
        memorySnapshot: String
    ) {
        self.origin = origin
        self.destinations = destinations
        self.waypoints = waypoints
        self.styleTags = styleTags
        self.freeText = freeText
        self.startDate = startDate
        self.endDate = endDate
        self.tripDayCount = max(1, tripDayCount)
        self.memorySnapshot = memorySnapshot
    }

    private enum CodingKeys: String, CodingKey {
        case origin
        case destinations
        case waypoints
        case styleTags
        case freeText
        case startDate
        case endDate
        case tripDayCount
        case memorySnapshot
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        origin = try container.decode(String.self, forKey: .origin)
        destinations = try container.decode([String].self, forKey: .destinations)
        waypoints = try container.decode([String].self, forKey: .waypoints)
        styleTags = try container.decode(StyleTags.self, forKey: .styleTags)
        freeText = try container.decode(String.self, forKey: .freeText)
        startDate = try container.decode(String.self, forKey: .startDate)
        endDate = try container.decode(String.self, forKey: .endDate)
        tripDayCount = max(1, try container.decodeIfPresent(Int.self, forKey: .tripDayCount) ?? 2)
        memorySnapshot = try container.decode(String.self, forKey: .memorySnapshot)
    }
}

public enum TripStatus: String, Codable, Equatable, Sendable {
    case draft
    case planning
    case confirmed
    case inProgress
    case finished
}

public struct DomainPlace: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let lat: Double
    public let lng: Double
    public let sourceRefs: [SourceRef]

    public init(id: String, name: String, category: String, lat: Double, lng: Double, sourceRefs: [SourceRef]) {
        self.id = id
        self.name = name
        self.category = category
        self.lat = lat
        self.lng = lng
        self.sourceRefs = sourceRefs
    }
}

public struct GuideCard: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let placeID: String
    public let tips: String
    public let bestTime: String?
    public let mustTry: [String]
    public let trustScore: Double
    public let isVerified: Bool
    public let styleMatch: Double
    public let source: SourceRef

    public init(
        id: String,
        placeID: String,
        tips: String,
        bestTime: String?,
        mustTry: [String],
        trustScore: Double,
        isVerified: Bool,
        styleMatch: Double,
        source: SourceRef
    ) {
        self.id = id
        self.placeID = placeID
        self.tips = tips
        self.bestTime = bestTime
        self.mustTry = mustTry
        self.trustScore = trustScore
        self.isVerified = isVerified
        self.styleMatch = styleMatch
        self.source = source
    }
}

public struct DomainStop: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let order: Int
    public let kind: StopKind
    public let plannedStart: String
    public let plannedDurationMin: Int
    public let budgetCents: Int?
    public let place: DomainPlace

    public init(id: String, order: Int, kind: StopKind, plannedStart: String, plannedDurationMin: Int, budgetCents: Int?, place: DomainPlace) {
        self.id = id
        self.order = order
        self.kind = kind
        self.plannedStart = plannedStart
        self.plannedDurationMin = plannedDurationMin
        self.budgetCents = budgetCents
        self.place = place
    }
}

public struct DomainDay: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let index: Int
    public let date: String
    public let city: String
    public let theme: String
    public var stops: [DomainStop]

    public init(id: String, index: Int, date: String, city: String, theme: String, stops: [DomainStop]) {
        self.id = id
        self.index = index
        self.date = date
        self.city = city
        self.theme = theme
        self.stops = stops
    }
}

public struct DomainTrip: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let origin: String
    public let destinations: [String]
    public let waypoints: [String]
    public let startDate: String
    public let endDate: String
    public let styleTags: StyleTags
    public var status: TripStatus
    public var days: [DomainDay]

    public init(
        id: String,
        title: String,
        subtitle: String,
        origin: String,
        destinations: [String],
        waypoints: [String],
        startDate: String,
        endDate: String,
        styleTags: StyleTags,
        status: TripStatus,
        days: [DomainDay]
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.origin = origin
        self.destinations = destinations
        self.waypoints = waypoints
        self.startDate = startDate
        self.endDate = endDate
        self.styleTags = styleTags
        self.status = status
        self.days = days
    }
}

public enum WatchKind: String, Codable, Equatable, CaseIterable, Sendable {
    case flight
    case train
    case coach
    case carRental
    case lodging
    case ticket
}

public struct PricePrediction: Codable, Equatable, Sendable {
    public var lowCents: Int?
    public var highCents: Int?
    public var buyWindowStart: String?
    public var buyWindowEnd: String?
    public var confidence: Confidence?
    public var generatedAt: String
    public var disclaimer: String

    public init(
        lowCents: Int?,
        highCents: Int?,
        buyWindowStart: String?,
        buyWindowEnd: String?,
        confidence: Confidence?,
        generatedAt: String,
        disclaimer: String
    ) {
        self.lowCents = lowCents
        self.highCents = highCents
        self.buyWindowStart = buyWindowStart
        self.buyWindowEnd = buyWindowEnd
        self.confidence = confidence
        self.generatedAt = generatedAt
        self.disclaimer = disclaimer
    }
}

public enum PredictionValidationError: Codable, Equatable, Sendable {
    case missingRange
    case missingBuyWindow
    case missingConfidence
    case missingDisclaimer
    case bannedClaim(String)
}

public enum PredictionValidationResult: Codable, Equatable, Sendable {
    case success
    case failure(PredictionValidationError)
}

public enum PredictionGuard {
    private static let bannedClaims = ["稳赚", "必降", "保证最低价", "保底", "一定降"]

    public static func validate(_ prediction: PricePrediction) -> PredictionValidationResult {
        guard let low = prediction.lowCents, let high = prediction.highCents, low > 0, high >= low else {
            return .failure(.missingRange)
        }
        guard prediction.buyWindowStart?.isEmpty == false, prediction.buyWindowEnd?.isEmpty == false else {
            return .failure(.missingBuyWindow)
        }
        guard prediction.confidence != nil else {
            return .failure(.missingConfidence)
        }
        guard !prediction.disclaimer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(.missingDisclaimer)
        }
        if let banned = bannedClaims.first(where: { prediction.disclaimer.contains($0) }) {
            return .failure(.bannedClaim(banned))
        }
        return .success
    }
}

public struct DomainWatchItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var kind: WatchKind
    public var title: String
    public var targetPriceCents: Int?
    public var currentPriceCents: Int?
    public var providerRef: SourceRef
    public var isActive: Bool
    public var pricePoints: [PricePoint]
    public var prediction: PricePrediction?
    public var reservationWindow: ReservationWindow?

    public init(
        id: String,
        kind: WatchKind,
        title: String,
        targetPriceCents: Int? = nil,
        currentPriceCents: Int? = nil,
        providerRef: SourceRef,
        isActive: Bool,
        pricePoints: [PricePoint] = [],
        prediction: PricePrediction? = nil,
        reservationWindow: ReservationWindow? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.targetPriceCents = targetPriceCents
        self.currentPriceCents = currentPriceCents
        self.providerRef = providerRef
        self.isActive = isActive
        self.pricePoints = pricePoints
        self.prediction = prediction
        self.reservationWindow = reservationWindow
    }
}
