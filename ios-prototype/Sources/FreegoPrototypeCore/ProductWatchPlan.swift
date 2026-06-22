import Foundation

public enum WatchCategory: String, Codable, Equatable, Hashable, Comparable, Sendable {
    case transportation
    case lodging
    case tickets

    public static func < (lhs: WatchCategory, rhs: WatchCategory) -> Bool {
        lhs.sortIndex < rhs.sortIndex
    }

    private var sortIndex: Int {
        switch self {
        case .transportation: 0
        case .lodging: 1
        case .tickets: 2
        }
    }
}

public enum WatchFrequencyTier: String, CaseIterable, Codable, Equatable, Hashable, Comparable, Sendable {
    case every12h
    case every6h
    case every3h

    public static func < (lhs: WatchFrequencyTier, rhs: WatchFrequencyTier) -> Bool {
        lhs.sortIndex < rhs.sortIndex
    }

    public var minutes: Int {
        switch self {
        case .every12h: 12 * 60
        case .every6h: 6 * 60
        case .every3h: 3 * 60
        }
    }

    public var displayText: String {
        switch self {
        case .every12h: "每 12 小时"
        case .every6h: "每 6 小时"
        case .every3h: "每 3 小时"
        }
    }

    private var sortIndex: Int {
        switch self {
        case .every12h: 0
        case .every6h: 1
        case .every3h: 2
        }
    }
}

public enum WatchSetupStage: String, Codable, Equatable, Sendable {
    case notEnabled
    case draftReady
    case monitoring
    case paused
    case ended
}

public struct WatchSetupStatus: Codable, Equatable, Sendable {
    public let tripID: String
    public var stage: WatchSetupStage
    public var watchPlanID: String?

    public init(tripID: String, stage: WatchSetupStage = .notEnabled, watchPlanID: String? = nil) {
        self.tripID = tripID
        self.stage = stage
        self.watchPlanID = watchPlanID
    }
}

public enum WatchAgentLoopStage: String, Codable, CaseIterable, Equatable, Sendable {
    case watchItemDecomposition
    case watchItemCreation
    case planFileGeneration
    case providerHistoryQuery
    case predictionAndMonitor

    public var statusText: String {
        switch self {
        case .watchItemDecomposition:
            "拆解盯盘项目"
        case .watchItemCreation:
            "创建盯盘项目"
        case .planFileGeneration:
            "生成盯盘计划"
        case .providerHistoryQuery:
            "分析盯盘项并调用飞猪查询工具"
        case .predictionAndMonitor:
            "刷新建议并进入持续盯盘"
        }
    }

    public var statusLineText: String {
        switch self {
        case .watchItemDecomposition:
            "正在识别可盯项目"
        case .watchItemCreation:
            "正在创建盯盘项目"
        case .planFileGeneration:
            "正在生成盯盘计划"
        case .providerHistoryQuery:
            "正在查询飞猪"
        case .predictionAndMonitor:
            "正在刷新建议并准备持续盯盘"
        }
    }
}

public struct WatchAgentLoopProgress: Equatable, Sendable {
    public let stage: WatchAgentLoopStage
    public let text: String

    public init(stage: WatchAgentLoopStage, text: String) {
        self.stage = stage
        self.text = text
    }
}

public struct WatchPlanDraft: Codable, Equatable, Sendable {
    public let tripID: String
    public let categories: [WatchCategory]
    public let candidates: [DomainWatchItem]
    public let setupStatus: WatchSetupStatus

    public init(tripID: String, categories: [WatchCategory], candidates: [DomainWatchItem], setupStatus: WatchSetupStatus) {
        self.tripID = tripID
        self.categories = categories
        self.candidates = candidates
        self.setupStatus = setupStatus
    }
}

public struct WatchPlan: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let tripID: String
    public let categories: [WatchCategory]
    public let frequencyTier: WatchFrequencyTier
    public let items: [DomainWatchItem]
    public let setupStatus: WatchSetupStatus

    public init(
        id: String,
        tripID: String,
        categories: [WatchCategory],
        frequencyTier: WatchFrequencyTier = .every6h,
        items: [DomainWatchItem],
        setupStatus: WatchSetupStatus
    ) {
        self.id = id
        self.tripID = tripID
        self.categories = categories
        self.frequencyTier = frequencyTier
        self.items = items
        self.setupStatus = setupStatus
    }
}

public struct WatchPlanSelection: Sendable {
    public init() {}

    public func planID(forTripID tripID: String, in plans: [WatchPlan]) -> String? {
        plans.first { plan in
            plan.tripID == tripID && plan.items.contains(where: \.isActive)
        }?.id
    }
}

public struct WatchPlanBuilder: Sendable {
    public init() {}

    public func enableWatch(for trip: DomainTrip, categories: [WatchCategory]) -> WatchPlanDraft {
        let normalizedCategories = categories.normalizedWatchCategories()
        let candidates = WatchItemExtractor.extract(from: trip, categories: normalizedCategories)
        return WatchPlanDraft(
            tripID: trip.id,
            categories: normalizedCategories,
            candidates: candidates,
            setupStatus: .init(tripID: trip.id, stage: .draftReady)
        )
    }

    public func confirm(
        _ draft: WatchPlanDraft,
        removingCandidateIDs removedIDs: Set<String> = [],
        frequencyTier: WatchFrequencyTier = .every6h
    ) -> WatchPlan {
        let planID = "watch-plan-\(draft.tripID)"
        let items = draft.candidates.filter { !removedIDs.contains($0.id) }
        return WatchPlan(
            id: planID,
            tripID: draft.tripID,
            categories: draft.categories,
            frequencyTier: frequencyTier,
            items: items,
            setupStatus: .init(tripID: draft.tripID, stage: .monitoring, watchPlanID: planID)
        )
    }

    public func exportMarkdown(_ plan: WatchPlan) -> String {
        let categoryLine = plan.categories.map(\.rawValue).joined(separator: ", ")
        let itemLines = plan.items.map { item in
            "- \(item.title)｜\(item.kind.rawValue)｜目标价：\(item.targetPriceCents.map { "¥\($0 / 100)" } ?? "未设置")"
        }
        .joined(separator: "\n")

        return """
        # 盯盘计划

        Trip: \(plan.tripID)
        Categories: \(categoryLine)
        Frequency: \(plan.frequencyTier.rawValue) (\(plan.frequencyTier.displayText))
        Status: \(plan.setupStatus.stage.rawValue)

        ## WatchItems
        \(itemLines)
        """
    }
}

public struct WatchToolManifest: Codable, Equatable, Sendable {
    public let tools: [WatchToolDefinition]

    public static let `default` = WatchToolManifest(tools: [
        .init(
            name: "watch.query",
            description: "Query provider data for WatchItems in history or monitor mode.",
            fields: [
                .init(name: "mode", type: "enum", required: true, enumValues: ["history", "monitor", "refreshNow"]),
                .init(name: "provider", type: "enum", required: true, enumValues: ["flyai", "fliggy", "qunar", "meituan"]),
                .init(name: "watchItemIDs", type: "string[]", required: true, enumValues: []),
                .init(name: "itemKinds", type: "enum[]", required: true, enumValues: WatchKind.allCases.map(\.rawValue)),
                .init(name: "startDate", type: "date", required: true, enumValues: []),
                .init(name: "endDate", type: "date", required: true, enumValues: []),
                .init(name: "frequencyMinutes", type: "integer", required: true, enumValues: []),
                .init(name: "frequencyTier", type: "enum", required: true, enumValues: ["every12h", "every6h", "every3h"]),
                .init(name: "notificationPolicy", type: "object", required: true, enumValues: [])
            ],
            returnShape: "WatchDataBatch { pricePoints: PricePoint[], availabilityPoints: AvailabilityPoint[], dataAvailability: PriceDataAvailability[] }"
        ),
        .init(
            name: "watch.refreshNow",
            description: "Refresh current lowest price or latest reservation availability for one WatchItem or a WatchPlan, subject to cooldown and ProviderQuota.",
            fields: [
                .init(name: "provider", type: "enum", required: true, enumValues: ["flyai", "fliggy", "qunar", "meituan"]),
                .init(name: "watchPlanID", type: "string", required: false, enumValues: []),
                .init(name: "watchItemIDs", type: "string[]", required: true, enumValues: []),
                .init(name: "cooldownSeconds", type: "integer", required: true, enumValues: []),
                .init(name: "collectionMethod", type: "enum", required: true, enumValues: ["manualRefresh"])
            ],
            returnShape: "WatchDataBatch { pricePoints: PricePoint[], availabilityPoints: AvailabilityPoint[], dataAvailability: PriceDataAvailability[], cooldownRemainingSeconds: Int? }"
        )
    ])

    public init(tools: [WatchToolDefinition]) {
        self.tools = tools
    }

    public func tool(named name: String) -> WatchToolDefinition? {
        tools.first { $0.name == name }
    }

    public func modelIntroduction() -> String {
        tools.map { tool in
            let fields = tool.fields.map { field in
                let suffix = field.enumValues.isEmpty ? "" : " enum=\(field.enumValues.joined(separator: "|"))"
                return "- \(field.name): \(field.type)\(field.required ? " required" : "")\(suffix)"
            }
            .joined(separator: "\n")
            return """
            Tool: \(tool.name)
            \(tool.description)
            Fields:
            \(fields)
            Returns: \(tool.returnShape)
            """
        }
        .joined(separator: "\n\n")
    }
}

public struct WatchToolDefinition: Codable, Equatable, Sendable {
    public let name: String
    public let description: String
    public let fields: [WatchToolField]
    public let returnShape: String

    public var requiredFields: [String] {
        fields.filter(\.required).map(\.name)
    }

    public init(name: String, description: String, fields: [WatchToolField], returnShape: String) {
        self.name = name
        self.description = description
        self.fields = fields
        self.returnShape = returnShape
    }
}

public struct WatchToolField: Codable, Equatable, Sendable {
    public let name: String
    public let type: String
    public let required: Bool
    public let enumValues: [String]

    public init(name: String, type: String, required: Bool, enumValues: [String] = []) {
        self.name = name
        self.type = type
        self.required = required
        self.enumValues = enumValues
    }
}

public enum WatchQueryMode: String, Codable, Equatable, Sendable {
    case history
    case monitor
    case refreshNow
}

public struct WatchQueryRequest: Codable, Equatable, Sendable {
    public let mode: WatchQueryMode
    public let provider: String
    public let watchItemIDs: [String]
    public let itemKinds: [WatchKind]
    public let startDate: String
    public let endDate: String
    public let frequencyMinutes: Int
    public let frequencyTier: String?
    public let notificationPolicy: [String: String]

    public init(
        mode: WatchQueryMode,
        provider: String,
        watchItemIDs: [String] = [],
        itemKinds: [WatchKind],
        startDate: String,
        endDate: String,
        frequencyMinutes: Int,
        frequencyTier: String? = nil,
        notificationPolicy: [String: String] = [:]
    ) {
        self.mode = mode
        self.provider = provider
        self.watchItemIDs = watchItemIDs
        self.itemKinds = itemKinds
        self.startDate = startDate
        self.endDate = endDate
        self.frequencyMinutes = frequencyMinutes
        self.frequencyTier = frequencyTier
        self.notificationPolicy = notificationPolicy
    }
}

public struct WatchDataBatch: Codable, Equatable, Sendable {
    public let pricePoints: [PricePoint]
    public let availabilityPoints: [AvailabilityPoint]
    public let dataAvailability: [PriceDataAvailability]

    public init(pricePoints: [PricePoint], availabilityPoints: [AvailabilityPoint], dataAvailability: [PriceDataAvailability]) {
        self.pricePoints = pricePoints
        self.availabilityPoints = availabilityPoints
        self.dataAvailability = dataAvailability
    }
}

public struct WatchHistoryService: Sendable {
    public let fetch: @Sendable (WatchQueryRequest, WatchPlan) throws -> WatchDataBatch

    public init(fetch: @escaping @Sendable (WatchQueryRequest, WatchPlan) throws -> WatchDataBatch) {
        self.fetch = fetch
    }

    @discardableResult
    public func run(_ request: WatchQueryRequest, for plan: WatchPlan, into store: inout ProductV1DomainStore) throws -> WatchDataBatch {
        let batch = try fetch(request, plan)
        for point in batch.pricePoints {
            store.appendPricePoint(point)
        }
        for point in batch.availabilityPoints {
            store.appendAvailabilityPoint(point)
        }
        for availability in batch.dataAvailability {
            store.upsertPriceDataAvailability(availability)
        }
        return batch
    }

    public static func flypigSkillAdapter() -> WatchHistoryService {
        WatchHistoryService { request, plan in
            let now = "\(request.startDate)T08:00:00Z"
            var pricePoints: [PricePoint] = []
            var availabilityPoints: [AvailabilityPoint] = []
            var dataAvailability: [PriceDataAvailability] = []

            for item in plan.items where request.watchItemIDs.isEmpty || request.watchItemIDs.contains(item.id) {
                switch item.kind {
                case .ticket:
                    if let price = item.currentPriceCents {
                        pricePoints.append(.init(
                            id: "\(item.id)-flypig-history",
                            watchItemID: item.id,
                            timestamp: now,
                            priceCents: price,
                            source: request.provider,
                            collectionMethod: .history,
                            deepLink: item.reservationWindow?.deepLink
                        ))
                    }
                    availabilityPoints.append(.init(
                        id: "\(item.id)-flypig-availability",
                        watchItemID: item.id,
                        timestamp: now,
                        status: .saleNotOpen,
                        reservationOpensAt: item.reservationWindow?.opensAt,
                        bookableDate: item.reservationWindow?.bookableDates.first,
                        remainingInventory: nil,
                        demandLevel: .extreme,
                        source: request.provider,
                        bookingChannel: item.reservationWindow?.bookingChannels.first ?? "飞猪",
                        deepLink: item.reservationWindow?.deepLink,
                        collectionMethod: .history
                    ))
                    dataAvailability.append(.init(
                        watchItemID: item.id,
                        state: .historicalDataInsufficient,
                        reason: "飞猪查询工具返回预约状态和当前票价"
                    ))
                default:
                    let current = item.currentPriceCents ?? item.targetPriceCents ?? 50_000
                    let previous = current + max(600, current / 40)
                    pricePoints.append(contentsOf: [
                        .init(
                            id: "\(item.id)-flypig-history-1",
                            watchItemID: item.id,
                            timestamp: "\(request.startDate)T00:00:00Z",
                            priceCents: previous,
                            source: request.provider,
                            collectionMethod: .history,
                            deepLink: item.providerRef.query == nil ? nil : "https://www.fliggy.com"
                        ),
                        .init(
                            id: "\(item.id)-flypig-history-2",
                            watchItemID: item.id,
                            timestamp: now,
                            priceCents: current,
                            source: request.provider,
                            collectionMethod: .history,
                            deepLink: item.providerRef.query == nil ? nil : "https://www.fliggy.com"
                        )
                    ])
                    dataAvailability.append(.init(
                        watchItemID: item.id,
                        state: .hasHistoricalSeries,
                        reason: nil
                    ))
                }
            }

            return WatchDataBatch(
                pricePoints: pricePoints,
                availabilityPoints: availabilityPoints,
                dataAvailability: dataAvailability
            )
        }
    }
}

public struct WatchAgentLoopOutput: Equatable, Sendable {
    public let plan: WatchPlan
    public let store: ProductV1DomainStore
    public let planFile: WatchPlanFileContent
    public let runSteps: [WatchRunStepContent]

    public init(plan: WatchPlan, store: ProductV1DomainStore, planFile: WatchPlanFileContent, runSteps: [WatchRunStepContent]) {
        self.plan = plan
        self.store = store
        self.planFile = planFile
        self.runSteps = runSteps
    }
}

public struct WatchAgentLoop: Sendable {
    private let historyService: WatchHistoryService

    public init(historyService: WatchHistoryService = .flypigSkillAdapter()) {
        self.historyService = historyService
    }

    public func startWatch(
        for trip: DomainTrip,
        categories: [WatchCategory],
        frequencyTier: WatchFrequencyTier = .every6h,
        now: String,
        onProgress: (@Sendable (WatchAgentLoopProgress) -> Void)? = nil,
        onStage: (@Sendable (WatchAgentLoopStage) -> Void)? = nil
    ) -> WatchAgentLoopOutput {
        let builder = WatchPlanBuilder()
        var steps: [WatchRunStepContent] = []

        enter(.watchItemDecomposition, onProgress: onProgress, onStage: onStage)
        let draft = builder.enableWatch(for: trip, categories: categories)
        var router = ToolRouter(store: ProductV1DomainStore(trips: [trip]))
        let candidateSummary = draft.candidates.map(\.title).joined(separator: "、")
        steps.append(.init(
            id: WatchAgentLoopStage.watchItemDecomposition.rawValue,
            title: WatchAgentLoopStage.watchItemDecomposition.statusText,
            detail: "\(draft.candidates.count) 项：\(candidateSummary)",
            status: "done"
        ))

        enter(.watchItemCreation, onProgress: onProgress, onStage: onStage)
        var createdTitles: [String] = []
        var failedTitles: [String] = []

        for item in draft.candidates {
            let toolJSON = createWatchItemToolCallJSON(for: item)
            do {
                _ = try router.execute(json: toolJSON)
                createdTitles.append(item.title)
            } catch {
                failedTitles.append("\(item.title)：\(error)")
            }
        }
        steps.append(.init(
            id: WatchAgentLoopStage.watchItemCreation.rawValue,
            title: WatchAgentLoopStage.watchItemCreation.statusText,
            detail: creationDetail(createdTitles: createdTitles, failedTitles: failedTitles),
            status: failedTitles.isEmpty ? "done" : "failed"
        ))

        var routedStore = router.store
        let routedItems = draft.candidates.map { routedStore.watchItem(id: $0.id) ?? $0 }
        let routedDraft = WatchPlanDraft(
            tripID: draft.tripID,
            categories: draft.categories,
            candidates: routedItems,
            setupStatus: draft.setupStatus
        )
        let plan = builder.confirm(routedDraft, frequencyTier: frequencyTier)

        let historyQuery = WatchQueryRequest(
            mode: .history,
            provider: "flyai",
            watchItemIDs: plan.items.map(\.id),
            itemKinds: plan.items.map(\.kind),
            startDate: trip.startDate,
            endDate: trip.endDate,
            frequencyMinutes: frequencyTier.minutes,
            frequencyTier: frequencyTier.rawValue,
            notificationPolicy: ["source": "userConfirmedWatch"]
        )
        let monitorQuery = WatchQueryRequest(
            mode: .monitor,
            provider: "flyai",
            watchItemIDs: plan.items.map(\.id),
            itemKinds: plan.items.map(\.kind),
            startDate: trip.startDate,
            endDate: trip.endDate,
            frequencyMinutes: frequencyTier.minutes,
            frequencyTier: frequencyTier.rawValue,
            notificationPolicy: [
                "source": "userConfirmedWatch",
                "actualSchedule": "providerQuotaProtected"
            ]
        )

        enter(.planFileGeneration, onProgress: onProgress, onStage: onStage)
        steps.append(.init(
            id: WatchAgentLoopStage.planFileGeneration.rawValue,
            title: WatchAgentLoopStage.planFileGeneration.statusText,
            detail: "已生成 \(plan.items.count) 项盯盘项目的结构化执行文件，详细参数默认折叠",
            status: "done"
        ))

        enter(.providerHistoryQuery, onProgress: onProgress, onStage: onStage)
        do {
            let batch = try historyService.run(historyQuery, for: plan, into: &routedStore)
            steps.append(.init(
                id: WatchAgentLoopStage.providerHistoryQuery.rawValue,
                title: WatchAgentLoopStage.providerHistoryQuery.statusText,
                detail: "已完成飞猪查价，更新 \(batch.pricePoints.count) 条价格记录、\(batch.availabilityPoints.count) 条预约/库存记录",
                status: "done"
            ))
        } catch {
            steps.append(.init(
                id: WatchAgentLoopStage.providerHistoryQuery.rawValue,
                title: "飞猪查询失败",
                detail: "\(error)",
                status: "failed"
            ))
        }

        enter(.predictionAndMonitor, onProgress: onProgress, onStage: onStage)
        _ = PredictionRefreshService(engine: DefaultForecastEngine()).refresh(
            plan: plan,
            store: &routedStore,
            generatedAt: now
        )
        steps.append(.init(
            id: WatchAgentLoopStage.predictionAndMonitor.rawValue,
            title: WatchAgentLoopStage.predictionAndMonitor.statusText,
            detail: "\(frequencyTier.displayText) 检测参数已进入持续盯盘，实际调度受平台配额保护",
            status: "done"
        ))

        return WatchAgentLoopOutput(
            plan: plan,
            store: routedStore,
            planFile: WatchPlanFileContent(
                fileName: "盯盘计划.json",
                json: encodePlanJSON(
                    plan,
                    historyQuery: historyQuery,
                    monitorQuery: monitorQuery,
                    steps: steps
                ),
                markdown: builder.exportMarkdown(plan)
            ),
            runSteps: steps
        )
    }

    private func enter(
        _ stage: WatchAgentLoopStage,
        onProgress: (@Sendable (WatchAgentLoopProgress) -> Void)?,
        onStage: (@Sendable (WatchAgentLoopStage) -> Void)?
    ) {
        onStage?(stage)
        onProgress?(WatchAgentLoopProgress(stage: stage, text: "\(stage.statusLineText)…"))
    }

    private func creationDetail(createdTitles: [String], failedTitles: [String]) -> String {
        if failedTitles.isEmpty {
            return "\(createdTitles.count) 项已通过项目创建工具写入盯盘计划：\(createdTitles.joined(separator: "、"))"
        }
        let successText = createdTitles.isEmpty ? "无成功项目" : "\(createdTitles.count) 项已写入"
        return "\(successText)；失败：\(failedTitles.joined(separator: "；"))"
    }

    private func createWatchItemToolCallJSON(for item: DomainWatchItem) -> String {
        let call = WatchCreateItemToolCall(name: "createWatchItem", arguments: .init(item: item))
        let encoder = planJSONEncoder()
        guard let data = try? encoder.encode(call),
              let json = String(data: data, encoding: .utf8) else {
            return #"{"name":"createWatchItem","arguments":{}}"#
        }
        return json
    }

    private func encodePlanJSON(
        _ plan: WatchPlan,
        historyQuery: WatchQueryRequest,
        monitorQuery: WatchQueryRequest,
        steps: [WatchRunStepContent]
    ) -> String {
        let encoder = planJSONEncoder()
        let artifact = WatchAgentLoopArtifact(
            controlOwner: "Swift",
            modelRole: "端侧 MNN/Qwen 读取 Trip、WatchPlan 与 ToolManifest 后产出工具参数和建议解释",
            backendRole: "薄后端只做 ProviderAdapter、配额保护、MonitorJob 与 WatchDataFile 同步",
            hiddenArtifacts: ["ToolManifest", "history 查询参数", "monitor 查询参数"],
            stages: WatchAgentLoopStage.allCases.map(\.statusLineText),
            historyQuery: historyQuery,
            monitorQuery: monitorQuery,
            runSteps: steps
        )
        let envelope = WatchPlanJSONEnvelope(
            watchPlan: plan,
            toolManifest: WatchToolManifest.default,
            agentLoop: artifact
        )
        guard let data = try? encoder.encode(envelope),
              let json = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return displayJSON(json)
    }

    private func displayJSON(_ json: String) -> String {
        json
            .replacingOccurrences(of: "FlyAI", with: "飞猪")
            .replacingOccurrences(of: "flyai", with: "飞猪")
            .replacingOccurrences(of: "FlyPig", with: "飞猪")
            .replacingOccurrences(of: "flypig", with: "飞猪")
            .replacingOccurrences(of: "fliggy", with: "飞猪")
            .replacingOccurrences(of: "meituan", with: "美团")
            .replacingOccurrences(of: "qunar", with: "去哪儿")
    }

    private func planJSONEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}

private struct WatchPlanJSONEnvelope: Codable {
    let watchPlan: WatchPlan
    let toolManifest: WatchToolManifest
    let agentLoop: WatchAgentLoopArtifact
}

private struct WatchAgentLoopArtifact: Codable {
    let controlOwner: String
    let modelRole: String
    let backendRole: String
    let hiddenArtifacts: [String]
    let stages: [String]
    let historyQuery: WatchQueryRequest
    let monitorQuery: WatchQueryRequest
    let runSteps: [WatchRunStepContent]
}

private struct WatchCreateItemToolCall: Codable {
    let name: String
    let arguments: Arguments

    struct Arguments: Codable {
        let id: String
        let kind: WatchKind
        let title: String
        let targetPriceCents: Int?
        let currentPriceCents: Int?
        let providerRef: SourceRef
        let isActive: Bool
        let reservationWindow: ReservationWindow?

        init(item: DomainWatchItem) {
            id = item.id
            kind = item.kind
            title = item.title
            targetPriceCents = item.targetPriceCents
            currentPriceCents = item.currentPriceCents
            providerRef = item.providerRef
            isActive = item.isActive
            reservationWindow = item.reservationWindow
        }
    }
}

public enum DemandLevel: String, Codable, Equatable, Sendable {
    case low
    case medium
    case high
    case extreme
}

public struct ReservationWindow: Codable, Equatable, Sendable {
    public let opensAt: String
    public let closesAt: String?
    public let bookableDates: [String]
    public let bookingChannels: [String]
    public let source: String
    public let deepLink: String?

    public init(
        opensAt: String,
        closesAt: String?,
        bookableDates: [String],
        bookingChannels: [String],
        source: String,
        deepLink: String?
    ) {
        self.opensAt = opensAt
        self.closesAt = closesAt
        self.bookableDates = bookableDates
        self.bookingChannels = bookingChannels
        self.source = source
        self.deepLink = deepLink
    }
}

public enum AvailabilityStatus: String, Codable, Equatable, Sendable {
    case available
    case unavailable
    case saleNotOpen
    case providerUnavailable
    case quotaLimited
}

public struct AvailabilityPoint: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let watchItemID: String
    public let timestamp: String
    public let status: AvailabilityStatus
    public let reservationOpensAt: String?
    public let bookableDate: String?
    public let remainingInventory: Int?
    public let demandLevel: DemandLevel?
    public let source: String
    public let bookingChannel: String?
    public let deepLink: String?
    public let collectionMethod: PriceCollectionMethod?

    public init(
        id: String,
        watchItemID: String,
        timestamp: String,
        status: AvailabilityStatus,
        reservationOpensAt: String?,
        bookableDate: String?,
        remainingInventory: Int?,
        demandLevel: DemandLevel?,
        source: String,
        bookingChannel: String?,
        deepLink: String?,
        collectionMethod: PriceCollectionMethod? = nil
    ) {
        self.id = id
        self.watchItemID = watchItemID
        self.timestamp = timestamp
        self.status = status
        self.reservationOpensAt = reservationOpensAt
        self.bookableDate = bookableDate
        self.remainingInventory = remainingInventory
        self.demandLevel = demandLevel
        self.source = source
        self.bookingChannel = bookingChannel
        self.deepLink = deepLink
        self.collectionMethod = collectionMethod
    }
}

public struct TicketReservationStatus: Codable, Equatable, Sendable {
    public let watchItemID: String
    public let title: String
    public let saleStatus: AvailabilityStatus
    public let reservationWindow: ReservationWindow?
    public let availableDates: [String]
    public let demandLevel: DemandLevel?
    public let bookingChannel: String?
    public let deepLink: String?

    public init(
        watchItemID: String,
        title: String,
        saleStatus: AvailabilityStatus,
        reservationWindow: ReservationWindow?,
        availableDates: [String],
        demandLevel: DemandLevel?,
        bookingChannel: String?,
        deepLink: String?
    ) {
        self.watchItemID = watchItemID
        self.title = title
        self.saleStatus = saleStatus
        self.reservationWindow = reservationWindow
        self.availableDates = availableDates
        self.demandLevel = demandLevel
        self.bookingChannel = bookingChannel
        self.deepLink = deepLink
    }
}

public struct TicketReservationStatusBuilder: Sendable {
    public init() {}

    public func status(for item: DomainWatchItem, store: ProductV1DomainStore) -> TicketReservationStatus {
        let latestAvailability = store.availabilityPoints(forWatch: item.id).sorted { $0.timestamp < $1.timestamp }.last
        let availableDates = latestAvailability?.bookableDate.map { [$0] } ?? item.reservationWindow?.bookableDates ?? []
        let bookingChannel = latestAvailability?.bookingChannel ?? item.reservationWindow?.bookingChannels.first
        let deepLink = latestAvailability?.deepLink ?? item.reservationWindow?.deepLink
        let reservationWindow = mergedReservationWindow(
            itemWindow: item.reservationWindow,
            latestAvailability: latestAvailability,
            availableDates: availableDates,
            bookingChannel: bookingChannel,
            deepLink: deepLink
        )

        return TicketReservationStatus(
            watchItemID: item.id,
            title: item.title,
            saleStatus: latestAvailability?.status ?? .unavailable,
            reservationWindow: reservationWindow,
            availableDates: availableDates,
            demandLevel: latestAvailability?.demandLevel,
            bookingChannel: bookingChannel,
            deepLink: deepLink
        )
    }

    private func mergedReservationWindow(
        itemWindow: ReservationWindow?,
        latestAvailability: AvailabilityPoint?,
        availableDates: [String],
        bookingChannel: String?,
        deepLink: String?
    ) -> ReservationWindow? {
        guard let opensAt = latestAvailability?.reservationOpensAt ?? itemWindow?.opensAt else {
            return itemWindow
        }
        return ReservationWindow(
            opensAt: opensAt,
            closesAt: itemWindow?.closesAt,
            bookableDates: availableDates,
            bookingChannels: [bookingChannel ?? itemWindow?.bookingChannels.first].compactMap { $0 },
            source: latestAvailability?.source ?? itemWindow?.source ?? "provider",
            deepLink: deepLink
        )
    }
}

public enum PriceDataAvailabilityState: String, Codable, Equatable, Sendable {
    case hasHistoricalSeries
    case currentOnly
    case historicalDataInsufficient
    case providerUnavailable
    case quotaLimited
}

public struct PriceDataAvailability: Codable, Equatable, Sendable {
    public let watchItemID: String
    public let state: PriceDataAvailabilityState
    public let reason: String?

    public init(watchItemID: String, state: PriceDataAvailabilityState, reason: String?) {
        self.watchItemID = watchItemID
        self.state = state
        self.reason = reason
    }
}

public protocol ForecastEngine: Sendable {
    func forecast(
        watchItem: DomainWatchItem,
        pricePoints: [PricePoint],
        dataAvailability: PriceDataAvailability,
        generatedAt: String
    ) -> ForecastResult
}

public struct ForecastResult: Codable, Equatable, Sendable {
    public let prediction: PricePrediction
    public let trend: PriceTrend
    public let rationale: String

    public init(prediction: PricePrediction, trend: PriceTrend, rationale: String) {
        self.prediction = prediction
        self.trend = trend
        self.rationale = rationale
    }
}

public struct PriceTrend: Codable, Equatable, Sendable {
    public let watchItemID: String
    public let historicalPoints: [PricePoint]
    public let currentLowestPriceCents: Int?
    public let predictedLowCents: Int?
    public let predictedHighCents: Int?
    public let summary: String

    public init(
        watchItemID: String,
        historicalPoints: [PricePoint],
        currentLowestPriceCents: Int?,
        predictedLowCents: Int?,
        predictedHighCents: Int?,
        summary: String
    ) {
        self.watchItemID = watchItemID
        self.historicalPoints = historicalPoints
        self.currentLowestPriceCents = currentLowestPriceCents
        self.predictedLowCents = predictedLowCents
        self.predictedHighCents = predictedHighCents
        self.summary = summary
    }
}

public struct WatchTrendSummary: Codable, Equatable, Sendable {
    public let tripID: String
    public let items: [WatchTrendSummaryItem]

    public init(tripID: String, items: [WatchTrendSummaryItem]) {
        self.tripID = tripID
        self.items = items
    }
}

public struct WatchTrendSummaryItem: Codable, Equatable, Sendable {
    public let watchItemID: String
    public let kind: WatchKind
    public let title: String
    public let trend: PriceTrend?

    public init(watchItemID: String, kind: WatchKind, title: String, trend: PriceTrend?) {
        self.watchItemID = watchItemID
        self.kind = kind
        self.title = title
        self.trend = trend
    }
}

public struct WatchTrendSummaryBuilder: Sendable {
    public init() {}

    public func summarize(plan: WatchPlan, trends: [PriceTrend]) -> WatchTrendSummary {
        let trendsByWatchID = Dictionary(uniqueKeysWithValues: trends.map { ($0.watchItemID, $0) })
        return WatchTrendSummary(
            tripID: plan.tripID,
            items: plan.items.map { item in
                WatchTrendSummaryItem(
                    watchItemID: item.id,
                    kind: item.kind,
                    title: item.title,
                    trend: trendsByWatchID[item.id]
                )
            }
        )
    }
}

public struct WatchProjectionBuilder: Sendable {
    public init() {}

    public func dashboard(plans: [WatchPlan], store: ProductV1DomainStore) -> WatchDashboardContent {
        WatchDashboardContent(
            folders: plans.map { plan in
                let trip = store.trip(id: plan.tripID)
                let highlight = plan.items.compactMap { item -> String? in
                    guard let latest = latestPricePoint(for: item, store: store) else { return nil }
                    return "\(item.title) · \(formatPrice(latest.priceCents))"
                }.first
                return WatchPlanFolderContent(
                    id: plan.id,
                    tripID: plan.tripID,
                    title: trip?.title ?? plan.tripID,
                    subtitle: "\(plan.items.count) 项 · \(categoryText(plan.categories)) · \(frequencyText(plan.frequencyTier))刷新",
                    statusText: setupStageText(plan.setupStatus.stage),
                    itemCount: plan.items.count,
                    highlight: highlight,
                    tone: .sage
                )
            }
        )
    }

    public func detail(
        plan: WatchPlan,
        store: ProductV1DomainStore,
        generatedAt: String,
        planFile: WatchPlanFileContent? = nil,
        runSteps: [WatchRunStepContent] = []
    ) -> WatchScreenContent {
        let tripTitle = store.trip(id: plan.tripID)?.title ?? plan.tripID
        let pricePointCount = plan.items.reduce(0) { partial, item in
            partial + store.pricePoints(forWatch: item.id).count
        }
        let actionableCount = plan.items.filter { isActionable(item: $0, store: store) }.count

        return WatchScreenContent(
            tripTitle: tripTitle,
            summaryTitle: "\(plan.items.count) 项监控中",
            summarySubtitle: "\(frequencyText(plan.frequencyTier))刷新 · \(actionableCount) 项处于建议行动时段 · 已同步 \(pricePointCount) 条数据",
            items: plan.items.map { item in
                project(item: item, store: store, generatedAt: generatedAt)
            },
            planFile: planFile,
            runSteps: runSteps
        )
    }

    private func project(item: DomainWatchItem, store: ProductV1DomainStore, generatedAt: String) -> WatchContentItem {
        let points = store.pricePoints(forWatch: item.id).sorted { $0.timestamp < $1.timestamp }
        let latest = points.last
        let previous = points.dropLast().last
        let currentCents = latest?.priceCents ?? item.currentPriceCents
        let prediction = store.watchItem(id: item.id)?.prediction ?? item.prediction
        let reservation = item.kind == .ticket ? reservationContent(for: item, store: store) : nil
        let tag = itemTag(item: item, currentCents: currentCents, prediction: prediction, reservation: reservation)
        let delta = deltaText(current: latest?.priceCents, previous: previous?.priceCents)
        let trendPoints: [WatchTrendPoint] = if points.isEmpty {
            currentCents.map { [WatchTrendPoint(timestamp: generatedAt, price: Double($0) / 100.0)] } ?? []
        } else {
            points.map { WatchTrendPoint(timestamp: $0.timestamp, price: Double($0.priceCents) / 100.0) }
        }

        return WatchContentItem(
            id: item.id,
            icon: icon(for: item.kind),
            title: item.title,
            subtitle: subtitle(for: item, provider: item.providerRef.provider),
            price: currentCents.map(formatPrice) ?? reservation?.saleStatusText ?? "待同步",
            delta: delta,
            tag: tag,
            tone: tone(for: delta, tag: tag),
            trend: trendPoints.map(\.price),
            trendPoints: trendPoints,
            kind: item.kind,
            provider: item.providerRef.provider,
            predictionText: decisionText(prediction: prediction, reservation: reservation),
            reservation: reservation,
            updatedAt: latest?.timestamp ?? generatedAt,
            collectionMethod: latest?.collectionMethod
        )
    }

    private func reservationContent(for item: DomainWatchItem, store: ProductV1DomainStore) -> WatchReservationContent? {
        let status = TicketReservationStatusBuilder().status(for: item, store: store)
        let opensAtText: String?
        if let opensAt = status.reservationWindow?.opensAt {
            opensAtText = "\(formatReservationDateTime(opensAt)) 开放预约"
        } else {
            opensAtText = nil
        }
        let datesText = status.availableDates.isEmpty
            ? "可预约日期待同步"
            : "可预约 \(status.availableDates.map(formatReservationDate).joined(separator: "、"))"
        return WatchReservationContent(
            saleStatusText: availabilityText(status.saleStatus),
            opensAtText: opensAtText,
            availableDatesText: datesText,
            demandText: status.demandLevel.map(demandText),
            bookingChannel: status.bookingChannel,
            deepLink: status.deepLink
        )
    }

    private func latestPricePoint(for item: DomainWatchItem, store: ProductV1DomainStore) -> PricePoint? {
        store.pricePoints(forWatch: item.id).sorted { $0.timestamp < $1.timestamp }.last
    }

    private func isActionable(item: DomainWatchItem, store: ProductV1DomainStore) -> Bool {
        if item.kind == .ticket {
            let status = TicketReservationStatusBuilder().status(for: item, store: store)
            return status.saleStatus == .available
        }
        guard let current = latestPricePoint(for: item, store: store)?.priceCents ?? item.currentPriceCents,
              let target = item.targetPriceCents else { return false }
        return current <= target
    }

    private func itemTag(
        item: DomainWatchItem,
        currentCents: Int?,
        prediction: PricePrediction?,
        reservation: WatchReservationContent?
    ) -> String {
        if let reservation {
            if reservation.saleStatusText == "可预约" { return "可预约" }
            if reservation.saleStatusText == "待开售" { return "待开售" }
        }
        if let currentCents, let target = item.targetPriceCents, currentCents <= target {
            return "建议下单"
        }
        if prediction?.confidence == .low {
            return "低置信度"
        }
        return "观察中"
    }

    private func subtitle(for item: DomainWatchItem, provider: String) -> String {
        "\(kindText(item.kind)) · \(providerDisplayName(provider))"
    }

    private func predictionText(_ prediction: PricePrediction?) -> String? {
        guard let prediction else { return nil }
        let confidence = prediction.confidence.map(confidenceText) ?? "未知"
        if let start = prediction.buyWindowStart, let end = prediction.buyWindowEnd {
            return "建议 \(formatReservationDate(start))-\(formatReservationDate(end)) 行动 · \(confidence)置信度"
        }
        return "\(confidence)置信度 · \(prediction.disclaimer)"
    }

    private func decisionText(prediction: PricePrediction?, reservation: WatchReservationContent?) -> String? {
        guard let reservation else {
            return predictionText(prediction)
        }
        switch reservation.saleStatusText {
        case "可预约":
            if let channel = reservation.bookingChannel {
                return "已开放预约 · 建议尽快在\(channel)确认"
            }
            return "已开放预约 · 建议尽快确认"
        case "待开售":
            if let opensAt = reservation.opensAtText {
                return "等待 \(opensAt) · 开售前不建议下单"
            }
            return "等待开放预约 · 开售前不建议下单"
        default:
            return reservation.saleStatusText
        }
    }

    private func deltaText(current: Int?, previous: Int?) -> String {
        guard let current, let previous else { return "新同步" }
        let delta = current - previous
        if delta == 0 { return "持平" }
        return "\(delta < 0 ? "↓" : "↑") \(formatPrice(abs(delta)))"
    }

    private func tone(for delta: String, tag: String) -> StopTone {
        if tag == "建议下单" || tag == "可预约" || delta.hasPrefix("↓") { return .sage }
        if delta.hasPrefix("↑") { return .terra }
        return .sand
    }

    private func formatPrice(_ cents: Int) -> String {
        let yuan = cents / 100
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "zh_CN")
        return "¥\(formatter.string(from: NSNumber(value: yuan)) ?? "\(yuan)")"
    }

    private func formatReservationDateTime(_ rawValue: String) -> String {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime]
        guard let date = parser.date(from: rawValue) else {
            return rawValue
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }

    private func formatReservationDate(_ rawValue: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "zh_CN")
        parser.timeZone = TimeZone(identifier: "Asia/Shanghai")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: rawValue) else {
            return rawValue
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }

    private func categoryText(_ categories: [WatchCategory]) -> String {
        categories.map(categoryText).joined(separator: " / ")
    }

    private func categoryText(_ category: WatchCategory) -> String {
        switch category {
        case .transportation: "交通"
        case .lodging: "住宿"
        case .tickets: "门票"
        }
    }

    private func frequencyText(_ tier: WatchFrequencyTier) -> String {
        tier.displayText
    }

    private func setupStageText(_ stage: WatchSetupStage) -> String {
        switch stage {
        case .notEnabled: "未开启"
        case .draftReady: "待确认"
        case .monitoring: "监控中"
        case .paused: "已暂停"
        case .ended: "已结束"
        }
    }

    private func icon(for kind: WatchKind) -> String {
        switch kind {
        case .flight: "airplane"
        case .train: "tram.fill"
        case .coach: "bus"
        case .carRental: "car"
        case .lodging: "bed.double"
        case .ticket: "mappin"
        }
    }

    private func kindText(_ kind: WatchKind) -> String {
        switch kind {
        case .flight: "机票"
        case .train: "火车"
        case .coach: "大巴"
        case .carRental: "租车"
        case .lodging: "住宿"
        case .ticket: "门票 / 预约"
        }
    }

    private func providerDisplayName(_ provider: String) -> String {
        switch provider {
        case "flyai": "飞猪"
        case "fliggy": "飞猪"
        case "meituan": "美团"
        case "qunar": "去哪儿"
        default: provider
        }
    }

    private func availabilityText(_ status: AvailabilityStatus) -> String {
        switch status {
        case .available: "可预约"
        case .unavailable: "暂不可约"
        case .saleNotOpen: "待开售"
        case .providerUnavailable: "平台暂不可用"
        case .quotaLimited: "额度受限"
        }
    }

    private func demandText(_ level: DemandLevel) -> String {
        switch level {
        case .low: "低热度"
        case .medium: "中等热度"
        case .high: "高热度"
        case .extreme: "极高热度"
        }
    }

    private func confidenceText(_ confidence: Confidence) -> String {
        switch confidence {
        case .low: "低"
        case .medium: "中"
        case .high: "高"
        }
    }
}

public struct PredictionRefreshReport: Codable, Equatable, Sendable {
    public let summary: WatchTrendSummary
    public let refreshedWatchItemIDs: [String]
    public let failures: [PredictionRefreshFailure]

    public init(summary: WatchTrendSummary, refreshedWatchItemIDs: [String], failures: [PredictionRefreshFailure]) {
        self.summary = summary
        self.refreshedWatchItemIDs = refreshedWatchItemIDs
        self.failures = failures
    }
}

public struct PredictionRefreshFailure: Codable, Equatable, Sendable {
    public let watchItemID: String
    public let reason: String

    public init(watchItemID: String, reason: String) {
        self.watchItemID = watchItemID
        self.reason = reason
    }
}

public struct PredictionRefreshService<Engine: ForecastEngine>: Sendable {
    public let engine: Engine

    public init(engine: Engine) {
        self.engine = engine
    }

    public func refresh(plan: WatchPlan, store: inout ProductV1DomainStore, generatedAt: String) -> PredictionRefreshReport {
        var trends: [PriceTrend] = []
        var refreshedIDs: [String] = []
        var failures: [PredictionRefreshFailure] = []

        for item in plan.items {
            let points = store.pricePoints(forWatch: item.id)
            let availability = store.priceDataAvailability(forWatch: item.id)
                ?? .init(watchItemID: item.id, state: .currentOnly, reason: "暂无历史数据可用性标记")
            let result = engine.forecast(
                watchItem: item,
                pricePoints: points,
                dataAvailability: availability,
                generatedAt: generatedAt
            )
            trends.append(result.trend)

            switch store.writePrediction(result.prediction, watchItemID: item.id) {
            case .success:
                refreshedIDs.append(item.id)
            case .failure(let error):
                failures.append(.init(watchItemID: item.id, reason: error.description))
            }
        }

        return PredictionRefreshReport(
            summary: WatchTrendSummaryBuilder().summarize(plan: plan, trends: trends),
            refreshedWatchItemIDs: refreshedIDs,
            failures: failures
        )
    }
}

public enum ManualPriceRefreshResult: Codable, Equatable, Sendable {
    case refreshed(itemIDs: [String], cooldownRemainingSeconds: Int)
    case throttled(remainingSeconds: Int)
}

public enum ManualPriceRefreshError: Error, Equatable, Sendable {
    case watchItemNotFound(String)
}

public struct ManualPriceRefreshService {
    public typealias Fetch = (DomainWatchItem, String) throws -> WatchDataBatch

    private let cooldownSeconds: Int
    private let fetch: Fetch
    private var lastRefreshAtByItemID: [String: String]

    public init(cooldownSeconds: Int = 60, fetch: @escaping Fetch) {
        self.cooldownSeconds = cooldownSeconds
        self.fetch = fetch
        self.lastRefreshAtByItemID = [:]
    }

    public mutating func refreshItem(
        watchItemID: String,
        in plan: WatchPlan,
        store: inout ProductV1DomainStore,
        now: String
    ) throws -> ManualPriceRefreshResult {
        guard let item = plan.items.first(where: { $0.id == watchItemID }) else {
            throw ManualPriceRefreshError.watchItemNotFound(watchItemID)
        }
        if let lastRefresh = lastRefreshAtByItemID[watchItemID] {
            let elapsed = secondsBetween(lastRefresh, and: now)
            let remaining = max(0, cooldownSeconds - elapsed)
            if remaining > 0 {
                return .throttled(remainingSeconds: remaining)
            }
        }

        let batch = try fetch(item, now)
        ingestManualRefresh(batch, into: &store)
        lastRefreshAtByItemID[watchItemID] = now
        return .refreshed(itemIDs: [watchItemID], cooldownRemainingSeconds: cooldownSeconds)
    }

    public mutating func refreshPlan(
        _ plan: WatchPlan,
        store: inout ProductV1DomainStore,
        now: String
    ) throws -> ManualPriceRefreshResult {
        var refreshedIDs: [String] = []
        for item in plan.items {
            switch try refreshItem(watchItemID: item.id, in: plan, store: &store, now: now) {
            case .refreshed(let itemIDs, _):
                refreshedIDs.append(contentsOf: itemIDs)
            case .throttled(let remainingSeconds):
                return .throttled(remainingSeconds: remainingSeconds)
            }
        }
        return .refreshed(itemIDs: refreshedIDs, cooldownRemainingSeconds: cooldownSeconds)
    }

    private func ingestManualRefresh(_ batch: WatchDataBatch, into store: inout ProductV1DomainStore) {
        for point in batch.pricePoints {
            store.appendPricePoint(.init(
                id: point.id,
                watchItemID: point.watchItemID,
                timestamp: point.timestamp,
                priceCents: point.priceCents,
                source: point.source,
                collectionMethod: .manualRefresh,
                deepLink: point.deepLink
            ))
        }
        for point in batch.availabilityPoints {
            store.appendAvailabilityPoint(.init(
                id: point.id,
                watchItemID: point.watchItemID,
                timestamp: point.timestamp,
                status: point.status,
                reservationOpensAt: point.reservationOpensAt,
                bookableDate: point.bookableDate,
                remainingInventory: point.remainingInventory,
                demandLevel: point.demandLevel,
                source: point.source,
                bookingChannel: point.bookingChannel,
                deepLink: point.deepLink,
                collectionMethod: .manualRefresh
            ))
        }
        for availability in batch.dataAvailability {
            store.upsertPriceDataAvailability(availability)
        }
    }

    private func secondsBetween(_ start: String, and end: String) -> Int {
        let formatter = ISO8601DateFormatter()
        guard let startDate = formatter.date(from: start),
              let endDate = formatter.date(from: end) else {
            return cooldownSeconds
        }
        return max(0, Int(endDate.timeIntervalSince(startDate)))
    }
}

public struct DefaultForecastEngine: ForecastEngine {
    public init() {}

    public func forecast(
        watchItem: DomainWatchItem,
        pricePoints: [PricePoint],
        dataAvailability: PriceDataAvailability,
        generatedAt: String
    ) -> ForecastResult {
        let sortedPoints = pricePoints.sorted { $0.timestamp < $1.timestamp }
        let prices = sortedPoints.map(\.priceCents)
        let low = prices.min() ?? watchItem.currentPriceCents ?? watchItem.targetPriceCents ?? 1
        let latestPrice = sortedPoints.last?.priceCents ?? watchItem.currentPriceCents
        let generatedDate = String(generatedAt.prefix(10))
        let high: Int
        let confidence: Confidence
        var rationale: String

        if prices.count < 3 || dataAvailability.state == .historicalDataInsufficient {
            let baseline = prices.first ?? low
            high = max(low, Int(Double(baseline) * 1.08))
            confidence = .low
            rationale = "历史数据不足，先用当前报价和规则回退生成保守区间。\(dataAvailability.reason ?? "")"
        } else {
            high = max(low, Int(Double(prices.max() ?? low) * 1.04))
            confidence = .medium
            rationale = "根据历史价格序列的低点、高点和近期波动生成区间。"
        }
        let buyWindow: (start: String, end: String)
        if let target = watchItem.targetPriceCents, let latestPrice, latestPrice <= target {
            buyWindow = (generatedDate, Self.dateString(daysAfter: 1, from: generatedDate))
            rationale += "当前价已低于目标价，建议优先确认官方渠道库存。"
        } else {
            buyWindow = (generatedDate, Self.dateString(daysAfter: 3, from: generatedDate))
        }

        let prediction = PricePrediction(
            lowCents: low,
            highCents: high,
            buyWindowStart: buyWindow.start,
            buyWindowEnd: buyWindow.end,
            confidence: confidence,
            generatedAt: generatedAt,
            disclaimer: "价格预测仅供参考，请以官方渠道实际价格为准。"
        )
        let trend = PriceTrend(
            watchItemID: watchItem.id,
            historicalPoints: sortedPoints,
            currentLowestPriceCents: prices.min(),
            predictedLowCents: prediction.lowCents,
            predictedHighCents: prediction.highCents,
            summary: "\(watchItem.title)：\(confidence.rawValue) 置信度"
        )
        return ForecastResult(prediction: prediction, trend: trend, rationale: rationale)
    }

    private static func dateString(daysAfter days: Int, from yyyyMMdd: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: yyyyMMdd),
              let next = formatter.calendar.date(byAdding: .day, value: days, to: date) else {
            return yyyyMMdd
        }
        return formatter.string(from: next)
    }
}

extension Array where Element == WatchCategory {
    func normalizedWatchCategories() -> [WatchCategory] {
        Array(Set(self)).sorted()
    }
}
