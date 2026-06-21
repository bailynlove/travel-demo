import SwiftUI

@main
struct FreegoPrototypeApp: App {
    var body: some Scene {
        WindowGroup {
            PrototypeRoot()
        }
    }
}

// MARK: - MNN runtime resolver (#22)
// Activates the native runtime automatically once `MNN.framework` is vendored
// (see Frameworks/README.md). Until then the app falls back to the stub.
#if MNN_ENABLED
struct NativeMNNRuntime: MNNRuntimeBridge {
    var isAvailable: Bool { true }
    func runtimeVersion() -> String? { MNNLLMBridge.runtimeVersion() }
}

func resolveMNNRuntime() -> MNNRuntimeBridge { NativeMNNRuntime() }
#else
func resolveMNNRuntime() -> MNNRuntimeBridge { UnavailableMNNRuntime() }
#endif

/// Fallback engine for the simulator / before MNN is linked, so 生成行程 and
/// 直接对话 run end-to-end without a device. On device, `resolveLLMEngine()`
/// returns `MNNLLMEngine` (real Qwen). Streams char-by-char like the real engine.
actor CannedLLMEngine: LLMEngine {
    func generate(_ prompt: Prompt, mode: ThinkMode, tools: [ToolSpec], onToken: (@Sendable (String) -> Void)?) async -> LLMResponse {
        let text: String
        if prompt.system.contains("主题标签") {
            text = "自然风光,美食探店,历史古迹,摄影出片,温泉康养,夜景漫步,町屋咖啡"
        } else if prompt.system.contains("拆解成需要搜索的项目") {
            text = """
            ```json
            {
              "searchTasks": [
                { "query": "京都 清水寺 错峰 慢游", "destination": "京都", "category": "poi", "limit": 3 },
                { "query": "京都 伏见稻荷 日落 路线", "destination": "京都", "category": "poi", "limit": 3 }
              ]
            }
            ```
            """
        } else if prompt.system.contains("阅读结构化搜索结果") {
            text = "攻略摘要：建议清晨先到清水寺错峰，午后留给东山街巷慢走，傍晚再去伏见稻荷看光线变化。"
        } else if mode == .thinking || prompt.system.contains("快速规划要点") {
            // Planning path (#101): emit a valid structured album so the success
            // path is exercised in the simulator instead of a parse failure.
            text = """
            已为你做端侧研究：清晨清水寺错峰，午后伏见稻荷看日落，避开人多。

            ```json
            {
              "title": "关西の初夏",
              "destinations": ["大阪", "京都"],
              "dayCount": 2,
              "cover": { "title": "关西の初夏", "subtitle": "大阪・京都 2 天", "themeColorToken": "kansaiEarlySummerCover" },
              "keySuggestions": ["清晨清水寺错峰", "黄昏伏见稻荷看日落"],
              "trip": {
                "title": "关西の初夏", "subtitle": "大阪・京都 2 天", "todayIndex": 0,
                "albumThemeColorToken": "kansaiEarlySummerCover",
                "days": [
                  { "id": 0, "city": "大阪", "theme": "抵达与心斋桥", "tone": "terra",
                    "stops": [ { "id": "osaka-castle", "time": "10:00", "kind": "景点", "name": "大阪城", "duration": "90m", "tone": "terra", "meta": "建议上午到达", "isWatched": false, "isVerified": true } ] },
                  { "id": 1, "city": "京都", "theme": "东山慢走", "tone": "sand",
                    "stops": [ { "id": "kiyomizu", "time": "08:30", "kind": "景点", "name": "清水寺", "duration": "120m", "tone": "sand", "meta": "建议清晨避开人流", "isWatched": true, "isVerified": true } ] }
                ]
              }
            }
            ```
            """
        } else {
            text = "建议保留核心打卡点、压缩用餐时间，约省 1.5 小时。（端侧快速模式）"
        }
        if let onToken { for character in text { onToken(String(character)) } }
        return LLMResponse(text: text, toolCalls: [], metrics: LLMResponseMetrics(prefillTokensPerSecond: 120, decodeTokensPerSecond: 40))
    }
}

#if MNN_ENABLED
func resolveLLMEngine() -> any LLMEngine {
    // Construct the on-device engine exactly once app-wide. SwiftUI may
    // re-initialize PrototypeRoot (scene rebuilds); without caching each
    // re-init built a new MNNLLMEngine, and the create page's theme generation
    // loaded the model a second time — doubling memory. The cache guarantees a
    // single shared engine for both the conversation and the create page.
    resolveLLMEngineCache.engine {
        if let config = ModelLocator.bundledConfigPath(for: .qwen2B)?.path {
            return MNNLLMEngine(configPath: config)
        }
        return CannedLLMEngine()
    }
}
#else
func resolveLLMEngine() -> any LLMEngine {
    resolveLLMEngineCache.engine { CannedLLMEngine() }
}
#endif

private let resolveLLMEngineCache = EngineCache()

struct PrototypeRoot: View {
    private let productData = ProductDataStore.bundled
    private let engine: any LLMEngine
    private let repository: SwiftDataTripRepository
    @State private var shellState: InteractionShellState
    @State private var productStore: ProductStore
    @State private var watchRuntime: WatchRuntimeState
    @State private var planningForm = CreatePlanningForm(catalog: ProductDataStore.bundled.createCatalog)
    @State private var planningMode: PlanningMode = PlanningModePresentation.fastDefault.defaultMode
    @State private var conversationStore: ConversationStore
    @State private var isConversationPresented = false
    @State private var presentedAlbumTrip: TripNowTrip?
    @State private var presentedAlbumTripID: String?

    init() {
        let resolvedEngine = resolveLLMEngine()
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
#else
        let arguments: [String] = []
#endif
        let opensWatch = arguments.contains("--freego-open-watch") || arguments.contains("--freego-open-watch-detail")
        var initialWatchRuntime = WatchRuntimeState.demo()
        if arguments.contains("--freego-open-watch-detail"), let firstPlan = initialWatchRuntime.plans.first {
            initialWatchRuntime.openPlan(id: firstPlan.id)
        }

        self.engine = resolvedEngine
        let repo = (try? SwiftDataTripRepository()) ?? (try! SwiftDataTripRepository(inMemory: true))
        self.repository = repo
        _shellState = State(initialValue: InteractionShellState(activeView: opensWatch ? .watch : .home))
        _productStore = State(initialValue: ProductStore(repository: repo))
        _watchRuntime = State(initialValue: initialWatchRuntime)
        _conversationStore = State(initialValue: ConversationStore(
            engine: resolvedEngine,
            repository: repo,
            fastPlanningLoop: FastPlanningAgentLoop(searchClient: BackendSearchSkillProxyClient())
        ))
    }

    private func openChat() -> ConversationSession {
        let session = conversationStore.resumeLatestOrCreate()
        isConversationPresented = true
        return session
    }

    private func openChat(autoSend: String?) {
        let session = openChat()
        if let autoSend { Task { await session.send(autoSend) } }
    }

    private func generateTripViaChat() {
        let request = planningForm.planningRequest()
        let mode = PlanningModePresentation.fastDefault.defaultMode
        // #96: each 生成规划 opens a brand-new conversation session.
        isConversationPresented = true
        let conversationStore = self.conversationStore
        let store = productStore
        Task {
            _ = await conversationStore.generatePlan(request: request, mode: mode, store: store)
        }
    }

    private var keyboardIgnoredEdges: Edge.Set {
        let policy = ConversationPagePresentation.fullScreenAssistant
            .rootKeyboardSafeAreaPolicy(isAssistantPresented: isConversationPresented)
        return policy == .ignoredByShell ? .all : Edge.Set()
    }

    @Namespace private var tripNowExpansionNamespace

    private var currentTrip: TripNowTrip { productStore.currentProjection }
    private var activeAlbumTrip: TripNowTrip { presentedAlbumTrip ?? currentTrip }
    private var activeAlbumTripID: String? { presentedAlbumTripID ?? productStore.currentTripID }
    private var homeContent: HomeContent { productStore.homeContent(fallback: productData.home) }

    private func openTripAlbum(id: String) {
        if let trip = productStore.projection(forTripID: id) {
            productStore.selectTrip(id: id)
            presentedAlbumTrip = trip
            presentedAlbumTripID = id
            shellState.openTripAlbumFromHome()
        }
    }

    private func deleteTrip(id: String) {
        productStore.deleteTrip(id: id)
        if shellState.isTripAlbumPresented && (presentedAlbumTripID == nil || presentedAlbumTripID == id) {
            presentedAlbumTrip = nil
            presentedAlbumTripID = nil
        }
    }

    private func deleteTrips(ids: Set<String>) {
        let deletesCurrentTrip = productStore.currentTripID.map { ids.contains($0) } ?? false
        productStore.deleteTrips(ids: ids)
        if deletesCurrentTrip || presentedAlbumTripID.map({ ids.contains($0) }) == true {
            presentedAlbumTrip = nil
            presentedAlbumTripID = nil
            _ = shellState.closeTripAlbum()
        }
    }

    private let playerExpansionAnimation = Animation.interpolatingSpring(stiffness: 230, damping: 27)
    private let overlayFollowUpDelay: TimeInterval = 0.28
    private var tripAlbumOverlayZIndex: Double {
        shellState.tripAlbumPresentationLayer == .conversationTopOverlay ? 60 : 11
    }
    private var meSidebarDragGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onEnded { value in
                guard !isConversationPresented else { return }
                shellState.completeMeSidebarDrag(
                    fromLeftEdge: value.startLocation.x < 26,
                    translationX: value.translation.width,
                    sidebarWidth: 320
                )
            }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                switch shellState.activeView {
                case .home:
                    HomeScreen(route: .constant(.home), content: homeContent) {
                        shellState.openMeSidebar()
                    } onOpenAlbum: {
                        presentedAlbumTrip = currentTrip
                        presentedAlbumTripID = productStore.currentTripID
                        shellState.openTripAlbumFromHome()
                    } onOpenTrip: { id in
                        openTripAlbum(id: id)
                    } onOpenAllTrips: {
                        shellState.openTripLibraryFromHome()
                    } onDeleteTrip: { id in
                        deleteTrip(id: id)
                    }
                        .transition(.opacity)
                case .watch:
                    WatchScreen(route: .constant(.watch), runtime: $watchRuntime) {
                        shellState.openMeSidebar()
                    }
                        .transition(.opacity)
                case .create:
                    CreateScreen(form: $planningForm, mode: $planningMode, engine: engine) {
                        openChat(autoSend: nil)
                    }
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if shellState.isTripNowPresented {
                TripNowRoutePlayer(shellState: $shellState, trip: currentTrip, expansionNamespace: tripNowExpansionNamespace)
                .transition(.playerExpansion)
                .ignoresSafeArea()
                .zIndex(10)
            }

            if shellState.isTripAlbumPresented {
                TripAlbumOverlay(
                    trip: activeAlbumTrip,
                    hasWatchItems: activeAlbumTripID.map { !productStore.watchItems(forTripID: $0).isEmpty } ?? false,
                    onClose: {
                        let destination = shellState.closeTripAlbum()
                        presentedAlbumTrip = nil
                        presentedAlbumTripID = nil
                        if destination == .conversation {
                            isConversationPresented = true
                        }
                    },
                    onOpenStop: { stop in
                        shellState.openPlaceDetail(stopID: stop.id)
                    },
                    onWatch: {
                        shellState.activeView = .watch
                        _ = shellState.closeTripAlbum()
                        presentedAlbumTrip = nil
                        presentedAlbumTripID = nil
                    }
                )
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .zIndex(tripAlbumOverlayZIndex)
            }

            if let stop = shellState.selectedPlaceDetail(in: currentTrip) {
                PlaceDetailSheet(stop: stop) {
                    shellState.closePlaceDetail()
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(12)
            }

            if shellState.isTripLibraryPresented {
                TripLibraryOverlay(
                    trips: productStore.tripSummaries(),
                    onClose: { shellState.closeTripLibrary() },
                    onOpenTrip: { id in openTripAlbum(id: id) },
                    onDeleteTrip: { id in deleteTrip(id: id) },
                    onDeleteTrips: { ids in deleteTrips(ids: ids) }
                )
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .zIndex(17)
            }

            if shellState.isMeSidebarOpen {
                MeSidebarOverlay {
                    shellState.closeMeSidebar()
                } onOpenTripLibrary: {
                    shellState.openTripLibraryFromMeSidebar()
                }
                .transition(.move(edge: .leading).combined(with: .opacity))
                .zIndex(18)
            }

            FloatingGlassLayer(shellState: $shellState, tripNowExpansionNamespace: tripNowExpansionNamespace, engine: engine, onGenerate: { generateTripViaChat() })
                .padding(.horizontal, 16)
                .padding(.bottom, CGFloat(shellState.floatingDockPresentation.bottomInset))
                .allowsHitTesting(!isConversationPresented && shellState.floatingChromePresentation == .foregroundChromeVisible)
                .allowsHitTesting(!isConversationPresented && shellState.floatingChromePresentation == .foregroundChromeVisible)
                .zIndex(shellState.floatingChromePresentation == .foregroundChromeVisible ? 30 : 1)

            if isConversationPresented, let conversation = conversationStore.currentSession {
                ConversationPage(
                    session: conversation,
                    summaries: conversationStore.summaries
                ) {
                    isConversationPresented = false
                } onSelectSession: { id in
                    _ = conversationStore.selectSession(id: id)
                } onStartNewSession: {
                    _ = conversationStore.startNewSession()
                } onOpenAlbum: { trip in
                    presentedAlbumTrip = trip
                    presentedAlbumTripID = nil
                    shellState.openTripAlbumFromConversation()
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .ignoresSafeArea(.container, edges: .all)
                .zIndex(40)
                .onDisappear {
                    conversationStore.save()
                }
            }
        }
        .background(DS.paper)
        .ignoresSafeArea(.keyboard, edges: keyboardIgnoredEdges)
        .animation(.snappy(duration: 0.28), value: shellState.activeView)
        .animation(.snappy(duration: 0.28), value: shellState.isMeSidebarOpen)
        .animation(playerExpansionAnimation, value: shellState.isTripNowPresented)
        .animation(.snappy(duration: 0.24), value: shellState.isTripAlbumPresented)
        .simultaneousGesture(meSidebarDragGesture)
        .onChange(of: shellState.isTripNowPresented) { _, isPresented in
            guard !isPresented, shellState.pendingOverlayDestination == .tripAlbum else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + overlayFollowUpDelay) {
                guard shellState.pendingOverlayDestination == .tripAlbum else { return }
                shellState.completePendingOverlayTransition()
            }
        }
        // #97: the 旅行中 bar is driven only by real in-progress trips. Re-derive
        // whenever the saved trips change (generate / delete / refresh) and on appear.
        .onChange(of: productStore.trips) { _, _ in
            shellState.inProgressEvents = productStore.inProgressEvents()
        }
        .onAppear {
            shellState.inProgressEvents = productStore.inProgressEvents()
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
    let engine: any LLMEngine
    var onGenerate: () -> Void = {}

    var body: some View {
        VStack(spacing: 10) {
            // #97: the 旅行中 bar only renders when there are real in-progress
            // trips — never a bundled mock fallback.
            if shellState.hasInProgressEvent {
                InProgressBar(
                    event: shellState.currentInProgressEvent,
                    canGoPrevious: shellState.inProgressIndex > 0,
                    canGoNext: shellState.inProgressIndex < shellState.inProgressEvents.count - 1,
                    isTripNowPresented: shellState.isTripNowPresented,
                    expansionNamespace: tripNowExpansionNamespace
                ) {
                    shellState.showPreviousInProgressEvent()
                } onNext: {
                    shellState.showNextInProgressEvent()
                } onOpen: {
                    _ = shellState.openCurrentInProgressEvent()
                }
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
                    HStack(spacing: 11) {
                        Button { shellState.returnHomeFromChatDock() } label: {
                            Image(systemName: "house")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(DS.ink)
                                .frame(width: 62, height: 62)
                        }
                        .buttonStyle(.plain)
                        .liquidGlass(cornerRadius: 31)
                        .accessibilityLabel("返回主页")

                        Button(action: onGenerate) {
                            HStack(spacing: 8) {
                                Image(systemName: "sparkles").font(.system(size: 18, weight: .semibold))
                                Text("生成行程").font(.system(size: 16, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 62)
                            .background(DS.brand)
                            .clipShape(Capsule())
                            .shadow(color: DS.brand.opacity(0.32), radius: 12, y: 5)
                        }
                        .buttonStyle(.plain)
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
    let hasWatchItems: Bool
    let onClose: () -> Void
    let onOpenStop: (TripNowStop) -> Void
    let onWatch: () -> Void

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
                if !hasWatchItems {
                    Button(action: onWatch) {
                        HStack(spacing: 4) {
                            Image(systemName: "gauge.with.dots.needle.bottom.50percent")
                                .font(.system(size: 13, weight: .semibold))
                            Text("去盯盘")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(DS.brandDeep)
                    }
                    .buttonStyle(.plain)
                }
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
                        Text("6 天 · Freego AI 规划 · 2026")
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
    let onOpenTripLibrary: () -> Void
    @AppStorage("developerMode") private var developerMode = false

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
                    Button(action: onOpenTripLibrary) {
                        SidebarRow(icon: "suitcase", label: "我的旅行", value: "全部")
                    }
                    .buttonStyle(.plain)
                    SidebarRow(icon: "bookmark", label: "收藏地点", value: "26")
                    SidebarRow(icon: "photo.on.rectangle", label: "旅行专辑", value: "4")
                }

                SidebarGroup(title: "偏好") {
                    SidebarRow(icon: "sparkles", label: "模型记忆", value: "已记录 1 条")
                    SidebarRow(icon: "slider.horizontal.3", label: "旅行偏好", value: "适中")
                    SidebarRow(icon: "bell", label: "通知与盯盘", value: "3 项")
                    // #104 — developer mode toggle (persisted). Shows PP/TG speed on
                    // the create page and under each assistant reply.
                    SidebarToggleRow(icon: "hammer", label: "开发者模式", isOn: $developerMode)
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

/// #104 — a sidebar row with a toggle (used for the developer-mode switch).
struct SidebarToggleRow: View {
    let icon: String
    let label: String
    @Binding var isOn: Bool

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
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(DS.brand)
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
    let engine: any LLMEngine
    let onHome: () -> Void

    @State private var input = ""
    @State private var reply = ""
    @State private var isBusy = false

    var body: some View {
        VStack(spacing: 8) {
            if !reply.isEmpty {
                Text(reply)
                    .font(.system(size: 13.5))
                    .foregroundStyle(DS.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(13)
                    .liquidGlass(cornerRadius: 18)
            }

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
                    TextField("拿不定主意？直接对话", text: $input)
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(DS.ink)
                        .submitLabel(.send)
                        .onSubmit(send)
                        .disabled(isBusy)
                    Spacer(minLength: 4)
                    Button(action: send) {
                        Image(systemName: isBusy ? "ellipsis" : "arrow.right")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(DS.brand)
                            .clipShape(Circle())
                            .shadow(color: DS.brand.opacity(0.32), radius: 10, y: 4)
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy || input.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .frame(height: 62)
                .padding(.leading, 18)
                .padding(.trailing, 8)
                .liquidGlass(cornerRadius: 31)
            }
        }
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isBusy else { return }
        input = ""
        reply = ""
        isBusy = true
        Task {
            let full = await QuickAssistConversation().reply(to: text, engine: engine)
            reply = full.text
            isBusy = false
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
    let content: HomeContent
    var onOpenMe: () -> Void = {}
    var onOpenAlbum: () -> Void = {}
    var onOpenTrip: (String) -> Void = { _ in }
    var onOpenAllTrips: () -> Void = {}
    var onDeleteTrip: (String) -> Void = { _ in }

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
                        Text(content.dateWeatherText)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DS.ink3)
                        Text(content.greeting)
                            .font(DS.serif(31))
                            .foregroundStyle(DS.ink)
                    }

                    // #99: 即将出发 only renders when there is a real upcoming trip.
                    if let upcoming = content.upcoming {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionLabel("即将出发")
                            Button(action: onOpenAlbum) {
                                VStack(spacing: 0) {
                                    PhotoBlock(tone: albumThemeColor(upcoming.themeColorToken), height: 188, overlay: AnyView(
                                        ZStack(alignment: .bottomLeading) {
                                            LinearGradient(colors: [.clear, .black.opacity(0.52)], startPoint: .top, endPoint: .bottom)
                                            VStack(alignment: .leading, spacing: 5) {
                                                Badge(title: upcoming.badgeTitle, color: .black.opacity(0.5), inverted: true, icon: "gauge.with.dots.needle.bottom.50percent")
                                                    .padding(.bottom, 62)
                                                HStack(alignment: .bottom) {
                                                    VStack(alignment: .leading, spacing: 3) {
                                                        Text(upcoming.title)
                                                            .font(DS.serif(24))
                                                        Text(upcoming.subtitle)
                                                            .font(.system(size: 13, weight: .medium))
                                                    }
                                                    Spacer()
                                                    VStack(spacing: 0) {
                                                        Text(upcoming.countdownNumber).font(.system(size: 30, weight: .bold))
                                                        Text(upcoming.countdownUnit).font(.system(size: 11, weight: .medium))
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
                                            Text(upcoming.watchTitle)
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundStyle(DS.ink)
                                            Text(upcoming.watchSubtitle)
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
                    }

                    HStack {
                        SectionLabel("我的旅行")
                        Spacer()
                        Button(action: onOpenAllTrips) {
                            HStack(spacing: 4) {
                                Text(content.tripCountText)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.brandDeep)
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(spacing: 12) {
                        ForEach(content.trips) { trip in
                            SwipeDeleteRow(
                                onOpen: {
                                    onOpenTrip(trip.id)
                                },
                                onDelete: {
                                    onDeleteTrip(trip.id)
                                }
                            ) {
                                TripRow(
                                    title: trip.title,
                                    subtitle: trip.subtitle,
                                    note: trip.note,
                                    badge: trip.badge,
                                    tone: stopToneColor(trip.tone),
                                    badgeColor: stopToneColor(trip.badgeTone)
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, CGFloat(InteractionPrototypeContent.floatingLayerClearance))
            }
        }
    }
}

struct TripLibraryOverlay: View {
    let trips: [HomeTripSummary]
    let onClose: () -> Void
    let onOpenTrip: (String) -> Void
    let onDeleteTrip: (String) -> Void
    let onDeleteTrips: (Set<String>) -> Void
    @State private var selection = TripLibrarySelectionState()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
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

                VStack(alignment: .leading, spacing: 2) {
                    Text("我的旅行")
                        .font(DS.serif(25))
                        .foregroundStyle(DS.ink)
                    Text("全部 \(trips.count)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DS.ink3)
                }
                Spacer()
                if selection.isSelectionMode {
                    Button {
                        let ids = selection.consumeSelectedTripIDsForDeletion()
                        guard !ids.isEmpty else { return }
                        onDeleteTrips(ids)
                    } label: {
                        Text("删除")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(selection.canDeleteSelection ? .red : DS.ink3)
                    }
                    .buttonStyle(.plain)
                    .disabled(!selection.canDeleteSelection)
                    Button("取消") {
                        selection.exitSelectionMode()
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                    .buttonStyle(.plain)
                } else {
                    Button {
                        selection.enterSelectionMode()
                    } label: {
                        Image(systemName: "checklist")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(DS.ink2)
                            .frame(width: 38, height: 38)
                            .background(DS.card)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(DS.hairline))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 12)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if trips.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "suitcase")
                                .font(.system(size: 28, weight: .semibold))
                                .foregroundStyle(DS.ink3)
                            Text("还没有旅行")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(DS.ink2)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 96)
                    } else {
                        ForEach(trips) { trip in
                            SwipeDeleteRow(
                                onOpen: {
                                    if selection.isSelectionMode {
                                        selection.toggleTrip(id: trip.id)
                                    } else {
                                        onOpenTrip(trip.id)
                                    }
                                },
                                onDelete: {
                                    onDeleteTrip(trip.id)
                                }
                            ) {
                                HStack(spacing: 10) {
                                    if selection.isSelectionMode {
                                        Image(systemName: selection.selectedTripIDs.contains(trip.id) ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 21, weight: .semibold))
                                            .foregroundStyle(selection.selectedTripIDs.contains(trip.id) ? DS.brandDeep : DS.ink3)
                                    }
                                    TripRow(
                                        title: trip.title,
                                        subtitle: trip.subtitle,
                                        note: trip.note,
                                        badge: trip.badge,
                                        tone: stopToneColor(trip.tone),
                                        badgeColor: stopToneColor(trip.badgeTone)
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, CGFloat(InteractionPrototypeContent.floatingLayerClearance))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DS.paper)
    }
}

struct SwipeDeleteRow<Content: View>: View {
    let onOpen: () -> Void
    let onDelete: () -> Void
    @ViewBuilder var content: () -> Content
    @State private var intent = SwipeDeleteRowIntent()

    var body: some View {
        ZStack(alignment: .trailing) {
            Button(role: .destructive) {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                    intent.reset()
                }
                onDelete()
            } label: {
                VStack(spacing: 5) {
                    Image(systemName: "trash")
                        .font(.system(size: 16, weight: .semibold))
                    Text("删除")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(width: CGFloat(SwipeDeleteRowIntent.revealWidth))
                .frame(maxHeight: .infinity)
            }
            .buttonStyle(.plain)
            .background(Color.red.opacity(0.88))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .zIndex(intent.offsetX != 0 ? 1 : 0)

            content()
                .offset(x: CGFloat(intent.offsetX))
                .contentShape(Rectangle())
                .onTapGesture {
                    if intent.consumeTapToOpen() {
                        onOpen()
                    } else {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {}
                    }
                }
                .highPriorityGesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in
                            intent.updateDrag(translationX: Double(value.translation.width))
                        }
                        .onEnded { value in
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                                _ = intent.completeDrag(
                                    translationX: Double(value.translation.width),
                                    predictedEndTranslationX: Double(value.predictedEndTranslation.width)
                                )
                            }
                        }
                )
                .zIndex(intent.offsetX == 0 ? 1 : 0)
        }
        .clipped()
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
    @Binding var form: CreatePlanningForm
    @Binding var mode: PlanningMode
    let engine: any LLMEngine
    var onOpenChat: () -> Void = {}

    @State private var loadingThemes = false
    @State private var themeMetrics: LLMResponseMetrics?
    @AppStorage("developerMode") private var developerMode = false
    @State private var themeRefreshState = CreateThemeOptionsRefreshState()
    @State private var activeLocationPicker: CreateLocationPickerMode?
    @State private var isPresentingDateRangePicker = false
    private let modePresentation = PlanningModePresentation.fastDefault

    private static let transportIcons = ["飞机": "airplane", "轨道": "tram", "水路": "sailboat", "公路": "car", "推荐": "sparkles"]
    private static let stayIcons = ["酒店": "bed.double", "民宿": "house", "推荐": "sparkles"]
    private let budgets = ["穷游", "舒适", "品质"]

    var body: some View {
        PrototypeShell {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        Text("你想去哪？")
                            .font(DS.serif(30))
                            .foregroundStyle(DS.ink)
                        Spacer()
                        Button(action: onOpenChat) {
                            MascotGlyph().frame(width: 40, height: 40)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("打开对话")
                    }
                    .padding(.top, 4)
                    RouteCard(form: form) { mode in
                        activeLocationPicker = mode
                    }
                    if modePresentation.showsModeSwitcher {
                        modeToggle
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeader("节奏", "\(form.pacePercent)%")
                        PaceSlider(
                            progress: Binding(
                                get: { form.paceProgress },
                                set: { form.setPaceProgress($0) }
                            ),
                            pacePercent: form.pacePercent,
                            descriptor: form.pace
                        )
                    }
                    durationCard
                    // 主题（多选，推荐在首，目的地驱动）
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            SectionLabel("主题")
                            Spacer()
                            Text(loadingThemes ? "生成中…" : "多选")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(DS.ink3)
                            if developerMode, let footer = themeMetrics?.footerText(developerModeEnabled: true) {
                                Text("· \(footer)")
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundStyle(DS.ink3)
                            }
                        }
                        FlowLayout(items: form.themeOptions) { theme in
                            Button { form.toggleTheme(theme) } label: {
                                Chip(title: theme, active: form.isThemeSelected(theme), icon: theme == CreatePlanningForm.recommended ? "sparkles" : nil)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    // 交通偏好（单选）
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("交通方式", "单选")
                        FlowLayout(items: form.transportOptions) { title in
                            Button { form.selectTransport(title) } label: {
                                Chip(title: title, active: title == form.selectedTransport, icon: Self.transportIcons[title])
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    // 住宿偏好（单选）
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("住宿偏好", "单选")
                        FlowLayout(items: form.stayOptions) { title in
                            Button { form.selectStay(title) } label: {
                                Chip(title: title, active: title == form.selectedStay, icon: Self.stayIcons[title])
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 12) {
                        headcountCard
                        budgetCard
                    }
                    Text("下方按「生成行程」开始 · \(MNNRuntimeStatus.displayText(resolveMNNRuntime()))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DS.ink3)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 150)
            }
            .background(DS.paper2)
        }
        .task(id: form.destinationRouteText) { await loadThemes() }
        .sheet(item: $activeLocationPicker) { mode in
            LocationPickerSheet(form: $form, mode: mode) {
                activeLocationPicker = nil
            }
            .presentationDetents([.fraction(CGFloat(form.locationPickerPresentation(for: mode).sheetHeightFraction))])
            .presentationDragIndicator(.visible)
        }
    }

    private func sectionHeader(_ title: String, _ trailing: String) -> some View {
        HStack {
            SectionLabel(title)
            Spacer()
            Text(trailing)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DS.ink3)
        }
    }

    // 快速模式 / 深度搜索 切换
    private var modeToggle: some View {
        HStack(spacing: 0) {
            ForEach(modePresentation.visibleModes, id: \.self) { option in
                let active = mode == option
                Button { mode = option } label: {
                    Text(option == .quick ? "快速模式" : "深度搜索")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(active ? .white : DS.ink2)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(active ? DS.brand : Color.clear)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(DS.card)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(DS.hairline))
    }

    /// #98 — date range picker replaces the trip-duration stepper. Shows the
    /// departure/return dates and the auto-derived day count; tapping opens a
    /// graphical calendar to pick the range.
    private var durationCard: some View {
        Button { isPresentingDateRangePicker = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.brandDeep)
                    .frame(width: 34, height: 34)
                    .background(DS.brandTint)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("出行日期")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(DS.ink3)
                    HStack(spacing: 8) {
                        Text(form.startDate)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(DS.ink3)
                        Text(form.endDate)
                        Text("· \(form.tripDayCount) 天")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.brandDeep)
                    }
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(DS.ink)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink3)
            }
            .foregroundStyle(DS.ink2)
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hairline))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("选择出行日期，出发 \(form.startDate)，返程 \(form.endDate)")
        .sheet(isPresented: $isPresentingDateRangePicker) {
            DateRangePickerSheet(form: $form)
        }
    }

    private var headcountCard: some View {
        HStack {
            Text("总人数").font(.system(size: 13, weight: .medium)).foregroundStyle(DS.ink3)
            Spacer()
            Button { form.headcount = max(1, form.headcount - 1) } label: { Image(systemName: "minus") }
            Text("\(form.headcount)").font(.system(size: 16, weight: .bold)).frame(minWidth: 22)
            Button { form.headcount += 1 } label: { Image(systemName: "plus") }
        }
        .foregroundStyle(DS.ink2)
        .padding(.horizontal, 14).padding(.vertical, 13)
        .background(DS.card).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hairline))
    }

    private var budgetCard: some View {
        Button {
            let i = budgets.firstIndex(of: form.budget) ?? 0
            form.budget = budgets[(i + 1) % budgets.count]
        } label: {
            HStack {
                Text("预算").font(.system(size: 13, weight: .medium)).foregroundStyle(DS.ink3)
                Spacer()
                Text(form.budget).font(.system(size: 16, weight: .semibold)).foregroundStyle(DS.ink)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12)).foregroundStyle(DS.ink3)
            }
            .padding(.horizontal, 14).padding(.vertical, 13)
            .background(DS.card).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.hairline))
        }
        .buttonStyle(.plain)
    }

    private func loadThemes() async {
        guard themeRefreshState.beginLoadingIfNeeded(for: form) else { return }
        loadingThemes = true
        let result = await ThemeOptionGenerator().themesWithMetrics(
            for: form.planningRequest(),
            transport: form.selectedTransport,
            stay: form.selectedStay,
            engine: engine
        )
        guard !Task.isCancelled else { return }
        form.setThemeOptions(result.themes)
        themeMetrics = result.metrics
        loadingThemes = false
    }
}

/// #98 — graphical date-range picker for the create form. Bound to the form's
/// start/end date strings; the return date can't precede the departure date.
struct DateRangePickerSheet: View {
    @Binding var form: CreatePlanningForm
    @Environment(\.dismiss) private var dismiss

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private var startDateBinding: Binding<Date> {
        Binding(
            get: { Self.formatter.date(from: form.startDate) ?? Date() },
            set: { form.setDateRange(start: Self.formatter.string(from: $0), end: form.endDate) }
        )
    }

    private var endDateBinding: Binding<Date> {
        Binding(
            get: { Self.formatter.date(from: form.endDate) ?? Date() },
            set: { form.setDateRange(start: form.startDate, end: Self.formatter.string(from: $0)) }
        )
    }

    private var endLowerBound: Date {
        Self.formatter.date(from: form.startDate) ?? Date()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("选择出行日期")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(DS.ink)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("出发日期")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.ink3)
                        DatePicker(
                            "出发日期",
                            selection: startDateBinding,
                            displayedComponents: .date
                        )
                        .datePickerStyle(.graphical)
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("返程日期")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.ink3)
                        DatePicker(
                            "返程日期",
                            selection: endDateBinding,
                            in: endLowerBound...,
                            displayedComponents: .date
                        )
                        .datePickerStyle(.graphical)
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                    }
                    Text("共 \(form.tripDayCount) 天")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DS.brandDeep)
                }
                .padding(20)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(DS.brand)
                }
            }
        }
        .presentationDetents([.large])
    }
}

struct RouteCard: View {
    let form: CreatePlanningForm
    let onSelect: (CreateLocationPickerMode) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button {
                onSelect(.origin)
            } label: {
                RouteLine(icon: "location.north", color: DS.brand, label: "出发地", value: form.originRouteText, trailing: "target")
            }
            .buttonStyle(.plain)
            Divider().background(DS.hairline).padding(.leading, 36)
            Button {
                onSelect(.destination)
            } label: {
                RouteLine(icon: "mappin", color: DS.terra, label: "目的地", value: form.destinationRouteText, trailing: "plus")
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hairline))
    }
}

struct LocationPickerSheet: View {
    @Binding var form: CreatePlanningForm
    let mode: CreateLocationPickerMode
    let onClose: () -> Void
    @State private var scope: CreateLocationScope = .domestic
    @State private var searchText = ""

    private var presentation: CreateLocationPickerPresentation {
        form.locationPickerPresentation(for: mode)
    }

    private var content: CreateLocationPickerContent {
        form.locationPickerContent(for: mode, scope: scope)
    }

    private var searchResults: [String] {
        form.searchLocationNames(searchText, scope: scope)
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private let cityGrid = [GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(DS.ink3)
                        TextField("搜索城市", text: $searchText)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(DS.ink)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(DS.card)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hairline))

                    LocationScopeToggle(selection: $scope)
                        .frame(maxWidth: .infinity, alignment: .trailing)

                    if isSearching {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionLabel("搜索结果")
                            if searchResults.isEmpty {
                                Text("没有找到匹配城市")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(DS.ink3)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 8)
                            } else {
                                LazyVGrid(columns: cityGrid, spacing: 10) {
                                    ForEach(searchResults, id: \.self) { city in
                                        LocationCityButton(title: city) {
                                            form.selectLocation(city, for: mode)
                                            onClose()
                                        }
                                    }
                                }
                            }
                        }
                    } else {
                        if presentation.showsCurrentLocation, let current = form.currentLocationCandidate(for: mode) {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionLabel("当前位置")
                                LocationCityButton(title: current, subtitle: "使用当前定位") {
                                    form.selectCurrentLocation(for: mode)
                                    onClose()
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            SectionLabel("热门位置")
                            LazyVGrid(columns: cityGrid, spacing: 10) {
                                ForEach(content.hotLocations, id: \.self) { city in
                                    LocationCityButton(title: city) {
                                        form.selectLocation(city, for: mode)
                                        onClose()
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            SectionLabel("按拼音选择")
                            VStack(spacing: 12) {
                                ForEach(content.pinyinGroups) { group in
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(group.letter)
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(DS.brandDeep)
                                        LazyVGrid(columns: cityGrid, spacing: 10) {
                                            ForEach(group.cities, id: \.self) { city in
                                                LocationCityButton(title: city) {
                                                    form.selectLocation(city, for: mode)
                                                    onClose()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(22)
            }
            .background(DS.paper2)
            .navigationTitle(presentation.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭", action: onClose)
                }
            }
        }
    }
}

struct LocationScopeToggle: View {
    @Binding var selection: CreateLocationScope

    var body: some View {
        HStack(spacing: 4) {
            ForEach(CreateLocationScope.allCases) { scope in
                Button {
                    selection = scope
                } label: {
                    Text(scope.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(selection == scope ? .white : DS.ink2)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(selection == scope ? DS.brand : Color.clear)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(DS.card)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(DS.hairline))
    }
}

struct LocationCityButton: View {
    let title: String
    var subtitle: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(DS.ink)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(DS.ink3)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DS.ink3)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, subtitle == nil ? 13 : 11)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hairline))
        }
        .buttonStyle(.plain)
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
    @Binding var progress: Double
    let pacePercent: Int
    let descriptor: String

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { geo in
                let knobSize: CGFloat = 24
                let clampedProgress = min(max(progress, 0), 1)
                let fillWidth = max(geo.size.width * clampedProgress, knobSize)
                let knobOffset = clampedProgress * max(geo.size.width - knobSize, 0)

                ZStack(alignment: .leading) {
                    Capsule().fill(DS.paper2).frame(height: 8)
                    Capsule().fill(DS.brand).frame(width: fillWidth, height: 8)
                    Circle()
                        .fill(.white)
                        .frame(width: knobSize, height: knobSize)
                        .overlay(Circle().stroke(DS.brand, lineWidth: 2))
                        .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
                        .offset(x: knobOffset)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let next = min(max(value.location.x / max(geo.size.width, 1), 0), 1)
                            progress = next
                        }
                )
            }
            .frame(height: 24)
            HStack {
                Text("0% · 休闲")
                Spacer()
                Text("\(pacePercent)% · \(descriptor)")
                    .foregroundStyle(DS.brandDeep)
                    .fontWeight(.semibold)
                Spacer()
                Text("100% · 特种兵")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(DS.ink3)
        }
        .padding(.horizontal, 4)
        .animation(.snappy(duration: 0.18), value: pacePercent)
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
        ChipFlowLayout(spacing: 8) {
            ForEach(Array(items), id: \.self) { item in
                content(item)
            }
        }
    }
}

struct ChipFlowLayout: Layout {
    let spacing: CGFloat

    init(spacing: CGFloat = 8) {
        self.spacing = spacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layoutFrames(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = layoutFrames(proposal: ProposedViewSize(width: bounds.width, height: proposal.height), subviews: subviews)
        for (index, frame) in layout.frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func layoutFrames(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        let maxWidth = proposal.width ?? .greatestFiniteMagnitude
        var frames: [CGRect] = []
        var cursor = CGPoint.zero
        var rowHeight: CGFloat = 0
        var contentWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if cursor.x > 0, cursor.x + size.width > maxWidth {
                cursor.x = 0
                cursor.y += rowHeight + spacing
                rowHeight = 0
            }

            let frame = CGRect(origin: cursor, size: size)
            frames.append(frame)
            contentWidth = max(contentWidth, frame.maxX)
            cursor.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }

        return (
            CGSize(width: proposal.width ?? contentWidth, height: cursor.y + rowHeight),
            frames
        )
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
    private let trip = ProductDataStore.bundled.currentTrip

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                ForEach(Array(trip.days.enumerated()), id: \.offset) { index, day in
                    VStack(spacing: 1) {
                        Text("DAY")
                            .font(.system(size: 10, weight: .bold))
                        Text("\(index + 1)")
                            .font(.system(size: 19, weight: .bold))
                        Text(day.city.components(separatedBy: " ").first ?? day.city)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(index == trip.todayIndex ? .white : DS.ink3)
                    .frame(width: 52, height: 66)
                    .background(index == trip.todayIndex ? DS.brand : DS.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(index == trip.todayIndex ? .clear : DS.hairline))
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
    private let adjustment = ProductDataStore.bundled.adjustment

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
                        text: adjustment.userReason,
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
                        let event = plan.accept(adjustment)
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
    private let content = ProductDataStore.bundled.decision

    var body: some View {
        PrototypeShell(title: content.title, subtitle: content.subtitle, showsBack: true, trailing: content.modeLabel) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(content.questionTitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DS.ink3)
                        Text(content.question)
                            .font(DS.serif(17))
                            .foregroundStyle(DS.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(15)
                    .background(DS.card)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hairline))

                    ForEach(content.options) { option in
                        DecisionOption(option: option)
                    }

                    Text(content.disclaimer)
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
    let option: DecisionOptionData

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if option.recommended {
                Badge(title: "推荐", color: DS.brand, inverted: true, icon: "sparkles")
                    .offset(y: -4)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(option.title)
                    .font(DS.serif(17))
                Spacer()
                Text(option.saving)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(option.recommended ? DS.brandDeep : DS.ink2)
            }
            ForEach(option.points) { point in
                HStack(spacing: 8) {
                    Image(systemName: point.systemImage)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(point.isPositive ? DS.brand : DS.terra)
                        .frame(width: 15)
                    Text(point.text)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(point.isPositive ? DS.ink2 : DS.ink3)
                }
            }
            Text("采用此方案")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(option.recommended ? .white : DS.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(option.recommended ? DS.brand : .clear)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(option.recommended ? .clear : DS.hairline, lineWidth: 1.5))
        }
        .padding(16)
        .background(option.recommended ? DS.brandTint : DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(option.recommended ? DS.brand : DS.hairline, lineWidth: option.recommended ? 1.5 : 1))
    }
}

struct JournalScreen: View {
    @Binding var route: TravelAppRoute
    private let content = ProductDataStore.bundled.journal

    var body: some View {
        PrototypeShell(title: content.title, subtitle: content.subtitle, showsBack: true, trailing: content.progressText) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(Array(content.stops.enumerated()), id: \.element.id) { index, stop in
                        JournalStopView(stop: stop, isLast: index == content.stops.count - 1)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 114)
            }
        }
    }
}

struct JournalStopView: View {
    let stop: JournalStopData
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
                    PhotoBlock(tone: stopToneColor(stop.tone), height: 42)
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
                        Text(stop.note ?? "")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DS.ink2)
                            .lineSpacing(4)
                        HStack(spacing: 8) {
                            ForEach(Array(stop.photoTones.enumerated()), id: \.offset) { _, tone in
                                PhotoBlock(tone: stopToneColor(tone), height: 62).frame(width: 62)
                            }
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

struct WatchRuntimeState {
    var plans: [WatchPlan]
    var store: ProductV1DomainStore
    var selectedPlanID: String?
    private var manualRefresh: ManualPriceRefreshService

    var dashboard: WatchDashboardContent {
        WatchProjectionBuilder().dashboard(plans: plans, store: store)
    }

    var selectedContent: WatchScreenContent? {
        guard let plan = selectedPlan else { return nil }
        return WatchProjectionBuilder().detail(plan: plan, store: store, generatedAt: Self.nowString())
    }

    var selectedPlan: WatchPlan? {
        plans.first { $0.id == selectedPlanID }
    }

    static func demo() -> WatchRuntimeState {
        let engine = ProductV1PlanningEngine(pathSolver: PathSolver())
        let kansai = engine.generateTrip(from: defaultWatchRequest()).trip
        let hangzhou = engine.generateTrip(from: PlanningRequest(
            origin: "北京",
            destinations: ["杭州"],
            waypoints: [],
            styleTags: .init(pace: "适中", themes: ["博物馆", "美食"], companions: "朋友", budget: "舒适"),
            freeText: "想看西湖和博物馆",
            startDate: "2026-07-12",
            endDate: "2026-07-15",
            memorySnapshot: ""
        )).trip
        let builder = WatchPlanBuilder()
        let kansaiPlan = builder.confirm(builder.enableWatch(for: kansai, categories: [.transportation, .lodging, .tickets]))
        let hangzhouPlan = builder.confirm(builder.enableWatch(for: hangzhou, categories: [.lodging, .tickets]))
        let plans = [Self.addReservationWindows(to: kansaiPlan), Self.addReservationWindows(to: hangzhouPlan)]
        var store = ProductV1DomainStore(watchItems: plans.flatMap(\.items), trips: [kansai, hangzhou])
        Self.seedWatchData(for: plans, into: &store)
        for plan in plans {
            _ = PredictionRefreshService(engine: DefaultForecastEngine()).refresh(
                plan: plan,
                store: &store,
                generatedAt: Self.nowString()
            )
        }
        return WatchRuntimeState(
            plans: plans,
            store: store,
            selectedPlanID: nil,
            manualRefresh: ManualPriceRefreshService(cooldownSeconds: 60) { item, now in
                try Self.fetchNow(item: item, now: now)
            }
        )
    }

    mutating func openPlan(id: String) {
        selectedPlanID = id
    }

    mutating func closePlan() {
        selectedPlanID = nil
    }

    mutating func refreshSelectedPlan() -> ManualPriceRefreshResult? {
        guard let plan = selectedPlan else { return nil }
        return refresh(plan: plan)
    }

    mutating func refreshItem(id: String) -> ManualPriceRefreshResult? {
        guard let plan = selectedPlan else { return nil }
        do {
            let result = try manualRefresh.refreshItem(
                watchItemID: id,
                in: plan,
                store: &store,
                now: Self.nowString()
            )
            refreshPrediction(for: plan)
            return result
        } catch {
            return nil
        }
    }

    mutating func createPlanFromCurrentTrip(categories: [WatchCategory], frequencyTier: WatchFrequencyTier) {
        let engine = ProductV1PlanningEngine(pathSolver: PathSolver())
        let trip = engine.generateTrip(from: Self.defaultWatchRequest()).trip
        let builder = WatchPlanBuilder()
        let plan = Self.addReservationWindows(
            to: builder.confirm(
                builder.enableWatch(for: trip, categories: categories),
                frequencyTier: frequencyTier
            )
        )
        plans = plans.filter { $0.id != plan.id } + [plan]
        store.upsertTrip(trip)
        for item in plan.items {
            store.upsertWatchItem(item)
        }
        Self.seedWatchData(for: [plan], into: &store)
        refreshPrediction(for: plan)
        selectedPlanID = plan.id
    }

    private mutating func refresh(plan: WatchPlan) -> ManualPriceRefreshResult? {
        do {
            let result = try manualRefresh.refreshPlan(plan, store: &store, now: Self.nowString())
            refreshPrediction(for: plan)
            return result
        } catch {
            return nil
        }
    }

    private mutating func refreshPrediction(for plan: WatchPlan) {
        _ = PredictionRefreshService(engine: DefaultForecastEngine()).refresh(
            plan: plan,
            store: &store,
            generatedAt: Self.nowString()
        )
    }

    private static func addReservationWindows(to plan: WatchPlan) -> WatchPlan {
        WatchPlan(
            id: plan.id,
            tripID: plan.tripID,
            categories: plan.categories,
            frequencyTier: plan.frequencyTier,
            items: plan.items.map { item in
                guard item.kind == .ticket else { return item }
                var ticket = item
                ticket.reservationWindow = .init(
                    opensAt: "2026-06-22T20:00:00+08:00",
                    closesAt: nil,
                    bookableDates: ["2026-06-29"],
                    bookingChannels: ["官方预约渠道", "飞猪"],
                    source: "provider",
                    deepLink: "https://www.fliggy.com"
                )
                return ticket
            },
            setupStatus: plan.setupStatus
        )
    }

    private static func defaultWatchRequest() -> PlanningRequest {
        PlanningRequest(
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

    private static func seedWatchData(for plans: [WatchPlan], into store: inout ProductV1DomainStore) {
        for plan in plans {
            for item in plan.items {
                switch item.kind {
                case .flight:
                    appendPrices(
                        [46_500, 46_200, 45_900, 45_600, 45_200, 44_900, 44_500, 44_100, 43_800, 43_800, 43_800, 43_800],
                        item: item,
                        source: "flyai",
                        into: &store
                    )
                case .lodging:
                    appendPrices(
                        [179_000, 180_000, 181_000, 181_500, 182_000, 183_000, 184_000, 185_000, 186_000, 185_500, 184_500, 184_000],
                        item: item,
                        source: "meituan",
                        into: &store
                    )
                case .ticket:
                    store.appendAvailabilityPoint(.init(
                        id: "\(item.id)-availability-seed",
                        watchItemID: item.id,
                        timestamp: nowString(),
                        status: .saleNotOpen,
                        reservationOpensAt: item.reservationWindow?.opensAt,
                        bookableDate: item.reservationWindow?.bookableDates.first,
                        remainingInventory: nil,
                        demandLevel: .high,
                        source: "flyai",
                        bookingChannel: item.reservationWindow?.bookingChannels.first,
                        deepLink: item.reservationWindow?.deepLink,
                        collectionMethod: .scheduled
                    ))
                    if let price = item.currentPriceCents {
                        appendPrices(Array(repeating: price, count: seedCadenceTimestamps.count), item: item, source: "flyai", into: &store)
                    }
                default:
                    appendPrices([item.currentPriceCents ?? 50_000], item: item, source: item.providerRef.provider, into: &store)
                }
                store.upsertPriceDataAvailability(.init(watchItemID: item.id, state: .hasHistoricalSeries, reason: nil))
            }
        }
    }

    private static let seedCadenceTimestamps = [
        "2026-06-17T16:00:00Z",
        "2026-06-17T22:00:00Z",
        "2026-06-18T04:00:00Z",
        "2026-06-18T10:00:00Z",
        "2026-06-18T16:00:00Z",
        "2026-06-18T22:00:00Z",
        "2026-06-19T04:00:00Z",
        "2026-06-19T10:00:00Z",
        "2026-06-19T16:00:00Z",
        "2026-06-19T22:00:00Z",
        "2026-06-20T04:00:00Z",
        "2026-06-20T10:00:00Z"
    ]

    private static func appendPrices(_ cents: [Int], item: DomainWatchItem, source: String, into store: inout ProductV1DomainStore) {
        for (index, value) in cents.enumerated() {
            store.appendPricePoint(.init(
                id: "\(item.id)-seed-\(index)",
                watchItemID: item.id,
                timestamp: seedCadenceTimestamps[index % seedCadenceTimestamps.count],
                priceCents: value,
                source: source,
                collectionMethod: index == 0 ? .history : .scheduled,
                deepLink: item.reservationWindow?.deepLink
            ))
        }
    }

    private static func fetchNow(item: DomainWatchItem, now: String) throws -> WatchDataBatch {
        if item.kind == .ticket {
            return WatchDataBatch(
                pricePoints: item.currentPriceCents.map {
                    [PricePoint(id: "\(item.id)-manual-\(now)", watchItemID: item.id, timestamp: now, priceCents: $0, source: "flyai", deepLink: item.reservationWindow?.deepLink)]
                } ?? [],
                availabilityPoints: [
                    .init(
                        id: "\(item.id)-availability-\(now)",
                        watchItemID: item.id,
                        timestamp: now,
                        status: .saleNotOpen,
                        reservationOpensAt: item.reservationWindow?.opensAt,
                        bookableDate: item.reservationWindow?.bookableDates.first,
                        remainingInventory: nil,
                        demandLevel: .extreme,
                        source: "flyai",
                        bookingChannel: item.reservationWindow?.bookingChannels.first,
                        deepLink: item.reservationWindow?.deepLink
                    )
                ],
                dataAvailability: [.init(watchItemID: item.id, state: .currentOnly, reason: "手动刷新返回当前预约状态")]
            )
        }

        let discount: Int
        switch item.kind {
        case .flight: discount = 1_200
        case .lodging: discount = 2_000
        default: discount = 600
        }
        let refreshedPrice = max(1_000, (item.currentPriceCents ?? item.targetPriceCents ?? 50_000) - discount)
        return WatchDataBatch(
            pricePoints: [
                PricePoint(id: "\(item.id)-manual-\(now)", watchItemID: item.id, timestamp: now, priceCents: refreshedPrice, source: item.providerRef.provider, deepLink: nil)
            ],
            availabilityPoints: [],
            dataAvailability: [.init(watchItemID: item.id, state: .currentOnly, reason: "手动刷新返回当前最低价")]
        )
    }

    private static func nowString() -> String {
        ISO8601DateFormatter().string(from: Date())
    }
}

struct WatchScreen: View {
    @Binding var route: TravelAppRoute
    @Binding var runtime: WatchRuntimeState
    var onOpenMe: () -> Void = {}
    @State private var selectedItem: WatchContentItem?
    @State private var isShowingAddWatch = false
    @State private var refreshCooldownRemaining = 0
    @State private var statusText = "增量自动同步中"
    @State private var didApplyDebugLaunch = false

    var body: some View {
        PrototypeShell {
            ScrollView(showsIndicators: false) {
                if let content = runtime.selectedContent {
                    detailContent(content)
                } else {
                    folderContent(runtime.dashboard)
                }
            }
        }
        .sheet(item: $selectedItem) { item in
            WatchItemDetailSheet(item: item, frequencyTier: runtime.selectedPlan?.frequencyTier ?? .every6h) {
                let result = runtime.refreshItem(id: item.id)
                if result != nil {
                    statusText = "刚刚更新 \(item.title)"
                }
                return result
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $isShowingAddWatch) {
            WatchAddSheet { categories, frequencyTier in
                runtime.createPlanFromCurrentTrip(categories: categories, frequencyTier: frequencyTier)
            }
            .presentationDetents([.medium])
        }
        .onAppear(perform: applyDebugLaunchIfNeeded)
    }

    private func folderContent(_ dashboard: WatchDashboardContent) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            header(title: "盯盘", subtitle: "\(dashboard.folders.count) 个旅行文件夹 · 增量自动同步中", showsBack: false)

            VStack(spacing: 12) {
                ForEach(dashboard.folders) { folder in
                    Button {
                        runtime.openPlan(id: folder.id)
                    } label: {
                        WatchFolderCard(folder: folder)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("打开\(folder.title)盯盘文件夹")
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, CGFloat(InteractionPrototypeContent.floatingLayerClearance))
    }

    private func detailContent(_ content: WatchScreenContent) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            header(title: content.tripTitle, subtitle: "\(content.items.count) 项监控中 · \(statusText)", showsBack: true)

            HStack(spacing: 13) {
                Image(systemName: "chart.line.downtrend.xyaxis")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(.white.opacity(0.20))
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(content.summaryTitle)
                        .font(.system(size: 15, weight: .semibold))
                    Text(content.summarySubtitle)
                        .font(.system(size: 12.5, weight: .medium))
                        .opacity(0.9)
                }
                Spacer()
                Button {
                    refreshAll()
                } label: {
                    Label(refreshCooldownRemaining > 0 ? "\(refreshCooldownRemaining)s" : "更新", systemImage: "arrow.clockwise")
                        .font(.system(size: 12, weight: .bold))
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(.white.opacity(refreshCooldownRemaining > 0 ? 0.16 : 0.24))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(refreshCooldownRemaining > 0)
                .accessibilityLabel(refreshCooldownRemaining > 0 ? "更新冷却中，还剩 \(refreshCooldownRemaining) 秒" : "更新盯盘价格")
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .background(DS.brand)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(spacing: 12) {
                ForEach(content.items) { item in
                    Button {
                        selectedItem = item
                    } label: {
                        WatchMonitorCard(item: item)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("查看\(item.title)盯盘详情")
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, CGFloat(InteractionPrototypeContent.floatingLayerClearance))
    }

    private func header(title: String, subtitle: String, showsBack: Bool) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                if showsBack {
                    Button {
                        runtime.closePlan()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(DS.ink2)
                            .frame(width: 44, height: 44)
                            .background(DS.card)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    Button(action: onOpenMe) {
                        AvatarButton()
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button {
                    isShowingAddWatch = true
                } label: {
                    IconButton(systemName: "plus")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("添加盯盘")
            }
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(DS.serif(31))
                    .foregroundStyle(DS.ink)
                Text(subtitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DS.ink3)
            }
        }
    }

    private func refreshAll() {
        guard refreshCooldownRemaining == 0 else { return }
        if let result = runtime.refreshSelectedPlan() {
            switch result {
            case .refreshed(let itemIDs, _):
                statusText = "刚刚更新 \(itemIDs.count) 项"
                startRefreshCooldown(from: 60)
            case .throttled(let remaining):
                statusText = "更新冷却中，还剩 \(remaining) 秒"
                startRefreshCooldown(from: remaining)
            }
        } else {
            startRefreshCooldown(from: 60)
        }
    }

    private func startRefreshCooldown(from seconds: Int) {
        refreshCooldownRemaining = seconds
        Task {
            for second in stride(from: max(0, seconds - 1), through: 0, by: -1) {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                await MainActor.run {
                    refreshCooldownRemaining = second
                    if second == 0 {
                        statusText = "增量自动同步中"
                    }
                }
            }
        }
    }

    private func applyDebugLaunchIfNeeded() {
#if DEBUG
        guard !didApplyDebugLaunch else { return }
        didApplyDebugLaunch = true
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--freego-open-watch-add") {
            isShowingAddWatch = true
        }
        if arguments.contains("--freego-open-watch-ticket-detail") {
            selectedItem = runtime.selectedContent?.items.first { $0.kind == .ticket }
        }
        if arguments.contains("--freego-open-watch-flight-detail") {
            selectedItem = runtime.selectedContent?.items.first { $0.kind == .flight }
        }
#endif
    }
}

struct WatchFolderCard: View {
    let folder: WatchPlanFolderContent

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(stopToneColor(folder.tone).opacity(0.16))
                Image(systemName: "folder")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(stopToneColor(folder.tone))
            }
            .frame(width: 62, height: 62)

            VStack(alignment: .leading, spacing: 5) {
                Text(folder.title)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(DS.ink)
                Text(folder.subtitle)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(DS.ink3)
                if let highlight = folder.highlight {
                    Text(highlight)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(stopToneColor(folder.tone))
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 8) {
                Badge(title: folder.statusText, color: stopToneColor(folder.tone))
                Image(systemName: "chevron.right")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(DS.ink3)
            }
        }
        .padding(16)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hairline))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct WatchMonitorCard: View {
    let item: WatchContentItem

    var body: some View {
        let itemColor = stopToneColor(item.tone)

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
                Badge(title: item.tag, color: itemColor)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Sparkline(values: item.trend.map { CGFloat($0) }, color: itemColor)
                    .frame(width: 86, height: 34)
                Text(item.price)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(DS.ink)
                Text(item.delta)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(itemColor)
            }
        }
        .padding(14)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hairline))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct WatchItemDetailSheet: View {
    let item: WatchContentItem
    let frequencyTier: WatchFrequencyTier
    var onRefresh: () -> ManualPriceRefreshResult? = { nil }
    @Environment(\.dismiss) private var dismiss
    @State private var status = "当前展示最近一次同步数据"
    @State private var refreshCooldownRemaining = 0

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    Image(systemName: item.icon)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(DS.ink2)
                        .frame(width: 48, height: 48)
                        .background(DS.paper2)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(DS.ink)
                        Text(item.subtitle)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DS.ink3)
                    }
                }

                ScrollView(.horizontal, showsIndicators: item.chartTrendPoints.count > 5) {
                    PriceTrendChart(points: item.chartTrendPoints, color: stopToneColor(item.tone))
                        .frame(width: chartContentWidth(for: item.chartTrendPoints), height: 142)
                }
                    .frame(height: 142)
                    .padding(16)
                    .background(DS.card)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hairline))

                HStack {
                    Label("\(frequencyTier.displayText)同步", systemImage: "clock")
                    Spacer()
                    Text("\(max(item.trendPoints.count, item.trend.count)) 条价格点")
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(DS.ink3)

                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.reservation == nil ? "当前价" : "当前票价")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DS.ink3)
                        Text(item.price)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(DS.ink)
                    }
                    Spacer()
                    Badge(title: item.tag, color: stopToneColor(item.tone))
                }

                if let prediction = item.predictionText {
                    Text(prediction)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(DS.ink2)
                }

                if let reservation = item.reservation {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("预约信息")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(DS.ink)
                            Spacer()
                            Badge(title: reservation.saleStatusText, color: stopToneColor(item.tone))
                        }
                        if let opensAt = reservation.opensAtText {
                            Label(opensAt, systemImage: "calendar.badge.clock")
                        }
                        Label(reservation.availableDatesText, systemImage: "ticket")
                        if let demand = reservation.demandText {
                            Label(demand, systemImage: "flame")
                        }
                        if let channel = reservation.bookingChannel {
                            Label(channel, systemImage: "link")
                        }
                        if let deepLink = reservation.deepLink {
                            Text(deepLink)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(DS.ink3)
                                .lineLimit(2)
                        }
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(DS.ink2)
                    .padding(14)
                    .background(DS.card)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hairline))
                }

                Text(status)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(DS.ink3)

                Button {
                    refreshCurrentItem()
                } label: {
                    Label(refreshCooldownRemaining > 0 ? "\(refreshCooldownRemaining)s" : "更新当前项", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(DS.brand)
                .disabled(refreshCooldownRemaining > 0)

                Spacer()
            }
            .padding(22)
            .background(DS.paper)
            .navigationTitle("盯盘详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func refreshCurrentItem() {
        guard refreshCooldownRemaining == 0 else { return }
        guard let result = onRefresh() else {
            startCooldown(from: 60)
            return
        }
        switch result {
        case .refreshed:
            status = "刚刚请求更新，当前项进入 60 秒冷却"
            startCooldown(from: 60)
        case .throttled(let remaining):
            status = "更新冷却中，还剩 \(remaining) 秒"
            startCooldown(from: remaining)
        }
    }

    private func startCooldown(from seconds: Int) {
        refreshCooldownRemaining = seconds
        Task {
            for second in stride(from: max(0, seconds - 1), through: 0, by: -1) {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                await MainActor.run {
                    refreshCooldownRemaining = second
                    if second == 0 {
                        status = "当前展示最近一次同步数据"
                    }
                }
            }
        }
    }

    private func chartContentWidth(for points: [WatchTrendPoint]) -> CGFloat {
        let visiblePointCount = max(points.count, 1)
        return max(320, CGFloat(visiblePointCount) * 58 + 54)
    }
}

struct WatchAddSheet: View {
    var onCreate: ([WatchCategory], WatchFrequencyTier) -> Void = { _, _ in }
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<WatchCategory> = [.transportation, .lodging, .tickets]
    @State private var selectedFrequency: WatchFrequencyTier = .every6h

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("选择要新增的盯盘类型")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(DS.ink)

                ForEach([WatchCategory.transportation, .lodging, .tickets], id: \.self) { category in
                    Button {
                        if selected.contains(category) {
                            selected.remove(category)
                        } else {
                            selected.insert(category)
                        }
                    } label: {
                        HStack {
                            Text(title(for: category))
                                .font(.system(size: 16, weight: .semibold))
                            Spacer()
                            Image(systemName: selected.contains(category) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selected.contains(category) ? DS.brand : DS.ink3)
                        }
                        .foregroundStyle(DS.ink)
                        .padding(16)
                        .background(DS.card)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hairline))
                    }
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("刷新频率")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DS.ink2)

                    HStack(spacing: 8) {
                        ForEach(WatchFrequencyTier.allCases, id: \.self) { tier in
                            Button {
                                selectedFrequency = tier
                            } label: {
                                Text(tier.displayText)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(selectedFrequency == tier ? .white : DS.ink2)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(selectedFrequency == tier ? DS.brand : DS.card)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(selectedFrequency == tier ? .clear : DS.hairline))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    onCreate(Array(selected).sorted(), selectedFrequency)
                    dismiss()
                } label: {
                    Text("开启盯盘")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(selected.isEmpty ? DS.ink3 : DS.brand)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(selected.isEmpty)

                Spacer()
            }
            .padding(22)
            .background(DS.paper)
            .navigationTitle("添加盯盘")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func title(for category: WatchCategory) -> String {
        switch category {
        case .transportation: "交通"
        case .lodging: "住宿"
        case .tickets: "门票 / 预约"
        }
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

            ZStack {
                if values.count == 1 {
                    let y = geo.size.height * 0.52
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geo.size.width, y: y))
                    }
                    .stroke(color.opacity(0.42), style: StrokeStyle(lineWidth: 2, lineCap: .round))

                    Circle()
                        .fill(color)
                        .frame(width: 6, height: 6)
                        .position(x: geo.size.width * 0.5, y: y)
                } else {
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
    }
}

private extension WatchContentItem {
    var chartTrendPoints: [WatchTrendPoint] {
        if !trendPoints.isEmpty {
            return trendPoints
        }
        return trend.enumerated().map { index, value in
            WatchTrendPoint(timestamp: "第\(index + 1)点", price: value)
        }
    }
}

struct PriceTrendChart: View {
    let points: [WatchTrendPoint]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let normalizedPoints = points.isEmpty ? [WatchTrendPoint(timestamp: "当前", price: 0)] : points
            let prices = normalizedPoints.map { CGFloat($0.price) }
            let rawLow = prices.min() ?? 0
            let rawHigh = prices.max() ?? 1
            let padding = max(1, (rawHigh - rawLow) * 0.16)
            let axisLow = max(0, rawLow - padding)
            let axisHigh = rawHigh + padding
            let range = max(1, axisHigh - axisLow)
            let labelWidth: CGFloat = 46
            let rightInset: CGFloat = 30
            let topInset: CGFloat = 18
            let bottomInset: CGFloat = 42
            let plotRect = CGRect(
                x: labelWidth,
                y: topInset,
                width: max(1, geo.size.width - labelWidth - rightInset),
                height: max(1, geo.size.height - topInset - bottomInset)
            )
            let resolvedDates = normalizedPoints.compactMap { parseChartDate($0.timestamp) }
            let usesTimeScale = resolvedDates.count == normalizedPoints.count && resolvedDates.first != resolvedDates.last
            let startTime = resolvedDates.first?.timeIntervalSince1970 ?? 0
            let endTime = resolvedDates.last?.timeIntervalSince1970 ?? startTime
            let timeRange = max(1, endTime - startTime)
            let chartPoints = normalizedPoints.enumerated().map { index, point in
                let xStep = normalizedPoints.count > 1 ? plotRect.width / CGFloat(normalizedPoints.count - 1) : 0
                let x: CGFloat
                if usesTimeScale {
                    let currentTime = resolvedDates[index].timeIntervalSince1970
                    x = plotRect.minX + CGFloat((currentTime - startTime) / timeRange) * plotRect.width
                } else {
                    x = plotRect.minX + CGFloat(index) * xStep
                }
                return CGPoint(
                    x: x,
                    y: yPosition(for: CGFloat(point.price), in: plotRect, low: axisLow, range: range)
                )
            }
            let yTicks = yTickValues(low: axisLow, high: axisHigh)
            let xTicks = Array(normalizedPoints.indices)

            ZStack(alignment: .topLeading) {
                Text("价格")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(DS.ink3)
                    .position(x: labelWidth * 0.5, y: 4)

                ForEach(Array(yTicks.enumerated()), id: \.offset) { _, tick in
                    let y = yPosition(for: tick, in: plotRect, low: axisLow, range: range)
                    Path { path in
                        path.move(to: CGPoint(x: plotRect.minX, y: y))
                        path.addLine(to: CGPoint(x: plotRect.maxX, y: y))
                    }
                    .stroke(DS.hairline.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))

                    Text(formatPriceTick(tick))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(DS.ink3)
                        .frame(width: labelWidth - 8, alignment: .trailing)
                        .position(x: (labelWidth - 8) * 0.5, y: y)
                }

                Path { path in
                    path.move(to: CGPoint(x: plotRect.minX, y: plotRect.minY))
                    path.addLine(to: CGPoint(x: plotRect.minX, y: plotRect.maxY))
                    path.addLine(to: CGPoint(x: plotRect.maxX, y: plotRect.maxY))
                }
                .stroke(DS.ink3.opacity(0.28), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))

                if chartPoints.count == 1 {
                    let point = chartPoints[0]
                    Path { path in
                        path.move(to: CGPoint(x: plotRect.minX, y: point.y))
                        path.addLine(to: CGPoint(x: plotRect.maxX, y: point.y))
                    }
                    .stroke(color.opacity(0.5), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                } else {
                    Path { path in
                        guard let first = chartPoints.first else { return }
                        path.move(to: first)
                        for point in chartPoints.dropFirst() {
                            path.addLine(to: point)
                        }
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                }

                ForEach(Array(chartPoints.enumerated()), id: \.offset) { _, point in
                    Circle()
                        .fill(color)
                        .frame(width: 6, height: 6)
                        .position(point)
                }

                ForEach(xTicks, id: \.self) { index in
                    let point = chartPoints[index]
                    Path { path in
                        path.move(to: CGPoint(x: point.x, y: plotRect.maxY))
                        path.addLine(to: CGPoint(x: point.x, y: plotRect.maxY + 4))
                    }
                    .stroke(DS.ink3.opacity(0.3), lineWidth: 1)

                    Text(formatTimeTick(normalizedPoints[index].timestamp))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(DS.ink3)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .frame(width: 52)
                        .position(x: point.x, y: plotRect.maxY + 22)
                }
            }
        }
    }

    private func yTickValues(low: CGFloat, high: CGFloat) -> [CGFloat] {
        [high, (high + low) / 2, low]
    }

    private func yPosition(for value: CGFloat, in plotRect: CGRect, low: CGFloat, range: CGFloat) -> CGFloat {
        plotRect.maxY - ((value - low) / range * plotRect.height)
    }

    private func formatPriceTick(_ price: CGFloat) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        formatter.locale = Locale(identifier: "zh_CN")
        return "¥\(formatter.string(from: NSNumber(value: Double(price))) ?? "\(Int(price))")"
    }

    private func formatTimeTick(_ timestamp: String) -> String {
        if let date = parseChartDate(timestamp) {
            return chartDateTimeFormatter.string(from: date)
        }

        let dateParser = DateFormatter()
        dateParser.locale = Locale(identifier: "zh_CN")
        dateParser.timeZone = TimeZone(identifier: "Asia/Shanghai")
        dateParser.dateFormat = "yyyy-MM-dd"
        if let date = dateParser.date(from: timestamp) {
            return chartDateFormatter.string(from: date)
        }

        return timestamp
    }

    private func parseChartDate(_ timestamp: String) -> Date? {
        let isoParser = ISO8601DateFormatter()
        isoParser.formatOptions = [.withInternetDateTime]
        if let date = isoParser.date(from: timestamp) {
            return date
        }

        let dateParser = DateFormatter()
        dateParser.locale = Locale(identifier: "zh_CN")
        dateParser.timeZone = TimeZone(identifier: "Asia/Shanghai")
        dateParser.dateFormat = "yyyy-MM-dd"
        return dateParser.date(from: timestamp)
    }

    private var chartDateTimeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "M/d\nHH:mm"
        return formatter
    }

    private var chartDateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "M/d"
        return formatter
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
    private let data = ProductDataStore.bundled.priceChart

    var body: some View {
        GeometryReader { geo in
            let hist = data.history.map { CGFloat($0) }
            let pred = data.prediction.map { CGFloat($0) }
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

// MARK: - 对话页 (#28) + 入口 (#32)

struct ConversationPage: View {
    @Bindable var session: ConversationSession
    let summaries: [ConversationStore.Summary]
    let onClose: () -> Void
    let onSelectSession: (UUID) -> Void
    let onStartNewSession: () -> Void
    let onOpenAlbum: (TripNowTrip) -> Void
    @State private var input = ""
    @State private var isSessionSidebarOpen = false
    @FocusState private var isComposerFocused: Bool
    private let presentation = ConversationPagePresentation.fullScreenAssistant

    var body: some View {
        GeometryReader { geo in
            ZStack {
                DS.paper.ignoresSafeArea(.container, edges: .all)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: dismissKeyboardFromEmptySpace)

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 14) {
                            ForEach(session.messages) { message in
                                ConversationBubble(
                                    message: message,
                                    onToggleThinking: { session.toggleThinking(forMessageID: message.id) },
                                    onOpenAlbum: onOpenAlbum
                                )
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 12)
                        .padding(.bottom, 28)
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(perform: dismissKeyboardFromEmptySpace)
                    .onChange(of: session.messages.last?.text) { _, _ in
                        if let last = session.messages.last {
                            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

            }
            .safeAreaInset(edge: .top) {
                HStack {
                    Button {
                        isSessionSidebarOpen = true
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(DS.ink2)
                            .frame(
                                width: CGFloat(presentation.headerButtonHitSize),
                                height: CGFloat(presentation.headerButtonHitSize)
                            )
                            .background(DS.card)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(DS.hairline))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    HStack(spacing: 7) {
                        MascotGlyph().frame(width: 26, height: 26)
                        Text("Freego 助手").font(.system(size: 16, weight: .semibold)).foregroundStyle(DS.ink)
                    }
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(DS.ink2)
                            .frame(
                                width: CGFloat(presentation.headerButtonHitSize),
                                height: CGFloat(presentation.headerButtonHitSize)
                            )
                            .background(DS.card)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(DS.hairline))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, CGFloat(presentation.topChromePadding(safeAreaTop: Int(geo.safeAreaInsets.top))))
                .padding(.bottom, 8)
                .background(DS.paper)
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    TextField("问点什么…", text: $input)
                        .font(.system(size: 15))
                        .foregroundStyle(DS.ink)
                        .submitLabel(.send)
                        .onSubmit(send)
                        .focused($isComposerFocused)
                        .disabled(session.isBusy)
                    // #103: while generating, the send button becomes a stop button.
                    Button {
                        if session.isBusy {
                            session.stop()
                        } else {
                            send()
                        }
                    } label: {
                        Image(systemName: session.isBusy ? "stop.fill" : "arrow.up")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(session.isBusy ? DS.ink2 : DS.brand)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(session.isBusy ? !session.canStop : input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .background(DS.card)
                .overlay(Rectangle().fill(DS.hairline).frame(height: 1), alignment: .top)
            }
            .overlay(alignment: .leading) {
                if isSessionSidebarOpen {
                    ConversationSessionSidebarOverlay(
                        width: CGFloat(presentation.sessionSwitcherWidth(containerWidth: Int(geo.size.width))),
                        summaries: summaries,
                        onClose: { isSessionSidebarOpen = false },
                        onSelectSession: { id in
                            onSelectSession(id)
                            isSessionSidebarOpen = false
                        },
                        onStartNewSession: {
                            onStartNewSession()
                            isSessionSidebarOpen = false
                        }
                    )
                    .transition(.move(edge: .leading).combined(with: .opacity))
                    .zIndex(20)
                }
            }
        }
    }

    private func send() {
        let text = input
        input = ""
        isComposerFocused = false
        Task { await session.send(text) }
    }

    private func dismissKeyboardFromEmptySpace() {
        isComposerFocused = false
    }
}

struct ConversationBubble: View {
    let message: ConversationSession.Message
    let onToggleThinking: () -> Void
    let onOpenAlbum: (TripNowTrip) -> Void
    @AppStorage("developerMode") private var developerMode = false

    var body: some View {
        HStack {
            if message.role == .user { Spacer(minLength: 44) }
            VStack(alignment: .leading, spacing: 10) {
                if message.role == .user {
                    Text(message.text.isEmpty ? "…" : message.text)
                        .font(.system(size: 15))
                        .foregroundStyle(.white)
                } else {
                    // ADR-0006 — stage status line (正在规划搜索项 → 正在搜索 →
                    // 规划中 → 生成专辑中 → 生成完毕). Spinner only while a stage is
                    // in flight; on success it shows「生成完毕」beside the album card.
                    if let status = message.statusText {
                        HStack(spacing: 6) {
                            if message.album == nil && message.generationError == nil {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(DS.brand)
                            }
                            Text(status)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(DS.brandDeep)
                        }
                    }
                    if !message.thinkingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        AssistantThinkingDisclosure(
                            text: message.thinkingText,
                            title: message.thinkingDisclosureTitle,
                            isCollapsed: message.isThinkingCollapsed,
                            action: onToggleThinking
                        )
                    }
                    AssistantMarkdownText(message.text.isEmpty ? "…" : message.text)
                    if let album = message.album {
                        // #135 — real, clickable album card once generation finishes.
                        ConversationAlbumCard(album: album) {
                            onOpenAlbum(album.trip)
                        }
                    } else if message.isAlbumGenerating {
                        // #135 — placeholder album card during「生成专辑中」: fades in,
                        // not interactive. Replaced by the clickable card above once ready.
                        AlbumGeneratingPlaceholderCard()
                            .allowsHitTesting(false)
                    }
                    // #104 — developer-mode PP/TG footer under the model's reply.
                    if let footer = message.metrics?.footerText(developerModeEnabled: developerMode) {
                        Text(footer)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(DS.ink3)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(message.role == .user ? DS.brand : DS.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(message.role == .user ? Color.clear : DS.hairline))
            if message.role == .assistant { Spacer(minLength: 44) }
        }
        .id(message.id)
    }
}

struct ConversationSessionSidebarOverlay: View {
    let width: CGFloat
    let summaries: [ConversationStore.Summary]
    let onClose: () -> Void
    let onSelectSession: (UUID) -> Void
    let onStartNewSession: () -> Void

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    MascotGlyph().frame(width: 38, height: 38)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Freego 助手")
                            .font(DS.serif(22))
                            .foregroundStyle(DS.ink)
                        Text("切换会话")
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
                .padding(.bottom, 20)

                Button(action: onStartNewSession) {
                    HStack(spacing: 10) {
                        Image(systemName: "plus.bubble")
                            .font(.system(size: 16, weight: .semibold))
                        Text("开始新会话")
                            .font(.system(size: 14.5, weight: .semibold))
                        Spacer()
                    }
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(DS.brand)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.bottom, 18)

                SidebarGroup(title: "会话") {
                    if summaries.isEmpty {
                        HStack {
                            Text("暂无历史会话")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(DS.ink3)
                            Spacer()
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 13)
                    } else {
                        ForEach(summaries) { summary in
                            Button {
                                onSelectSession(summary.id)
                            } label: {
                                ConversationSessionSidebarRow(summary: summary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer()
            }
            .frame(width: width)
            .frame(maxHeight: .infinity)
            .background(DS.paper)
            .shadow(color: .black.opacity(0.18), radius: 28, x: 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct ConversationSessionSidebarRow: View {
    let summary: ConversationStore.Summary

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: summary.mode == .deep ? "sparkles" : "bolt")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(DS.brandDeep)
                .frame(width: 32, height: 32)
                .background(DS.brandTint)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(summary.title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(DS.ink)
                    .lineLimit(1)
                Text(summary.subtitle)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(1)
            }
            Spacer()
            if summary.isCurrent {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.brandDeep)
            }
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

struct AssistantThinkingDisclosure: View {
    let text: String
    let title: String
    let isCollapsed: Bool
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: action) {
                HStack(spacing: 7) {
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(DS.ink2)
            }
            .buttonStyle(.plain)

            if !isCollapsed {
                Text(text)
                    .font(.system(size: 13))
                    .foregroundStyle(DS.ink3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(DS.paper.opacity(0.68))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.hairline))
            }
        }
    }
}

struct AssistantMarkdownText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(AssistantMarkdownRenderer.blocks(from: text).enumerated()), id: \.offset) { _, block in
                switch block {
                case .paragraph(let paragraph):
                    markdownText(paragraph)
                case .list(let items):
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .top, spacing: 7) {
                                Text("•")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(DS.brandDeep)
                                markdownText(item)
                            }
                        }
                    }
                case .table(let headers, let rows):
                    AssistantMarkdownTable(headers: headers, rows: rows)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func markdownText(_ value: String) -> some View {
        if let markdown = try? AttributedString(
            markdown: value,
            options: .init(interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
        ) {
            return Text(markdown)
                .font(.system(size: 15))
                .foregroundStyle(DS.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            return Text(value)
                .font(.system(size: 15))
                .foregroundStyle(DS.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct AssistantMarkdownTable: View {
    let headers: [String]
    let rows: [[String]]

    var body: some View {
        VStack(spacing: 0) {
            tableRow(headers, isHeader: true)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                tableRow(row, isHeader: false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DS.hairline))
    }

    private func tableRow(_ cells: [String], isHeader: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(normalized(cells).enumerated()), id: \.offset) { _, cell in
                Text(cell)
                    .font(.system(size: 12.5, weight: isHeader ? .semibold : .regular))
                    .foregroundStyle(isHeader ? DS.ink : DS.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background(isHeader ? DS.card : Color.white.opacity(0.38))
            }
        }
    }

    private func normalized(_ cells: [String]) -> [String] {
        let width = max(headers.count, cells.count, 1)
        if cells.count >= width { return Array(cells.prefix(width)) }
        return cells + Array(repeating: "", count: width - cells.count)
    }
}

/// #135 — a non-clickable album card shown during「生成专辑中」. It fades in
/// (opacity animates) to signal the album is materializing; once the real album
/// arrives it is replaced by the clickable `ConversationAlbumCard`.
struct AlbumGeneratingPlaceholderCard: View {
    @State private var opacity: Double = 0.35

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(DS.brandTint)
                .frame(width: 68, height: 68)
                .overlay(
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(DS.brandDeep)
                )
            VStack(alignment: .leading, spacing: 4) {
                Text("ALBUM")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(DS.ink3)
                Text("生成专辑中…")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.ink2)
                ProgressView()
                    .controlSize(.mini)
                    .tint(DS.brand)
            }
            Spacer()
        }
        .padding(12)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.hairline))
        .opacity(opacity)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                opacity = 0.9
            }
        }
    }
}

struct ConversationAlbumCard: View {
    let album: TravelPlanAlbum
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(albumThemeColor(album.cover.themeColorToken))
                    .frame(width: 68, height: 68)
                    .overlay(
                        VStack(alignment: .leading, spacing: 4) {
                            Text("ALBUM")
                                .font(.system(size: 9, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.72))
                            Spacer()
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(10)
                    )

                VStack(alignment: .leading, spacing: 5) {
                    Text(album.cover.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(DS.ink)
                        .lineLimit(2)
                    Text(album.cover.subtitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(DS.ink2)
                        .lineLimit(2)
                    Text("\(album.dayCount) 天 · \(album.destinations.joined(separator: " · "))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DS.brandDeep)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.ink3)
            }
            .padding(12)
            .background(Color.white.opacity(0.72))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hairline))
        }
        .buttonStyle(.plain)
    }
}

/// Original simplified robot-cat glyph (round face + bell). NOT Doraemon artwork.
struct MascotGlyph: View {
    var body: some View {
        ZStack {
            Circle().fill(DS.brand)
            VStack(spacing: 2) {
                HStack(spacing: 5) {
                    Capsule().fill(.white).frame(width: 3, height: 5)
                    Capsule().fill(.white).frame(width: 3, height: 5)
                }
                Circle().fill(.white).frame(width: 3, height: 3)
            }
            .offset(y: -1)
            Image(systemName: "bell.fill").font(.system(size: 7)).foregroundStyle(.white).offset(y: 9)
        }
    }
}
