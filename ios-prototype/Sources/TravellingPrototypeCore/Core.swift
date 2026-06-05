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

public enum InteractionPrimaryView: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    case home
    case watch
    case create
}

public enum InteractionDockMode: String, Codable, Equatable, Sendable {
    case glass
    case compactCreate
}

public enum FloatingDockLeftRailShape: String, Codable, Equatable, Sendable {
    case expandedCapsule
    case collapsedCircle
}

public enum FloatingDockContentTransition: String, Codable, Equatable, Sendable {
    case switchInPlace
}

public struct FloatingDockPresentation: Codable, Equatable, Sendable {
    public let planIconSystemName: String
    public let usesLiquidGlass: Bool
    public let bottomInset: Int
    public let leftRailShape: FloatingDockLeftRailShape
    public let contentTransition: FloatingDockContentTransition

    public init(
        planIconSystemName: String,
        usesLiquidGlass: Bool,
        bottomInset: Int,
        leftRailShape: FloatingDockLeftRailShape,
        contentTransition: FloatingDockContentTransition
    ) {
        self.planIconSystemName = planIconSystemName
        self.usesLiquidGlass = usesLiquidGlass
        self.bottomInset = bottomInset
        self.leftRailShape = leftRailShape
        self.contentTransition = contentTransition
    }
}

public enum InProgressEventKind: String, Codable, Equatable, Sendable {
    case trip
    case watch
}

public enum InProgressOpenTarget: String, Codable, Equatable, Sendable {
    case tripNow
    case watch
}

public enum OverlayFollowUpDestination: String, Codable, Equatable, Sendable {
    case tripAlbum
}

public enum TripNowPresentationStyle: String, Codable, Equatable, Sendable {
    case inProgressBarExpansion
}

public enum TripNowExpansionAnchor: String, Codable, Equatable, Sendable {
    case inProgressBar
}

public enum TripNowBackgroundSafeAreaCoverage: String, Codable, Equatable, Sendable {
    case allEdges
}

public enum TripNowContentSafeAreaPolicy: String, Codable, Equatable, Sendable {
    case belowDynamicIsland
}

public struct TripNowSurfacePresentation: Codable, Equatable, Sendable {
    public let anchor: TripNowExpansionAnchor
    public let animatesSourceBarChrome: Bool
    public let coversSafeArea: Bool
    public let backgroundSafeAreaCoverage: TripNowBackgroundSafeAreaCoverage
    public let contentSafeAreaPolicy: TripNowContentSafeAreaPolicy
    public let dynamicIslandContentClearance: Int
    public let minimumDynamicIslandSafeAreaTopInset: Int
    public let collapsedCornerRadius: Int
    public let expandedCornerRadius: Int
    public let expandedBackgroundOpacity: Double

    public init(
        anchor: TripNowExpansionAnchor,
        animatesSourceBarChrome: Bool,
        coversSafeArea: Bool,
        backgroundSafeAreaCoverage: TripNowBackgroundSafeAreaCoverage,
        contentSafeAreaPolicy: TripNowContentSafeAreaPolicy,
        dynamicIslandContentClearance: Int,
        minimumDynamicIslandSafeAreaTopInset: Int,
        collapsedCornerRadius: Int,
        expandedCornerRadius: Int,
        expandedBackgroundOpacity: Double
    ) {
        self.anchor = anchor
        self.animatesSourceBarChrome = animatesSourceBarChrome
        self.coversSafeArea = coversSafeArea
        self.backgroundSafeAreaCoverage = backgroundSafeAreaCoverage
        self.contentSafeAreaPolicy = contentSafeAreaPolicy
        self.dynamicIslandContentClearance = dynamicIslandContentClearance
        self.minimumDynamicIslandSafeAreaTopInset = minimumDynamicIslandSafeAreaTopInset
        self.collapsedCornerRadius = collapsedCornerRadius
        self.expandedCornerRadius = expandedCornerRadius
        self.expandedBackgroundOpacity = expandedBackgroundOpacity
    }

    public static let inProgressBarExpansion = TripNowSurfacePresentation(
        anchor: .inProgressBar,
        animatesSourceBarChrome: true,
        coversSafeArea: true,
        backgroundSafeAreaCoverage: .allEdges,
        contentSafeAreaPolicy: .belowDynamicIsland,
        dynamicIslandContentClearance: 12,
        minimumDynamicIslandSafeAreaTopInset: 59,
        collapsedCornerRadius: 22,
        expandedCornerRadius: 0,
        expandedBackgroundOpacity: 1
    )
}

public enum FloatingChromePresentation: String, Codable, Equatable, Sendable {
    case foregroundChromeVisible
    case tripNowTakesOver
    case sidebarTakesOver
}

public struct InProgressEvent: Codable, Equatable, Identifiable, Sendable {
    public let kind: InProgressEventKind
    public let tag: String
    public let title: String
    public let subtitle: String
    public let progress: Double

    public var id: InProgressEventKind { kind }

    public init(kind: InProgressEventKind, tag: String, title: String, subtitle: String, progress: Double) {
        self.kind = kind
        self.tag = tag
        self.title = title
        self.subtitle = subtitle
        self.progress = progress
    }
}

public enum InProgressEvents {
    public static let designReference: [InProgressEvent] = [
        .init(kind: .trip, tag: "行程中", title: "关西の初夏 · 第 3 天", subtitle: "下一站 伏见稻荷大社 · 电车 18 分", progress: 0.62),
        .init(kind: .watch, tag: "盯盘中", title: "上海 → 大阪 · ¥438", subtitle: "较昨日 ↓ ¥220 · 建议下单", progress: 0.34)
    ]
}

public struct InteractionShellState: Codable, Equatable, Sendable {
    public static let primaryViews: [InteractionPrimaryView] = [.home, .watch, .create]

    public var activeView: InteractionPrimaryView
    public var inProgressIndex: Int
    public var isTripNowPresented: Bool
    public var selectedTripDayIndex: Int
    public var isMeSidebarOpen: Bool
    public var isTripAlbumPresented: Bool
    public var selectedPlaceStopID: String?
    public var pendingOverlayDestination: OverlayFollowUpDestination?

    public init(
        activeView: InteractionPrimaryView = .home,
        inProgressIndex: Int = 0,
        isTripNowPresented: Bool = false,
        selectedTripDayIndex: Int = TripNowMock.kansai.todayIndex,
        isMeSidebarOpen: Bool = false,
        isTripAlbumPresented: Bool = false,
        selectedPlaceStopID: String? = nil,
        pendingOverlayDestination: OverlayFollowUpDestination? = nil
    ) {
        self.activeView = activeView
        self.inProgressIndex = inProgressIndex
        self.isTripNowPresented = isTripNowPresented
        self.selectedTripDayIndex = selectedTripDayIndex
        self.isMeSidebarOpen = isMeSidebarOpen
        self.isTripAlbumPresented = isTripAlbumPresented
        self.selectedPlaceStopID = selectedPlaceStopID
        self.pendingOverlayDestination = pendingOverlayDestination
    }

    public var dockMode: InteractionDockMode {
        activeView == .create ? .compactCreate : .glass
    }

    public var floatingDockPresentation: FloatingDockPresentation {
        FloatingDockPresentation(
            planIconSystemName: "paperplane.fill",
            usesLiquidGlass: true,
            bottomInset: 2,
            leftRailShape: activeView == .create ? .collapsedCircle : .expandedCapsule,
            contentTransition: .switchInPlace
        )
    }

    public var tripNowPresentationStyle: TripNowPresentationStyle {
        .inProgressBarExpansion
    }

    public var floatingChromePresentation: FloatingChromePresentation {
        if isTripNowPresented {
            return .tripNowTakesOver
        }
        if isMeSidebarOpen {
            return .sidebarTakesOver
        }
        return .foregroundChromeVisible
    }

    public mutating func startPlanning() {
        activeView = .create
    }

    public mutating func returnHomeFromChatDock() {
        activeView = .home
    }

    public var currentInProgressEvent: InProgressEvent {
        let events = InProgressEvents.designReference
        let index = min(max(inProgressIndex, 0), events.count - 1)
        return events[index]
    }

    public mutating func showNextInProgressEvent() {
        let maxIndex = InProgressEvents.designReference.count - 1
        inProgressIndex = min(inProgressIndex + 1, maxIndex)
    }

    public mutating func showPreviousInProgressEvent() {
        inProgressIndex = max(inProgressIndex - 1, 0)
    }

    @discardableResult
    public mutating func openCurrentInProgressEvent() -> InProgressOpenTarget {
        switch currentInProgressEvent.kind {
        case .trip:
            isTripNowPresented = true
            selectedTripDayIndex = TripNowMock.kansai.todayIndex
            return .tripNow
        case .watch:
            activeView = .watch
            return .watch
        }
    }

    public mutating func selectTripDay(index: Int, in trip: TripNowTrip) {
        selectedTripDayIndex = min(max(index, 0), trip.days.count - 1)
    }

    public func currentTripDay(in trip: TripNowTrip) -> TripNowDay {
        let index = min(max(selectedTripDayIndex, 0), trip.days.count - 1)
        return trip.days[index]
    }

    public mutating func closeTripNow() {
        isTripNowPresented = false
        selectedPlaceStopID = nil
    }

    /// Dismisses the player when the grabber is dragged downward past ~18% of the
    /// view height. Upward or short drags leave it presented.
    public mutating func completeTripNowDrag(translationY: Double, viewHeight: Double) {
        guard translationY > 0 else { return }
        if translationY > max(viewHeight * 0.18, 120) {
            closeTripNow()
        }
    }

    public mutating func openMeSidebar() {
        isMeSidebarOpen = true
    }

    public mutating func closeMeSidebar() {
        isMeSidebarOpen = false
    }

    public mutating func completeMeSidebarDrag(fromLeftEdge: Bool, translationX: Double, sidebarWidth: Double) {
        guard fromLeftEdge else { return }
        isMeSidebarOpen = translationX > sidebarWidth * 0.4
    }

    public mutating func openTripAlbum() {
        isTripAlbumPresented = true
    }

    public mutating func openTripAlbumFromHome() {
        isTripNowPresented = false
        isTripAlbumPresented = true
        selectedPlaceStopID = nil
        pendingOverlayDestination = nil
    }

    public mutating func requestTripAlbumFromTripNow() {
        isTripNowPresented = false
        isTripAlbumPresented = false
        selectedPlaceStopID = nil
        pendingOverlayDestination = .tripAlbum
    }

    public mutating func completePendingOverlayTransition() {
        guard let pendingOverlayDestination else { return }
        switch pendingOverlayDestination {
        case .tripAlbum:
            isTripAlbumPresented = true
        }
        self.pendingOverlayDestination = nil
    }

    public mutating func closeTripAlbum() {
        isTripAlbumPresented = false
        selectedPlaceStopID = nil
        pendingOverlayDestination = nil
    }

    public mutating func openPlaceDetail(stopID: String) {
        selectedPlaceStopID = stopID
    }

    public mutating func closePlaceDetail() {
        selectedPlaceStopID = nil
    }

    public func selectedPlaceDetail(in trip: TripNowTrip) -> TripNowStop? {
        guard let selectedPlaceStopID else { return nil }
        return trip.days.flatMap(\.stops).first { $0.id == selectedPlaceStopID }
    }
}

public struct InteractionContentSummary: Codable, Equatable, Sendable {
    public let view: InteractionPrimaryView
    public let title: String
    public let bottomClearance: Int

    public init(view: InteractionPrimaryView, title: String, bottomClearance: Int) {
        self.view = view
        self.title = title
        self.bottomClearance = bottomClearance
    }
}

public enum InteractionPrototypeContent {
    public static let floatingLayerClearance = 168

    public static let primarySummaries: [InteractionContentSummary] = [
        .init(view: .home, title: "你好，准备出发", bottomClearance: floatingLayerClearance),
        .init(view: .watch, title: "盯盘", bottomClearance: floatingLayerClearance),
        .init(view: .create, title: "你想去哪？", bottomClearance: 150)
    ]
}

public enum SidebarGestureAttachment: String, Codable, Equatable, Sendable {
    case simultaneous
}

public enum FloatingGlassHitPolicy {
    public static let decorativeChromeAllowsHitTesting = false
    public static let sidebarGestureAttachment: SidebarGestureAttachment = .simultaneous
}

public struct TripNowTransitLeg: Codable, Equatable, Sendable {
    public let mode: String
    public let distance: String
    public let duration: String

    public init(mode: String, distance: String, duration: String) {
        self.mode = mode
        self.distance = distance
        self.duration = duration
    }
}

public struct TripNowStop: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let time: String
    public let kind: StopKind
    public let name: String
    public let duration: String
    public let tone: StopTone
    public let meta: String
    public let isWatched: Bool
    public let isVerified: Bool
    public let incomingLeg: TripNowTransitLeg?

    public init(
        id: String,
        time: String,
        kind: StopKind,
        name: String,
        duration: String,
        tone: StopTone,
        meta: String,
        isWatched: Bool = false,
        isVerified: Bool = false,
        incomingLeg: TripNowTransitLeg? = nil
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
        self.incomingLeg = incomingLeg
    }
}

public struct TripNowDay: Codable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let city: String
    public let theme: String
    public let tone: StopTone
    public let stops: [TripNowStop]

    public init(id: Int, city: String, theme: String, tone: StopTone, stops: [TripNowStop]) {
        self.id = id
        self.city = city
        self.theme = theme
        self.tone = tone
        self.stops = stops
    }
}

public struct TripNowFusedDayHeader: Codable, Equatable, Sendable {
    public let albumTitle: String
    public let albumThemeColorToken: TripAlbumThemeColorToken
    public let displayMode: TripNowDayHeaderDisplayMode
    public let backgroundStyle: TripNowDayHeaderBackgroundStyle
    public let backgroundOpacity: Double
    public let swipeActivationRegion: TripNowDaySwipeRegion
    public let dayCounterTitle: String
    public let dayCounterLabel: String
    public let dayCounterLayout: TripNowDayCounterLayout
    public let dayIndex: Int
    public let leadingDayLabel: String?
    public let todayBadge: String?
    public let cityTitle: String
    public let cityEmphasis: TripNowCityEmphasis
    public let themeTitle: String
    public let absoluteDateText: String
    public let stopCountText: String
    public let pageLayout: TripNowPageLayout

    public init(
        albumTitle: String,
        albumThemeColorToken: TripAlbumThemeColorToken,
        displayMode: TripNowDayHeaderDisplayMode,
        backgroundStyle: TripNowDayHeaderBackgroundStyle,
        backgroundOpacity: Double,
        swipeActivationRegion: TripNowDaySwipeRegion,
        dayCounterTitle: String,
        dayCounterLabel: String,
        dayCounterLayout: TripNowDayCounterLayout,
        dayIndex: Int,
        leadingDayLabel: String?,
        todayBadge: String?,
        cityTitle: String,
        cityEmphasis: TripNowCityEmphasis,
        themeTitle: String,
        absoluteDateText: String,
        stopCountText: String,
        pageLayout: TripNowPageLayout
    ) {
        self.albumTitle = albumTitle
        self.albumThemeColorToken = albumThemeColorToken
        self.displayMode = displayMode
        self.backgroundStyle = backgroundStyle
        self.backgroundOpacity = backgroundOpacity
        self.swipeActivationRegion = swipeActivationRegion
        self.dayCounterTitle = dayCounterTitle
        self.dayCounterLabel = dayCounterLabel
        self.dayCounterLayout = dayCounterLayout
        self.dayIndex = dayIndex
        self.leadingDayLabel = leadingDayLabel
        self.todayBadge = todayBadge
        self.cityTitle = cityTitle
        self.cityEmphasis = cityEmphasis
        self.themeTitle = themeTitle
        self.absoluteDateText = absoluteDateText
        self.stopCountText = stopCountText
        self.pageLayout = pageLayout
    }
}

public enum TripAlbumThemeColorToken: String, Codable, Equatable, Sendable {
    case kansaiEarlySummerCover
}

public enum TripNowDayHeaderDisplayMode: String, Codable, Equatable, Sendable {
    case integratedSingleSelectedDay
}

public enum TripNowDayCounterLayout: String, Codable, Equatable, Sendable {
    case stacked
}

public enum TripNowCityEmphasis: String, Codable, Equatable, Sendable {
    case prominent
}

public enum TripNowPageLayout: String, Codable, Equatable, Sendable {
    case fullBleed
}

public enum TripNowDayHeaderBackgroundStyle: String, Codable, Equatable, Sendable {
    case albumTheme
}

public enum TripNowDaySwipeRegion: String, Codable, Equatable, Sendable {
    case header
}

public enum TripNowGlassMenuPresentation: String, Codable, Equatable, Sendable {
    case liquidGlass
}

public struct TripNowMenuOption: Codable, Equatable, Sendable {
    public let title: String
    public let systemImage: String

    public init(title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }
}

public enum TripNowOverflowMenu {
    public static let presentation: TripNowGlassMenuPresentation = .liquidGlass
    public static let buttonWidth = 34
    public static let options: [TripNowMenuOption] = [
        .init(title: "分享", systemImage: "square.and.arrow.up"),
        .init(title: "查看旅行专辑", systemImage: "photo.on.rectangle.angled")
    ]
}

public struct TripNowTrip: Codable, Equatable, Sendable {
    public let title: String
    public let subtitle: String
    public let todayIndex: Int
    public let albumThemeColorToken: TripAlbumThemeColorToken
    public let days: [TripNowDay]

    public init(title: String, subtitle: String, todayIndex: Int, albumThemeColorToken: TripAlbumThemeColorToken, days: [TripNowDay]) {
        self.title = title
        self.subtitle = subtitle
        self.todayIndex = todayIndex
        self.albumThemeColorToken = albumThemeColorToken
        self.days = days
    }

    public static var kansai: TripNowTrip {
        TripNowMock.kansai
    }

    public func fusedDayHeader(for index: Int) -> TripNowFusedDayHeader {
        let safeIndex = min(max(index, 0), days.count - 1)
        let day = days[safeIndex]
        let calendar = Calendar(identifier: .gregorian)
        let startDate = DateComponents(calendar: calendar, year: 2026, month: 6, day: 24).date ?? Date(timeIntervalSince1970: 0)
        let displayDate = calendar.date(byAdding: .day, value: safeIndex, to: startDate) ?? startDate
        let parts = calendar.dateComponents([.month, .day], from: displayDate)
        let dateText = "\(parts.month ?? 6)月\(parts.day ?? 24)日"
        let city = day.city.components(separatedBy: " ").first ?? day.city

        return TripNowFusedDayHeader(
            albumTitle: title,
            albumThemeColorToken: albumThemeColorToken,
            displayMode: .integratedSingleSelectedDay,
            backgroundStyle: .albumTheme,
            backgroundOpacity: TripNowSurfacePresentation.inProgressBarExpansion.expandedBackgroundOpacity,
            swipeActivationRegion: .header,
            dayCounterTitle: "DAY",
            dayCounterLabel: String(format: "%02d/%d", safeIndex + 1, days.count),
            dayCounterLayout: .stacked,
            dayIndex: safeIndex,
            leadingDayLabel: nil,
            todayBadge: safeIndex == todayIndex ? "今天" : nil,
            cityTitle: city,
            cityEmphasis: .prominent,
            themeTitle: day.theme,
            absoluteDateText: dateText,
            stopCountText: "\(day.stops.count) 站",
            pageLayout: .fullBleed
        )
    }
}

public struct TripPlaceSource: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let source: String
    public let snippet: String
    public let tone: StopTone

    public init(id: String, title: String, source: String, snippet: String, tone: StopTone) {
        self.id = id
        self.title = title
        self.source = source
        self.snippet = snippet
        self.tone = tone
    }
}

public enum TripPlaceSources {
    public static func description(for stopID: String, fallbackName: String) -> String {
        switch stopID {
        case "fushimi-tripnow":
            "朱红千本鸟居一路向山，越往上越安静；走到四ツ辻可俯瞰京都，体力允许再上奥社。"
        case "kiyomizu-tripnow":
            "清晨开门即入，沿清水坂拾级而上，木造舞台凌空俯瞰京都市景，是东山最经典的开场。"
        default:
            "\(fallbackName) 是本日行程的一站。引用内容由 AI 汇总自公开来源，可能存在偏差，请以官方信息为准。"
        }
    }

    public static func sources(for stopID: String) -> [TripPlaceSource] {
        switch stopID {
        case "fushimi-tripnow":
            [
                .init(id: "fushimi-official", title: "伏见稻荷大社 · 参道地图", source: "inari.jp", snippet: "全程登顶约 2 小时，四ツ辻为折返点。", tone: .sage),
                .init(id: "fushimi-crowd", title: "避开人潮：千本鸟居空镜时段", source: "知乎 · 回答", snippet: "清晨与日落后人最少，山腰段反而清净。", tone: .terra)
            ]
        case "kiyomizu-tripnow":
            [
                .init(id: "kiyomizu-official", title: "清水寺 · 官方参拜指南", source: "kiyomizudera.or.jp", snippet: "开放时间 6:00-18:00，夜间特别拜观期另计。", tone: .sage),
                .init(id: "kiyomizu-photo", title: "京都摄影：清水舞台怎么拍", source: "马蜂窝 · 攻略", snippet: "子安塔方向回望舞台，晴天上午顺光最佳。", tone: .terra)
            ]
        default:
            [
                .init(id: "\(stopID)-official", title: "官方参观指南", source: "official.jp", snippet: "开放时间、门票与季节活动的权威信息。", tone: .sage),
                .init(id: "\(stopID)-local", title: "在地达人经验", source: "小红书 · 笔记", snippet: "动线、机位与避峰时段的真实经验分享。", tone: .terra)
            ]
        }
    }
}

public enum TripNowMock {
    public static let kansai = TripNowTrip(
        title: "关西の初夏",
        subtitle: "大阪 · 京都 · 奈良",
        todayIndex: 2,
        albumThemeColorToken: .kansaiEarlySummerCover,
        days: [
            .init(id: 0, city: "大阪", theme: "初到 · 道顿堀的夜", tone: .terra, stops: [
                .init(id: "airport-namba", time: "14:30", kind: .transportation, name: "关西机场 → 难波", duration: "50m", tone: .sky, meta: "南海电铁 特急"),
                .init(id: "namba-stay", time: "16:00", kind: .lodging, name: "难波 · 町家民宿", duration: "入住", tone: .sand, meta: "步行 3 分到地铁", incomingLeg: .init(mode: "电车", distance: "38km", duration: "50 分")),
                .init(id: "dotonbori", time: "18:30", kind: .restaurant, name: "道顿堀 · 章鱼烧巡礼", duration: "2h", tone: .terra, meta: "评分 4.6 · 已验证", isVerified: true, incomingLeg: .init(mode: "步行", distance: "600m", duration: "8 分"))
            ]),
            .init(id: 1, city: "大阪", theme: "环球的尖叫一日", tone: .sky, stops: [
                .init(id: "usj", time: "09:00", kind: .attraction, name: "日本环球影城", duration: "全天", tone: .sky, meta: "建议买快速通行", isWatched: true),
                .init(id: "sanrio-lunch", time: "13:00", kind: .restaurant, name: "园区 · 三丽鸥午餐", duration: "1h", tone: .terra, meta: "错峰就餐", incomingLeg: .init(mode: "步行", distance: "园区内", duration: "5 分")),
                .init(id: "namba-return", time: "20:00", kind: .lodging, name: "难波 · 町家民宿", duration: "返回", tone: .sand, meta: "环球 → 难波 25 分", incomingLeg: .init(mode: "电车", distance: "12km", duration: "25 分"))
            ]),
            .init(id: 2, city: "京都", theme: "京都，慢走东山", tone: .terra, stops: [
                .init(id: "kiyomizu-tripnow", time: "09:00", kind: .attraction, name: "清水寺", duration: "1.5h", tone: .terra, meta: "建议早到避人 · ¥40", isWatched: true),
                .init(id: "ninenzaka-tripnow", time: "11:00", kind: .attraction, name: "二年坂 · 三年坂", duration: "1h", tone: .sand, meta: "老街 · 摄影出片", incomingLeg: .init(mode: "步行", distance: "800m", duration: "12 分")),
                .init(id: "tofu-tripnow", time: "12:30", kind: .restaurant, name: "京豆庵 · 汤豆腐", duration: "1h", tone: .sage, meta: "评分 4.6 · 已验证真实", isVerified: true, incomingLeg: .init(mode: "步行", distance: "300m", duration: "5 分")),
                .init(id: "fushimi-tripnow", time: "15:00", kind: .attraction, name: "伏见稻荷大社", duration: "2h", tone: .terra, meta: "千本鸟居", incomingLeg: .init(mode: "电车", distance: "6km", duration: "18 分")),
                .init(id: "gion-stay", time: "18:00", kind: .lodging, name: "祇园 · 设计旅宿", duration: "入住", tone: .sand, meta: "近八坂神社", incomingLeg: .init(mode: "电车", distance: "5km", duration: "15 分"))
            ]),
            .init(id: 3, city: "京都", theme: "岚山与竹林深处", tone: .sage, stops: [
                .init(id: "arashiyama-bamboo", time: "08:30", kind: .nature, name: "岚山竹林小径", duration: "1h", tone: .sage, meta: "趁早人少"),
                .init(id: "tenryuji", time: "10:00", kind: .attraction, name: "天龙寺 · 曹源池庭园", duration: "1h", tone: .terra, meta: "世界遗产", incomingLeg: .init(mode: "步行", distance: "400m", duration: "6 分")),
                .init(id: "togetsukyo", time: "12:00", kind: .attraction, name: "渡月桥", duration: "40m", tone: .sky, meta: "桂川风光", incomingLeg: .init(mode: "步行", distance: "700m", duration: "10 分"))
            ]),
            .init(id: 4, city: "奈良", theme: "与鹿同行的午后", tone: .terra, stops: [
                .init(id: "nara-park", time: "10:00", kind: .attraction, name: "奈良公园", duration: "1.5h", tone: .sage, meta: "鹿仙贝 ¥200"),
                .init(id: "todaiji", time: "12:00", kind: .attraction, name: "东大寺 · 大佛殿", duration: "1h", tone: .terra, meta: "世界最大木造", incomingLeg: .init(mode: "步行", distance: "900m", duration: "13 分")),
                .init(id: "kasuga", time: "14:00", kind: .nature, name: "春日大社", duration: "1h", tone: .sage, meta: "三千石灯笼", incomingLeg: .init(mode: "步行", distance: "1.2km", duration: "18 分"))
            ]),
            .init(id: 5, city: "奈良 → 返程", theme: "慢慢说再见", tone: .sand, stops: [
                .init(id: "naramachi", time: "09:30", kind: .restaurant, name: "奈良町 · 早餐与手信", duration: "1.5h", tone: .terra, meta: "柿叶寿司"),
                .init(id: "kix-return", time: "13:00", kind: .transportation, name: "关西机场 · 返程", duration: "值机", tone: .sky, meta: "HARUKA 特急", incomingLeg: .init(mode: "电车", distance: "70km", duration: "75 分"))
            ])
        ]
    )
}

public struct BottomNavigationPresentation: Equatable, Sendable {
    public let verticalOffset: Int
    public let castsShadow: Bool

    public init(verticalOffset: Int, castsShadow: Bool) {
        self.verticalOffset = verticalOffset
        self.castsShadow = castsShadow
    }
}

public struct BottomNavigationLayout: Equatable, Sendable {
    public let selection: TravelAppRoute

    public init(selection: TravelAppRoute) {
        self.selection = selection
    }

    public func presentation(for route: TravelAppRoute) -> BottomNavigationPresentation {
        BottomNavigationPresentation(
            verticalOffset: 0,
            castsShadow: route == selection
        )
    }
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
    case transportation = "交通"
    case nature = "自然"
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
