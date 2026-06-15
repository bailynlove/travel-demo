import Foundation
@testable import TravellingPrototypeCore

/// Deterministic scripted engine for tests (the `FakeLLMEngine` of ADR-0004).
/// An actor so it is Sendable and records prompts safely. Streams each scripted
/// response character-by-character through `onToken`, in order.
actor ScriptedLLMEngine: LLMEngine {
    private var responses: [String]
    private(set) var prompts: [Prompt] = []

    init(responses: [String]) {
        self.responses = responses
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
        return LLMResponse(text: text, toolCalls: [])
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
