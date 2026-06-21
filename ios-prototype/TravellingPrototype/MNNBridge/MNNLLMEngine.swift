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

        // #150 — clear the KV cache / conversation state before each independent
        // node so memory doesn't accumulate across the Agent Loop's heavy nodes.
        bridge.resetSession()

        // #104/#124 — measure prefill (prompt processing) and decode (token
        // generation) throughput. The bridge always streams decoded chunks to its
        // streambuf, so we ALWAYS install an internal onToken (even when the caller
        // passes nil) to capture `firstTokenAt` at the true first decoded token.
        // Without this, a non-streaming caller (e.g. the album node) left
        // `firstTokenAt` unset until generation finished, collapsing prefill+decode
        // into "prefill" and reporting ~0 decode — the wrong PP/TG the user saw.
        let promptTokens = max(1, prompt.system.count / 4)
        let started = Date()
        var firstTokenAt: Date?
        var decodedTokens = 0
        let callerOnToken = onToken
        let measuredOnToken: (String) -> Void = { chunk in
            if firstTokenAt == nil { firstTokenAt = Date() }
            decodedTokens += max(1, chunk.count / 4)
            callerOnToken?(chunk)
        }
        let text: String
        if tools.isEmpty {
            text = bridge.response(
                for: prompt.system,
                thinking: thinking,
                maxNewTokens: effectiveMaxNewTokens,
                onToken: measuredOnToken
            )
        } else {
            let messages = MNNNativeToolChatTemplate.messages(for: prompt, tools: tools).map {
                ["role": $0.role, "content": $0.content]
            }
            let configJSON = MNNNativeToolChatTemplate.configJSON(
                thinking: thinking,
                maxNewTokens: effectiveMaxNewTokens,
                tools: tools
            )
            text = bridge.response(
                forChatMessages: messages,
                jinjaConfigJSON: configJSON,
                maxNewTokens: effectiveMaxNewTokens,
                onToken: measuredOnToken
            )
        }
        // If the model produced no streamed tokens (empty output), fall back to now.
        if firstTokenAt == nil { firstTokenAt = Date() }
        if decodedTokens == 0 { decodedTokens = max(1, text.count / 4) }

        // #150 — release the KV cache accumulated during this turn.
        bridge.resetSession()

        let finished = Date()
        let prefillSeconds = max(0.001, firstTokenAt!.timeIntervalSince(started))
        let decodeSeconds = max(0.001, finished.timeIntervalSince(firstTokenAt!))
        let metrics = LLMResponseMetrics(
            prefillTokensPerSecond: Double(promptTokens) / prefillSeconds,
            decodeTokensPerSecond: Double(decodedTokens) / decodeSeconds
        )

        // Surface any tool calls the model emitted (Hermes XML or native JSON).
        let toolCalls = HermesToolCallParser.parse(text).map(\.name)
            + NativeJSONToolCallParser.parse(text).map(\.name)
        return LLMResponse(text: text, toolCalls: toolCalls, metrics: metrics)
    }
}
