import Foundation
@testable import TravellingPrototypeCore

/// Deterministic scripted engine for tests (the `FakeLLMEngine` of ADR-0004).
/// An actor so it is Sendable and records prompts safely. Streams each scripted
/// response character-by-character through `onToken`, in order.
actor ScriptedLLMEngine: LLMEngine {
    private var responses: [String]
    private(set) var prompts: [Prompt] = []
    private let metrics: LLMResponseMetrics?

    init(responses: [String], metrics: LLMResponseMetrics? = LLMResponseMetrics(prefillTokensPerSecond: 120, decodeTokensPerSecond: 40)) {
        self.responses = responses
        self.metrics = metrics
    }

    var promptCount: Int { prompts.count }

    func generate(_ prompt: Prompt, mode: ThinkMode, tools: [ToolSpec], onToken: (@Sendable (String) -> Void)?) async -> LLMResponse {
        prompts.append(prompt)
        let text = responses.isEmpty ? "" : responses.removeFirst()
        if let onToken {
            for character in text {
                onToken(String(character))
            }
        }
        return LLMResponse(text: text, toolCalls: [], metrics: metrics)
    }
}

actor PromptAwareLLMEngine: LLMEngine {
    private(set) var prompts: [Prompt] = []
    private var callCount = 0
    private let responder: @Sendable (Prompt, Int) -> String

    init(responder: @escaping @Sendable (Prompt, Int) -> String) {
        self.responder = responder
    }

    func generate(_ prompt: Prompt, mode: ThinkMode, tools: [ToolSpec], onToken: (@Sendable (String) -> Void)?) async -> LLMResponse {
        prompts.append(prompt)
        callCount += 1
        let text = responder(prompt, callCount)
        if let onToken {
            for character in text {
                onToken(String(character))
            }
        }
        return LLMResponse(text: text, toolCalls: [], metrics: LLMResponseMetrics(prefillTokensPerSecond: 120, decodeTokensPerSecond: 40))
    }
}

/// Thread-safe sink for streamed tokens (sync callback, ordered).
final class TokenCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []

    func add(_ token: String) {
        lock.lock(); storage.append(token); lock.unlock()
    }

    var chunks: [String] {
        lock.lock(); defer { lock.unlock() }
        return storage
    }
}

actor DelayedStreamingLLMEngine: LLMEngine {
    private var warmupResponses: [String]
    private let delayedResponse: String
    private var promptsStorage: [Prompt] = []
    private var delayedCallStarted = false
    private var delayedCallWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    init(warmupResponses: [String], delayedResponse: String) {
        self.warmupResponses = warmupResponses
        self.delayedResponse = delayedResponse
    }

    var prompts: [Prompt] { promptsStorage }

    func waitForDelayedCall() async {
        if delayedCallStarted { return }
        await withCheckedContinuation { continuation in
            delayedCallWaiters.append(continuation)
        }
    }

    func releaseDelayedResponse() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }

    func generate(_ prompt: Prompt, mode: ThinkMode, tools: [ToolSpec], onToken: (@Sendable (String) -> Void)?) async -> LLMResponse {
        promptsStorage.append(prompt)
        guard let onToken else {
            let text = warmupResponses.isEmpty ? "" : warmupResponses.removeFirst()
            return LLMResponse(text: text, toolCalls: [])
        }

        delayedCallStarted = true
        delayedCallWaiters.forEach { $0.resume() }
        delayedCallWaiters.removeAll()

        await withCheckedContinuation { continuation in
            releaseContinuation = continuation
        }

        for character in delayedResponse {
            onToken(String(character))
        }
        return LLMResponse(text: delayedResponse, toolCalls: [])
    }
}

actor BlockingLLMEngine: LLMEngine {
    private var responses: [String]
    private let blockedCallIndex: Int
    private var callCount = 0
    private var blockedCallStarted = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    init(responses: [String], blockedCallIndex: Int) {
        self.responses = responses
        self.blockedCallIndex = blockedCallIndex
    }

    func waitForBlockedCall() async {
        if blockedCallStarted { return }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func releaseBlockedCall() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }

    func generate(_ prompt: Prompt, mode: ThinkMode, tools: [ToolSpec], onToken: (@Sendable (String) -> Void)?) async -> LLMResponse {
        callCount += 1
        let currentCall = callCount
        if currentCall == blockedCallIndex {
            blockedCallStarted = true
            waiters.forEach { $0.resume() }
            waiters.removeAll()
            await withCheckedContinuation { continuation in
                releaseContinuation = continuation
            }
        }

        let text = responses.isEmpty ? "" : responses.removeFirst()
        if let onToken {
            for character in text {
                onToken(String(character))
            }
        }
        return LLMResponse(text: text, toolCalls: [], metrics: LLMResponseMetrics(prefillTokensPerSecond: 120, decodeTokensPerSecond: 40))
    }
}
