import XCTest
@testable import FreegoPrototypeCore

final class InteractionShellTests: XCTestCase {
    func testInteractionShellStartsOnHomeWithThreePrimaryViews() {
        let state = InteractionShellState()

        XCTAssertEqual(InteractionShellState.primaryViews, [.home, .watch, .create])
        XCTAssertEqual(state.activeView, .home)
    }

    func testPlanningActionEntersCreateModeAndHomeActionReturnsHome() {
        var state = InteractionShellState()

        state.startPlanning()

        XCTAssertEqual(state.activeView, .create)
        XCTAssertEqual(state.dockMode, .compactCreate)

        state.returnHomeFromChatDock()

        XCTAssertEqual(state.activeView, .home)
        XCTAssertEqual(state.dockMode, .glass)
    }

    func testFloatingDockPresentationMatchesCreateEntryDesign() {
        var state = InteractionShellState()

        XCTAssertEqual(state.floatingDockPresentation.planIconSystemName, "paperplane.fill")
        XCTAssertTrue(state.floatingDockPresentation.usesLiquidGlass)
        XCTAssertEqual(state.floatingDockPresentation.bottomInset, 2)
        XCTAssertEqual(state.floatingDockPresentation.leftRailShape, .expandedCapsule)
        XCTAssertEqual(state.floatingDockPresentation.contentTransition, .switchInPlace)

        state.startPlanning()

        XCTAssertEqual(state.floatingDockPresentation.leftRailShape, .collapsedCircle)
        XCTAssertEqual(state.floatingDockPresentation.contentTransition, .switchInPlace)
    }

    func testFloatingChromeIsCoveredByFullScreenOverlays() {
        var state = InteractionShellState()

        XCTAssertEqual(state.floatingChromePresentation, .foregroundChromeVisible)

        _ = state.openCurrentInProgressEvent()
        XCTAssertEqual(state.floatingChromePresentation, .tripNowTakesOver)

        state.closeTripNow()
        state.openTripAlbumFromHome()
        XCTAssertEqual(state.floatingChromePresentation, .tripAlbumTakesOver)

        state.closeTripAlbum()
        state.openMeSidebar()
        XCTAssertEqual(state.floatingChromePresentation, .sidebarTakesOver)
    }

    func testPrimaryViewsHavePrototypeContentSummariesAndFloatingLayerClearance() {
        let summaries = InteractionPrototypeContent.primarySummaries

        XCTAssertEqual(summaries.map(\.view), [.home, .watch, .create])
        XCTAssertEqual(summaries.map(\.title), [HomeTripPhase.pendingDeparture.slogan, "盯盘", "你想去哪？"])
        XCTAssertTrue(summaries.allSatisfy { $0.bottomClearance >= 150 })
    }

    func testInProgressEventSwitchesAndOpensTheExpectedTarget() {
        var state = InteractionShellState()

        XCTAssertEqual(state.currentInProgressEvent.kind, .trip)
        XCTAssertEqual(state.openCurrentInProgressEvent(), .tripNow)
        XCTAssertEqual(state.tripNowPresentationStyle, .inProgressBarExpansion)

        state.showNextInProgressEvent()

        XCTAssertEqual(state.currentInProgressEvent.kind, .watch)
        XCTAssertEqual(state.openCurrentInProgressEvent(), .watch)
        XCTAssertEqual(state.activeView, .watch)
    }

    func testTripNowOpensOnTodayAndCanSwitchDaysThenClose() {
        var state = InteractionShellState()

        _ = state.openCurrentInProgressEvent()

        XCTAssertTrue(state.isTripNowPresented)
        XCTAssertEqual(TripNowMock.kansai.days.count, 6)
        XCTAssertEqual(state.selectedTripDayIndex, TripNowMock.kansai.todayIndex)
        XCTAssertEqual(state.currentTripDay(in: .kansai).theme, "京都，慢走东山")

        state.selectTripDay(index: state.selectedTripDayIndex + 1, in: .kansai)

        XCTAssertEqual(state.currentTripDay(in: .kansai).theme, "岚山与竹林深处")

        state.closeTripNow()

        XCTAssertFalse(state.isTripNowPresented)
    }

    func testTripNowGrabberDragDownDismissesPlayerPastThreshold() {
        var state = InteractionShellState()
        _ = state.openCurrentInProgressEvent()
        XCTAssertTrue(state.isTripNowPresented)

        // A small downward drag should keep the player presented.
        state.completeTripNowDrag(translationY: 40, viewHeight: 900)
        XCTAssertTrue(state.isTripNowPresented)

        // A drag past the threshold dismisses it.
        state.completeTripNowDrag(translationY: 200, viewHeight: 900)
        XCTAssertFalse(state.isTripNowPresented)
    }

    func testTripNowUpwardDragNeverDismissesPlayer() {
        var state = InteractionShellState()
        _ = state.openCurrentInProgressEvent()

        state.completeTripNowDrag(translationY: -500, viewHeight: 900)

        XCTAssertTrue(state.isTripNowPresented)
    }

    func testTripNowFusedDayHeaderHighlightsTodayAndKeepsOtherDaysSwitchable() {
        let trip = TripNowTrip.kansai

        let today = trip.fusedDayHeader(for: trip.todayIndex)

        XCTAssertEqual(today.albumTitle, "关西の初夏")
        XCTAssertEqual(today.displayMode, .integratedSingleSelectedDay)
        XCTAssertEqual(today.backgroundStyle, .albumTheme)
        XCTAssertEqual(today.backgroundOpacity, 1, accuracy: 0.001)
        XCTAssertEqual(today.swipeActivationRegion, .header)
        XCTAssertEqual(today.dayCounterLabel, "03/6")
        XCTAssertEqual(today.dayCounterTitle, "DAY")
        XCTAssertEqual(today.dayCounterLayout, .stacked)
        XCTAssertEqual(today.todayBadge, "今天")
        XCTAssertEqual(today.cityTitle, "京都")
        XCTAssertEqual(today.cityEmphasis, .prominent)
        XCTAssertEqual(today.themeTitle, "京都，慢走东山")
        XCTAssertEqual(today.absoluteDateText, "6月26日")
        XCTAssertEqual(today.pageLayout, .fullBleed)
        XCTAssertEqual(today.albumThemeColorToken, .kansaiEarlySummerCover)

        let next = trip.fusedDayHeader(for: trip.todayIndex + 1)

        XCTAssertEqual(next.dayCounterLabel, "04/6")
        XCTAssertNil(next.todayBadge)
        XCTAssertEqual(next.albumThemeColorToken, today.albumThemeColorToken)
        XCTAssertEqual(next.cityTitle, "京都")
        XCTAssertEqual(next.themeTitle, "岚山与竹林深处")
        XCTAssertEqual(next.absoluteDateText, "6月27日")
    }

    func testTripNowUsesInProgressBarAnchoredExpansionAnimation() {
        let state = InteractionShellState()
        let presentation = TripNowSurfacePresentation.inProgressBarExpansion

        XCTAssertEqual(state.tripNowPresentationStyle, .inProgressBarExpansion)
        XCTAssertEqual(presentation.anchor, .inProgressBar)
        XCTAssertTrue(presentation.animatesSourceBarChrome)
        XCTAssertTrue(presentation.coversSafeArea)
        XCTAssertEqual(presentation.backgroundSafeAreaCoverage, .allEdges)
        XCTAssertEqual(presentation.contentSafeAreaPolicy, .belowDynamicIsland)
        XCTAssertEqual(presentation.dynamicIslandContentClearance, 12)
        XCTAssertGreaterThanOrEqual(presentation.minimumDynamicIslandSafeAreaTopInset, 58)
        XCTAssertEqual(presentation.collapsedCornerRadius, 22)
        XCTAssertEqual(presentation.expandedCornerRadius, 0)
        XCTAssertEqual(presentation.expandedBackgroundOpacity, 1, accuracy: 0.001)
    }

    func testConversationPageKeepsHeaderControlsBelowDynamicIslandWithTappableTargets() {
        let presentation = ConversationPagePresentation.fullScreenAssistant

        XCTAssertGreaterThanOrEqual(presentation.headerButtonHitSize, 44)
        XCTAssertGreaterThanOrEqual(presentation.topChromePadding(safeAreaTop: 0), 67)
        XCTAssertEqual(presentation.topChromePadding(safeAreaTop: 59), 71)
        XCTAssertEqual(presentation.sessionSwitcherPresentation, .sidebar)
        XCTAssertEqual(presentation.sessionSwitcherCoverage, .fullConversationPage)
        XCTAssertEqual(presentation.sessionSwitcherWidth(containerWidth: 390), 234)
    }

    func testConversationSessionSidebarKeepsHeaderBelowDynamicIsland() {
        let presentation = ConversationPagePresentation.fullScreenAssistant

        XCTAssertGreaterThanOrEqual(presentation.sessionSwitcherTopPadding(safeAreaTop: 0), 67)
        XCTAssertEqual(presentation.sessionSwitcherTopPadding(safeAreaTop: 59), 71)
    }

    func testConversationPageLetsKeyboardMoveTheComposerWhenPresented() {
        let presentation = ConversationPagePresentation.fullScreenAssistant

        XCTAssertEqual(presentation.rootKeyboardSafeAreaPolicy(isAssistantPresented: false), .ignoredByShell)
        XCTAssertEqual(presentation.rootKeyboardSafeAreaPolicy(isAssistantPresented: true), .respectedByAssistant)
    }

    func testConversationPageDismissesKeyboardFromEmptySpaceWithoutStealingControls() {
        let presentation = ConversationPagePresentation.fullScreenAssistant

        XCTAssertEqual(presentation.keyboardDismissTargets, [.messageListBackground, .pageBackground])
        XCTAssertFalse(presentation.dismissKeyboardBeforeRunningControlActions)
        XCTAssertEqual(presentation.emptySpaceTapPolicy, .dismissKeyboardAndConsume)
    }

    func testConversationComposerRemainsFocusableWhileAssistantGenerates() {
        let presentation = ConversationPagePresentation.fullScreenAssistant

        XCTAssertEqual(presentation.composerBusyFocusPolicy, .focusableWhileGenerating)
        XCTAssertTrue(presentation.composerAllowsFocus(isBusy: true))
        XCTAssertTrue(presentation.composerAllowsFocus(isBusy: false))
    }

    func testTripNowOverflowMenuUsesGlassMenuWithShareAndAlbumActions() {
        XCTAssertEqual(TripNowOverflowMenu.presentation, .liquidGlass)
        XCTAssertEqual(TripNowOverflowMenu.buttonWidth, 34)
        XCTAssertEqual(TripNowOverflowMenu.options.map(\.title), ["分享", "查看旅行专辑"])
        XCTAssertEqual(TripNowOverflowMenu.options.map(\.systemImage), ["square.and.arrow.up", "photo.on.rectangle.angled"])
    }

    func testTripAlbumCanOpenDirectlyFromHomeOrAfterTripNowShrinksBackToSubBar() {
        var state = InteractionShellState()

        state.openTripAlbumFromHome()

        XCTAssertTrue(state.isTripAlbumPresented)
        XCTAssertFalse(state.isTripNowPresented)
        XCTAssertNil(state.pendingOverlayDestination)

        var tripState = InteractionShellState()
        _ = tripState.openCurrentInProgressEvent()

        tripState.requestTripAlbumFromTripNow()

        XCTAssertFalse(tripState.isTripNowPresented)
        XCTAssertFalse(tripState.isTripAlbumPresented)
        XCTAssertEqual(tripState.pendingOverlayDestination, .tripAlbum)

        tripState.completePendingOverlayTransition()

        XCTAssertTrue(tripState.isTripAlbumPresented)
        XCTAssertNil(tripState.pendingOverlayDestination)
    }

    func testTripAlbumOpenedFromConversationReturnsToConversationOnClose() {
        var state = InteractionShellState(activeView: .create)

        state.openTripAlbumFromConversation()

        XCTAssertTrue(state.isTripAlbumPresented)
        XCTAssertFalse(state.isTripNowPresented)
        XCTAssertEqual(state.tripAlbumPresentationLayer, .conversationTopOverlay)

        let destination = state.closeTripAlbum()

        XCTAssertEqual(destination, .conversation)
        XCTAssertFalse(state.isTripAlbumPresented)
        XCTAssertEqual(state.tripAlbumPresentationLayer, .primarySurface)
    }

    func testMeSidebarOpensFromAvatarOrEdgeDragAndClosesWithoutChangingView() {
        var state = InteractionShellState(activeView: .watch)

        state.openMeSidebar()

        XCTAssertTrue(state.isMeSidebarOpen)
        XCTAssertEqual(state.activeView, .watch)

        state.closeMeSidebar()
        state.completeMeSidebarDrag(fromLeftEdge: true, translationX: 150, sidebarWidth: 320)

        XCTAssertTrue(state.isMeSidebarOpen)

        state.closeMeSidebar()

        XCTAssertFalse(state.isMeSidebarOpen)
        XCTAssertEqual(state.activeView, .watch)
    }

    func testMeSidebarEdgeDragOnlyWorksOnHomeAndWatchPrimarySurfaces() {
        var homeState = InteractionShellState(activeView: .home)
        homeState.completeMeSidebarDrag(fromLeftEdge: true, translationX: 150, sidebarWidth: 320)

        XCTAssertTrue(homeState.isMeSidebarOpen)

        var watchState = InteractionShellState(activeView: .watch)
        watchState.completeMeSidebarDrag(fromLeftEdge: true, translationX: 150, sidebarWidth: 320)

        XCTAssertTrue(watchState.isMeSidebarOpen)

        var createState = InteractionShellState(activeView: .create)
        createState.completeMeSidebarDrag(fromLeftEdge: true, translationX: 150, sidebarWidth: 320)

        XCTAssertFalse(createState.isMeSidebarOpen)
    }

    func testMeSidebarEdgeDragIsDisabledOnOverlaySurfaces() {
        var albumState = InteractionShellState(activeView: .home)
        albumState.openTripAlbumFromHome()

        albumState.completeMeSidebarDrag(fromLeftEdge: true, translationX: 150, sidebarWidth: 320)

        XCTAssertFalse(albumState.isMeSidebarOpen)
        XCTAssertTrue(albumState.isTripAlbumPresented)

        var tripNowState = InteractionShellState(activeView: .home)
        _ = tripNowState.openCurrentInProgressEvent()
        tripNowState.completeMeSidebarDrag(fromLeftEdge: true, translationX: 150, sidebarWidth: 320)

        XCTAssertFalse(tripNowState.isMeSidebarOpen)
        XCTAssertTrue(tripNowState.isTripNowPresented)

        var libraryState = InteractionShellState(activeView: .home)
        libraryState.openTripLibraryFromHome()
        libraryState.completeMeSidebarDrag(fromLeftEdge: true, translationX: 150, sidebarWidth: 320)

        XCTAssertFalse(libraryState.isMeSidebarOpen)
        XCTAssertTrue(libraryState.isTripLibraryPresented)

        var placeState = InteractionShellState(activeView: .watch)
        placeState.openPlaceDetail(stopID: "stop-1")
        placeState.completeMeSidebarDrag(fromLeftEdge: true, translationX: 150, sidebarWidth: 320)

        XCTAssertFalse(placeState.isMeSidebarOpen)
        XCTAssertEqual(placeState.selectedPlaceStopID, "stop-1")
    }

    func testTripLibraryOpensFromHomeAllOrMeSidebar() {
        var state = InteractionShellState()

        state.openTripLibraryFromHome()

        XCTAssertTrue(state.isTripLibraryPresented)
        XCTAssertFalse(state.isMeSidebarOpen)

        state.closeTripLibrary()
        state.openMeSidebar()
        state.openTripLibraryFromMeSidebar()

        XCTAssertTrue(state.isTripLibraryPresented)
        XCTAssertFalse(state.isMeSidebarOpen)
    }

    func testTripLibrarySelectionSupportsBulkDeletionCandidates() {
        var selection = TripLibrarySelectionState()

        selection.enterSelectionMode()
        selection.toggleTrip(id: "trip-a")
        selection.toggleTrip(id: "trip-b")

        XCTAssertEqual(selection.selectedTripIDs, ["trip-a", "trip-b"])
        XCTAssertTrue(selection.canDeleteSelection)

        selection.toggleTrip(id: "trip-a")

        XCTAssertEqual(selection.selectedTripIDs, ["trip-b"])

        let ids = selection.consumeSelectedTripIDsForDeletion()

        XCTAssertEqual(ids, ["trip-b"])
        XCTAssertFalse(selection.isSelectionMode)
        XCTAssertTrue(selection.selectedTripIDs.isEmpty)
        XCTAssertFalse(selection.canDeleteSelection)
    }

    func testSwipeDeleteRowIntentSeparatesHorizontalDragFromOpeningTrip() {
        var intent = SwipeDeleteRowIntent()

        intent.updateDrag(translationX: -54)
        let dragResult = intent.completeDrag(translationX: -54, predictedEndTranslationX: -86)

        XCTAssertEqual(dragResult, .revealDelete)
        XCTAssertFalse(intent.consumeTapToOpen())
        XCTAssertEqual(intent.offsetX, -78)

        intent.reset()

        XCTAssertTrue(intent.consumeTapToOpen())
        XCTAssertEqual(intent.offsetX, 0)
    }

    func testSwipeDeleteRowIntentResetClosesRevealedDeleteState() {
        var intent = SwipeDeleteRowIntent()

        // Reveal delete button
        intent.updateDrag(translationX: -54)
        let dragResult = intent.completeDrag(translationX: -54, predictedEndTranslationX: -86)
        XCTAssertEqual(dragResult, .revealDelete)
        XCTAssertEqual(intent.offsetX, -SwipeDeleteRowIntent.revealWidth)

        // Simulate delete button tap resetting the row
        intent.reset()

        XCTAssertEqual(intent.offsetX, 0)
        XCTAssertTrue(intent.consumeTapToOpen())
    }

    func testAlbumAndPlaceDetailOverlayStackKeepsTripContext() {
        var state = InteractionShellState()
        _ = state.openCurrentInProgressEvent()

        state.openTripAlbum()
        state.openPlaceDetail(stopID: "fushimi-tripnow")

        XCTAssertTrue(state.isTripAlbumPresented)
        XCTAssertEqual(state.selectedPlaceStopID, "fushimi-tripnow")
        XCTAssertEqual(state.selectedPlaceDetail(in: .kansai)?.name, "伏见稻荷大社")
        XCTAssertFalse(TripPlaceSources.sources(for: "fushimi-tripnow").isEmpty)

        state.closePlaceDetail()

        XCTAssertNil(state.selectedPlaceStopID)
        XCTAssertTrue(state.isTripAlbumPresented)

        state.closeTripAlbum()

        XCTAssertFalse(state.isTripAlbumPresented)
    }

    func testTripAlbumCanPresentWatchPlanDetailWithoutLeavingAlbum() {
        var state = InteractionShellState(activeView: .create)

        state.openTripAlbumFromConversation()
        state.openWatchPlanDetailFromTripAlbum(planID: "watch-plan-trip-1")

        XCTAssertTrue(state.isTripAlbumPresented)
        XCTAssertEqual(state.selectedWatchPlanDetailID, "watch-plan-trip-1")
        XCTAssertEqual(state.activeView, .create)
        XCTAssertEqual(state.tripAlbumPresentationLayer, .conversationTopOverlay)

        state.closeWatchPlanDetail()

        XCTAssertNil(state.selectedWatchPlanDetailID)
        XCTAssertTrue(state.isTripAlbumPresented)

        state.closeTripAlbum()

        XCTAssertFalse(state.isTripAlbumPresented)
        XCTAssertNil(state.selectedWatchPlanDetailID)
    }

    func testFloatingGlassChromeDoesNotInterceptDockControls() {
        XCTAssertFalse(FloatingGlassHitPolicy.decorativeChromeAllowsHitTesting)
        XCTAssertEqual(FloatingGlassHitPolicy.sidebarGestureAttachment, .edgeOverlay)
        XCTAssertLessThanOrEqual(FloatingGlassHitPolicy.sidebarEdgeActivationWidth, 20)

        var state = InteractionShellState()
        state.completeMeSidebarDrag(fromLeftEdge: false, translationX: 220, sidebarWidth: 320)

        XCTAssertFalse(state.isMeSidebarOpen)
        XCTAssertEqual(state.activeView, .home)
    }
}
