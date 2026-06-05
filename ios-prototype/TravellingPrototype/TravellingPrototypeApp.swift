import SwiftUI

@main
struct TravellingPrototypeApp: App {
    var body: some Scene {
        WindowGroup {
            PrototypeRoot()
        }
    }
}

struct PrototypeRoot: View {
    @State private var shellState = InteractionShellState()
    @Namespace private var tripNowExpansionNamespace

    private let playerExpansionAnimation = Animation.interpolatingSpring(stiffness: 230, damping: 27)
    private let overlayFollowUpDelay: TimeInterval = 0.28

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                switch shellState.activeView {
                case .home:
                    HomeScreen(route: .constant(.home)) {
                        shellState.openMeSidebar()
                    } onOpenAlbum: {
                        shellState.openTripAlbumFromHome()
                    }
                        .transition(.opacity)
                case .watch:
                    WatchScreen(route: .constant(.watch)) {
                        shellState.openMeSidebar()
                    }
                        .transition(.opacity)
                case .create:
                    CreateScreen(route: .constant(.create))
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if shellState.isTripNowPresented {
                TripNowRoutePlayer(shellState: $shellState, trip: .kansai, expansionNamespace: tripNowExpansionNamespace)
                .transition(.playerExpansion)
                .ignoresSafeArea()
                .zIndex(10)
            }

            if shellState.isTripAlbumPresented {
                TripAlbumOverlay(trip: .kansai) {
                    shellState.closeTripAlbum()
                } onOpenStop: { stop in
                    shellState.openPlaceDetail(stopID: stop.id)
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .zIndex(11)
            }

            if let stop = shellState.selectedPlaceDetail(in: .kansai) {
                PlaceDetailSheet(stop: stop) {
                    shellState.closePlaceDetail()
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(12)
            }

            if shellState.isMeSidebarOpen {
                MeSidebarOverlay {
                    shellState.closeMeSidebar()
                }
                .transition(.move(edge: .leading).combined(with: .opacity))
                .zIndex(18)
            }

            FloatingGlassLayer(shellState: $shellState, tripNowExpansionNamespace: tripNowExpansionNamespace)
                .padding(.horizontal, 16)
                .padding(.bottom, CGFloat(shellState.floatingDockPresentation.bottomInset))
                .zIndex(shellState.floatingChromePresentation == .foregroundChromeVisible ? 30 : 1)
        }
        .background(DS.paper)
        .ignoresSafeArea(.keyboard)
        .animation(.snappy(duration: 0.28), value: shellState.activeView)
        .animation(.snappy(duration: 0.28), value: shellState.isMeSidebarOpen)
        .animation(playerExpansionAnimation, value: shellState.isTripNowPresented)
        .animation(.snappy(duration: 0.24), value: shellState.isTripAlbumPresented)
        .simultaneousGesture(
            DragGesture(minimumDistance: 10)
                .onEnded { value in
                    shellState.completeMeSidebarDrag(
                        fromLeftEdge: value.startLocation.x < 26,
                        translationX: value.translation.width,
                        sidebarWidth: 320
                    )
                }
        )
        .onChange(of: shellState.isTripNowPresented) { _, isPresented in
            guard !isPresented, shellState.pendingOverlayDestination == .tripAlbum else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + overlayFollowUpDelay) {
                guard shellState.pendingOverlayDestination == .tripAlbum else { return }
                shellState.completePendingOverlayTransition()
            }
        }
    }
}

struct PlayerExpansionTransition: ViewModifier {
    let isActive: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(isActive ? 0.16 : 1, anchor: .bottom)
            .offset(y: isActive ? 392 : 0)
            .opacity(isActive ? 0.98 : 1)
            .blur(radius: isActive ? 8 : 0)
            .clipShape(RoundedRectangle(cornerRadius: CGFloat(isActive ? TripNowSurfacePresentation.inProgressBarExpansion.collapsedCornerRadius : TripNowSurfacePresentation.inProgressBarExpansion.expandedCornerRadius), style: .continuous))
    }
}

extension AnyTransition {
    static var playerExpansion: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: PlayerExpansionTransition(isActive: true),
                identity: PlayerExpansionTransition(isActive: false)
            ),
            removal: .modifier(
                active: PlayerExpansionTransition(isActive: true),
                identity: PlayerExpansionTransition(isActive: false)
            )
        )
    }
}

enum DS {
    static let paper = Color(hex: 0xF8F5EE)
    static let paper2 = Color(hex: 0xF0ECE2)
    static let card = Color(hex: 0xFFFDF8)
    static let ink = Color(hex: 0x3B352D)
    static let ink2 = Color(hex: 0x756C60)
    static let ink3 = Color(hex: 0xA39B90)
    static let hairline = Color(hex: 0xE4DDD2)
    static let brand = Color(hex: 0x3F8066)
    static let brandDeep = Color(hex: 0x2F6C55)
    static let brandTint = Color(hex: 0xE0F2EA)
    static let terra = Color(hex: 0xC07050)
    static let terraTint = Color(hex: 0xF5E1D6)
    static let ochre = Color(hex: 0xD3AA55)
    static let ochreTint = Color(hex: 0xF6EBCD)
    static let sage = Color(hex: 0xA8C7B2)
    static let sky = Color(hex: 0x9DC4D9)

    static func serif(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

func stopToneColor(_ tone: StopTone) -> Color {
    switch tone {
    case .terra: DS.terra
    case .sand: DS.ochre
    case .sage: DS.sage
    case .sky: DS.sky
    }
}

func albumThemeColor(_ token: TripAlbumThemeColorToken) -> Color {
    switch token {
    case .kansaiEarlySummerCover:
        Color(hex: 0x8B736C)
    }
}

func stopKindIcon(_ kind: StopKind) -> String {
    switch kind {
    case .restaurant: "fork.knife"
    case .lodging: "bed.double"
    case .attraction: "mappin"
    case .transportation: "tram"
    case .nature: "mountain.2"
    }
}

func stopKindColor(_ kind: StopKind) -> Color {
    switch kind {
    case .restaurant: DS.ochre
    case .lodging: DS.sky
    case .attraction: DS.terra
    case .transportation: DS.brand
    case .nature: DS.sage
    }
}

struct PrototypeShell<Content: View>: View {
    let title: String?
    let subtitle: String?
    let showsBack: Bool
    let trailing: String?
    let content: Content

    init(title: String? = nil, subtitle: String? = nil, showsBack: Bool = false, trailing: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.showsBack = showsBack
        self.trailing = trailing
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            if title != nil || showsBack {
                HeaderBar(title: title ?? "", subtitle: subtitle, showsBack: showsBack, trailing: trailing)
            }
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DS.paper)
    }
}

struct HeaderBar: View {
    let title: String
    let subtitle: String?
    let showsBack: Bool
    let trailing: String?

    var body: some View {
        HStack(spacing: 12) {
            if showsBack {
                IconButton(systemName: "chevron.left")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(title.count > 8 ? .system(size: 17, weight: .semibold) : DS.serif(20))
                    .foregroundStyle(DS.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DS.ink3)
                }
            }
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.brandDeep)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }
}

struct PrototypeTabBar: View {
    @Binding var selection: TravelAppRoute
    private let items = BottomNavigationModel.designReferenceItems

    var body: some View {
        let layout = BottomNavigationLayout(selection: selection)

        HStack(spacing: 0) {
            ForEach(items, id: \.route) { item in
                let presentation = layout.presentation(for: item.route)

                Button {
                    selection = item.route
                } label: {
                    VStack(spacing: item.isPrimary ? 0 : 4) {
                        Image(systemName: item.systemImage)
                            .font(.system(size: item.isPrimary ? 24 : 20, weight: .semibold))
                            .frame(width: item.isPrimary ? 52 : 38, height: item.isPrimary ? 52 : 34)
                            .background(item.isPrimary ? DS.brand : Color.clear)
                            .foregroundStyle(item.isPrimary ? .white : (selection == item.route ? DS.brand : DS.ink3))
                            .clipShape(RoundedRectangle(cornerRadius: item.isPrimary ? 18 : 10, style: .continuous))
                            .shadow(color: presentation.castsShadow ? DS.brand.opacity(0.30) : .clear, radius: 11, y: 6)
                            .offset(y: CGFloat(presentation.verticalOffset))
                        if !item.isPrimary {
                            Text(item.title)
                                .font(.system(size: 10, weight: selection == item.route ? .semibold : .medium))
                                .foregroundStyle(selection == item.route ? DS.brand : DS.ink3)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 9)
        .padding(.bottom, 12)
        .background(DS.card.opacity(0.92))
        .overlay(alignment: .top) {
            Rectangle().fill(DS.hairline).frame(height: 1)
        }
    }
}

struct FloatingGlassLayer: View {
    @Binding var shellState: InteractionShellState
    let tripNowExpansionNamespace: Namespace.ID

    var body: some View {
        VStack(spacing: 10) {
            InProgressBar(
                event: shellState.currentInProgressEvent,
                canGoPrevious: shellState.inProgressIndex > 0,
                canGoNext: shellState.inProgressIndex < InProgressEvents.designReference.count - 1,
                isTripNowPresented: shellState.isTripNowPresented,
                expansionNamespace: tripNowExpansionNamespace
            ) {
                shellState.showPreviousInProgressEvent()
            } onNext: {
                shellState.showNextInProgressEvent()
            } onOpen: {
                _ = shellState.openCurrentInProgressEvent()
            }

            Group {
                switch shellState.dockMode {
                case .glass:
                    GlassDock(active: shellState.activeView) { selected in
                        shellState.activeView = selected
                    } onPlan: {
                        shellState.startPlanning()
                    }
                case .compactCreate:
                    ChatDock {
                        shellState.returnHomeFromChatDock()
                    } onSend: {
                        shellState.returnHomeFromChatDock()
                    }
                }
            }
            .animation(.spring(response: 0.34, dampingFraction: 0.78), value: shellState.dockMode)
        }
    }
}

struct InProgressBar: View {
    let event: InProgressEvent
    let canGoPrevious: Bool
    let canGoNext: Bool
    let isTripNowPresented: Bool
    let expansionNamespace: Namespace.ID
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onOpen: () -> Void

    private var accent: Color {
        event.kind == .trip ? DS.brand : DS.terra
    }

    private var icon: String {
        event.kind == .trip ? "mountain.2" : "airplane"
    }

    private var ctaIcon: String {
        event.kind == .trip ? "location.north" : "gauge.with.dots.needle.bottom.50percent"
    }

    var body: some View {
        HStack(spacing: 11) {
            Button(action: canGoPrevious ? onPrevious : {}) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(canGoPrevious ? DS.ink2 : DS.ink3.opacity(0.35))
                    .frame(width: 18, height: 42)
            }
            .buttonStyle(.plain)

            Button(action: onOpen) {
                HStack(spacing: 11) {
                    PhotoBlock(tone: event.kind == .trip ? DS.sage : DS.terra, height: 42, overlay: AnyView(
                        Image(systemName: icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(DS.ink2.opacity(0.72))
                    ))
                    .frame(width: 42)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(accent)
                                .frame(width: 7, height: 7)
                            Text(event.tag)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(accent)
                            Text(event.title)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(DS.ink)
                                .lineLimit(1)
                        }
                        Text(event.subtitle)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(DS.ink3)
                            .lineLimit(1)
                        ProgressView(value: event.progress)
                            .tint(accent)
                            .scaleEffect(x: 1, y: 0.55, anchor: .center)
                    }

                    Image(systemName: ctaIcon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 38, height: 38)
                        .background(accent.opacity(0.12))
                        .clipShape(Circle())
                }
            }
            .buttonStyle(.plain)

            Button(action: canGoNext ? onNext : {}) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(canGoNext ? DS.ink2 : DS.ink3.opacity(0.35))
                    .frame(width: 18, height: 42)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .liquidGlass(cornerRadius: 22)
        .matchedGeometryEffect(
            id: TripNowExpansionGeometry.surfaceID,
            in: expansionNamespace,
            properties: .frame,
            anchor: .bottom,
            isSource: event.kind == .trip && !isTripNowPresented
        )
        .scaleEffect(event.kind == .trip && isTripNowPresented ? 1.08 : 1, anchor: .bottom)
        .offset(y: event.kind == .trip && isTripNowPresented ? -18 : 0)
        .opacity(event.kind == .trip && isTripNowPresented ? 0 : 1)
        .animation(.interpolatingSpring(stiffness: 230, damping: 27), value: isTripNowPresented)
    }
}

enum TripNowExpansionGeometry {
    static let surfaceID = "trip-now-in-progress-surface"
}

struct TripNowRoutePlayer: View {
    @Binding var shellState: InteractionShellState
    let trip: TripNowTrip
    let expansionNamespace: Namespace.ID

    @State private var dragOffset: CGFloat = 0

    var body: some View {
        let presentation = TripNowSurfacePresentation.inProgressBarExpansion

        GeometryReader { geo in
            ZStack {
                TripNowSurfaceBackground(trip: trip, opacity: presentation.expandedBackgroundOpacity)

                VStack(spacing: 0) {
                    // Draggable grabber — pull down to dismiss the player.
                    Capsule()
                        .fill(DS.hairline)
                        .frame(width: 40, height: 5)
                        .frame(maxWidth: .infinity)
                        .padding(.top, max(geo.safeAreaInsets.top, CGFloat(presentation.minimumDynamicIslandSafeAreaTopInset)) + CGFloat(presentation.dynamicIslandContentClearance))
                        .padding(.bottom, 6)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 4)
                                .onChanged { value in
                                    dragOffset = max(0, value.translation.height)
                                }
                                .onEnded { value in
                                    shellState.completeTripNowDrag(
                                        translationY: value.translation.height,
                                        viewHeight: geo.size.height
                                    )
                                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                                        dragOffset = 0
                                    }
                                }
                        )

                    TabView(selection: Binding(
                        get: { shellState.selectedTripDayIndex },
                        set: { shellState.selectTripDay(index: $0, in: trip) }
                    )) {
                        ForEach(Array(trip.days.enumerated()), id: \.offset) { index, day in
                            TripNowUnifiedDayPage(
                                header: trip.fusedDayHeader(for: index),
                                day: day,
                                index: index,
                                trip: trip,
                                onAlbum: { shellState.requestTripAlbumFromTripNow() },
                                onOpenStop: { stop in shellState.openPlaceDetail(stopID: stop.id) }
                            )
                            .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .matchedGeometryEffect(
                id: TripNowExpansionGeometry.surfaceID,
                in: expansionNamespace,
                properties: .frame,
                anchor: .bottom,
                isSource: shellState.isTripNowPresented
            )
            .offset(y: dragOffset)
        }
        .ignoresSafeArea()
    }
}

struct TripNowSurfaceBackground: View {
    let trip: TripNowTrip
    let opacity: Double

    var body: some View {
        ZStack {
            albumThemeColor(trip.albumThemeColorToken)
                .opacity(opacity)
            LinearGradient(
                colors: [.white.opacity(0.18), .clear, .black.opacity(0.05)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .ignoresSafeArea(.container, edges: .all)
    }
}

struct TripNowUnifiedDayPage: View {
    let header: TripNowFusedDayHeader
    let day: TripNowDay
    let index: Int
    let trip: TripNowTrip
    let onAlbum: () -> Void
    let onOpenStop: (TripNowStop) -> Void

    var body: some View {
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) {
                            Circle().fill(DS.brandDeep).frame(width: 7, height: 7)
                            Text("行程中")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(DS.brandDeep)
                            Text("·")
                                .foregroundStyle(DS.ink3.opacity(0.7))
                            Button(action: onAlbum) {
                                Text(header.albumTitle)
                                    .font(DS.serif(18))
                                    .foregroundStyle(DS.ink)
                            }
                            .buttonStyle(.plain)
                            Spacer()
                            Menu {
                                Button {
                                } label: {
                                    Label(TripNowOverflowMenu.options[0].title, systemImage: TripNowOverflowMenu.options[0].systemImage)
                                }
                                Button(action: onAlbum) {
                                    Label(TripNowOverflowMenu.options[1].title, systemImage: TripNowOverflowMenu.options[1].systemImage)
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(DS.ink2)
                                    .frame(width: CGFloat(TripNowOverflowMenu.buttonWidth), height: 34)
                            }
                            .buttonStyle(.plain)
                            .liquidGlass(cornerRadius: 17)
                            .accessibilityLabel("更多")
                        }

                        HStack(alignment: .bottom, spacing: 14) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(header.dayCounterTitle)
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundStyle(DS.ink3)
                                    .tracking(1)
                                Text(header.dayCounterLabel)
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .foregroundStyle(DS.ink)
                            }

                            Text(header.cityTitle)
                                .font(DS.serif(38))
                                .foregroundStyle(DS.ink)

                            if let todayBadge = header.todayBadge {
                                Text(todayBadge)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(DS.brandDeep)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(.white.opacity(0.50))
                                    .clipShape(Capsule())
                                    .padding(.bottom, 4)
                            }
                            Spacer()
                        }

                        Text(header.themeTitle)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(DS.ink2)
                            .lineLimit(1)

                        HStack(spacing: 7) {
                            Image(systemName: "calendar")
                            Text(header.absoluteDateText)
                            Text("·")
                                .opacity(0.55)
                            Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                            Text(header.stopCountText)
                            Spacer()
                            Image(systemName: "hand.draw")
                            Text("左右滑动切换")
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DS.ink3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.top, 2)
                    .padding(.bottom, 16)

                    TripMiniMap(day: day)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 8)

                    TripStopList(stops: day.stops, onOpenStop: onOpenStop)
                        .padding(.horizontal, 18)
                        .padding(.top, 6)
                        .padding(.bottom, 34)
                }
                .frame(minHeight: geo.size.height, alignment: .top)
            }
        }
    }
}

struct TripDayHeader: View {
    let day: TripNowDay
    let index: Int
    let trip: TripNowTrip

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                SectionLabel("DAY \(String(format: "%02d", index + 1)) / \(trip.days.count)")
                if index == trip.todayIndex {
                    Badge(title: "今天", color: DS.brand, inverted: true)
                }
            }
            Text(day.theme)
                .font(DS.serif(28))
                .foregroundStyle(DS.ink)
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                Text("6月\(24 + index)日")
                Text("·")
                    .opacity(0.5)
                Image(systemName: "mappin")
                Text(day.city)
                Text("·")
                    .opacity(0.5)
                Text("\(day.stops.count) 站")
            }
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(DS.ink3)
        }
    }
}

struct TripMiniMap: View {
    let day: TripNowDay

    var body: some View {
        GeometryReader { geo in
            let points = mapPoints(count: day.stops.count, size: geo.size)
            ZStack {
                DiagonalStripes(color: stopToneColor(day.tone))
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to: first)
                    for point in points.dropFirst() {
                        path.addLine(to: point)
                    }
                }
                .stroke(DS.ink.opacity(0.55), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [2, 9]))

                ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                    ZStack {
                        Circle().fill(.white)
                        Circle().stroke(DS.terra, lineWidth: 1.5)
                        Text("\(index + 1)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(DS.terra)
                    }
                    .frame(width: 26, height: 26)
                    .position(point)
                }

                Text("MAP · 当日路线")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(DS.ink2.opacity(0.72))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.white.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(10)
            }
        }
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hairline))
    }

    private func mapPoints(count: Int, size: CGSize) -> [CGPoint] {
        guard count > 0 else { return [] }
        return (0..<count).map { index in
            let progress = CGFloat(index) / CGFloat(max(1, count - 1))
            return CGPoint(
                x: 42 + progress * max(1, size.width - 84),
                y: 54 + sin(progress * .pi * 1.3) * 26 + CGFloat(index % 2) * 28
            )
        }
    }
}

struct TripStopList: View {
    let stops: [TripNowStop]
    let onOpenStop: (TripNowStop) -> Void

    var body: some View {
        VStack(spacing: 4) {
            ForEach(stops) { stop in
                if let leg = stop.incomingLeg {
                    TripTransitLegRow(leg: leg)
                }
                TripStopRow(stop: stop, onOpen: onOpenStop)
            }
        }
    }
}

struct TripTransitLegRow: View {
    let leg: TripNowTransitLeg

    var body: some View {
        HStack(spacing: 9) {
            Rectangle()
                .fill(DS.hairline)
                .frame(width: 2, height: 22)
            Image(systemName: leg.mode == "步行" ? "location.north" : "tram")
                .font(.system(size: 12, weight: .semibold))
            Text("\(leg.mode) \(leg.duration) · \(leg.distance)")
                .font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(DS.ink3)
        .padding(.leading, 46)
        .padding(.vertical, 2)
    }
}

struct TripStopRow: View {
    let stop: TripNowStop
    let onOpen: (TripNowStop) -> Void

    var body: some View {
        Button {
            onOpen(stop)
        } label: {
            HStack(alignment: .center, spacing: 10) {
                Text(stop.time)
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(DS.ink2)
                    .frame(width: 38, alignment: .trailing)

                HStack(spacing: 12) {
                    PhotoBlock(tone: stopToneColor(stop.tone), height: 56, overlay: AnyView(
                        Image(systemName: stopKindIcon(stop.kind))
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(DS.ink2.opacity(0.64))
                    ))
                    .frame(width: 56)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: stopKindIcon(stop.kind))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(stopKindColor(stop.kind))
                            Text("\(stop.kind.rawValue) · \(stop.duration)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(DS.ink3)
                            if stop.isWatched {
                                Image(systemName: "gauge.with.dots.needle.bottom.50percent")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(DS.brand)
                            }
                        }
                        Text(stop.name)
                            .font(DS.serif(16.5))
                            .foregroundStyle(DS.ink)
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            if stop.isVerified {
                                Image(systemName: "checkmark.circle")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(DS.brand)
                            }
                            Text(stop.meta)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(DS.ink3)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    VStack(spacing: 3) {
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule().fill(DS.ink3.opacity(0.55)).frame(width: 16, height: 2)
                        }
                    }
                }
                .padding(11)
                .background(DS.card)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hairline))
            }
        }
        .buttonStyle(.plain)
    }
}

struct TripAlbumOverlay: View {
    let trip: TripNowTrip
    let onClose: () -> Void
    let onOpenStop: (TripNowStop) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(DS.ink2)
                        .frame(width: 38, height: 38)
                        .background(DS.card)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(DS.hairline))
                }
                .buttonStyle(.plain)
                Spacer()
                IconButton(systemName: "square.and.arrow.up")
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 6)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    VStack(spacing: 14) {
                        PhotoBlock(tone: albumThemeColor(trip.albumThemeColorToken), height: 236, overlay: AnyView(
                            LinearGradient(colors: [.white.opacity(0.10), .clear, .black.opacity(0.30)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        ))
                        .frame(width: 236)
                        .shadow(color: .black.opacity(0.20), radius: 22, y: 14)
                        Text(trip.title)
                            .font(DS.serif(28))
                            .foregroundStyle(DS.ink)
                        Text(trip.subtitle)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DS.brandDeep)
                        Text("6 天 · 旅人 AI 规划 · 2026")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(DS.ink3)
                    }

                    ForEach(Array(trip.days.enumerated()), id: \.offset) { index, day in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                Text("第 \(index + 1) 天")
                                    .font(DS.serif(19))
                                    .foregroundStyle(DS.ink)
                                Text("\(day.city) · \(day.theme)")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(DS.ink3)
                                    .lineLimit(1)
                                Spacer()
                            }
                            TripStopList(stops: day.stops, onOpenStop: onOpenStop)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 36)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DS.paper)
    }
}

struct PlaceDetailSheet: View {
    let stop: TripNowStop
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    PhotoBlock(tone: stopToneColor(stop.tone), height: 188, overlay: AnyView(
                        LinearGradient(colors: [.clear, .black.opacity(0.62)], startPoint: .top, endPoint: .bottom)
                    ))
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 7) {
                            Badge(title: stop.kind.rawValue, color: .black.opacity(0.45), inverted: true, icon: stopKindIcon(stop.kind))
                            Text("\(stop.time) · \(stop.duration)")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        Text(stop.name)
                            .font(DS.serif(26))
                    }
                    .foregroundStyle(.white)
                    .padding(18)

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(.black.opacity(0.36))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(14)
                }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 9) {
                            PrimaryButton(title: "导航前往", icon: "location.north")
                            SecondaryButton(title: "收藏", icon: "bookmark")
                        }
                        Text(TripPlaceSources.description(for: stop.id, fallbackName: stop.name))
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(DS.ink2)
                            .lineSpacing(5)

                        HStack(spacing: 7) {
                            Image(systemName: "sparkles")
                                .foregroundStyle(DS.brandDeep)
                            SectionLabel("资料来源 · AI 整理引用")
                        }

                        VStack(spacing: 11) {
                            ForEach(TripPlaceSources.sources(for: stop.id)) { source in
                                SourceCard(source: source)
                            }
                        }

                        Text("引用内容由 AI 汇总自公开来源，可能存在偏差，请以官方信息为准。")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(DS.ink3)
                            .lineSpacing(3)
                    }
                    .padding(20)
                }
            }
            .frame(maxHeight: UIScreen.main.bounds.height * 0.86)
            .background(DS.paper)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: .black.opacity(0.22), radius: 28, y: -10)
        }
    }
}

struct SourceCard: View {
    let source: TripPlaceSource

    var body: some View {
        HStack(spacing: 12) {
            PhotoBlock(tone: stopToneColor(source.tone), height: 58, overlay: AnyView(
                Image(systemName: "photo")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(DS.ink2.opacity(0.52))
            ))
            .frame(width: 58)

            VStack(alignment: .leading, spacing: 5) {
                Text(source.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.ink)
                    .lineLimit(2)
                Text(source.snippet)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(2)
                Label(source.source, systemImage: "globe")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(DS.brandDeep)
            }

            Image(systemName: "arrow.up.right")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(DS.ink3)
        }
        .padding(11)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(DS.hairline))
    }
}

struct MeSidebarOverlay: View {
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    AvatarButton()
                    VStack(alignment: .leading, spacing: 3) {
                        Text("林屿")
                            .font(DS.serif(22))
                            .foregroundStyle(DS.ink)
                        Text("8 段旅行 · 26 个收藏地点")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(DS.ink3)
                    }
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(DS.ink2)
                            .frame(width: 34, height: 34)
                            .background(DS.card)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(DS.hairline))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 26)
                .padding(.horizontal, 20)
                .padding(.bottom, 22)

                SidebarGroup(title: "旅行") {
                    SidebarRow(icon: "suitcase", label: "我的旅行", value: "全部 8")
                    SidebarRow(icon: "bookmark", label: "收藏地点", value: "26")
                    SidebarRow(icon: "photo.on.rectangle", label: "旅行专辑", value: "4")
                }

                SidebarGroup(title: "偏好") {
                    SidebarRow(icon: "sparkles", label: "模型记忆", value: "已记录 1 条")
                    SidebarRow(icon: "slider.horizontal.3", label: "旅行偏好", value: "适中")
                    SidebarRow(icon: "bell", label: "通知与盯盘", value: "3 项")
                }

                Spacer()

                Button(action: onClose) {
                    HStack {
                        Image(systemName: "gearshape")
                        Text("设置")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(DS.ink3)
                    }
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                    .padding(14)
                    .background(DS.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hairline))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .frame(width: 320)
            .frame(maxHeight: .infinity)
            .background(DS.paper)
            .clipShape(RoundedRectangle(cornerRadius: 0, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 28, x: 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct SidebarGroup<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title)
                .padding(.horizontal, 20)
            VStack(spacing: 0) {
                content
            }
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hairline))
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 18)
    }
}

struct SidebarRow: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(DS.brandDeep)
                .frame(width: 32, height: 32)
                .background(DS.brandTint)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(label)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(DS.ink)
            Spacer()
            Text(value)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(DS.ink3)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(DS.hairline)
                .frame(height: 1)
                .padding(.leading, 57)
        }
    }
}

struct TripNowPlaceholder: View {
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                Capsule()
                    .fill(DS.hairline)
                    .frame(width: 40, height: 5)
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(DS.ink2)
                            .frame(width: 38, height: 38)
                            .background(DS.card)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(DS.hairline))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    VStack(spacing: 2) {
                        HStack(spacing: 6) {
                            Circle().fill(DS.brand).frame(width: 7, height: 7)
                            Text("行程中")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(DS.brand)
                        }
                        Text("关西の初夏")
                            .font(DS.serif(16))
                            .foregroundStyle(DS.ink)
                    }
                    Spacer()
                    IconButton(systemName: "ellipsis")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 10)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    SectionLabel("DAY 03 / 6")
                    Text("京都，慢走东山")
                        .font(DS.serif(28))
                        .foregroundStyle(DS.ink)
                    Text("TripNow 路线播放器入口已接入；Day 横滑、MiniMap 和 StopList 会在 #8 完成。")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(DS.ink2)
                        .lineSpacing(5)
                    PhotoBlock(tone: DS.terra, height: 156, label: "MAP · 当日路线")
                    TripRow(title: "伏见稻荷大社", subtitle: "千本鸟居 · 电车 18 分", note: "下一站", badge: "17:00", tone: DS.terra, badgeColor: DS.brand)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 36)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DS.paper)
    }
}

struct GlassDock: View {
    let active: InteractionPrimaryView
    let onTab: (InteractionPrimaryView) -> Void
    let onPlan: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            HStack(spacing: 0) {
                GlassDockTab(title: "主页", systemName: "house", active: active == .home) {
                    onTab(.home)
                }
                GlassDockTab(title: "盯盘", systemName: "gauge.with.dots.needle.bottom.50percent", active: active == .watch) {
                    onTab(.watch)
                }
            }
            .frame(height: 62)
            .padding(.horizontal, 8)
            .liquidGlass(cornerRadius: 30)

            Button(action: onPlan) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(DS.brandDeep)
                    .frame(width: 62, height: 62)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .liquidGlass(cornerRadius: 31)
            .accessibilityLabel("新增行程")
        }
    }
}

struct GlassDockTab: View {
    let title: String
    let systemName: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: systemName)
                    .font(.system(size: 22, weight: active ? .semibold : .medium))
                Text(title)
                    .font(.system(size: 10.5, weight: active ? .bold : .medium))
            }
            .foregroundStyle(active ? DS.brand : DS.ink3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.plain)
    }
}

struct ChatDock: View {
    let onHome: () -> Void
    let onSend: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            Button(action: onHome) {
                Image(systemName: "house")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(DS.ink)
                    .frame(width: 62, height: 62)
            }
            .buttonStyle(.plain)
            .liquidGlass(cornerRadius: 31)
            .accessibilityLabel("返回主页")

            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(DS.brandDeep)
                Text("拿不定主意？直接对话")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(1)
                Spacer()
                Button(action: onSend) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(DS.brand)
                        .clipShape(Circle())
                        .shadow(color: DS.brand.opacity(0.32), radius: 10, y: 4)
                }
                .buttonStyle(.plain)
            }
            .frame(height: 62)
            .padding(.leading, 18)
            .padding(.trailing, 8)
            .liquidGlass(cornerRadius: 31)
        }
    }
}

struct LiquidGlassModifier: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(DS.card.opacity(0.18))
                    )
                    .overlay(alignment: .topLeading) {
                        RadialGradient(
                            colors: [.white.opacity(0.72), .white.opacity(0.20), .clear],
                            center: .topLeading,
                            startRadius: 0,
                            endRadius: 110
                        )
                        .blendMode(.screen)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(.white.opacity(0.68), lineWidth: 1)
                    .allowsHitTesting(false)
            )
            .overlay(alignment: .topLeading) {
                LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.05), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.14), radius: 22, y: 10)
            .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    }
}

extension View {
    func liquidGlass(cornerRadius: CGFloat) -> some View {
        modifier(LiquidGlassModifier(cornerRadius: cornerRadius))
    }
}

struct IconButton: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(DS.ink2)
            .frame(width: 40, height: 40)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(DS.hairline))
    }
}

struct AvatarButton: View {
    var showsName = false

    var body: some View {
        HStack(spacing: 9) {
            ZStack {
                PhotoBlock(tone: DS.sage, height: 42)
                    .frame(width: 42)
                    .clipShape(Circle())
                Text("林")
                    .font(DS.serif(18))
                    .foregroundStyle(DS.brandDeep)
            }
            if showsName {
                VStack(alignment: .leading, spacing: 1) {
                    Text("我的")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DS.ink3)
                    Text("林屿")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DS.ink)
                }
            }
        }
    }
}

struct Chip: View {
    let title: String
    var active = false
    var icon: String?

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
            }
            Text(title)
                .font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(active ? DS.brandDeep : DS.ink2)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(active ? DS.brandTint : DS.card)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(active ? DS.brand : DS.hairline, lineWidth: active ? 1.5 : 1))
    }
}

struct Badge: View {
    let title: String
    var color: Color = DS.brand
    var inverted = false
    var icon: String?

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
            }
            Text(title)
                .font(.system(size: 11, weight: .bold))
        }
        .foregroundStyle(inverted ? .white : color)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(inverted ? color : color.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

struct PhotoBlock: View {
    var tone: Color = DS.terra
    var height: CGFloat
    var label: String = ""
    var overlay: AnyView?

    var body: some View {
        ZStack {
            DiagonalStripes(color: tone)
            if let overlay {
                overlay
            } else if !label.isEmpty {
                VStack(spacing: 7) {
                    Image(systemName: "photo")
                    Text(label.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                }
                .foregroundStyle(DS.ink2.opacity(0.55))
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct DiagonalStripes: View {
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack {
                color.opacity(0.42)
                Path { path in
                    let width = geo.size.width
                    let height = geo.size.height
                    var x: CGFloat = -height
                    while x < width + height {
                        path.move(to: CGPoint(x: x, y: height))
                        path.addLine(to: CGPoint(x: x + height, y: 0))
                        x += 28
                    }
                }
                .stroke(color.opacity(0.35), lineWidth: 14)
            }
        }
    }
}

struct PrimaryButton: View {
    let title: String
    var icon: String = "arrow.right"

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
            Image(systemName: icon)
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(DS.brand)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: DS.brand.opacity(0.22), radius: 15, y: 7)
    }
}

struct HomeScreen: View {
    @Binding var route: TravelAppRoute
    var onOpenMe: () -> Void = {}
    var onOpenAlbum: () -> Void = {}

    var body: some View {
        PrototypeShell {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .center) {
                        Button(action: onOpenMe) {
                            AvatarButton(showsName: true)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        IconButton(systemName: "bell")
                    }
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("六月 · 上海多云")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DS.ink3)
                        Text("你好，准备出发")
                            .font(DS.serif(31))
                            .foregroundStyle(DS.ink)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        SectionLabel("即将出发")
                        Button(action: onOpenAlbum) {
                            VStack(spacing: 0) {
                                PhotoBlock(tone: albumThemeColor(.kansaiEarlySummerCover), height: 188, overlay: AnyView(
                                    ZStack(alignment: .bottomLeading) {
                                        LinearGradient(colors: [.clear, .black.opacity(0.52)], startPoint: .top, endPoint: .bottom)
                                        VStack(alignment: .leading, spacing: 5) {
                                            Badge(title: "盯盘中", color: .black.opacity(0.5), inverted: true, icon: "gauge.with.dots.needle.bottom.50percent")
                                                .padding(.bottom, 62)
                                            HStack(alignment: .bottom) {
                                                VStack(alignment: .leading, spacing: 3) {
                                                    Text("关西の初夏")
                                                        .font(DS.serif(24))
                                                    Text("大阪 · 京都 · 奈良 · 6 天")
                                                        .font(.system(size: 13, weight: .medium))
                                                }
                                                Spacer()
                                                VStack(spacing: 0) {
                                                    Text("12").font(.system(size: 30, weight: .bold))
                                                    Text("天后").font(.system(size: 11, weight: .medium))
                                                }
                                            }
                                        }
                                        .foregroundStyle(.white)
                                        .padding(16)
                                    }
                                ))
                                HStack(spacing: 10) {
                                    Image(systemName: "chart.line.downtrend.xyaxis")
                                        .foregroundStyle(DS.brandDeep)
                                        .frame(width: 34, height: 34)
                                        .background(DS.brandTint)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("机票较昨日 ↓ ¥220")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(DS.ink)
                                        Text("建议 6/12-6/15 下单 · 置信中")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(DS.ink3)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundStyle(DS.ink3)
                                }
                                .padding(14)
                                .background(DS.card)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 24).stroke(DS.hairline))
                            .shadow(color: .black.opacity(0.08), radius: 18, y: 12)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack {
                        SectionLabel("我的旅行")
                        Spacer()
                        Text("全部 8")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.brandDeep)
                    }

                    VStack(spacing: 12) {
                        Button(action: onOpenAlbum) {
                            TripRow(title: "滇西环线", subtitle: "大理 · 丽江 · 香格里拉", note: "第 3 天 / 8", badge: "行程中", tone: DS.sage, badgeColor: DS.brand)
                        }
                        .buttonStyle(.plain)
                        Button(action: onOpenAlbum) {
                            TripRow(title: "周末·莫干山", subtitle: "裸心谷 · 露营", note: "已写游记", badge: "已完成", tone: DS.ochre, badgeColor: DS.ink3)
                        }
                        .buttonStyle(.plain)
                        Button(action: onOpenAlbum) {
                            TripRow(title: "北海道·雪", subtitle: "札幌 · 小樽 · 富良野", note: "5 个停留点", badge: "草稿", tone: DS.sky, badgeColor: DS.ochre)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, CGFloat(InteractionPrototypeContent.floatingLayerClearance))
            }
        }
    }
}

struct SectionLabel: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.system(size: 12, weight: .bold))
            .tracking(1.2)
            .foregroundStyle(DS.ink3)
    }
}

struct TripRow: View {
    let title: String
    let subtitle: String
    let note: String
    let badge: String
    let tone: Color
    let badgeColor: Color

    var body: some View {
        HStack(spacing: 13) {
            PhotoBlock(tone: tone, height: 64, label: "cover")
                .frame(width: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(DS.serif(17))
                    .foregroundStyle(DS.ink)
                Text(subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(1)
                Text(note)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DS.ink3)
            }
            Spacer()
            Badge(title: badge, color: badgeColor)
        }
        .padding(10)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hairline))
    }
}

struct CreateScreen: View {
    @Binding var route: TravelAppRoute
    private let themes = ["自然风光", "美食探店", "历史古迹", "摄影出片", "户外徒步", "人文艺术", "夜生活", "温泉康养"]
    private let active = ["自然风光", "美食探店", "摄影出片"]
    private let transport = [("飞机", "airplane"), ("轨道", "tram"), ("水路", "sailboat"), ("公路", "car"), ("推荐", "sparkles")]
    private let stay = [("酒店", "bed.double"), ("民宿", "house"), ("推荐", "sparkles")]

    var body: some View {
        PrototypeShell {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    Text("你想去哪？")
                        .font(DS.serif(30))
                        .foregroundStyle(DS.ink)
                        .padding(.top, 4)
                    RouteCard()
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            SectionLabel("节奏")
                            Spacer()
                            Text("继承上次")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(DS.ink3)
                        }
                        PaceSlider()
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            SectionLabel("主题")
                            Spacer()
                            Text("多选")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(DS.ink3)
                        }
                        FlowLayout(items: themes) { theme in
                            Chip(title: theme, active: active.contains(theme))
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            SectionLabel("交通偏好")
                            Spacer()
                            Text("单选")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(DS.ink3)
                        }
                        FlowLayout(items: transport.map(\.0)) { title in
                            Chip(title: title, active: title == "飞机", icon: transport.first { $0.0 == title }?.1)
                        }
                        .frame(height: 48)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            SectionLabel("住宿偏好")
                            Spacer()
                            Text("单选")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(DS.ink3)
                        }
                        FlowLayout(items: stay.map(\.0)) { title in
                            Chip(title: title, active: title == "民宿", icon: stay.first { $0.0 == title }?.1)
                        }
                        .frame(height: 48)
                    }
                    HStack(spacing: 12) {
                        StepperCard(label: "总人数", value: "2", unit: "人")
                        PickerCard(label: "预算", value: "舒适")
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 150)
            }
            .background(DS.paper2)
        }
    }
}

struct RouteCard: View {
    var body: some View {
        VStack(spacing: 0) {
            RouteLine(icon: "location.north", color: DS.brand, label: "出发地", value: "上海（当前定位）", trailing: "target")
            Divider().background(DS.hairline).padding(.leading, 36)
            RouteLine(icon: "mappin", color: DS.terra, label: "目的地", value: "大阪 · 京都 · 奈良", trailing: "plus")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hairline))
    }
}

struct RouteLine: View {
    let icon: String
    let color: Color
    let label: String
    let value: String
    let trailing: String

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DS.ink3)
                Text(value)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DS.ink)
            }
            Spacer()
            Image(systemName: trailing)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(trailing == "plus" ? DS.brandDeep : DS.ink3)
        }
        .padding(.vertical, 13)
    }
}

struct PaceSlider: View {
    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(DS.paper2).frame(height: 8)
                    Capsule().fill(DS.brand).frame(width: geo.size.width * 0.52, height: 8)
                    Circle()
                        .fill(.white)
                        .frame(width: 24, height: 24)
                        .overlay(Circle().stroke(DS.brand, lineWidth: 2))
                        .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
                        .offset(x: geo.size.width * 0.52 - 12)
                }
            }
            .frame(height: 24)
            HStack {
                Text("休闲")
                Spacer()
                Text("适中").foregroundStyle(DS.brandDeep).fontWeight(.semibold)
                Spacer()
                Text("特种兵")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(DS.ink3)
        }
        .padding(.horizontal, 4)
    }
}

struct PickerCard: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(label)
            HStack {
                Text(value)
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(DS.ink3)
            }
            .padding(14)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hairline))
        }
    }
}

struct StepperCard: View {
    let label: String
    let value: String
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(label)
            HStack {
                SmallSquareButton(systemName: "minus")
                Spacer()
                Text(value)
                    .font(.system(size: 16, weight: .semibold))
                Text(unit)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.ink3)
                    .padding(.leading, -4)
                Spacer()
                SmallSquareButton(systemName: "plus", highlighted: true)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hairline))
        }
    }
}

struct SmallSquareButton: View {
    let systemName: String
    var highlighted = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(highlighted ? DS.brandDeep : DS.ink2)
            .frame(width: 30, height: 30)
            .background(DS.paper)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(DS.hairline))
    }
}

struct FlowLayout<Data: RandomAccessCollection, Content: View>: View where Data.Element: Hashable {
    let items: Data
    let content: (Data.Element) -> Content

    var body: some View {
        var width = CGFloat.zero
        var height = CGFloat.zero

        return GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                ForEach(Array(items), id: \.self) { item in
                    content(item)
                        .padding(.trailing, 8)
                        .padding(.bottom, 8)
                        .alignmentGuide(.leading) { dimensions in
                            if width + dimensions.width > geometry.size.width {
                                width = 0
                                height -= dimensions.height
                            }
                            let result = width
                            if item == items.last {
                                width = 0
                            } else {
                                width += dimensions.width
                            }
                            return result
                        }
                        .alignmentGuide(.top) { _ in
                            let result = height
                            if item == items.last {
                                height = 0
                            }
                            return result
                        }
                }
            }
        }
        .frame(height: 104)
    }
}

struct PlanScreen: View {
    @Binding var route: TravelAppRoute
    @Binding var plan: ItineraryPlan
    @State private var editing = false

    var body: some View {
        PrototypeShell(title: "关西の初夏", subtitle: "6 天 · 已就近优化", showsBack: true, trailing: "分享") {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    DayTabs()
                    HStack(alignment: .center) {
                        Text("第 3 天 · 京都东山")
                            .font(DS.serif(20))
                            .foregroundStyle(DS.ink)
                        Spacer()
                        if !editing {
                            Text("约 6.5h · ¥120")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(DS.ink3)
                        }
                        Button {
                            withAnimation(.snappy) {
                                editing.toggle()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: editing ? "checkmark" : "slider.horizontal.3")
                                Text(editing ? "完成" : "编辑")
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(editing ? .white : DS.ink2)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(editing ? DS.brand : DS.card)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(editing ? .clear : DS.hairline, lineWidth: 1.5))
                            .shadow(color: editing ? DS.brand.opacity(0.22) : .clear, radius: 10, y: 4)
                        }
                        .buttonStyle(.plain)
                    }
                    VStack(spacing: 8) {
                        ForEach(plan.rows) { row in
                            PlanStopView(row: row, editing: editing) { stopID in
                                try? plan.removeStop(id: stopID)
                            }
                        }
                    }
                    if editing {
                        VStack(spacing: 10) {
                            Button {} label: {
                                HStack {
                                    Image(systemName: "plus")
                                    Text("加入地点")
                                }
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(DS.brandDeep)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hairline, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
                            }
                            .buttonStyle(.plain)

                            Button { route = .adjust } label: {
                                HStack {
                                    Image(systemName: "sparkles")
                                    Text("对话调整 · 连接旅途变更")
                                }
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(DS.brandDeep)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(DS.brandTint)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        Button { route = .decide } label: {
                            HStack {
                                Image(systemName: "sparkles")
                                Text("旅途中遇到变化，打开决策助手")
                                Spacer()
                                Image(systemName: "chevron.right")
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DS.brandDeep)
                            .padding(15)
                            .background(DS.brandTint)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 114)
            }
            .background(editing ? DS.paper2 : DS.paper)
        }
    }
}

struct DayTabs: View {
    private let days = [("1", "大阪"), ("2", "大阪"), ("3", "京都"), ("4", "京都"), ("5", "奈良"), ("6", "奈良")]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    VStack(spacing: 1) {
                        Text("DAY")
                            .font(.system(size: 10, weight: .bold))
                        Text(day.0)
                            .font(.system(size: 19, weight: .bold))
                        Text(day.1)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(index == 2 ? .white : DS.ink3)
                    .frame(width: 52, height: 66)
                    .background(index == 2 ? DS.brand : DS.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(index == 2 ? .clear : DS.hairline))
                }
            }
        }
    }
}

struct PlanStopView: View {
    let row: ItineraryRow
    let editing: Bool
    let onDelete: (String) -> Void

    var body: some View {
        switch row {
        case .transit(_, let text):
            HStack(spacing: 10) {
                Rectangle().fill(DS.hairline).frame(width: 2, height: 26)
                Image(systemName: "location.north.line")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DS.ink3)
                Text(text)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.ink3)
                Spacer()
            }
            .padding(.leading, 49)
            .opacity(editing ? 0.45 : 1)
        case .stop(let stop):
            HStack(alignment: .center, spacing: 13) {
                if editing {
                    VStack(spacing: 3) {
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule().fill(DS.ink3).frame(width: 14, height: 2)
                        }
                    }
                    .opacity(0.55)
                } else {
                    Text(stop.time)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(DS.ink2)
                        .frame(width: 40, alignment: .trailing)
                        .padding(.top, 14)
                }
                HStack(spacing: 12) {
                    PhotoBlock(tone: color(for: stop.tone), height: 54)
                        .frame(width: 54)
                    VStack(alignment: .leading, spacing: 3) {
                        if editing {
                            Text(stop.time)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(DS.ink3)
                        }
                        HStack(spacing: 5) {
                            Image(systemName: icon(for: stop.kind))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(DS.terra)
                            Text("\(stop.kind.rawValue) · \(stop.duration)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(DS.ink3)
                        }
                        Text(stop.name)
                            .font(DS.serif(17))
                        Text(stop.meta)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DS.ink3)
                    }
                    Spacer()
                    if editing {
                        Button {
                            onDelete(stop.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .background(DS.terra)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                    } else if stop.isWatched {
                        Image(systemName: "gauge.with.dots.needle.bottom.50percent")
                            .foregroundStyle(DS.brand)
                    }
                }
                .padding(11)
                .background(DS.card)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(editing ? DS.hairline.opacity(0.95) : DS.hairline, lineWidth: editing ? 1.5 : 1))
            }
        }
    }

    func icon(for kind: StopKind) -> String {
        stopKindIcon(kind)
    }

    func color(for tone: StopTone) -> Color {
        stopToneColor(tone)
    }
}

struct AdjustScreen: View {
    @Binding var route: TravelAppRoute
    @Binding var plan: ItineraryPlan
    @Binding var adjustmentMemory: [AdjustmentMemoryEvent]

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar(title: "调整行程", subtitle: "第 3 天 · 京都东山", showsBack: false, trailing: "盯盘已暂停")
                .overlay(alignment: .leading) {
                    Button {
                        route = .plan
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(DS.ink2)
                            .frame(width: 40, height: 40)
                            .background(DS.card)
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 13).stroke(DS.hairline))
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 20)
                }

            HStack(spacing: 12) {
                Image(systemName: "clock")
                    .foregroundStyle(DS.brandDeep)
                    .frame(width: 38, height: 38)
                    .background(DS.brandTint)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("当前：清水寺 · 14:20")
                        .font(.system(size: 14, weight: .semibold))
                    Text("原计划 13:30 离开 · 已超 50 分钟")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DS.ink3)
                }
                Spacer()
                Circle()
                    .fill(DS.terra)
                    .frame(width: 10, height: 10)
                    .shadow(color: DS.terra.opacity(0.35), radius: 0, x: 0, y: 0)
            }
            .padding(14)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hairline))
            .padding(.horizontal, 20)
            .padding(.bottom, 14)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    ChatBubble(
                        icon: "sparkles",
                        text: "看起来清水寺逛得比预期久。后面怎么调？说说发生了什么。",
                        isUser: false
                    )

                    FlowLayout(items: ["多逛了约 1 小时", "有个地方关门了", "太累想少一站", "天气变差了"]) { chip in
                        Chip(title: chip, active: chip == "多逛了约 1 小时")
                    }
                    .padding(.leading, 42)

                    ChatBubble(
                        icon: nil,
                        text: TripAdjustment.preserveFushimiInariSunset.userReason,
                        isUser: true
                    )

                    VStack(alignment: .leading, spacing: 12) {
                        ChatBubble(
                            icon: "sparkles",
                            text: "没问题，日落大约 19:10，伏见稻荷需要 2 小时。我帮你调整了：",
                            isUser: false
                        )
                        VStack(spacing: 8) {
                            AdjustmentDiffRow(icon: "xmark", title: "删除 · 二年坂午后闲逛", note: "省 45 分钟", color: DS.terra, background: DS.terraTint)
                            AdjustmentDiffRow(icon: "clock", title: "压缩 · 午餐至 30 分钟", note: "建议打包带走", color: DS.ochre, background: DS.ochreTint)
                            AdjustmentDiffRow(icon: "checkmark", title: "保留 · 伏见稻荷 · 17:00 到", note: "能赶上日落", color: DS.brand, background: DS.brandTint)
                        }
                        .padding(.leading, 42)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }

            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    SecondaryButton(title: "再改改", icon: "arrow.uturn.backward")
                    Button {
                        let event = plan.accept(.preserveFushimiInariSunset)
                        adjustmentMemory.append(event)
                        route = .plan
                    } label: {
                        PrimaryButton(title: "采用新路线", icon: "checkmark")
                    }
                    .buttonStyle(.plain)
                }
                Text("建议仅供参考，变更不可强制要求最终结果")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DS.ink3)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
        }
        .background(DS.paper2)
    }
}

struct ChatBubble: View {
    let icon: String?
    let text: String
    let isUser: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if isUser {
                Spacer(minLength: 44)
            } else {
                Image(systemName: icon ?? "sparkles")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.brandDeep)
                    .frame(width: 32, height: 32)
                    .background(DS.brandTint)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            Text(text)
                .font(.system(size: 14, weight: .medium))
                .lineSpacing(4)
                .foregroundStyle(isUser ? .white : DS.ink)
                .padding(.horizontal, 15)
                .padding(.vertical, 13)
                .background(isUser ? DS.brand : DS.card)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(isUser ? .clear : DS.hairline))

            if !isUser {
                Spacer(minLength: 24)
            }
        }
    }
}

struct AdjustmentDiffRow: View {
    let icon: String
    let title: String
    let note: String
    let color: Color
    let background: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 18)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DS.ink)
            Spacer()
            Text(note)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DS.ink3)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

struct MeScreen: View {
    let memory: [AdjustmentMemoryEvent]

    var body: some View {
        PrototypeShell(title: "我的", subtitle: "原型记忆 · \(memory.count) 条") {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    SectionLabel("调整偏好记忆")
                    if memory.isEmpty {
                        Text("采用一次新路线后，这里会显示结构化行程调整记忆。")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(DS.ink2)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(DS.card)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    } else {
                        ForEach(memory) { event in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(event.dayTitle)
                                    .font(DS.serif(17))
                                Text(event.acceptedRouteSummary)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(DS.ink2)
                                ForEach(event.preferenceSignals, id: \.self) { signal in
                                    Badge(title: signal, color: DS.brand)
                                }
                            }
                            .padding(16)
                            .background(DS.card)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hairline))
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 114)
            }
        }
    }
}

struct DecideScreen: View {
    @Binding var route: TravelAppRoute

    var body: some View {
        PrototypeShell(title: "决策助手", subtitle: "京都 · 第 3 天 14:20", showsBack: true, trailing: "快速") {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("你的问题")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DS.ink3)
                        Text("时间不太够，故宫和景山只能去一个，怎么选？")
                            .font(DS.serif(17))
                            .foregroundStyle(DS.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(15)
                    .background(DS.card)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hairline))

                    DecisionOption(
                        recommended: true,
                        title: "方案 A · 保清水寺，舍景山",
                        saving: "省 1.5h",
                        points: [
                            ("checkmark", "仍可赶上伏见稻荷日落", true),
                            ("checkmark", "步行更少，节奏轻松", true),
                            ("xmark", "本次错过景山夜景", false)
                        ]
                    )

                    DecisionOption(
                        recommended: false,
                        title: "方案 B · 两个都去",
                        saving: "压缩午餐 30 分",
                        points: [
                            ("checkmark", "景点全保留", true),
                            ("xmark", "伏见稻荷可能错过日落", false),
                            ("xmark", "全天偏赶", false)
                        ]
                    )

                    Text("建议仅供参考，由你做最终决定")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DS.ink3)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 114)
            }
        }
    }
}

struct DecisionOption: View {
    let recommended: Bool
    let title: String
    let saving: String
    let points: [(String, String, Bool)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if recommended {
                Badge(title: "推荐", color: DS.brand, inverted: true, icon: "sparkles")
                    .offset(y: -4)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(DS.serif(17))
                Spacer()
                Text(saving)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(recommended ? DS.brandDeep : DS.ink2)
            }
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                HStack(spacing: 8) {
                    Image(systemName: point.0)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(point.2 ? DS.brand : DS.terra)
                        .frame(width: 15)
                    Text(point.1)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(point.2 ? DS.ink2 : DS.ink3)
                }
            }
            Text("采用此方案")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(recommended ? .white : DS.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(recommended ? DS.brand : .clear)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(recommended ? .clear : DS.hairline, lineWidth: 1.5))
        }
        .padding(16)
        .background(recommended ? DS.brandTint : DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(recommended ? DS.brand : DS.hairline, lineWidth: recommended ? 1.5 : 1))
    }
}

struct JournalScreen: View {
    @Binding var route: TravelAppRoute
    private let stops: [JournalStop] = [
        .init(name: "清水寺", time: "09:00", tone: DS.terra, done: true, open: false),
        .init(name: "二年坂 · 三年坂", time: "11:00", tone: DS.ochre, done: true, open: true),
        .init(name: "京豆庵 汤豆腐", time: "12:30", tone: DS.sage, done: true, open: false),
        .init(name: "伏见稻荷大社", time: "15:00", tone: DS.terra, done: false, open: false),
        .init(name: "鸭川夜色", time: "19:00", tone: DS.sky, done: false, open: false)
    ]

    var body: some View {
        PrototypeShell(title: "打卡 · 第 3 天", subtitle: "京都东山 · 6 月 26 日", showsBack: true, trailing: "3 / 5") {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(Array(stops.enumerated()), id: \.offset) { index, stop in
                        JournalStopView(stop: stop, isLast: index == stops.count - 1)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 114)
            }
        }
    }
}

struct JournalStop {
    let name: String
    let time: String
    let tone: Color
    let done: Bool
    let open: Bool
}

struct JournalStopView: View {
    let stop: JournalStop
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(stop.done ? DS.brand : DS.card)
                        .overlay(Circle().stroke(stop.done ? .clear : DS.hairline, lineWidth: 1.5))
                    if stop.done {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 28, height: 28)
                if !isLast {
                    Rectangle()
                        .fill(DS.hairline)
                        .frame(width: 2, height: stop.open ? 122 : 32)
                }
            }

            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 10) {
                    PhotoBlock(tone: stop.tone, height: 42)
                        .frame(width: 42)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(stop.name)
                            .font(DS.serif(16))
                            .foregroundStyle(stop.done ? DS.ink : DS.ink3)
                        Text(stop.done ? "\(stop.time) · 已打卡" : stop.time)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DS.ink3)
                    }
                    Spacer()
                    if !stop.done {
                        Text("打卡")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DS.brandDeep)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .overlay(Capsule().stroke(DS.brand, lineWidth: 1.5))
                    }
                }

                if stop.open {
                    VStack(alignment: .leading, spacing: 11) {
                        Text("石板坂道上人很多，和 @阿 May 在 @三年坂 吃了抹茶可丽饼")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DS.ink2)
                            .lineSpacing(4)
                        HStack(spacing: 8) {
                            PhotoBlock(tone: DS.ochre, height: 62).frame(width: 62)
                            PhotoBlock(tone: DS.terra, height: 62).frame(width: 62)
                            RoundedRectangle(cornerRadius: 11)
                                .stroke(DS.hairline, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                                .frame(width: 62, height: 62)
                                .overlay(Image(systemName: "camera").foregroundStyle(DS.ink3))
                        }
                    }
                    .padding(13)
                    .background(DS.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hairline))
                }
            }
            .padding(.bottom, stop.open ? 12 : 16)
        }
    }
}

struct WatchScreen: View {
    @Binding var route: TravelAppRoute
    var onOpenMe: () -> Void = {}
    private let items = [
        WatchItem(icon: "airplane", title: "上海 → 大阪", subtitle: "机票 · 6.24", price: "¥438", delta: "↓ ¥220", tag: "建议下单", color: DS.brand, trend: [560, 540, 520, 505, 488, 470, 455, 440, 438]),
        WatchItem(icon: "bed.double", title: "MIMARU 京都", subtitle: "住宿 · 3 晚", price: "¥1,860", delta: "↑ ¥140", tag: "价格回升", color: DS.terra, trend: [1600, 1650, 1700, 1720, 1780, 1800, 1860]),
        WatchItem(icon: "mappin", title: "环球影城门票", subtitle: "门票 · 1 日券", price: "¥520", delta: "持平", tag: "已达目标价", color: DS.brand, trend: [520, 518, 522, 520, 519, 520, 520])
    ]

    var body: some View {
        PrototypeShell {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Button(action: onOpenMe) {
                            AvatarButton()
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        IconButton(systemName: "plus")
                    }
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("盯盘")
                            .font(DS.serif(31))
                            .foregroundStyle(DS.ink)
                        Text("关西の初夏 · 3 项监控中")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DS.ink3)
                    }

                    HStack(spacing: 13) {
                        Image(systemName: "chart.line.downtrend.xyaxis")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(.white.opacity(0.20))
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("本次旅行已为你省下 ¥360")
                                .font(.system(size: 15, weight: .semibold))
                            Text("2 项处于建议下单时段")
                                .font(.system(size: 12.5, weight: .medium))
                                .opacity(0.9)
                        }
                        Spacer()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .background(DS.brand)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    VStack(spacing: 12) {
                        ForEach(items) { item in
                            WatchMonitorCard(item: item)
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, CGFloat(InteractionPrototypeContent.floatingLayerClearance))
            }
        }
    }
}

struct WatchItem: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let subtitle: String
    let price: String
    let delta: String
    let tag: String
    let color: Color
    let trend: [CGFloat]
}

struct WatchMonitorCard: View {
    let item: WatchItem

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: item.icon)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(DS.ink2)
                .frame(width: 44, height: 44)
                .background(DS.paper2)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.ink)
                Text(item.subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.ink3)
                Badge(title: item.tag, color: item.color)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Sparkline(values: item.trend, color: item.color)
                    .frame(width: 86, height: 34)
                Text(item.price)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(DS.ink)
                Text(item.delta)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(item.color)
            }
        }
        .padding(14)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hairline))
    }
}

struct Sparkline: View {
    let values: [CGFloat]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let low = values.min() ?? 0
            let high = values.max() ?? 1
            let range = max(1, high - low)
            let step = values.count > 1 ? geo.size.width / CGFloat(values.count - 1) : 0
            let points = values.enumerated().map { index, value in
                CGPoint(
                    x: CGFloat(index) * step,
                    y: geo.size.height - ((value - low) / range * (geo.size.height - 6)) - 3
                )
            }

            Path { path in
                guard let first = points.first else { return }
                path.move(to: first)
                for point in points.dropFirst() {
                    path.addLine(to: point)
                }
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }
}

struct SecondaryButton: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
            Text(title)
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(DS.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hairline, lineWidth: 1.5))
    }
}

struct Legend: View {
    let title: String
    let color: Color
    let dashed: Bool

    init(_ title: String, _ color: Color, dashed: Bool) {
        self.title = title
        self.color = color
        self.dashed = dashed
    }

    var body: some View {
        HStack(spacing: 5) {
            Rectangle()
                .fill(dashed ? .clear : color)
                .frame(width: 14, height: 2)
                .overlay(Rectangle().stroke(color, style: StrokeStyle(lineWidth: 2, dash: dashed ? [4, 3] : [])))
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DS.ink2)
        }
    }
}

struct PriceChart: View {
    private let hist: [CGFloat] = [560, 548, 572, 540, 520, 535, 510, 498, 505, 488, 476, 492, 470, 455, 462, 448, 440, 452, 438]
    private let pred: [CGFloat] = [438, 433, 440, 449, 458, 472, 486, 480, 492, 506, 515, 520]

    var body: some View {
        GeometryReader { geo in
            let minY: CGFloat = 400
            let maxY: CGFloat = 590
            let count = hist.count + pred.count - 1
            let size = geo.size
            let pad: CGFloat = 14
            let plotHeight = size.height - 36
            let x: (Int) -> CGFloat = { i in pad + CGFloat(i) / CGFloat(count) * (size.width - pad * 2) }
            let y: (CGFloat) -> CGFloat = { price in pad + (1 - (price - minY) / (maxY - minY)) * plotHeight }

            ZStack {
                ForEach([450, 500, 550], id: \.self) { value in
                    Path { path in
                        path.move(to: CGPoint(x: pad, y: y(CGFloat(value))))
                        path.addLine(to: CGPoint(x: size.width - pad, y: y(CGFloat(value))))
                    }
                    .stroke(DS.hairline, style: StrokeStyle(lineWidth: 1, dash: [3, 5]))
                }

                Rectangle()
                    .fill(DS.brand.opacity(0.10))
                    .frame(width: max(1, x(hist.count + 2) - x(hist.count - 1)), height: plotHeight)
                    .position(x: (x(hist.count - 1) + x(hist.count + 2)) / 2, y: pad + plotHeight / 2)

                chartPath(values: hist, start: 0, x: x, y: y)
                    .stroke(DS.ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

                chartPath(values: pred, start: hist.count - 1, x: x, y: y)
                    .stroke(DS.terra, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [2, 7]))

                Circle()
                    .fill(DS.brand)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .position(x: x(hist.count - 1), y: y(hist.last ?? 438))

                VStack {
                    Spacer()
                    HStack {
                        Text("近 18 天")
                        Spacer()
                        Text("建议下单").foregroundStyle(DS.brandDeep).fontWeight(.bold)
                        Spacer()
                        Text("预测 12 天")
                    }
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(DS.ink3)
                    .padding(.horizontal, 8)
                }
            }
        }
    }

    func chartPath(values: [CGFloat], start: Int, x: (Int) -> CGFloat, y: (CGFloat) -> CGFloat) -> Path {
        Path { path in
            for index in values.indices {
                let point = CGPoint(x: x(start + index), y: y(values[index]))
                if index == values.startIndex {
                    path.move(to: point)
                } else {
                    path.addLine(to: point)
                }
            }
        }
    }
}
