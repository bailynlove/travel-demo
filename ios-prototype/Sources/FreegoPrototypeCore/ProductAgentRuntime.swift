import Foundation
import Observation

// MARK: - Hermes tool-call parser (#24)

/// A tool call as the Qwen3.5 chat template emits it: name + string arguments.
public struct ParsedToolCall: Equatable, Sendable {
    public let name: String
    public let arguments: [String: String]

    public init(name: String, arguments: [String: String]) {
        self.name = name
        self.arguments = arguments
    }
}

/// Parses the model's `<tool_call><function=NAME><parameter=KEY>…</parameter></function></tool_call>`
/// output into `ParsedToolCall`s. Plain text (no tool call) yields an empty array.
public enum HermesToolCallParser {
    public static func parse(_ text: String) -> [ParsedToolCall] {
        let blocks = matches(in: text, pattern: "<tool_call>(.*?)</tool_call>")
        return blocks.compactMap { block in
            guard let name = firstGroup(in: block, pattern: "<function=(.*?)>") else { return nil }
            var arguments: [String: String] = [:]
            for param in pairs(in: block, pattern: "<parameter=(.*?)>(.*?)</parameter>") {
                arguments[param.0.trimmed] = param.1.trimmed
            }
            return ParsedToolCall(name: name.trimmed, arguments: arguments)
        }
    }

    private static func regex(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators])
    }

    private static func matches(in text: String, pattern: String) -> [String] {
        guard let re = regex(pattern) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
            ns.substring(with: $0.range(at: 1))
        }
    }

    private static func firstGroup(in text: String, pattern: String) -> String? {
        guard let re = regex(pattern) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    private static func pairs(in text: String, pattern: String) -> [(String, String)] {
        guard let re = regex(pattern) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
            (ns.substring(with: $0.range(at: 1)), ns.substring(with: $0.range(at: 2)))
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - MNN runtime seam (#22)

/// Swift-side handle to the native MNN LLM runtime. The real implementation lives
/// in the app target behind `#if canImport(MNN)` once `MNN.framework` is vendored
/// (build flags + steps in `Frameworks/README.md`). Core stays free of native types.
public protocol MNNRuntimeBridge: Sendable {
    var isAvailable: Bool { get }
    func runtimeVersion() -> String?
}

/// Used until `MNN.framework` is linked — the app falls back to this.
public struct UnavailableMNNRuntime: MNNRuntimeBridge {
    public init() {}
    public var isAvailable: Bool { false }
    public func runtimeVersion() -> String? { nil }
}

/// Formats the runtime status for the debug surface.
public enum MNNRuntimeStatus {
    public static func displayText(_ bridge: MNNRuntimeBridge) -> String {
        if bridge.isAvailable, let version = bridge.runtimeVersion() {
            return "MNN \(version)"
        }
        return "MNN 未链接"
    }
}

public enum ThinkMode: String, Codable, Equatable, Sendable {
    case thinking
    case nonThinking
}

public struct ToolSpec: Codable, Equatable, Sendable {
    public let name: String

    public init(name: String) {
        self.name = name
    }
}

/// End-to-end throughput of one engine turn (#104). PP = prefill (prompt
/// processing) tokens/s; TG = decode (token generation) tokens/s. Reported by the
/// engine and shown under developer mode.
public struct LLMResponseMetrics: Codable, Equatable, Sendable {
    public let prefillTokensPerSecond: Double
    public let decodeTokensPerSecond: Double

    public init(prefillTokensPerSecond: Double, decodeTokensPerSecond: Double) {
        self.prefillTokensPerSecond = prefillTokensPerSecond
        self.decodeTokensPerSecond = decodeTokensPerSecond
    }

    /// #104 — the one-line footer shown under a reply when developer mode is on.
    /// Nil when the toggle is off so the UI renders nothing.
    public func footerText(developerModeEnabled: Bool) -> String? {
        guard developerModeEnabled else { return nil }
        let pp = Int(prefillTokensPerSecond.rounded())
        let tg = Int(decodeTokensPerSecond.rounded())
        return "PP \(pp) · TG \(tg) tok/s"
    }
}

public struct LLMResponse: Codable, Equatable, Sendable {
    public let text: String
    public let toolCalls: [String]
    public let metrics: LLMResponseMetrics?

    public init(text: String, toolCalls: [String], metrics: LLMResponseMetrics? = nil) {
        self.text = text
        self.toolCalls = toolCalls
        self.metrics = metrics
    }
}

/// The on-device model seam (#21). Async + streaming so the real MNN runtime
/// (token-streaming) sits behind it while the test fake stays deterministic.
/// `onToken` receives partial tokens in order; the returned `LLMResponse.text`
/// is the full concatenation. No MNN/native types cross this boundary.
public protocol LLMEngine: Sendable {
    func generate(
        _ prompt: Prompt,
        mode: ThinkMode,
        tools: [ToolSpec],
        onToken: (@Sendable (String) -> Void)?
    ) async -> LLMResponse
}

public extension LLMEngine {
    /// Non-streaming convenience.
    func generate(_ prompt: Prompt, mode: ThinkMode, tools: [ToolSpec]) async -> LLMResponse {
        await generate(prompt, mode: mode, tools: tools, onToken: nil)
    }
}

public struct MNNChatTemplateMessage: Equatable, Sendable {
    public let role: String
    public let content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

public enum MNNNativeToolChatTemplate {
    public static func messages(for prompt: Prompt, tools: [ToolSpec]) -> [MNNChatTemplateMessage] {
        guard !tools.isEmpty else {
            return [MNNChatTemplateMessage(role: "user", content: prompt.system)]
        }
        return [
            MNNChatTemplateMessage(role: "system", content: prompt.system),
            MNNChatTemplateMessage(role: "user", content: "请根据系统指令调用可用工具完成任务。")
        ]
    }

    public static func configJSON(thinking: Bool, maxNewTokens: Int, tools: [ToolSpec]) -> String {
        let object: [String: Any] = [
            "jinja": [
                "context": [
                    "enable_thinking": thinking,
                    "tools": toolSchemas(for: tools),
                    "tool_choice": tools.isEmpty ? "none" : "auto"
                ] as [String: Any]
            ],
            "max_new_tokens": maxNewTokens
        ]
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8) else {
            return "{\"jinja\":{\"context\":{\"enable_thinking\":\(thinking)}},\"max_new_tokens\":\(maxNewTokens)}"
        }
        return json
    }

    private static func toolSchemas(for tools: [ToolSpec]) -> [[String: Any]] {
        tools.map { tool in
            switch tool.name {
            case TravelAlbumToolDispatcher.toolName:
                albumToolSchema
            default:
                [
                    "type": "function",
                    "function": [
                        "name": tool.name,
                        "description": "Host-executed tool.",
                        "parameters": [
                            "type": "object",
                            "properties": [:],
                            "additionalProperties": true
                        ]
                    ]
                ]
            }
        }
    }

    private static var albumToolSchema: [String: Any] {
        [
            "type": "function",
            "function": [
                "name": TravelAlbumToolDispatcher.toolName,
                "description": "Build and save a travel album from selected search-result IDs. The host constructs days, stops, times, kinds, and the album card.",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "title": [
                            "type": "string",
                            "description": "Required album title.",
                            "minLength": 1
                        ],
                        "subtitle": [
                            "type": "string",
                            "description": "Optional album subtitle."
                        ],
                        "dayThemes": [
                            "type": "array",
                            "description": "Required: one short theme per requested travel day. Do not include stops or prose.",
                            "items": ["type": "string", "minLength": 1],
                            "minItems": 1
                        ],
                        "selectedResultIds": [
                            "type": "array",
                            "description": "Required: IDs from the provided candidate search material, ordered by itinerary flow. Use candidate IDs only.",
                            "items": ["type": "string", "minLength": 1],
                            "minItems": 1
                        ]
                    ],
                    "required": ["title", "dayThemes", "selectedResultIds"],
                    "additionalProperties": false
                ]
            ]
        ]
    }
}

/// Caches the first engine a factory produces and returns it on every later
/// access. Used to guarantee the on-device LLM engine is constructed exactly
/// once app-wide, even when the app's root view is re-initialized by SwiftUI
/// (scene rebuilds) — which otherwise creates a second `MNNLLMEngine` that
/// loads the model a second time and doubles memory.
public final class EngineCache: @unchecked Sendable {
    private var value: (any LLMEngine)?
    private let lock = NSLock()

    public init() {}

    public func engine(or make: () -> any LLMEngine) -> any LLMEngine {
        lock.lock(); defer { lock.unlock() }
        if let value { return value }
        let built = make()
        value = built
        return built
    }
}

/// #150 — wraps an `LLMEngine` and invokes `reset` before and after every
/// `generate` call. The Agent Loop's nodes are independent prompts, so resetting
/// the runtime's KV cache / conversation state around each one prevents memory
/// accumulation across the heavy nodes. The reset seam lives here (testable);
/// the app layer plugs in the real MNN `resetSession`.
public struct ResettingLLMEngine: LLMEngine {
    private let base: any LLMEngine
    private let reset: @Sendable () -> Void

    public init(wrapping base: any LLMEngine, reset: @escaping @Sendable () -> Void) {
        self.base = base
        self.reset = reset
    }

    public func generate(
        _ prompt: Prompt,
        mode: ThinkMode,
        tools: [ToolSpec],
        onToken: (@Sendable (String) -> Void)?
    ) async -> LLMResponse {
        reset()
        let response = await base.generate(prompt, mode: mode, tools: tools, onToken: onToken)
        reset()
        return response
    }
}

/// Maps a skill to the Qwen think mode it should run in (深研→thinking, 快速→non-thinking).
public enum ModeSelector {
    public static func mode(for skill: Skill) -> ThinkMode {
        skill.mode
    }
}

public enum ControlFlow: Codable, Equatable, Sendable {
    case workflow([String])
    case boundedReAct(maxSteps: Int)
}

public struct Skill: Codable, Equatable, Sendable {
    public let id: ProductSkillID
    public let mode: ThinkMode
    public let allowedTools: [String]
    public let controlFlow: ControlFlow
    public let outputSchema: String
    public let systemPromptTemplate: String

    public init(id: ProductSkillID, mode: ThinkMode, allowedTools: [String], controlFlow: ControlFlow, outputSchema: String, systemPromptTemplate: String) {
        self.id = id
        self.mode = mode
        self.allowedTools = allowedTools
        self.controlFlow = controlFlow
        self.outputSchema = outputSchema
        self.systemPromptTemplate = systemPromptTemplate
    }

    public static let guideCollect = Skill(
        id: .guideCollect,
        mode: .thinking,
        allowedTools: ["searchGuide", "fetchPlaceDetails", "writeGuideCard", "upsertPlace", "upsertStop"],
        controlFlow: .workflow(["formulateQuery", "extractGuideCards", "breakTies"]),
        outputSchema: "TripWithGuideCards",
        systemPromptTemplate: "深研攻略搜集，Swift 控制工作流。请用中文输出思考过程和最终答复。"
    )

    public static func quickAssist(maxSteps: Int) -> Skill {
        Skill(
            id: .quickAssist,
            mode: .nonThinking,
            allowedTools: ["recall", "search_history"],
            controlFlow: .boundedReAct(maxSteps: maxSteps),
            outputSchema: "DecisionComparison",
            systemPromptTemplate: "快速模式，受限 ReAct。请用中文输出思考过程和最终答复。"
        )
    }
}

public struct SkillInput: Codable, Equatable, Sendable {
    public let text: String

    public init(text: String) {
        self.text = text
    }
}

public struct SkillOutput: Codable, Equatable, Sendable {
    public let steps: [String]
    public let responses: [String]

    public init(steps: [String], responses: [String]) {
        self.steps = steps
        self.responses = responses
    }
}

public enum SkillRunnerError: Error, Equatable, Sendable {
    case unsupportedControlFlow
}

public struct SkillRunner: Sendable {
    public let engine: any LLMEngine

    public init(engine: any LLMEngine) {
        self.engine = engine
    }

    public func run(_ skill: Skill, input: SkillInput) async throws -> SkillOutput {
        let mode = ModeSelector.mode(for: skill)
        let tools = skill.allowedTools.map(ToolSpec.init(name:))
        switch skill.controlFlow {
        case .workflow(let steps):
            var responses: [String] = []
            for step in steps {
                let prompt = Prompt(system: "\(skill.systemPromptTemplate)\nstep=\(step)\ninput=\(input.text)", estimatedTokens: 64)
                responses.append(await engine.generate(prompt, mode: mode, tools: tools).text)
            }
            return SkillOutput(steps: steps, responses: responses)
        case .boundedReAct(let maxSteps):
            var responses: [String] = []
            var steps: [String] = []
            for index in 1...maxSteps {
                let step = "react-\(index)"
                steps.append(step)
                let prompt = Prompt(system: "\(skill.systemPromptTemplate)\nstep=\(step)\ninput=\(input.text)", estimatedTokens: 48)
                responses.append(await engine.generate(prompt, mode: mode, tools: tools).text)
            }
            return SkillOutput(steps: steps, responses: responses)
        }
    }
}

public struct ToolRouter: Sendable {
    public private(set) var store: ProductV1DomainStore
    public private(set) var memory: MemoryStore

    public init(store: ProductV1DomainStore, memory: MemoryStore = MemoryStore()) {
        self.store = store
        self.memory = memory
    }

    public mutating func execute(json: String) throws -> ToolExecutionResult {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(ToolEnvelope.self, from: data) else {
            throw ToolRouterError.invalidJSON
        }
        let decoder = JSONDecoder()
        switch envelope.name {
        case "writePrediction":
            return try dispatchWritePrediction(data, decoder)
        case "upsertPlace":
            let call = try decode(WriteToolCall<DomainPlace>.self, data, decoder)
            store.upsertPlace(call.arguments)
            return audited("upsertPlace", "placeUpserted")
        case "writeGuideCard":
            let call = try decode(WriteToolCall<GuideCard>.self, data, decoder)
            store.writeGuideCard(call.arguments)
            return audited("writeGuideCard", "guideCardWritten")
        case "createWatchItem":
            let call = try decode(WriteToolCall<CreateWatchItemArguments>.self, data, decoder)
            store.upsertWatchItem(call.arguments.makeWatchItem())
            return audited("createWatchItem", "watchItemCreated")
        case "appendPricePoint":
            let call = try decode(WriteToolCall<PricePoint>.self, data, decoder)
            store.appendPricePoint(call.arguments)
            return audited("appendPricePoint", "pricePointAppended")
        case "recordPlanDiff":
            let call = try decode(WriteToolCall<RecordPlanDiffArguments>.self, data, decoder)
            let a = call.arguments
            store.recordPlanDiff(tripID: a.tripID, from: a.from, to: a.to, timestamp: a.timestamp)
            return audited("recordPlanDiff", "planDiffRecorded")
        case "recordCheckIn":
            let call = try decode(WriteToolCall<RecordCheckInArguments>.self, data, decoder)
            let a = call.arguments
            store.recordCheckIn(stopID: a.stopID, note: a.note, timestamp: a.timestamp)
            return audited("recordCheckIn", "checkInRecorded")
        case "memory":
            let call = try decode(WriteToolCall<MemoryToolArguments>.self, data, decoder)
            return dispatchMemory(call.arguments)
        default:
            throw ToolRouterError.unsupportedTool(envelope.name)
        }
    }

    private mutating func dispatchWritePrediction(_ data: Data, _ decoder: JSONDecoder) throws -> ToolExecutionResult {
        guard let call = try? decoder.decode(WriteToolCall<WritePredictionArguments>.self, from: data) else {
            throw ToolRouterError.invalidJSON
        }
        let a = call.arguments
        let prediction = PricePrediction(
            lowCents: a.lowCents, highCents: a.highCents,
            buyWindowStart: a.buyWindowStart, buyWindowEnd: a.buyWindowEnd,
            confidence: a.confidence, generatedAt: a.generatedAt, disclaimer: a.disclaimer
        )
        switch store.writePrediction(prediction, watchItemID: a.watchItemId) {
        case .success:
            return .success("predictionWritten")
        case .failure(let error):
            return .failure("predictionGuard:\(error.description)")
        }
    }

    private mutating func dispatchMemory(_ args: MemoryToolArguments) -> ToolExecutionResult {
        let command: MemoryCommand
        switch args.action {
        case "add": command = .add(target: args.memoryTarget, text: args.text ?? "")
        case "replace": command = .replace(target: args.memoryTarget, oldText: args.oldText ?? "", text: args.text ?? "")
        case "remove": command = .remove(target: args.memoryTarget, text: args.text ?? "")
        default:
            store.appendAudit(toolName: "memory", success: false, message: "unknownAction:\(args.action)")
            return .failure("memory:unknownAction")
        }
        switch memory.apply(command) {
        case .success:
            return audited("memory", "memoryAdded")
        case .failure(let reason):
            store.appendAudit(toolName: "memory", success: false, message: "memory:\(reason)")
            return .failure(reason)
        }
    }

    private mutating func audited(_ tool: String, _ message: String) -> ToolExecutionResult {
        store.appendAudit(toolName: tool, success: true, message: message)
        return .success(message)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ data: Data, _ decoder: JSONDecoder) throws -> T {
        guard let value = try? decoder.decode(type, from: data) else {
            throw ToolRouterError.invalidJSON
        }
        return value
    }
}

private struct ToolEnvelope: Codable {
    let name: String
}

private struct WriteToolCall<Arguments: Codable>: Codable {
    let name: String
    let arguments: Arguments
}

private struct CreateWatchItemArguments: Codable {
    let id: String
    let kind: WatchKind
    let title: String
    let targetPriceCents: Int?
    let currentPriceCents: Int?
    let providerRef: SourceRef
    let isActive: Bool
    let reservationWindow: ReservationWindow?

    func makeWatchItem() -> DomainWatchItem {
        DomainWatchItem(
            id: id, kind: kind, title: title,
            targetPriceCents: targetPriceCents, currentPriceCents: currentPriceCents,
            providerRef: providerRef, isActive: isActive,
            reservationWindow: reservationWindow
        )
    }
}

private struct RecordPlanDiffArguments: Codable {
    let tripID: String
    let from: String
    let to: String
    let timestamp: String
}

private struct RecordCheckInArguments: Codable {
    let stopID: String
    let note: String
    let timestamp: String
}

private struct MemoryToolArguments: Codable {
    let action: String
    let target: String
    let text: String?
    let oldText: String?

    var memoryTarget: MemoryTarget {
        MemoryTarget(rawValue: target) ?? .user
    }
}

private struct WritePredictionArguments: Codable {
    let watchItemId: String
    let lowCents: Int?
    let highCents: Int?
    let buyWindowStart: String?
    let buyWindowEnd: String?
    let confidence: Confidence?
    let generatedAt: String
    let disclaimer: String
}


/// 直接对话 quick mode (#26, PRD §5.2): a single bounded, non-thinking turn that
/// streams the model's reply. If the model emits Hermes tool calls they can be
/// routed via HermesToolCallParser + ToolRouter (recall / search_history).
public struct QuickAssistConversation: Sendable {
    public init() {}

    @discardableResult
    public func reply(
        to input: String,
        engine: any LLMEngine,
        onToken: (@Sendable (String) -> Void)? = nil
    ) async -> (text: String, metrics: LLMResponseMetrics?) {
        let skill = Skill.quickAssist(maxSteps: 3)
        let prompt = Prompt(
            system: "\(skill.systemPromptTemplate)\n用户：\(input)",
            estimatedTokens: 64
        )
        let response = await engine.generate(
            prompt,
            mode: ModeSelector.mode(for: skill),
            tools: skill.allowedTools.map(ToolSpec.init(name:)),
            onToken: onToken
        )
        return (response.text, response.metrics)
    }
}

public struct TravelPlanAlbum: Codable, Equatable, Sendable {
    public struct Cover: Codable, Equatable, Sendable {
        public let title: String
        public let subtitle: String
        public let themeColorToken: TripAlbumThemeColorToken

        public init(title: String, subtitle: String, themeColorToken: TripAlbumThemeColorToken) {
            self.title = title
            self.subtitle = subtitle
            self.themeColorToken = themeColorToken
        }
    }

    public let title: String
    public let destinations: [String]
    public let dayCount: Int
    public let cover: Cover
    public let keySuggestions: [String]
    public let trip: TripNowTrip

    public init(
        title: String,
        destinations: [String],
        dayCount: Int,
        cover: Cover,
        keySuggestions: [String],
        trip: TripNowTrip
    ) {
        self.title = title
        self.destinations = destinations
        self.dayCount = dayCount
        self.cover = cover
        self.keySuggestions = keySuggestions
        self.trip = trip
    }

    // #149 — keySuggestions is optional on the wire: the slimmed album contract
    // no longer requires it, so decode tolerates its absence (defaults to empty).
    private enum CodingKeys: String, CodingKey {
        case title, destinations, dayCount, cover, keySuggestions, trip
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            title: try c.decode(String.self, forKey: .title),
            destinations: try c.decode([String].self, forKey: .destinations),
            dayCount: try c.decode(Int.self, forKey: .dayCount),
            cover: try c.decode(Cover.self, forKey: .cover),
            keySuggestions: try c.decodeIfPresent([String].self, forKey: .keySuggestions) ?? [],
            trip: try c.decode(TripNowTrip.self, forKey: .trip)
        )
    }

    public var hasRequiredPlanningContent: Bool {
        func isPresent(_ value: String) -> Bool {
            !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        guard isPresent(title),
              destinations.contains(where: isPresent),
              dayCount > 0,
              isPresent(cover.title),
              isPresent(cover.subtitle),
              isPresent(trip.title),
              isPresent(trip.subtitle),
              !trip.days.isEmpty else {
            return false
        }

        return trip.days.allSatisfy { day in
            isPresent(day.city) &&
            isPresent(day.theme) &&
            !day.stops.isEmpty &&
            day.stops.allSatisfy { stop in
                isPresent(stop.id) &&
                isPresent(stop.name)
            }
        }
    }

    public init(output: ProductV1PlanningOutput) {
        let destinations = output.trip.destinations
        self.init(
            title: output.trip.title,
            destinations: destinations,
            dayCount: output.trip.days.count,
            cover: Cover(
                title: output.trip.title,
                subtitle: output.trip.subtitle,
                themeColorToken: output.tripNowProjection.albumThemeColorToken
            ),
            keySuggestions: output.guideCards.map(\.tips),
            trip: output.tripNowProjection
        )
    }

    public func planningOutput(request: PlanningRequest) -> ProductV1PlanningOutput {
        let domainTrip = DomainTrip(
            id: "trip-\(title)",
            title: title,
            subtitle: cover.subtitle,
            origin: request.origin,
            destinations: destinations.isEmpty ? request.destinations : destinations,
            waypoints: request.waypoints,
            startDate: request.startDate,
            endDate: request.endDate,
            styleTags: request.styleTags,
            status: .confirmed,
            days: trip.days.enumerated().map { offset, day in
                DomainDay(
                    id: "day-\(day.id)",
                    index: offset,
                    date: dateString(from: request.startDate, addingDays: offset),
                    city: day.city,
                    theme: day.theme,
                    stops: day.stops.enumerated().map { stopOffset, stop in
                        DomainStop(
                            id: stop.id,
                            order: stopOffset,
                            kind: stop.kind,
                            plannedStart: stop.time,
                            plannedDurationMin: durationMinutes(from: stop.duration),
                            budgetCents: nil,
                            place: DomainPlace(
                                id: stop.id,
                                name: stop.name,
                                category: stop.kind.rawValue,
                                lat: 0,
                                lng: 0,
                                sourceRefs: [.init(provider: "model", externalID: stop.id)]
                            )
                        )
                    }
                )
            }
        )
        let guideCards = domainTrip.days.flatMap(\.stops).map { stop in
            GuideCard(
                id: "guide-\(stop.id)",
                placeID: stop.place.id,
                tips: keySuggestions.first ?? stop.place.name,
                bestTime: stop.plannedStart,
                mustTry: [stop.place.name],
                trustScore: 0.75,
                isVerified: true,
                styleMatch: 0.8,
                source: stop.place.sourceRefs.first ?? .init(provider: "model", externalID: stop.id)
            )
        }
        return ProductV1PlanningOutput(
            trip: domainTrip,
            guideCards: guideCards,
            watchItems: WatchItemExtractor.extract(from: domainTrip),
            tripNowProjection: trip
        )
    }

    private func dateString(from startDate: String, addingDays offset: Int) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: startDate),
              let shifted = formatter.calendar.date(byAdding: .day, value: offset, to: date) else {
            return startDate
        }
        return formatter.string(from: shifted)
    }

    private func durationMinutes(from text: String) -> Int {
        let digits = text.filter(\.isNumber)
        guard let value = Int(digits) else { return 60 }
        if text.localizedCaseInsensitiveContains("h") || text.contains("小时") {
            return value * 60
        }
        return value
    }
}

public struct AlbumDraft: Codable, Equatable, Sendable {
    public struct Day: Codable, Equatable, Sendable {
        public let city: String
        public let theme: String
        public let stops: [Stop]

        public init(city: String, theme: String, stops: [Stop]) {
            self.city = city
            self.theme = theme
            self.stops = stops
        }

        private enum CodingKeys: String, CodingKey {
            case city
            case destination
            case theme
            case stops
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.init(
                city: try c.decodeIfPresent(String.self, forKey: .city)
                    ?? c.decode(String.self, forKey: .destination),
                theme: try c.decode(String.self, forKey: .theme),
                stops: try c.decode([Stop].self, forKey: .stops)
            )
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(city, forKey: .city)
            try c.encode(theme, forKey: .theme)
            try c.encode(stops, forKey: .stops)
        }
    }

    public struct Stop: Codable, Equatable, Sendable {
        public let name: String
        public let kind: StopKind
        public let timeHint: String?
        public let durationHint: String?

        public init(name: String, kind: StopKind, timeHint: String? = nil, durationHint: String? = nil) {
            self.name = name
            self.kind = kind
            self.timeHint = timeHint
            self.durationHint = durationHint
        }

        private enum CodingKeys: String, CodingKey {
            case name
            case kind
            case timeHint
            case durationHint
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.init(
                name: try c.decode(String.self, forKey: .name),
                kind: Self.decodeKind(try c.decode(String.self, forKey: .kind)),
                timeHint: try c.decodeIfPresent(String.self, forKey: .timeHint),
                durationHint: try c.decodeIfPresent(String.self, forKey: .durationHint)
            )
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(name, forKey: .name)
            try c.encode(kind, forKey: .kind)
            try c.encodeIfPresent(timeHint, forKey: .timeHint)
            try c.encodeIfPresent(durationHint, forKey: .durationHint)
        }

        private static func decodeKind(_ rawValue: String) -> StopKind {
            let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if let kind = StopKind(rawValue: value) {
                return kind
            }
            if value.contains("餐") || value.localizedCaseInsensitiveContains("food") {
                return .restaurant
            }
            if value.contains("住") || value.contains("酒店") || value.localizedCaseInsensitiveContains("hotel") {
                return .lodging
            }
            if value.contains("交通") || value.contains("车") || value.localizedCaseInsensitiveContains("transport") {
                return .transportation
            }
            if value.contains("自然") || value.contains("公园") {
                return .nature
            }
            if value.contains("景") || value.contains("拍摄") || value.contains("备选") {
                return .attraction
            }
            return .attraction
        }
    }

    public let title: String
    public let subtitle: String?
    public let destinations: [String]?
    public let days: [Day]

    public init(title: String, subtitle: String? = nil, destinations: [String]? = nil, days: [Day]) {
        self.title = title
        self.subtitle = subtitle
        self.destinations = destinations
        self.days = days
    }
}

public struct TravelAlbumToolSourceCandidate: Equatable, Sendable {
    public let id: String
    public let title: String
    public let category: String
    public let snippet: String

    public init(id: String, title: String, category: String, snippet: String) {
        self.id = id
        self.title = title
        self.category = category
        self.snippet = snippet
    }
}

extension TravelAlbumToolSourceCandidate {
    var isUsableAlbumStopSource: Bool {
        Self.isUsableAlbumStopTitle(title)
    }

    private static func isUsableAlbumStopTitle(_ value: String) -> Bool {
        let title = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }

        let collapsed = title.replacingOccurrences(of: #"\s+"#, with: "", options: .regularExpression)
        let proseMarkers = [
            "以下是", "为您推荐", "给您推荐", "推荐的", "推荐您", "建议您",
            "均基于", "整理如下", "这里有", "可以考虑", "如果您", "若您",
            "好去处", "相关结果", "搜索结果"
        ]
        if proseMarkers.contains(where: { collapsed.contains($0) }) {
            return false
        }
        if collapsed.contains("寻找包含")
            || collapsed.hasPrefix("寻找")
            || (collapsed.hasPrefix("在") && collapsed.contains("寻找")) {
            return false
        }

        let sentencePunctuation = ["，", "。", "；", "：", ",", ";", ":"]
        if title.count > 24, sentencePunctuation.contains(where: { title.contains($0) }) {
            return false
        }
        if title.count > 32 {
            return false
        }
        return true
    }
}

public enum TravelAlbumBuilder {
    private static let maxStopsPerDay = 6

    public static func album(from response: String, request: PlanningRequest) -> TravelPlanAlbum? {
        for payload in jsonPayloads(in: response) {
            guard let data = payload.data(using: .utf8) else { continue }
            if let draft = decodeAlbumDraft(from: data),
               let album = build(draft: draft, request: request) {
                return album
            }
            if let album = try? JSONDecoder().decode(TravelPlanAlbum.self, from: data),
               album.hasRequiredPlanningContent {
                return album
            }
        }
        return nil
    }

    public static func build(draft: AlbumDraft, request: PlanningRequest) -> TravelPlanAlbum? {
        func present(_ value: String?) -> String? {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed?.isEmpty == false ? trimmed : nil
        }

        guard let title = present(draft.title), !draft.days.isEmpty else { return nil }
        let destinations = (draft.destinations ?? request.destinations)
            .compactMap(present)
        guard !destinations.isEmpty else { return nil }

        let dayModels = draft.days.prefix(max(1, request.tripDayCount)).enumerated().compactMap { dayOffset, day -> TripNowDay? in
            guard let city = present(day.city),
                  let theme = present(day.theme),
                  !day.stops.isEmpty else {
                return nil
            }

            let stops = day.stops.prefix(maxStopsPerDay).enumerated().compactMap { stopOffset, stop -> TripNowStop? in
                guard let name = present(stop.name) else { return nil }
                let time = validClockTime(present(stop.timeHint)) ?? defaultTime(for: stopOffset)
                let duration = present(stop.durationHint) ?? "60m"
                return TripNowStop(
                    id: stableID(city: city, name: name),
                    time: time,
                    kind: stop.kind,
                    name: name,
                    duration: duration,
                    tone: tone(for: dayOffset),
                    meta: "来自结构化专辑草稿"
                )
            }
            guard !stops.isEmpty else { return nil }
            return TripNowDay(
                id: dayOffset,
                city: city,
                theme: theme,
                tone: tone(for: dayOffset),
                stops: stops
            )
        }
        guard dayModels.count == min(draft.days.count, max(1, request.tripDayCount)) else { return nil }

        let subtitle = present(draft.subtitle) ?? "\(destinations.joined(separator: "・")) \(dayModels.count) 天"
        let trip = TripNowTrip(
            title: title,
            subtitle: subtitle,
            todayIndex: 0,
            albumThemeColorToken: .kansaiEarlySummerCover,
            days: dayModels
        )
        let album = TravelPlanAlbum(
            title: title,
            destinations: destinations,
            dayCount: dayModels.count,
            cover: TravelPlanAlbum.Cover(
                title: title,
                subtitle: subtitle,
                themeColorToken: .kansaiEarlySummerCover
            ),
            keySuggestions: dayModels.flatMap(\.stops).map(\.name),
            trip: trip
        )
        return album.hasRequiredPlanningContent ? album : nil
    }

    private struct AlbumDraftEnvelope: Decodable {
        let draft: AlbumDraft?

        private enum CodingKeys: String, CodingKey {
            case albumDraft = "AlbumDraft"
            case lowerAlbumDraft = "albumDraft"
            case arguments
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let draft = try c.decodeIfPresent(AlbumDraft.self, forKey: .albumDraft) {
                self.draft = draft
                return
            }
            if let draft = try c.decodeIfPresent(AlbumDraft.self, forKey: .lowerAlbumDraft) {
                self.draft = draft
                return
            }
            if let draft = try? c.decode(AlbumDraft.self, forKey: .arguments) {
                self.draft = draft
                return
            }
            if let rawArguments = try? c.decode(String.self, forKey: .arguments),
               let data = rawArguments.data(using: .utf8),
               let draft = try? JSONDecoder().decode(AlbumDraft.self, from: data) {
                self.draft = draft
                return
            }
            self.draft = nil
        }
    }

    private static func decodeAlbumDraft(from data: Data) -> AlbumDraft? {
        if let draft = try? JSONDecoder().decode(AlbumDraft.self, from: data) {
            return draft
        }
        if let envelope = try? JSONDecoder().decode(AlbumDraftEnvelope.self, from: data) {
            return envelope.draft
        }
        return nil
    }

    private static func jsonPayloads(in text: String) -> [String] {
        var payloads: [String] = []
        if let fenced = firstJSONFence(in: text) {
            payloads.append(fenced)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            payloads.append(trimmed)
        }
        payloads.append(contentsOf: balancedJSONObjectCandidates(in: text))

        var seen: Set<String> = []
        return payloads.filter { payload in
            guard !seen.contains(payload) else { return false }
            seen.insert(payload)
            return true
        }
    }

    private static func firstJSONFence(in text: String) -> String? {
        guard let fenceStart = text.range(of: "```json") ?? text.range(of: "```JSON") else { return nil }
        guard let contentStart = text[fenceStart.upperBound...].firstIndex(of: "\n") else { return nil }
        let jsonStart = text.index(after: contentStart)
        guard let fenceEnd = text[jsonStart...].range(of: "\n```") else { return nil }
        return String(text[jsonStart..<fenceEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func balancedJSONObjectCandidates(in text: String) -> [String] {
        var results: [String] = []
        var index = text.startIndex
        while index < text.endIndex {
            if text[index] == "{", let candidate = balancedJSONObjectCandidate(in: text, startingAt: index) {
                results.append(candidate)
            }
            text.formIndex(after: &index)
        }
        return results
    }

    private static func balancedJSONObjectCandidate(in text: String, startingAt start: String.Index) -> String? {
        var depth = 0
        var isInsideString = false
        var isEscaping = false
        var index = start

        while index < text.endIndex {
            let character = text[index]
            if isInsideString {
                if isEscaping {
                    isEscaping = false
                } else if character == "\\" {
                    isEscaping = true
                } else if character == "\"" {
                    isInsideString = false
                }
            } else if character == "\"" {
                isInsideString = true
            } else if character == "{" {
                depth += 1
            } else if character == "}", depth > 0 {
                depth -= 1
                if depth == 0 {
                    return String(text[start...index])
                }
            }
            text.formIndex(after: &index)
        }

        return nil
    }

    private static func defaultTime(for stopOffset: Int) -> String {
        ["09:00", "11:00", "14:00", "16:30"][min(stopOffset, 3)]
    }

    private static func validClockTime(_ value: String?) -> String? {
        guard let value else { return nil }
        let pattern = #"^([01]?[0-9]|2[0-3]):[0-5][0-9]$"#
        return value.range(of: pattern, options: .regularExpression) == nil ? nil : value
    }

    private static func tone(for offset: Int) -> StopTone {
        [.terra, .sand, .sage, .sky][offset % 4]
    }

    private static func stableID(city: String, name: String) -> String {
        "\(slug(city))-\(slug(name))"
    }

    private static func slug(_ value: String) -> String {
        let known: [String: String] = [
            "杭州": "hangzhou",
            "西湖": "xihu",
            "灵隐寺": "lingyin",
            "广州": "guangzhou",
            "上海": "shanghai",
            "北京": "beijing",
            "大阪": "osaka",
            "京都": "kyoto",
            "奈良": "nara"
        ]
        if let mapped = known[value] {
            return mapped
        }
        let latin = value.applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false) ?? value
        let allowed = CharacterSet.alphanumerics
        let parts = latin
            .lowercased()
            .unicodeScalars
            .map { allowed.contains($0) ? Character($0) : "-" }
        let collapsed = String(parts)
            .split(separator: "-")
            .joined(separator: "-")
        return collapsed.isEmpty ? "stop" : collapsed
    }
}

public enum TravelAlbumToolDispatcher {
    public static let toolName = "buildTravelAlbum"

    public static func album(
        from response: LLMResponse,
        streamedText: String,
        request: PlanningRequest
    ) -> TravelPlanAlbum? {
        album(from: response, streamedText: streamedText, request: request, sourceCandidates: [])
    }

    public static func album(
        from response: LLMResponse,
        streamedText: String,
        request: PlanningRequest,
        sourceCandidates: [TravelAlbumToolSourceCandidate]
    ) -> TravelPlanAlbum? {
        for text in [response.text, streamedText] where !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            for call in HermesToolCallParser.parse(text) where call.name == toolName {
                if let album = album(from: call, request: request, sourceCandidates: sourceCandidates) {
                    return album
                }
            }
            for call in NativeJSONToolCallParser.parse(text) where call.name == toolName {
                if let album = album(from: call, request: request, sourceCandidates: sourceCandidates) {
                    return album
                }
            }
            // #161 — when the model emits a malformed tool-call JSON (full-width
            // quotes, single quotes, truncated selectedResultIds), the strict
            // parsers above all reject it. Before giving up, try to salvage the
            // build-travel-album intent (title/subtitle/dayThemes/selectedResultIds)
            // from the loose text so the album still builds from bounded search
            // material instead of failing with "缺少必要内容".
            if let album = albumFromLenientToolCallText(text, request: request, sourceCandidates: sourceCandidates) {
                return album
            }
        }
        return nil
    }

    private static func album(
        from call: ParsedToolCall,
        request: PlanningRequest,
        sourceCandidates: [TravelAlbumToolSourceCandidate]
    ) -> TravelPlanAlbum? {
        if let album = albumFromIntent(arguments: call.arguments, request: request, sourceCandidates: sourceCandidates) {
            return album
        }

        let argumentKeys = ["draft", "albumDraft", "AlbumDraft", "arguments"]
        for key in argumentKeys {
            guard let rawValue = call.arguments[key] else { continue }
            for payload in payloads(from: rawValue) {
                if let album = TravelAlbumBuilder.album(from: payload, request: request) {
                    return album
                }
            }
        }
        return nil
    }

    private static func album(
        from call: NativeJSONToolCall,
        request: PlanningRequest,
        sourceCandidates: [TravelAlbumToolSourceCandidate]
    ) -> TravelPlanAlbum? {
        if let album = albumFromIntent(argumentsJSON: call.arguments, request: request, sourceCandidates: sourceCandidates) {
            return album
        }

        for payload in payloads(from: call.arguments) {
            if let album = TravelAlbumBuilder.album(from: payload, request: request) {
                return album
            }
        }
        return nil
    }

    private static func payloads(from rawValue: String) -> [String] {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var payloads = [trimmed]
        if let data = trimmed.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(String.self, from: data) {
            payloads.append(decoded.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        if let decoded = decodedEscapedParameterFragment(trimmed) {
            payloads.append(decoded)
        }

        var seen: Set<String> = []
        return payloads.filter { payload in
            guard !payload.isEmpty, !seen.contains(payload) else { return false }
            seen.insert(payload)
            return true
        }
    }

    private static func decodedEscapedParameterFragment(_ rawValue: String) -> String? {
        guard rawValue.contains(#"\""#) || rawValue.contains(#"\n"#) else { return nil }

        var quoted = "\""
        var previousWasBackslash = false
        for character in rawValue {
            switch character {
            case "\"":
                quoted += previousWasBackslash ? "\"" : "\\\""
            case "\n":
                quoted += "\\n"
            case "\r":
                quoted += "\\r"
            case "\t":
                quoted += "\\t"
            default:
                quoted.append(character)
            }
            previousWasBackslash = character == "\\"
        }
        quoted += "\""

        guard let data = quoted.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(String.self, from: data)
        else { return nil }

        return decoded.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func albumFromIntent(
        arguments: [String: String],
        request: PlanningRequest,
        sourceCandidates: [TravelAlbumToolSourceCandidate]
    ) -> TravelPlanAlbum? {
        guard !sourceCandidates.isEmpty,
              let title = present(arguments["title"]),
              let selectedIDs = stringArray(from: arguments["selectedResultIds"] ?? arguments["sourceIds"] ?? arguments["resultIds"]),
              !selectedIDs.isEmpty
        else { return nil }

        let dayThemes = stringArray(from: arguments["dayThemes"]) ?? []
        return albumFromIntent(
            title: title,
            subtitle: present(arguments["subtitle"]),
            dayThemes: dayThemes,
            selectedResultIDs: selectedIDs,
            request: request,
            sourceCandidates: sourceCandidates
        )
    }

    private static func albumFromIntent(
        argumentsJSON: String,
        request: PlanningRequest,
        sourceCandidates: [TravelAlbumToolSourceCandidate]
    ) -> TravelPlanAlbum? {
        for payload in payloads(from: argumentsJSON) {
            guard let data = payload.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let title = present(object["title"] as? String),
                  let selectedIDs = object["selectedResultIds"] as? [String] ?? object["sourceIds"] as? [String] ?? object["resultIds"] as? [String],
                  !selectedIDs.isEmpty
            else { continue }

            return albumFromIntent(
                title: title,
                subtitle: present(object["subtitle"] as? String),
                dayThemes: object["dayThemes"] as? [String] ?? [],
                selectedResultIDs: selectedIDs,
                request: request,
                sourceCandidates: sourceCandidates
            )
        }
        return nil
    }

    /// #161 — last-resort salvage of a build-travel-album intent from malformed
    /// model output. The model sometimes emits full-width/smart quotes (`”` `"`
    /// `‘` `'`) mixed with ASCII quotes, single-quoted strings, missing commas,
    /// and a truncated `selectedResultIds` array (bare numbers, no closing `]`).
    /// Strict JSON parsing rejects all of that. This normalizes the quote noise
    /// to ASCII and pulls the intent fields out with regexes, then delegates to
    /// the normal intent builder so the album is still constructed from bounded
    /// search candidates rather than failing.
    private static func albumFromLenientToolCallText(
        _ text: String,
        request: PlanningRequest,
        sourceCandidates: [TravelAlbumToolSourceCandidate]
    ) -> TravelPlanAlbum? {
        guard !sourceCandidates.isEmpty else { return nil }
        let normalized = normalizeToolCallQuotes(text)

        guard let title = present(lenientStringField(in: normalized, key: "title")) else { return nil }

        let subtitle = present(lenientStringField(in: normalized, key: "subtitle"))
        let dayThemes = lenientStringArrayField(in: normalized, key: "dayThemes")
        let validIDs = Set(sourceCandidates.map(\.id))
        let selectedResultIDs = lenientStringArrayField(in: normalized, key: "selectedResultIds")
            .filter { validIDs.contains($0) }

        guard !selectedResultIDs.isEmpty else { return nil }

        return albumFromIntent(
            title: title,
            subtitle: subtitle,
            dayThemes: dayThemes,
            selectedResultIDs: selectedResultIDs,
            request: request,
            sourceCandidates: sourceCandidates
        )
    }

    /// Replaces full-width, smart, and single quotes used as JSON delimiters
    /// with ASCII double quotes so one quote convention can be assumed when
    /// salvaging intent fields from malformed tool-call output.
    private static func normalizeToolCallQuotes(_ text: String) -> String {
        text.replacingOccurrences(of: "”", with: "\"")
            .replacingOccurrences(of: "“", with: "\"")
            .replacingOccurrences(of: "‘", with: "\"")
            .replacingOccurrences(of: "’", with: "\"")
            .replacingOccurrences(of: "'", with: "\"")
    }

    /// Pulls a `"key":"value"` string field out of loose, normalized text:
    /// match `key`, then a colon, then the first double-quoted string that
    /// follows. Returns that string's contents. Robust to stray prose before
    /// the key and to a missing opening quote on the key itself.
    private static func lenientStringField(in text: String, key: String) -> String? {
        guard let segment = segmentAfterKey(in: text, key: key) else { return nil }
        // First quoted string in the segment is the value.
        let pattern = ##"\"([^\"]+)\""##
        if let value = firstRegexMatch(in: segment, pattern: pattern) {
            return value
        }
        // Hermes-style `<parameter=title>杭州慢游两日` has a bare (unquoted)
        // value: take the trimmed segment up to the first newline.
        let bare = segment
            .components(separatedBy: "\n").first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return present(bare)
    }

    /// Pulls all double-quoted string elements from the segment after `key`'s
    /// colon, tolerating a truncated array (no closing `]`), bare elements, and
    /// full-width commas.
    private static func lenientStringArrayField(in text: String, key: String) -> [String] {
        guard let segment = segmentAfterKey(in: text, key: key) else { return [] }
        let pattern = ##"\"([^\"]+)\""##
        return allRegexMatches(in: segment, pattern: pattern).filter { present($0) != nil }
    }

    /// Returns the substring after the first occurrence of `key`, up to the next
    /// sibling field, or end of text. Tolerates both JSON-style (`"key":`) and
    /// Hermes-style (`<parameter=key>`) delimiters, so a truncated Hermes tool
    /// call (no closing tags) can still be salvaged field by field.
    private static func segmentAfterKey(in text: String, key: String) -> String? {
        // The key may be JSON-style (`"title":`, `title:`) or Hermes-style
        // (`<parameter=title>`).
        let startPattern = #"(?:<parameter=\#(key)>|"?\#(key)"?\s*[:：])"#
        guard let range = text.range(of: startPattern, options: .regularExpression) else { return nil }
        var rest = String(text[range.upperBound...])
        if rest.hasPrefix("[") { rest = String(rest.dropFirst()) }
        // Cut at the next sibling field declaration: a Hermes `<parameter=` /
        // closing tag, or a `word":` / `word:` at a line start.
        if let nextField = rest.range(of: #"(?:<parameter=|</parameter>|</?function|</?tool_call>|\n\s*"?[A-Za-z][A-Za-z0-9_]*"?\s*[:：])"#, options: .regularExpression) {
            rest = String(rest[..<nextField.lowerBound])
        }
        return rest
    }

    private static func firstRegexMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        let group = match.range(at: 1)
        guard group.location != NSNotFound else { return nil }
        return ns.substring(with: group)
    }

    private static func allRegexMatches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match -> String? in
            guard match.numberOfRanges > 1 else { return nil }
            let group = match.range(at: 1)
            guard group.location != NSNotFound else { return nil }
            return ns.substring(with: group)
        }
    }

    private static func albumFromIntent(
        title: String,
        subtitle: String?,
        dayThemes: [String],
        selectedResultIDs: [String],
        request: PlanningRequest,
        sourceCandidates: [TravelAlbumToolSourceCandidate]
    ) -> TravelPlanAlbum? {
        let usableSourceCandidates = sourceCandidates.filter(\.isUsableAlbumStopSource)
        let byID = Dictionary(uniqueKeysWithValues: usableSourceCandidates.map { ($0.id, $0) })
        var seen: Set<String> = []
        var selected = selectedResultIDs.compactMap { id -> TravelAlbumToolSourceCandidate? in
            guard let candidate = byID[id], !seen.contains(candidate.id) else { return nil }
            seen.insert(candidate.id)
            return candidate
        }

        guard !selected.isEmpty else { return nil }
        let requestedDayCount = max(1, request.tripDayCount)
        let targetStopCount = targetAlbumStopCount(for: request)
        for candidate in usableSourceCandidates where selected.count < targetStopCount && !seen.contains(candidate.id) {
            selected.append(candidate)
            seen.insert(candidate.id)
        }
        // A truncated tool call can still leave fewer total usable candidates
        // than the requested trip length. Do not invent places, but when real
        // candidates exist in the same bounded source set, use them to preserve
        // the user's requested number of days.
        let dayCount = min(requestedDayCount, selected.count)

        let chunkSize = max(1, Int(ceil(Double(selected.count) / Double(dayCount))))
        let days = (0..<dayCount).compactMap { dayIndex -> AlbumDraft.Day? in
            let start = dayIndex * chunkSize
            guard start < selected.count else { return nil }
            let end = min(start + chunkSize, selected.count)
            let dayCandidates = Array(selected[start..<end]).prefix(4)
            let stops = dayCandidates.enumerated().map { stopIndex, candidate in
                AlbumDraft.Stop(
                    name: candidate.title,
                    kind: kind(for: candidate),
                    timeHint: timeHint(for: stopIndex),
                    durationHint: "90m"
                )
            }
            guard !stops.isEmpty else { return nil }
            return AlbumDraft.Day(
                city: request.destinations[min(dayIndex, max(0, request.destinations.count - 1))],
                theme: present(dayThemes.indices.contains(dayIndex) ? dayThemes[dayIndex] : nil)
                    ?? dayCandidates.map(\.title).joined(separator: "、"),
                stops: stops
            )
        }

        guard days.count == dayCount else { return nil }
        return TravelAlbumBuilder.build(
            draft: AlbumDraft(
                title: title,
                subtitle: subtitle ?? "\(request.origin)出发・\(dayCount)天",
                destinations: request.destinations,
                days: days
            ),
            request: request
        )
    }

    private static func stringArray(from value: String?) -> [String]? {
        guard let value = present(value) else { return nil }
        if let data = value.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String].self, from: data) {
            return decoded.compactMap(present)
        }
        let split = value
            .split { character in
                character == "," || character == "，" || character == "\n" || character == "、"
            }
            .map(String.init)
            .compactMap(present)
        return split.isEmpty ? nil : split
    }

    private static func kind(for candidate: TravelAlbumToolSourceCandidate) -> StopKind {
        let text = "\(candidate.category) \(candidate.title) \(candidate.snippet)"
        if text.contains("住") || text.contains("酒店") || text.localizedCaseInsensitiveContains("hotel") {
            return .lodging
        }
        if isRestaurantText(text) {
            return .restaurant
        }
        if text.contains("交通") || text.contains("机场") || text.contains("火车") {
            return .transportation
        }
        if text.contains("公园") || text.contains("自然") {
            return .nature
        }
        return .attraction
    }

    private static func isRestaurantText(_ text: String) -> Bool {
        let keywords = [
            "餐", "饭", "早餐", "午餐", "晚餐", "夜宵", "宵夜", "轻食",
            "小吃", "菜馆", "餐厅", "馆子", "茶餐", "素食", "料理",
            "咖啡", "火锅", "美食", "面"
        ]
        return keywords.contains { text.contains($0) }
            || text.localizedCaseInsensitiveContains("restaurant")
            || text.localizedCaseInsensitiveContains("food")
            || text.localizedCaseInsensitiveContains("dining")
            || text.localizedCaseInsensitiveContains("cafe")
    }

    private static func timeHint(for stopIndex: Int) -> String {
        ["09:00", "14:00", "18:00", "20:00"][min(stopIndex, 3)]
    }

    private static func targetAlbumStopCount(for request: PlanningRequest) -> Int {
        let dayCount = max(1, request.tripDayCount)
        let stopsPerDay = if request.styleTags.pacePercent >= 80 {
            3
        } else if request.styleTags.pacePercent >= 50 {
            2
        } else {
            1
        }
        return dayCount * stopsPerDay
    }

    private static func present(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == false ? trimmed : nil
    }
}

public struct NativeJSONToolCall: Equatable, Sendable {
    public let name: String
    public let arguments: String

    public init(name: String, arguments: String) {
        self.name = name
        self.arguments = arguments
    }
}

public enum NativeJSONToolCallParser {
    public static func parse(_ text: String) -> [NativeJSONToolCall] {
        var calls: [NativeJSONToolCall] = []
        for payload in jsonPayloads(in: text) {
            guard let data = payload.data(using: .utf8) else { continue }
            if let envelope = try? JSONDecoder().decode(ToolCallsEnvelope.self, from: data) {
                calls.append(contentsOf: envelope.toolCalls.compactMap(\.nativeCall))
            }
            if let direct = try? JSONDecoder().decode(DirectToolCall.self, from: data),
               let native = direct.nativeCall {
                calls.append(native)
            }
        }
        return calls
    }

    private struct ToolCallsEnvelope: Decodable {
        let toolCalls: [DirectToolCall]

        private enum CodingKeys: String, CodingKey {
            case toolCalls = "tool_calls"
        }
    }

    private struct DirectToolCall: Decodable {
        let name: String?
        let arguments: JSONValue?
        let function: FunctionCall?

        var nativeCall: NativeJSONToolCall? {
            if let function {
                return NativeJSONToolCall(name: function.name, arguments: function.arguments.stringified)
            }
            guard let name, let arguments else { return nil }
            return NativeJSONToolCall(name: name, arguments: arguments.stringified)
        }
    }

    private struct FunctionCall: Decodable {
        let name: String
        let arguments: JSONValue
    }

    private enum JSONValue: Decodable {
        case string(String)
        case object([String: JSONValue])
        case array([JSONValue])
        case number(Double)
        case bool(Bool)
        case null

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() {
                self = .null
            } else if let value = try? container.decode(String.self) {
                self = .string(value)
            } else if let value = try? container.decode(Bool.self) {
                self = .bool(value)
            } else if let value = try? container.decode(Double.self) {
                self = .number(value)
            } else if let value = try? container.decode([JSONValue].self) {
                self = .array(value)
            } else {
                self = .object(try container.decode([String: JSONValue].self))
            }
        }

        var stringified: String {
            switch self {
            case .string(let value):
                return value
            default:
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                guard let data = try? encoder.encode(encodable),
                      let json = String(data: data, encoding: .utf8) else {
                    return ""
                }
                return json
            }
        }

        private var encodable: AnyEncodableJSONValue {
            AnyEncodableJSONValue(self)
        }
    }

    private struct AnyEncodableJSONValue: Encodable {
        let value: JSONValue

        init(_ value: JSONValue) {
            self.value = value
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch value {
            case .string(let value):
                try container.encode(value)
            case .object(let value):
                try container.encode(value.mapValues(AnyEncodableJSONValue.init))
            case .array(let value):
                try container.encode(value.map(AnyEncodableJSONValue.init))
            case .number(let value):
                try container.encode(value)
            case .bool(let value):
                try container.encode(value)
            case .null:
                try container.encodeNil()
            }
        }
    }

    private static func jsonPayloads(in text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var payloads = trimmed.isEmpty ? [] : [trimmed]
        payloads.append(contentsOf: balancedJSONObjectCandidates(in: text))
        var seen: Set<String> = []
        return payloads.filter { payload in
            guard !seen.contains(payload) else { return false }
            seen.insert(payload)
            return true
        }
    }

    private static func balancedJSONObjectCandidates(in text: String) -> [String] {
        var results: [String] = []
        var index = text.startIndex
        while index < text.endIndex {
            if text[index] == "{", let candidate = balancedJSONObjectCandidate(in: text, startingAt: index) {
                results.append(candidate)
            }
            text.formIndex(after: &index)
        }
        return results
    }

    private static func balancedJSONObjectCandidate(in text: String, startingAt start: String.Index) -> String? {
        var depth = 0
        var isInsideString = false
        var isEscaping = false
        var index = start

        while index < text.endIndex {
            let character = text[index]
            if isInsideString {
                if isEscaping {
                    isEscaping = false
                } else if character == "\\" {
                    isEscaping = true
                } else if character == "\"" {
                    isInsideString = false
                }
            } else if character == "\"" {
                isInsideString = true
            } else if character == "{" {
                depth += 1
            } else if character == "}", depth > 0 {
                depth -= 1
                if depth == 0 {
                    return String(text[start...index])
                }
            }
            text.formIndex(after: &index)
        }

        return nil
    }
}

public struct ParsedAssistantReply: Equatable, Sendable {
    public let markdownText: String
    public let album: TravelPlanAlbum?

    public init(markdownText: String, album: TravelPlanAlbum?) {
        self.markdownText = markdownText
        self.album = album
    }
}

public enum AssistantReplyParser {
    public static func parse(_ raw: String) -> ParsedAssistantReply {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let fenced = firstJSONFence(in: trimmed) else {
            return ParsedAssistantReply(markdownText: trimmed, album: nil)
        }

        let decoder = JSONDecoder()
        guard let data = fenced.json.data(using: .utf8),
              let album = try? decoder.decode(TravelPlanAlbum.self, from: data) else {
            return ParsedAssistantReply(markdownText: trimmed, album: nil)
        }

        let prefix = trimmed[..<fenced.range.lowerBound]
        let suffix = trimmed[fenced.range.upperBound...]
        let combined = "\(prefix)\n\(suffix)"
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return ParsedAssistantReply(markdownText: combined, album: album)
    }

    public static func encodeAlbumFence(_ album: TravelPlanAlbum) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(album),
              let json = String(data: data, encoding: .utf8) else {
            return nil
        }
        return "```json\n\(json)\n```"
    }

    private static func firstJSONFence(in text: String) -> (range: Range<String.Index>, json: String)? {
        let marker = "```json"
        guard let fenceStart = text.range(of: marker) else { return nil }
        guard let contentStart = text[fenceStart.upperBound...].firstIndex(of: "\n") else { return nil }
        let jsonStart = text.index(after: contentStart)
        guard let fenceEnd = text[jsonStart...].range(of: "\n```") else { return nil }
        let json = String(text[jsonStart..<fenceEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        let fullRange = fenceStart.lowerBound..<fenceEnd.upperBound
        return (fullRange, json)
    }
}

public enum AssistantMarkdownBlock: Codable, Equatable, Sendable {
    case paragraph(String)
    case list([String])
    case table(headers: [String], rows: [[String]])
}

public enum AssistantMarkdownRenderer {
    public static func blocks(from markdown: String) -> [AssistantMarkdownBlock] {
        let lines = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
        var blocks: [AssistantMarkdownBlock] = []
        var paragraph: [String] = []
        var index = 0

        func flushParagraph() {
            let text = paragraph
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
            if !text.isEmpty {
                blocks.append(.paragraph(text))
            }
            paragraph.removeAll()
        }

        while index < lines.count {
            let line = lines[index].trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flushParagraph()
                index += 1
                continue
            }

            if isTableHeader(at: index, lines: lines) {
                flushParagraph()
                let headers = tableCells(from: lines[index])
                index += 2
                var rows: [[String]] = []
                while index < lines.count, lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    rows.append(tableCells(from: lines[index]))
                    index += 1
                }
                blocks.append(.table(headers: headers, rows: rows))
                continue
            }

            if line.hasPrefix("- ") || line.hasPrefix("* ") {
                flushParagraph()
                var items: [String] = []
                while index < lines.count {
                    let itemLine = lines[index].trimmingCharacters(in: .whitespaces)
                    guard itemLine.hasPrefix("- ") || itemLine.hasPrefix("* ") else { break }
                    items.append(String(itemLine.dropFirst(2)).trimmingCharacters(in: .whitespaces))
                    index += 1
                }
                blocks.append(.list(items))
                continue
            }

            paragraph.append(line)
            index += 1
        }

        flushParagraph()
        return blocks
    }

    private static func isTableHeader(at index: Int, lines: [String]) -> Bool {
        guard index + 1 < lines.count else { return false }
        let header = lines[index].trimmingCharacters(in: .whitespaces)
        let divider = lines[index + 1].trimmingCharacters(in: .whitespaces)
        guard header.hasPrefix("|"), header.hasSuffix("|"),
              divider.hasPrefix("|"), divider.hasSuffix("|") else { return false }
        return tableCells(from: divider).allSatisfy { cell in
            let trimmed = cell.trimmingCharacters(in: .whitespaces)
            return !trimmed.isEmpty && trimmed.allSatisfy { $0 == "-" || $0 == ":" }
        }
    }

    private static func tableCells(from line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        return trimmed
            .split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
}

/// 对话页 session (#28). Holds the message history and streams the assistant
/// reply token-by-token IN ORDER onto the main actor (via an AsyncStream bridge,
/// so out-of-order Task hops can't scramble the text). UI binds to `messages`.
@MainActor
@Observable
public final class ConversationSession {
    public enum Role: Equatable, Sendable { case user, assistant }

    public struct PlanningStageDiagnostic: Equatable, Sendable {
        public let stage: PlanningAgentLoopStage
        public let text: String

        public init(stage: PlanningAgentLoopStage, text: String) {
            self.stage = stage.canonicalStage
            self.text = text
        }
    }

    public enum PlanningStepTraceState: String, Equatable, Sendable {
        case inProgress
        case completed
        case failed
    }

    public struct PlanningStepTraceEntry: Equatable, Sendable {
        public let stage: PlanningAgentLoopStage
        public let title: String
        public let detail: String
        public let state: PlanningStepTraceState

        public init(
            stage: PlanningAgentLoopStage,
            title: String,
            detail: String,
            state: PlanningStepTraceState
        ) {
            self.stage = stage.canonicalStage
            self.title = title
            self.detail = detail
            self.state = state
        }
    }

    public struct Message: Identifiable, Equatable, Sendable {
        public let id: Int
        public let role: Role
        public var text: String
        public var thinkingText: String
        public var isThinkingCollapsed: Bool
        public var firstTokenLatencyMilliseconds: Int?
        public var album: TravelPlanAlbum?
        /// Non-nil when this assistant turn failed to produce a usable plan (#101).
        /// The conversation keeps the model's text and surfaces a retry state
        /// instead of claiming success.
        public var generationError: String?
        /// #104 — engine PP/TG throughput for this turn, shown under developer mode.
        public var metrics: LLMResponseMetrics?
        /// ADR-0006 — the stage status line for fast planning (正在规划搜索项 →
        /// 正在搜索 → 规划中 → 生成专辑中). Nil outside an active/finished plan.
        public var statusText: String?
        /// #170 — canonical fast-planning stages reached by this assistant turn,
        /// in execution order. Ordinary chat text stays productized; developer
        /// diagnostics and future step-trace UI can read this structured field.
        public var planningStages: [PlanningAgentLoopStage]
        /// #170 — canonical fast-planning stage where this turn stopped, when it
        /// fails. Nil for successful/non-planning messages.
        public var failedPlanningStage: PlanningAgentLoopStage?
        /// #170 — raw model/search/provider details grouped by canonical stage
        /// for developer diagnostics. Ordinary assistant text must not depend on
        /// or expose these values.
        public var planningDiagnostics: [PlanningStageDiagnostic]
        /// #136 — the folded-thinking disclosure title. Unified to「思考过程」
        /// across fast-planning stages and deep mode.
        public var thinkingDisclosureTitle: String

        /// #135 — true while the album-generation stage is in flight: the status
        /// line reads「生成专辑中」and no album / error has landed yet. Drives the
        /// non-clickable, fading-in placeholder album card in the UI.
        public var isAlbumGenerating: Bool {
            statusText == "生成专辑中" && album == nil && generationError == nil
        }

        /// #173 — productized host-event trace for ordinary quick-planning UI.
        /// Raw model output, JSON, tool calls, provider commands, stderr, and
        /// retry internals stay in `planningDiagnostics` for developer mode.
        public var planningStepTrace: [PlanningStepTraceEntry] {
            planningStages.map { stage in
                let state = planningStepTraceState(for: stage)
                return PlanningStepTraceEntry(
                    stage: stage,
                    title: Self.planningStepTraceTitle(for: stage, state: state),
                    detail: Self.planningStepTraceDetail(for: stage, state: state),
                    state: state
                )
            }
        }

        /// Successful quick-planning results should lead with Final Prose and the
        /// album card; the trace is available but visually secondary/folded.
        public var isPlanningStepTraceSecondary: Bool {
            !planningStepTrace.isEmpty && generationError == nil
        }

        public var ordinaryPlanningStepTrace: [PlanningStepTraceEntry] {
            planningStepTrace
        }

        public func ordinaryThinkingText(developerModeEnabled: Bool) -> String? {
            let trimmed = thinkingText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            if !planningStepTrace.isEmpty && !developerModeEnabled {
                return nil
            }
            return thinkingText
        }

        public var retryAffordanceText: String? {
            generationError == nil ? nil : "重新生成"
        }

        public func developerPlanningDiagnostics(developerModeEnabled: Bool) -> [PlanningStageDiagnostic] {
            developerModeEnabled ? planningDiagnostics : []
        }

        public init(
            id: Int,
            role: Role,
            text: String,
            thinkingText: String = "",
            isThinkingCollapsed: Bool = true,
            firstTokenLatencyMilliseconds: Int? = nil,
            album: TravelPlanAlbum? = nil,
            generationError: String? = nil,
            metrics: LLMResponseMetrics? = nil,
            statusText: String? = nil,
            planningStages: [PlanningAgentLoopStage] = [],
            failedPlanningStage: PlanningAgentLoopStage? = nil,
            planningDiagnostics: [PlanningStageDiagnostic] = [],
            thinkingDisclosureTitle: String = "思考过程"
        ) {
            self.id = id
            self.role = role
            self.text = text
            self.thinkingText = thinkingText
            self.isThinkingCollapsed = isThinkingCollapsed
            self.firstTokenLatencyMilliseconds = firstTokenLatencyMilliseconds
            self.album = album
            self.generationError = generationError
            self.metrics = metrics
            self.statusText = statusText
            self.planningStages = planningStages
            self.failedPlanningStage = failedPlanningStage
            self.planningDiagnostics = planningDiagnostics
            self.thinkingDisclosureTitle = thinkingDisclosureTitle
        }

        private func planningStepTraceState(for stage: PlanningAgentLoopStage) -> PlanningStepTraceState {
            let stage = stage.canonicalStage
            if failedPlanningStage?.canonicalStage == stage {
                return .failed
            }
            if generationError != nil {
                return .completed
            }
            if statusText == "生成完毕" || album != nil {
                return .completed
            }
            if planningStages.last?.canonicalStage == stage {
                return .inProgress
            }
            return .completed
        }

        private static func planningStepTraceTitle(
            for stage: PlanningAgentLoopStage,
            state: PlanningStepTraceState
        ) -> String {
            switch state {
            case .inProgress:
                switch stage.canonicalStage {
                case .searchIntent: "正在识别需求"
                case .searchExecution: "正在搜索"
                case .itemPlan: "正在确定旅行项目"
                case .albumBuild: "正在生成专辑"
                case .finalProse: "正在整理说明"
                case .searchDecomposition, .guideSummary, .albumGeneration:
                    fatalError("canonicalStage never returns legacy stages")
                }
            case .completed:
                switch stage.canonicalStage {
                case .searchIntent: "已识别需求"
                case .searchExecution: "已执行搜索"
                case .itemPlan: "已确定旅行项目"
                case .albumBuild: "已生成专辑"
                case .finalProse: "已整理说明"
                case .searchDecomposition, .guideSummary, .albumGeneration:
                    fatalError("canonicalStage never returns legacy stages")
                }
            case .failed:
                switch stage.canonicalStage {
                case .searchIntent: "识别需求失败"
                case .searchExecution: "搜索失败"
                case .itemPlan: "确定旅行项目失败"
                case .albumBuild: "生成专辑失败"
                case .finalProse: "整理说明失败"
                case .searchDecomposition, .guideSummary, .albumGeneration:
                    fatalError("canonicalStage never returns legacy stages")
                }
            }
        }

        private static func planningStepTraceDetail(
            for stage: PlanningAgentLoopStage,
            state: PlanningStepTraceState
        ) -> String {
            switch state {
            case .inProgress:
                switch stage.canonicalStage {
                case .searchIntent: "正在根据创建表单整理旅行需求。"
                case .searchExecution: "正在执行必要搜索与补搜。"
                case .itemPlan: "正在从候选结果确定每天项目。"
                case .albumBuild: "正在由宿主构建旅行专辑。"
                case .finalProse: "正在基于已保存专辑整理说明。"
                case .searchDecomposition, .guideSummary, .albumGeneration:
                    fatalError("canonicalStage never returns legacy stages")
                }
            case .completed:
                switch stage.canonicalStage {
                case .searchIntent: "已根据创建表单整理旅行需求。"
                case .searchExecution: "已完成必要搜索与补搜。"
                case .itemPlan: "已从候选结果确定每天项目。"
                case .albumBuild: "已生成并保存旅行专辑。"
                case .finalProse: "已整理简洁说明。"
                case .searchDecomposition, .guideSummary, .albumGeneration:
                    fatalError("canonicalStage never returns legacy stages")
                }
            case .failed:
                switch stage.canonicalStage {
                case .searchIntent: "需求识别未完成，可重新生成。"
                case .searchExecution: "搜索未完成，可重新生成。"
                case .itemPlan: "项目计划未完成，可重新生成。"
                case .albumBuild: "专辑未保存，可重新生成。"
                case .finalProse: "说明未生成，可重新生成。"
                case .searchDecomposition, .guideSummary, .albumGeneration:
                    fatalError("canonicalStage never returns legacy stages")
                }
            }
        }
    }

    private enum PlanningStreamEvent: Sendable {
        case thinking(PlanningAgentLoopStage?, String)
        case visibleText(String)
        case status(PlanningAgentLoopStage)
    }

    public let id: UUID
    public private(set) var messages: [Message] = []
    public private(set) var isBusy = false
    public private(set) var mode: PlanningMode = .quick
    public private(set) var updatedAt: Date

    private let engine: any LLMEngine
    private let fastPlanningLoop: FastPlanningAgentLoop
    /// #103 — each generation gets an id so a stopped, slow-to-return engine
    /// cannot affect a later turn.
    private var activeGenerationID: UUID?
    private var activeAssistantIndex: Int?
    private var stoppedGenerationIDs: Set<UUID> = []
    private var activeCancelGeneration: (() -> Void)?

    /// #103 — a stop button is available exactly while a generation is in flight.
    public var canStop: Bool { isBusy && activeGenerationID != nil }

    /// #103 — requests cancellation of the in-flight generation. The streaming
    /// loop stops appending tokens at the next chunk, the bubble keeps whatever
    /// text was already streamed, no album is saved, and busy clears.
    public func stop() {
        guard isBusy, let generationID = activeGenerationID else { return }
        stoppedGenerationIDs.insert(generationID)
        activeCancelGeneration?()
        activeCancelGeneration = nil
        if let activeAssistantIndex {
            markStoppedAssistant(at: activeAssistantIndex)
        }
        activeGenerationID = nil
        activeAssistantIndex = nil
        noteActivity()
        isBusy = false
    }

    public init(
        id: UUID = UUID(),
        engine: any LLMEngine,
        messages: [Message] = [],
        mode: PlanningMode = .quick,
        fastPlanningLoop: FastPlanningAgentLoop = FastPlanningAgentLoop()
    ) {
        self.id = id
        self.engine = engine
        self.fastPlanningLoop = fastPlanningLoop
        self.messages = messages
        self.mode = mode
        self.updatedAt = Date()
    }

    /// Appends the user turn, then streams the assistant reply into a growing bubble.
    public func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isBusy else { return }

        let generationID = UUID()
        noteActivity()
        messages.append(Message(id: messages.count, role: .user, text: trimmed))
        let assistantIndex = messages.count
        messages.append(Message(id: assistantIndex, role: .assistant, text: ""))
        activeGenerationID = generationID
        activeAssistantIndex = assistantIndex
        isBusy = true

        let (tokens, continuation) = AsyncStream<String>.makeStream()
        let generation = Task {
            let result = await QuickAssistConversation().reply(
                to: trimmed,
                engine: engine,
                onToken: { continuation.yield($0) }
            )
            continuation.finish()
            return result
        }
        activeCancelGeneration = {
            generation.cancel()
            continuation.finish()
        }

        for await chunk in tokens {
            if isStopped(generationID) { break }
            messages[assistantIndex].text += chunk   // main actor, in order
        }

        if isStopped(generationID) {
            // #103: cancel, keep the partial text, surface a terminated state, no save.
            finishStoppedGeneration(generationID, assistantIndex: assistantIndex)
            return
        }

        // Reconcile with the full text (covers engines that don't stream).
        let result = await generation.value
        let parsed = AssistantReplyParser.parse(result.text)
        messages[assistantIndex].text = parsed.markdownText
        messages[assistantIndex].album = parsed.album
        messages[assistantIndex].metrics = result.metrics
        noteActivity()
        clearCompletedGeneration(generationID)
    }

    public func toggleThinking(forMessageID id: Int) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        guard !messages[index].thinkingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        messages[index].isThinkingCollapsed.toggle()
        noteActivity()
    }

    /// Runs the full planning workflow through the planner + model, streams the
    /// research reply into the conversation, then persists the generated trip.
    public func generateTrip(
        from request: PlanningRequest,
        mode: PlanningMode,
        store: ProductStore
    ) async {
        guard !isBusy else { return }

        let generationID = UUID()
        self.mode = mode
        noteActivity()
        let userText = Self.planningPrompt(for: request)
        messages.append(Message(id: messages.count, role: .user, text: userText))
        let assistantIndex = messages.count
        messages.append(Message(
            id: assistantIndex,
            role: .assistant,
            text: "",
            thinkingText: mode == .deep ? Self.preFirstTokenStatusText : ""
        ))
        activeGenerationID = generationID
        activeAssistantIndex = assistantIndex
        isBusy = true
        let generationStartedAt = Date()
        var hasReceivedFirstToken = false

        let (tokens, continuation) = AsyncStream<PlanningStreamEvent>.makeStream()
        let generation = Task {
            let output: PlanningOutcome
            switch mode {
            case .quick:
                output = await fastPlanningLoop.run(
                    request: request,
                    engine: engine,
                    onProgress: { continuation.yield(.thinking($0.stage, "\($0.text)\n")) },
                    onGuideSummary: { continuation.yield(.visibleText($0)) },
                    onStage: { continuation.yield(.status($0)) },
                    onThinkingToken: { stage, chunk in continuation.yield(.thinking(stage, chunk)) }
                )
            case .deep:
                output = await DeepResearchPlanner().plan(
                    request: request,
                    engine: engine,
                    mode: mode,
                    onToken: { continuation.yield(.thinking(nil, $0)) }
                )
            }
            continuation.finish()
            return output
        }
        activeCancelGeneration = {
            generation.cancel()
            continuation.finish()
        }

        for await event in tokens {
            if isStopped(generationID) { break }
            switch event {
            case .thinking(let stage, let chunk):
                if !hasReceivedFirstToken {
                    hasReceivedFirstToken = true
                    messages[assistantIndex].firstTokenLatencyMilliseconds = max(
                        0,
                        Int(Date().timeIntervalSince(generationStartedAt) * 1000)
                    )
                    if mode == .deep {
                        messages[assistantIndex].thinkingText = ""
                    }
                }
                messages[assistantIndex].thinkingText += chunk
                if let stage, !chunk.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    messages[assistantIndex].planningDiagnostics.append(
                        PlanningStageDiagnostic(stage: stage, text: chunk)
                    )
                }
            case .visibleText(let chunk):
                messages[assistantIndex].text += chunk
            case .status(let stage):
                messages[assistantIndex].statusText = stage.statusLineText
                let canonicalStage = stage.canonicalStage
                if messages[assistantIndex].planningStages.last != canonicalStage {
                    messages[assistantIndex].planningStages.append(canonicalStage)
                }
            }
        }

        if isStopped(generationID) {
            // #103: cancel, keep the partial text/thinking, surface a terminated
            // state, and do NOT persist an album.
            finishStoppedGeneration(generationID, assistantIndex: assistantIndex)
            return
        }

        let outcome = await generation.value
        if mode == .deep {
            messages[assistantIndex].thinkingText = Self.displayableChineseThinking(
                from: messages[assistantIndex].thinkingText,
                request: request
            )
        }
        let streamedText = mode == .deep ? messages[assistantIndex].thinkingText : messages[assistantIndex].text

        switch outcome {
        case .success(let output, let metrics):
            let advice = if streamedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                output.guideCards.first?.tips ?? "已生成新行程。"
            } else {
                streamedText
            }
            let album = TravelPlanAlbum(output: output)
            do {
                try store.commit(output)
            } catch {
                let failureMessage = "保存旅行专辑失败，请重新生成或重试。"
                messages[assistantIndex].album = nil
                messages[assistantIndex].generationError = failureMessage
                messages[assistantIndex].text = "\(failureMessage)\n\n模型输出：\(advice)"
                messages[assistantIndex].metrics = metrics
                messages[assistantIndex].statusText = nil
                noteActivity()
                clearCompletedGeneration(generationID)
                return
            }
            // ADR-0006 — fast-planning success body is the guide summary plus the
            // album card, with no legacy "已生成旅行计划专辑。核心建议：" prefix. Deep
            // mode keeps its existing success phrasing (it's a hidden surface).
            let finalAdvice = if mode == .quick {
                advice
            } else {
                "已生成旅行计划专辑。\n\n核心建议：\(advice)"
            }
            let mergedReply: String
            if let fence = AssistantReplyParser.encodeAlbumFence(album) {
                mergedReply = "\(finalAdvice)\n\n\(fence)"
            } else {
                mergedReply = finalAdvice
            }
            let parsed = AssistantReplyParser.parse(mergedReply)
            messages[assistantIndex].text = parsed.markdownText
            messages[assistantIndex].album = parsed.album
            messages[assistantIndex].generationError = nil
            messages[assistantIndex].metrics = metrics
            messages[assistantIndex].failedPlanningStage = nil
            // #134 — terminate the in-progress status line on success.
            messages[assistantIndex].statusText = "生成完毕"
        case .parseFailure(let rawResearch, let reason, let metrics):
            // #101: keep the model's text, surface an explicit retry state, and do
            // NOT persist a fixed-template album.
            let failureMessage = reason.displayMessage + "请重新生成或重试。"
            let streamedFailureText = streamedText.trimmingCharacters(in: .whitespacesAndNewlines)
            let rawFailureText = rawResearch.trimmingCharacters(in: .whitespacesAndNewlines)
            let modelText: String
            if streamedFailureText.isEmpty {
                modelText = rawFailureText.isEmpty ? "模型未返回可解析内容。" : rawFailureText
            } else if rawFailureText.isEmpty || streamedFailureText.contains(rawFailureText) {
                modelText = streamedFailureText
            } else {
                modelText = "\(streamedFailureText)\n\(rawFailureText)"
            }
            messages[assistantIndex].album = nil
            messages[assistantIndex].generationError = failureMessage
            if reason == .searchTaskDecompositionFailed || reason == .searchExecutionFailed {
                messages[assistantIndex].text = failureMessage
            } else {
                messages[assistantIndex].text = "\(failureMessage)\n\n模型输出：\(modelText)"
            }
            messages[assistantIndex].metrics = metrics
            messages[assistantIndex].failedPlanningStage = messages[assistantIndex].planningStages.last
            // #134 — hide the in-progress status line on failure.
            messages[assistantIndex].statusText = nil
        }
        noteActivity()
        clearCompletedGeneration(generationID)
    }

    public var displayTitle: String {
        if let albumTitle = messages.compactMap(\.album?.title).last {
            return albumTitle
        }
        if let lastUser = messages.last(where: { $0.role == .user })?.text,
           !lastUser.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return String(lastUser.prefix(18))
        }
        return "新会话"
    }

    public var displaySubtitle: String {
        messages.last?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? String((messages.last?.text ?? "").prefix(28))
            : "暂无消息"
    }

    private static func planningPrompt(for request: PlanningRequest) -> String {
        let destination = request.destinations.joined(separator: "、")
        let themes = request.styleTags.themes.isEmpty ? "未指定" : request.styleTags.themes.joined(separator: "、")
        return "帮我规划\(destination)的 \(request.tripDayCount) 天行程，节奏强度 \(request.styleTags.pacePercent)%（越接近100%越偏特种兵，越接近0%越偏休闲慢游），当前偏向\(request.styleTags.pace)，主题：\(themes)。"
    }

    private static let preFirstTokenStatusText = "正在准备上下文，马上开始中文研究。"

    private func isStopped(_ generationID: UUID) -> Bool {
        stoppedGenerationIDs.contains(generationID)
    }

    private func markStoppedAssistant(at index: Int) {
        guard messages.indices.contains(index) else { return }
        messages[index].album = nil
        messages[index].generationError = "生成已终止。"
        // #134 — hide the in-progress status line on stop.
        messages[index].statusText = nil
    }

    private func finishStoppedGeneration(_ generationID: UUID, assistantIndex: Int) {
        markStoppedAssistant(at: assistantIndex)
        stoppedGenerationIDs.remove(generationID)
        if activeGenerationID == generationID {
            clearActiveGeneration()
            isBusy = false
        }
        noteActivity()
    }

    private func clearCompletedGeneration(_ generationID: UUID) {
        if activeGenerationID == generationID {
            clearActiveGeneration()
            isBusy = false
        }
    }

    private func clearActiveGeneration() {
        activeGenerationID = nil
        activeAssistantIndex = nil
        activeCancelGeneration = nil
    }

    private static func displayableChineseThinking(from raw: String, request: PlanningRequest) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        let chineseCount = trimmed.unicodeScalars.filter { (0x4E00...0x9FFF).contains(Int($0.value)) }.count
        let latinCount = trimmed.unicodeScalars.filter { CharacterSet.letters.contains($0) && $0.isASCII }.count
        if chineseCount > 0 || latinCount <= chineseCount * 2 {
            return trimmed
        }
        let destination = request.destinations.joined(separator: "、")
        return "正在用中文整理\(destination)的研究过程：先核对人流、交通与时间窗口，再把关键建议汇总成可执行的旅行计划。"
    }

    private func noteActivity() {
        updatedAt = Date()
    }
}

@MainActor
@Observable
public final class ConversationStore {
    public struct Summary: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let title: String
        public let subtitle: String
        public let mode: PlanningMode
        public let isCurrent: Bool
    }

    public private(set) var sessions: [ConversationSession] = []
    public private(set) var currentSessionID: UUID?

    private let engine: any LLMEngine
    private let repository: SwiftDataTripRepository?
    private let fastPlanningLoop: FastPlanningAgentLoop

    public init(
        engine: any LLMEngine,
        repository: SwiftDataTripRepository? = nil,
        fastPlanningLoop: FastPlanningAgentLoop = FastPlanningAgentLoop()
    ) {
        self.engine = engine
        self.repository = repository
        self.fastPlanningLoop = fastPlanningLoop
        if let repository {
            sessions = (try? repository.loadConversationSessions(engine: engine)) ?? []
        }
    }

    public func save() {
        guard let repository else { return }
        try? repository.saveConversationSessions(sessions)
    }

    public var currentSession: ConversationSession? {
        guard let currentSessionID else { return nil }
        return sessions.first(where: { $0.id == currentSessionID })
    }

    public var summaries: [Summary] {
        sessions
            .sorted { $0.updatedAt > $1.updatedAt }
            .map { session in
                Summary(
                    id: session.id,
                    title: session.displayTitle,
                    subtitle: session.displaySubtitle,
                    mode: session.mode,
                    isCurrent: session.id == currentSessionID
                )
            }
    }

    @discardableResult
    public func resumeLatestOrCreate() -> ConversationSession {
        if let currentSession {
            return currentSession
        }
        if let latest = sessions.max(by: { $0.updatedAt < $1.updatedAt }) {
            currentSessionID = latest.id
            return latest
        }
        return startNewSession()
    }

    /// #174 — the Freego助手 entry opens a blank conversation after app cold
    /// launch, even when persisted history exists. During the same app run, an
    /// explicitly selected or newly created session remains current.
    @discardableResult
    public func openAssistantEntrySession() -> ConversationSession {
        if let currentSession {
            return currentSession
        }
        return startNewSession()
    }

    @discardableResult
    public func startNewSession() -> ConversationSession {
        let session = ConversationSession(engine: engine, fastPlanningLoop: fastPlanningLoop)
        sessions.append(session)
        currentSessionID = session.id
        return session
    }

    /// #96 — 生成规划 always opens a NEW conversation session for this plan,
    /// so the model is never polluted by a prior plan's destinations/dates/themes.
    /// Prior sessions stay in history for review. The new session becomes current.
    @discardableResult
    public func generatePlan(request: PlanningRequest, mode: PlanningMode, store: ProductStore) async -> ConversationSession {
        let session = startNewSession()
        await session.generateTrip(from: request, mode: mode, store: store)
        return session
    }

    @discardableResult
    public func selectSession(id: UUID) -> ConversationSession? {
        guard let session = sessions.first(where: { $0.id == id }) else { return nil }
        currentSessionID = session.id
        return session
    }

    /// #161 — removes a session from history. If the deleted session was current,
    /// current switches to the most recently updated remaining session (or nil when
    /// none remain). The deletion is persisted immediately via `save()`.
    @discardableResult
    public func deleteSession(id: UUID) -> ConversationSession? {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = sessions.remove(at: index)
        if currentSessionID == id {
            currentSessionID = sessions.max(by: { $0.updatedAt < $1.updatedAt })?.id
        }
        save()
        return removed
    }
}
