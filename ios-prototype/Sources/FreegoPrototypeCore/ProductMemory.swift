import Foundation

public enum MemoryTarget: String, Codable, Equatable, Sendable {
    case user
    case agent
}

public enum MemoryCommand: Codable, Equatable, Sendable {
    case add(target: MemoryTarget, text: String)
    case replace(target: MemoryTarget, oldText: String, text: String)
    case remove(target: MemoryTarget, text: String)
}

public enum MemoryWriteResult: Codable, Equatable, Sendable {
    case success
    case failure(String)
}

public struct MemoryStore: Codable, Equatable, Sendable {
    private var preferenceLines: [String]
    private var agentLines: [String]
    public let preferenceLimit: Int
    public let agentNotesLimit: Int

    public init(preferenceLimit: Int = 500, agentNotesLimit: Int = 800) {
        self.preferenceLines = []
        self.agentLines = []
        self.preferenceLimit = preferenceLimit
        self.agentNotesLimit = agentNotesLimit
    }

    public var preferenceFile: String {
        preferenceLines.map { "§ \($0)" }.joined(separator: "\n")
    }

    public var agentNotesFile: String {
        agentLines.map { "§ \($0)" }.joined(separator: "\n")
    }

    public var frozenBlock: String {
        """
        <frozen_memory>
        [user]
        \(preferenceFile)
        [agent]
        \(agentNotesFile)
        </frozen_memory>
        """
    }

    @discardableResult
    public mutating func apply(_ command: MemoryCommand) -> MemoryWriteResult {
        switch command {
        case .add(let target, let text):
            return add(text, to: target)
        case .replace(let target, let oldText, let text):
            return replace(oldText, with: text, in: target)
        case .remove(let target, let text):
            return remove(text, from: target)
        }
    }

    public func recall(_ query: String) -> [String] {
        (preferenceLines + agentLines).filter { $0.localizedCaseInsensitiveContains(query) }
    }

    private mutating func add(_ rawText: String, to target: MemoryTarget) -> MemoryWriteResult {
        let text = normalized(rawText)
        guard !text.isEmpty else { return .failure("emptyMemory") }
        var lines = lines(for: target)
        guard !lines.contains(text) else { return .failure("duplicateMemory") }
        lines.append(text)
        write(consolidate(lines, limit: limit(for: target)), to: target)
        return .success
    }

    private mutating func replace(_ oldText: String, with newText: String, in target: MemoryTarget) -> MemoryWriteResult {
        var lines = lines(for: target)
        guard let index = lines.firstIndex(of: normalized(oldText)) else { return .failure("memoryNotFound") }
        lines[index] = normalized(newText)
        write(consolidate(lines, limit: limit(for: target)), to: target)
        return .success
    }

    private mutating func remove(_ rawText: String, from target: MemoryTarget) -> MemoryWriteResult {
        var lines = lines(for: target)
        guard let index = lines.firstIndex(of: normalized(rawText)) else { return .failure("memoryNotFound") }
        lines.remove(at: index)
        write(lines, to: target)
        return .success
    }

    private func lines(for target: MemoryTarget) -> [String] {
        switch target {
        case .user:
            preferenceLines
        case .agent:
            agentLines
        }
    }

    private mutating func write(_ lines: [String], to target: MemoryTarget) {
        switch target {
        case .user:
            preferenceLines = lines
        case .agent:
            agentLines = lines
        }
    }

    private func limit(for target: MemoryTarget) -> Int {
        target == .user ? preferenceLimit : agentNotesLimit
    }

    private func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func consolidate(_ lines: [String], limit: Int) -> [String] {
        var result = lines
        while result.joined(separator: "\n").count > limit, result.count > 1 {
            let first = result.removeFirst()
            result[0] = "\(first)；\(result[0])"
        }
        return result
    }
}

public enum ProductSkillID: String, Codable, Equatable, Sendable {
    case guideCollect = "guide-collect"
    case watchPredict = "watch-predict"
    case quickAssist = "quick-assist"
    case reflect
}

public struct Prompt: Codable, Equatable, Sendable {
    public let system: String
    public let estimatedTokens: Int
    /// Output-side ceiling the runtime should reserve for this turn (max_new_tokens).
    /// nil means "use the engine default". The planning path (#100) sets this to an
    /// enlarged budget so multi-day album JSON isn't truncated mid-stream.
    public let maxOutputTokens: Int?

    public init(system: String, estimatedTokens: Int, maxOutputTokens: Int? = nil) {
        self.system = system
        self.estimatedTokens = estimatedTokens
        self.maxOutputTokens = maxOutputTokens
    }
}

public struct ContextBuilder: Codable, Equatable, Sendable {
    public let memory: MemoryStore
    public let tokenBudget: Int

    public init(memory: MemoryStore, tokenBudget: Int) {
        self.memory = memory
        self.tokenBudget = tokenBudget
    }

    public func build(skill: ProductSkillID, tripTitle: String?) -> Prompt {
        let title = tripTitle ?? "未命名行程"
        let system = """
        你是 Freego 端侧 Agent。当前 skill: \(skill.rawValue)。当前行程: \(title)。
        \(memory.frozenBlock)
        工具写入必须经过 ToolRouter；预测必须使用区间、置信度和免责声明。
        """
        return Prompt(system: system, estimatedTokens: min(tokenBudget, max(1, system.count / 4)))
    }
}


/// A deterministic experience-extraction rule: when `keyword` recurs across the
/// history layer often enough, `preference` becomes a durable user preference.
public struct ReflectRule: Codable, Equatable, Sendable {
    public let keyword: String
    public let preference: String

    public init(keyword: String, preference: String) {
        self.keyword = keyword
        self.preference = preference
    }
}

/// reflect skill (ADR-0003 收尾提炼): reads the history layer and consolidates
/// recurring signals into the bounded preference profile. Deterministic core; the
/// on-device model proposes additional rules at runtime.
public enum ReflectEngine {
    public static func distill(history: [HistoryEvent], rules: [ReflectRule], minOccurrences: Int = 2) -> [MemoryCommand] {
        rules.compactMap { rule in
            let hits = history.filter { $0.text.localizedCaseInsensitiveContains(rule.keyword) }.count
            guard hits >= minOccurrences else { return nil }
            return .add(target: .user, text: rule.preference)
        }
    }

    /// Applies commands to memory, returning how many succeeded (duplicates/empties skipped).
    @discardableResult
    public static func apply(_ commands: [MemoryCommand], to memory: inout MemoryStore) -> Int {
        commands.reduce(into: 0) { count, command in
            if memory.apply(command) == .success {
                count += 1
            }
        }
    }
}
