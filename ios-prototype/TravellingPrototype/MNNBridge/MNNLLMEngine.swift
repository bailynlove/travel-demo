import Foundation

// Real on-device engine (#24): conforms to the async `LLMEngine` seam (#21) by
// wrapping the blocking Obj-C++ `MNNLLMBridge` on a background executor and
// forwarding streamed tokens. Lives in the app target (links MNN.framework);
// `MNNLLMBridge` is visible via the bridging header. Device-only.
//
// This file is NOT compiled by `swift test` (it needs MNN.framework). It is
// exercised on device. The pure logic it depends on — ContextBuilder, SkillRunner,
// HermesToolCallParser, ToolRouter — is unit-tested in TravellingPrototypeCore.
actor MNNLLMEngine: LLMEngine {
    private let bridge: MNNLLMBridge
    private var loaded = false
    private let maxNewTokens: Int

    init(configPath: String, maxNewTokens: Int = 1024) {
        self.bridge = MNNLLMBridge(configPath: configPath)
        self.maxNewTokens = maxNewTokens
    }

    private func ensureLoaded() {
        guard !loaded else { return }
        loaded = bridge.load()
    }

    func generate(_ prompt: Prompt, mode: ThinkMode, tools: [ToolSpec], onToken: (@Sendable (String) -> Void)?) async -> LLMResponse {
        ensureLoaded()
        guard loaded else { return LLMResponse(text: "", toolCalls: []) }

        let thinking = (mode == .thinking)
        // #100: a prompt may carry a per-turn output ceiling (the planning path
        // lifts it ~10x). Fall back to the engine default when unset.
        let effectiveMaxNewTokens = prompt.maxOutputTokens ?? maxNewTokens

        // #104 — measure prefill (prompt processing) and decode (token generation)
        // throughput. Prefill ends at the first decoded token; decode runs until
        // the bridge returns. Token counts are estimated (chars/4 ≈ tokens).
        let promptTokens = max(1, prompt.system.count / 4)
        let started = Date()
        var firstTokenAt: Date?
        var decodedTokens = 0
        let measuredOnToken: ((String) -> Void)? = onToken.map { cb in
            { chunk in
                if firstTokenAt == nil { firstTokenAt = Date() }
                decodedTokens += max(1, chunk.count / 4)
                cb(chunk)
            }
        }
        let text = bridge.response(
            for: prompt.system,
            thinking: thinking,
            maxNewTokens: effectiveMaxNewTokens,
            onToken: measuredOnToken.map { cb in { chunk in cb(chunk) } }
        )
        // Engines that don't stream still produced `text` tokens.
        if firstTokenAt == nil { firstTokenAt = Date() }
        decodedTokens = max(decodedTokens, max(1, text.count / 4))

        let finished = Date()
        let prefillSeconds = max(0.001, firstTokenAt!.timeIntervalSince(started))
        let decodeSeconds = max(0.001, finished.timeIntervalSince(firstTokenAt!))
        let metrics = LLMResponseMetrics(
            prefillTokensPerSecond: Double(promptTokens) / prefillSeconds,
            decodeTokensPerSecond: Double(decodedTokens) / decodeSeconds
        )

        // Surface any Hermes tool calls the model emitted (quick-mode tool use).
        let toolCalls = HermesToolCallParser.parse(text).map(\.name)
        return LLMResponse(text: text, toolCalls: toolCalls, metrics: metrics)
    }
}
