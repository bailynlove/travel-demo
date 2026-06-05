import Foundation

public enum TravelAppRoute: String, Codable, Equatable, CaseIterable, Sendable {
    case home
    case watch
    case create
    case journal
    case me
    case plan
    case decide
    case adjust
}

public struct BottomNavigationItem: Equatable, Sendable {
    public let title: String
    public let route: TravelAppRoute
    public let systemImage: String
    public let isPrimary: Bool

    public init(title: String, route: TravelAppRoute, systemImage: String, isPrimary: Bool = false) {
        self.title = title
        self.route = route
        self.systemImage = systemImage
        self.isPrimary = isPrimary
    }
}

public enum BottomNavigationModel {
    public static let designReferenceItems: [BottomNavigationItem] = [
        .init(title: "首页", route: .home, systemImage: "house"),
        .init(title: "盯盘", route: .watch, systemImage: "gauge.with.dots.needle.bottom.50percent"),
        .init(title: "", route: .create, systemImage: "plus", isPrimary: true),
        .init(title: "游记", route: .journal, systemImage: "bookmark"),
        .init(title: "我的", route: .me, systemImage: "person")
    ]
}

public enum StopTone: String, Codable, Equatable, Sendable {
    case terra
    case sand
    case sage
    case sky
}

public enum StopKind: String, Codable, Equatable, Sendable {
    case attraction = "景点"
    case restaurant = "餐厅"
    case lodging = "住宿"
}

public struct ItineraryStop: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var time: String
    public var kind: StopKind
    public var name: String
    public var duration: String
    public var tone: StopTone
    public var meta: String
    public var isWatched: Bool
    public var isVerified: Bool

    public init(
        id: String,
        time: String,
        kind: StopKind,
        name: String,
        duration: String,
        tone: StopTone,
        meta: String,
        isWatched: Bool = false,
        isVerified: Bool = false
    ) {
        self.id = id
        self.time = time
        self.kind = kind
        self.name = name
        self.duration = duration
        self.tone = tone
        self.meta = meta
        self.isWatched = isWatched
        self.isVerified = isVerified
    }
}

public enum ItineraryRow: Codable, Equatable, Identifiable, Sendable {
    case stop(ItineraryStop)
    case transit(id: String, text: String)

    public var id: String {
        switch self {
        case .stop(let stop):
            stop.id
        case .transit(let id, _):
            id
        }
    }
}

public enum ItineraryPlanError: Error, Equatable, Sendable {
    case stopNotFound(String)
}

public struct ItineraryPlan: Codable, Equatable, Sendable {
    public var tripTitle: String
    public var dayTitle: String
    public var rows: [ItineraryRow]

    public init(tripTitle: String, dayTitle: String, rows: [ItineraryRow]) {
        self.tripTitle = tripTitle
        self.dayTitle = dayTitle
        self.rows = rows
    }

    public static let kansaiDay3 = ItineraryPlan(
        tripTitle: "关西の初夏",
        dayTitle: "第 3 天 · 京都东山",
        rows: [
            .stop(.init(id: "kiyomizu", time: "09:00", kind: .attraction, name: "清水寺", duration: "1.5h", tone: .terra, meta: "建议早到避人 · ¥40", isWatched: true)),
            .transit(id: "walk-kiyomizu-ninenzaka", text: "步行 12 分 · 800m"),
            .stop(.init(id: "ninenzaka", time: "11:00", kind: .attraction, name: "二年坂 · 三年坂", duration: "1h", tone: .sand, meta: "老街 · 摄影出片")),
            .stop(.init(id: "tofu-lunch", time: "12:30", kind: .restaurant, name: "京豆庵 汤豆腐", duration: "1h", tone: .sage, meta: "评分 4.6 · 已验证真实", isVerified: true)),
            .transit(id: "bus-lunch-fushimi", text: "公交 18 分"),
            .stop(.init(id: "fushimi-inari", time: "15:00", kind: .attraction, name: "伏见稻荷大社", duration: "2h", tone: .terra, meta: "千本鸟居"))
        ]
    )

    public var stopNames: [String] {
        rows.compactMap { row in
            if case .stop(let stop) = row {
                return stop.name
            }
            return nil
        }
    }

    public var transitTexts: [String] {
        rows.compactMap { row in
            if case .transit(_, let text) = row {
                return text
            }
            return nil
        }
    }

    public var stopSummaries: [String] {
        rows.flatMap { row -> [String] in
            if case .stop(let stop) = row {
                return [
                    "\(stop.name) · \(stop.duration) · \(stop.meta)",
                    "\(stop.name) · \(stop.time) · \(stop.meta)"
                ]
            }
            return []
        }
    }

    public mutating func removeStop(id: String) throws {
        guard let index = rows.firstIndex(where: { row in
            if case .stop(let stop) = row {
                return stop.id == id
            }
            return false
        }) else {
            throw ItineraryPlanError.stopNotFound(id)
        }

        rows.remove(at: index)

        let previousIndex = index - 1
        if previousIndex >= rows.startIndex, case .transit = rows[previousIndex] {
            rows.remove(at: previousIndex)
            return
        }

        if index < rows.endIndex, case .transit = rows[index] {
            rows.remove(at: index)
        }
    }

    @discardableResult
    public mutating func accept(_ adjustment: TripAdjustment) -> AdjustmentMemoryEvent {
        for stopID in adjustment.removedStopIDs {
            try? removeStop(id: stopID)
        }

        rows = rows.map { row in
            guard case .stop(var stop) = row else {
                return row
            }

            if let update = adjustment.stopUpdates[stop.id] {
                stop.time = update.time ?? stop.time
                stop.duration = update.duration ?? stop.duration
                stop.meta = update.meta ?? stop.meta
            }
            return .stop(stop)
        }

        return adjustment.memoryEvent(tripTitle: tripTitle, dayTitle: dayTitle)
    }
}

public struct StopUpdate: Codable, Equatable, Sendable {
    public let time: String?
    public let duration: String?
    public let meta: String?

    public init(time: String? = nil, duration: String? = nil, meta: String? = nil) {
        self.time = time
        self.duration = duration
        self.meta = meta
    }
}

public struct TripAdjustment: Codable, Equatable, Sendable {
    public let id: String
    public let triggerContext: String
    public let userReason: String
    public let removedStopIDs: [String]
    public let removedStopNames: [String]
    public let compressedStopNames: [String]
    public let keptStopNames: [String]
    public let acceptedRouteSummary: String
    public let preferenceSignals: [String]
    public let stopUpdates: [String: StopUpdate]

    public static let preserveFushimiInariSunset = TripAdjustment(
        id: "preserve-fushimi-sunset",
        triggerContext: "清水寺 · 14:20 · 原计划 13:30 离开 · 已超 50 分钟",
        userReason: "多逛了约 1 小时，现在 14:20，还想去伏见稻荷追日落",
        removedStopIDs: ["ninenzaka"],
        removedStopNames: ["二年坂 · 三年坂"],
        compressedStopNames: ["京豆庵 汤豆腐"],
        keptStopNames: ["清水寺", "伏见稻荷大社"],
        acceptedRouteSummary: "删除二年坂午后闲逛，午餐压缩至 30 分钟，保留伏见稻荷 17:00 到达追日落。",
        preferenceSignals: [
            "time_short_remove_lower_priority_wandering",
            "compress_meal_to_preserve_sunset_anchor"
        ],
        stopUpdates: [
            "tofu-lunch": .init(duration: "30m", meta: "建议打包带走"),
            "fushimi-inari": .init(time: "17:00", meta: "能赶上日落")
        ]
    )

    public func memoryEvent(tripTitle: String, dayTitle: String) -> AdjustmentMemoryEvent {
        AdjustmentMemoryEvent(
            id: "sample-\(id)",
            tripTitle: tripTitle,
            dayTitle: dayTitle,
            triggerContext: triggerContext,
            userReason: userReason,
            removedStops: removedStopNames,
            compressedStops: compressedStopNames,
            keptStops: keptStopNames,
            acceptedRouteSummary: acceptedRouteSummary,
            preferenceSignals: preferenceSignals
        )
    }
}

public struct AdjustmentMemoryEvent: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let tripTitle: String
    public let dayTitle: String
    public let triggerContext: String
    public let userReason: String
    public let removedStops: [String]
    public let compressedStops: [String]
    public let keptStops: [String]
    public let acceptedRouteSummary: String
    public let preferenceSignals: [String]

    public init(
        id: String,
        tripTitle: String,
        dayTitle: String,
        triggerContext: String,
        userReason: String,
        removedStops: [String],
        compressedStops: [String],
        keptStops: [String],
        acceptedRouteSummary: String,
        preferenceSignals: [String]
    ) {
        self.id = id
        self.tripTitle = tripTitle
        self.dayTitle = dayTitle
        self.triggerContext = triggerContext
        self.userReason = userReason
        self.removedStops = removedStops
        self.compressedStops = compressedStops
        self.keptStops = keptStops
        self.acceptedRouteSummary = acceptedRouteSummary
        self.preferenceSignals = preferenceSignals
    }
}
