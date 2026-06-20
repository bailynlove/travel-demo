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

    func makeWatchItem() -> DomainWatchItem {
        DomainWatchItem(
            id: id, kind: kind, title: title,
            targetPriceCents: targetPriceCents, currentPriceCents: currentPriceCents,
            providerRef: providerRef, isActive: isActive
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

        public init(
            id: Int,
            role: Role,
            text: String,
            thinkingText: String = "",
            isThinkingCollapsed: Bool = true,
            firstTokenLatencyMilliseconds: Int? = nil,
            album: TravelPlanAlbum? = nil,
            generationError: String? = nil,
            metrics: LLMResponseMetrics? = nil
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
        }
    }

    private enum PlanningStreamEvent: Sendable {
        case thinking(String)
        case visibleText(String)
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
                    onProgress: { continuation.yield(.thinking("\($0.text)\n")) },
                    onGuideSummary: { continuation.yield(.visibleText($0)) }
                )
            case .deep:
                output = await DeepResearchPlanner().plan(
                    request: request,
                    engine: engine,
                    mode: mode,
                    onToken: { continuation.yield(.thinking($0)) }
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
            case .thinking(let chunk):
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
            case .visibleText(let chunk):
                messages[assistantIndex].text += chunk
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
                noteActivity()
                clearCompletedGeneration(generationID)
                return
            }
            let finalAdvice = "已生成旅行计划专辑。\n\n核心建议：\(advice)"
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
            messages[assistantIndex].text = "\(failureMessage)\n\n模型输出：\(modelText)"
            messages[assistantIndex].metrics = metrics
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
            currentSessionID = sessions.max(by: { $0.updatedAt < $1.updatedAt })?.id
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
}
