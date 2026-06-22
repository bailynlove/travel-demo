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

public enum TripAlbumReturnDestination: String, Codable, Equatable, Sendable {
    case primarySurface
    case conversation
}

public enum TripAlbumPresentationLayer: String, Codable, Equatable, Sendable {
    case primarySurface
    case conversationTopOverlay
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

public enum ConversationKeyboardSafeAreaPolicy: String, Codable, Equatable, Sendable {
    case ignoredByShell
    case respectedByAssistant
}

public enum ConversationKeyboardDismissTarget: String, Codable, Equatable, Sendable {
    case messageListBackground
    case pageBackground
}

public enum ConversationEmptySpaceTapPolicy: String, Codable, Equatable, Sendable {
    case dismissKeyboardAndConsume
}

public enum ConversationComposerBusyFocusPolicy: String, Codable, Equatable, Sendable {
    case focusableWhileGenerating
}

public enum ConversationSessionSwitcherPresentation: String, Codable, Equatable, Sendable {
    case sidebar
}

public enum ConversationSessionSwitcherCoverage: String, Codable, Equatable, Sendable {
    case fullConversationPage
}

public struct ConversationPagePresentation: Codable, Equatable, Sendable {
    public let headerButtonHitSize: Int
    public let dynamicIslandContentClearance: Int
    public let minimumDynamicIslandSafeAreaTopInset: Int
    public let keyboardDismissTargets: [ConversationKeyboardDismissTarget]
    public let dismissKeyboardBeforeRunningControlActions: Bool
    public let emptySpaceTapPolicy: ConversationEmptySpaceTapPolicy
    public let composerBusyFocusPolicy: ConversationComposerBusyFocusPolicy
    public let sessionSwitcherPresentation: ConversationSessionSwitcherPresentation
    public let sessionSwitcherCoverage: ConversationSessionSwitcherCoverage

    public init(
        headerButtonHitSize: Int,
        dynamicIslandContentClearance: Int,
        minimumDynamicIslandSafeAreaTopInset: Int,
        keyboardDismissTargets: [ConversationKeyboardDismissTarget] = [.messageListBackground, .pageBackground],
        dismissKeyboardBeforeRunningControlActions: Bool = false,
        emptySpaceTapPolicy: ConversationEmptySpaceTapPolicy = .dismissKeyboardAndConsume,
        composerBusyFocusPolicy: ConversationComposerBusyFocusPolicy = .focusableWhileGenerating,
        sessionSwitcherPresentation: ConversationSessionSwitcherPresentation = .sidebar,
        sessionSwitcherCoverage: ConversationSessionSwitcherCoverage = .fullConversationPage
    ) {
        self.headerButtonHitSize = headerButtonHitSize
        self.dynamicIslandContentClearance = dynamicIslandContentClearance
        self.minimumDynamicIslandSafeAreaTopInset = minimumDynamicIslandSafeAreaTopInset
        self.keyboardDismissTargets = keyboardDismissTargets
        self.dismissKeyboardBeforeRunningControlActions = dismissKeyboardBeforeRunningControlActions
        self.emptySpaceTapPolicy = emptySpaceTapPolicy
        self.composerBusyFocusPolicy = composerBusyFocusPolicy
        self.sessionSwitcherPresentation = sessionSwitcherPresentation
        self.sessionSwitcherCoverage = sessionSwitcherCoverage
    }

    public func topChromePadding(safeAreaTop: Int) -> Int {
        max(safeAreaTop, minimumDynamicIslandSafeAreaTopInset) + dynamicIslandContentClearance
    }

    public func sessionSwitcherTopPadding(safeAreaTop: Int) -> Int {
        topChromePadding(safeAreaTop: safeAreaTop)
    }

    public func rootKeyboardSafeAreaPolicy(isAssistantPresented: Bool) -> ConversationKeyboardSafeAreaPolicy {
        isAssistantPresented ? .respectedByAssistant : .ignoredByShell
    }

    public func composerAllowsFocus(isBusy: Bool) -> Bool {
        switch composerBusyFocusPolicy {
        case .focusableWhileGenerating:
            return true
        }
    }

    public func sessionSwitcherWidth(containerWidth: Int) -> Int {
        max(180, containerWidth * 3 / 5)
    }

    public static let fullScreenAssistant = ConversationPagePresentation(
        headerButtonHitSize: 44,
        dynamicIslandContentClearance: 12,
        minimumDynamicIslandSafeAreaTopInset: 59
    )
}

public enum FloatingChromePresentation: String, Codable, Equatable, Sendable {
    case foregroundChromeVisible
    case tripNowTakesOver
    case tripAlbumTakesOver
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
        .init(kind: .watch, tag: "盯盘中", title: "上海 → 大阪 · ¥438", subtitle: "较昨日 ↓ ¥220 · 可考虑预订", progress: 0.34)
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
    public var isTripLibraryPresented: Bool
    public var selectedPlaceStopID: String?
    public var selectedWatchPlanDetailID: String?
    public var pendingOverlayDestination: OverlayFollowUpDestination?
    public var tripAlbumReturnDestination: TripAlbumReturnDestination
    public var tripAlbumPresentationLayer: TripAlbumPresentationLayer
    /// #97 — events backing the 旅行中 bar. Defaults to the design reference for
    /// the prototype shell; the real app overrides this with events derived from
    /// saved trips (`ProductStore.inProgressEvents`), and hides the bar when empty
    /// instead of falling back to bundled mock data.
    public var inProgressEvents: [InProgressEvent]

    public init(
        activeView: InteractionPrimaryView = .home,
        inProgressIndex: Int = 0,
        isTripNowPresented: Bool = false,
        selectedTripDayIndex: Int = TripNowMock.kansai.todayIndex,
        isMeSidebarOpen: Bool = false,
        isTripAlbumPresented: Bool = false,
        isTripLibraryPresented: Bool = false,
        selectedPlaceStopID: String? = nil,
        selectedWatchPlanDetailID: String? = nil,
        pendingOverlayDestination: OverlayFollowUpDestination? = nil,
        tripAlbumReturnDestination: TripAlbumReturnDestination = .primarySurface,
        tripAlbumPresentationLayer: TripAlbumPresentationLayer = .primarySurface,
        inProgressEvents: [InProgressEvent] = InProgressEvents.designReference
    ) {
        self.activeView = activeView
        self.inProgressIndex = inProgressIndex
        self.isTripNowPresented = isTripNowPresented
        self.selectedTripDayIndex = selectedTripDayIndex
        self.isMeSidebarOpen = isMeSidebarOpen
        self.isTripAlbumPresented = isTripAlbumPresented
        self.isTripLibraryPresented = isTripLibraryPresented
        self.selectedPlaceStopID = selectedPlaceStopID
        self.selectedWatchPlanDetailID = selectedWatchPlanDetailID
        self.pendingOverlayDestination = pendingOverlayDestination
        self.tripAlbumReturnDestination = tripAlbumReturnDestination
        self.tripAlbumPresentationLayer = tripAlbumPresentationLayer
        self.inProgressEvents = inProgressEvents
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
        if isTripAlbumPresented {
            return .tripAlbumTakesOver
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
        guard !inProgressEvents.isEmpty else {
            return InProgressEvent(kind: .trip, tag: "", title: "", subtitle: "", progress: 0)
        }
        let index = min(max(inProgressIndex, 0), inProgressEvents.count - 1)
        return inProgressEvents[index]
    }

    /// #97 — true when there is at least one real in-progress event to show. The
    /// bar is hidden (not rendered) when this is false.
    public var hasInProgressEvent: Bool { !inProgressEvents.isEmpty }

    public mutating func showNextInProgressEvent() {
        let maxIndex = inProgressEvents.count - 1
        guard maxIndex >= 0 else { return }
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

    public mutating func openTripLibraryFromHome() {
        isMeSidebarOpen = false
        isTripNowPresented = false
        isTripAlbumPresented = false
        selectedPlaceStopID = nil
        isTripLibraryPresented = true
    }

    public mutating func openTripLibraryFromMeSidebar() {
        closeMeSidebar()
        openTripLibraryFromHome()
    }

    public mutating func closeTripLibrary() {
        isTripLibraryPresented = false
    }

    public var canOpenMeSidebarFromEdgeDrag: Bool {
        let isPrimarySurface =
            !isTripNowPresented &&
            !isTripAlbumPresented &&
            !isTripLibraryPresented &&
            selectedPlaceStopID == nil &&
            selectedWatchPlanDetailID == nil &&
            pendingOverlayDestination == nil
        return isPrimarySurface && (activeView == .home || activeView == .watch)
    }

    public mutating func completeMeSidebarDrag(fromLeftEdge: Bool, translationX: Double, sidebarWidth: Double) {
        guard fromLeftEdge, canOpenMeSidebarFromEdgeDrag else { return }
        if translationX > sidebarWidth * 0.4 {
            isMeSidebarOpen = true
        }
    }

    public mutating func openTripAlbum() {
        isTripAlbumPresented = true
        tripAlbumReturnDestination = .primarySurface
        tripAlbumPresentationLayer = .primarySurface
    }

    public mutating func openTripAlbumFromHome() {
        isTripNowPresented = false
        isTripLibraryPresented = false
        isTripAlbumPresented = true
        selectedPlaceStopID = nil
        selectedWatchPlanDetailID = nil
        pendingOverlayDestination = nil
        tripAlbumReturnDestination = .primarySurface
        tripAlbumPresentationLayer = .primarySurface
    }

    public mutating func openTripAlbumFromConversation() {
        isTripNowPresented = false
        isTripAlbumPresented = true
        selectedPlaceStopID = nil
        selectedWatchPlanDetailID = nil
        pendingOverlayDestination = nil
        tripAlbumReturnDestination = .conversation
        tripAlbumPresentationLayer = .conversationTopOverlay
    }

    public mutating func requestTripAlbumFromTripNow() {
        isTripNowPresented = false
        isTripAlbumPresented = false
        selectedPlaceStopID = nil
        selectedWatchPlanDetailID = nil
        pendingOverlayDestination = .tripAlbum
        tripAlbumReturnDestination = .primarySurface
        tripAlbumPresentationLayer = .primarySurface
    }

    public mutating func completePendingOverlayTransition() {
        guard let pendingOverlayDestination else { return }
        switch pendingOverlayDestination {
        case .tripAlbum:
            isTripAlbumPresented = true
        }
        self.pendingOverlayDestination = nil
    }

    @discardableResult
    public mutating func closeTripAlbum() -> TripAlbumReturnDestination {
        let destination = tripAlbumReturnDestination
        isTripAlbumPresented = false
        selectedPlaceStopID = nil
        selectedWatchPlanDetailID = nil
        pendingOverlayDestination = nil
        tripAlbumReturnDestination = .primarySurface
        tripAlbumPresentationLayer = .primarySurface
        return destination
    }

    public mutating func openWatchPlanDetailFromTripAlbum(planID: String) {
        guard isTripAlbumPresented else { return }
        selectedWatchPlanDetailID = planID
    }

    public mutating func closeWatchPlanDetail() {
        selectedWatchPlanDetailID = nil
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
        .init(view: .home, title: HomeTripPhase.pendingDeparture.slogan, bottomClearance: floatingLayerClearance),
        .init(view: .watch, title: "盯盘", bottomClearance: floatingLayerClearance),
        .init(view: .create, title: "你想去哪？", bottomClearance: 150)
    ]
}

public enum SidebarGestureAttachment: String, Codable, Equatable, Sendable {
    case simultaneous
    case edgeOverlay
}

public enum FloatingGlassHitPolicy {
    public static let decorativeChromeAllowsHitTesting = false
    public static let sidebarGestureAttachment: SidebarGestureAttachment = .edgeOverlay
    public static let sidebarEdgeActivationWidth = 18
}

public enum SwipeDeleteRowDragResult: String, Codable, Equatable, Sendable {
    case revealDelete
    case close
}

public struct SwipeDeleteRowIntent: Codable, Equatable, Sendable {
    public static let revealWidth: Double = 78
    public private(set) var offsetX: Double
    private var suppressNextTap: Bool

    public init(offsetX: Double = 0, suppressNextTap: Bool = false) {
        self.offsetX = offsetX
        self.suppressNextTap = suppressNextTap
    }

    public mutating func updateDrag(translationX: Double) {
        if translationX < 0 {
            offsetX = max(-Self.revealWidth, translationX)
        } else if offsetX < 0 {
            offsetX = min(0, -Self.revealWidth + translationX)
        }
    }

    public mutating func completeDrag(translationX: Double, predictedEndTranslationX: Double) -> SwipeDeleteRowDragResult {
        let wasHorizontalSwipe = abs(translationX) >= 12 || abs(predictedEndTranslationX) >= 24
        suppressNextTap = wasHorizontalSwipe
        let shouldReveal = translationX < -32 || predictedEndTranslationX < -72
        offsetX = shouldReveal ? -Self.revealWidth : 0
        return shouldReveal ? .revealDelete : .close
    }

    public mutating func consumeTapToOpen() -> Bool {
        if suppressNextTap {
            suppressNextTap = false
            return false
        }
        guard offsetX == 0 else {
            offsetX = 0
            return false
        }
        return true
    }

    public mutating func reset() {
        offsetX = 0
        suppressNextTap = false
    }
}

public struct TripLibrarySelectionState: Codable, Equatable, Sendable {
    public private(set) var isSelectionMode: Bool
    public private(set) var selectedTripIDs: Set<String>

    public init(isSelectionMode: Bool = false, selectedTripIDs: Set<String> = []) {
        self.isSelectionMode = isSelectionMode
        self.selectedTripIDs = selectedTripIDs
    }

    public var canDeleteSelection: Bool {
        isSelectionMode && !selectedTripIDs.isEmpty
    }

    public mutating func enterSelectionMode() {
        isSelectionMode = true
    }

    public mutating func exitSelectionMode() {
        isSelectionMode = false
        selectedTripIDs.removeAll()
    }

    public mutating func toggleTrip(id: String) {
        guard isSelectionMode else { return }
        if selectedTripIDs.contains(id) {
            selectedTripIDs.remove(id)
        } else {
            selectedTripIDs.insert(id)
        }
    }

    public mutating func consumeSelectedTripIDsForDeletion() -> Set<String> {
        let ids = selectedTripIDs
        exitSelectionMode()
        return ids
    }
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

    // #102 — explainable degradation: when the model's album JSON omits optional
    // stop fields (time / duration / meta / flags), fill explainable defaults so
    // the album still decodes and saves instead of failing or substituting a whole
    // template trip. Required fields (id / kind / name / tone) must still be present.
    private enum CodingKeys: String, CodingKey {
        case id, time, kind, name, duration, tone, meta, isWatched, isVerified, incomingLeg
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func nonEmpty(_ key: CodingKeys, default fallback: String) throws -> String {
            let value = try c.decodeIfPresent(String.self, forKey: key)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (value?.isEmpty == false) ? value! : fallback
        }
        self.init(
            id: try c.decode(String.self, forKey: .id),
            time: try nonEmpty(.time, default: "09:00"),
            kind: try c.decode(StopKind.self, forKey: .kind),
            name: try c.decode(String.self, forKey: .name),
            duration: try nonEmpty(.duration, default: "60m"),
            tone: (try? c.decode(StopTone.self, forKey: .tone)) ?? .terra,
            meta: try nonEmpty(.meta, default: "建议错峰"),
            isWatched: try c.decodeIfPresent(Bool.self, forKey: .isWatched) ?? false,
            isVerified: try c.decodeIfPresent(Bool.self, forKey: .isVerified) ?? false,
            incomingLeg: try c.decodeIfPresent(TripNowTransitLeg.self, forKey: .incomingLeg)
        )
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
        ProductDataStore.bundled.placeContentByStopID[stopID]?.description
            ?? "\(fallbackName) 是本日行程的一站。引用内容由 AI 汇总自公开来源，可能存在偏差，请以官方信息为准。"
    }

    public static func sources(for stopID: String) -> [TripPlaceSource] {
        ProductDataStore.bundled.placeContentByStopID[stopID]?.sources ?? []
    }
}

public enum TripNowMock {
    public static var kansai: TripNowTrip {
        ProductDataStore.bundled.currentTrip
    }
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

    private enum CodingKeys: String, CodingKey {
        case type
        case stop
        case id
        case text
    }

    private enum RowType: String, Codable {
        case stop
        case transit
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(RowType.self, forKey: .type)
        switch type {
        case .stop:
            self = .stop(try container.decode(ItineraryStop.self, forKey: .stop))
        case .transit:
            self = .transit(
                id: try container.decode(String.self, forKey: .id),
                text: try container.decode(String.self, forKey: .text)
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .stop(let stop):
            try container.encode(RowType.stop, forKey: .type)
            try container.encode(stop, forKey: .stop)
        case .transit(let id, let text):
            try container.encode(RowType.transit, forKey: .type)
            try container.encode(id, forKey: .id)
            try container.encode(text, forKey: .text)
        }
    }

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

    public static var kansaiDay3: ItineraryPlan {
        ProductDataStore.bundled.itineraryPlan
    }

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

    public static var preserveFushimiInariSunset: TripAdjustment {
        ProductDataStore.bundled.adjustment
    }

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
