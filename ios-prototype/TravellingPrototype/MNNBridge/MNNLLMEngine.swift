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
        let text = bridge.response(
            for: prompt.system,
            thinking: thinking,
            maxNewTokens: effectiveMaxNewTokens,
            onToken: onToken.map { cb in { chunk in cb(chunk) } }
        )

        // Surface any Hermes tool calls the model emitted (quick-mode tool use).
        let toolCalls = HermesToolCallParser.parse(text).map(\.name)
        return LLMResponse(text: text, toolCalls: toolCalls)
    }
}
