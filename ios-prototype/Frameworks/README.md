# Vendoring MNN.framework (issue #22)

The on-device LLM runtime is the Alibaba **MNN** static framework. It is **not**
committed (large binary). Drop it here and the app links it automatically.

Reference: https://github.com/alibaba/MNN/blob/master/apps/iOS/MNNLLMChat/README.md

## 1. Build the framework

```bash
git clone https://github.com/alibaba/MNN.git
cd MNN
sh package_scripts/ios/buildiOS.sh \
  "-DMNN_BUILD_LLM=ON -DMNN_METAL=ON -DMNN_ARM82=ON \
   -DMNN_BUILD_DIFFUSION=ON -DLLM_SUPPORT_AUDIO=ON \
   -DLLM_SUPPORT_VISION=ON -DMNN_BUILD_LLM_OMNI=ON"
# add -DMNN_BUILD_MINI=ON to trim ~25% binary size if you don't need omni/vision
```

This produces `MNN-iOS-CPU-GPU/Static/MNN.framework`.

## 2. Drop it in + link

```bash
mv MNN-iOS-CPU-GPU/Static/MNN.framework ios-prototype/Frameworks/MNN.framework
```

In Xcode → TravellingPrototype target → **Build Phases → Link Binary With
Libraries** → add `Frameworks/MNN.framework`. Ensure **Framework Search Paths**
includes `$(SRCROOT)/Frameworks`.

## 3. It activates automatically

`resolveMNNRuntime()` (in `TravellingPrototypeApp.swift`) is guarded by
`#if canImport(MNN)`:

- **framework absent** → `UnavailableMNNRuntime` → 新增行程页显示 `MNN 未链接`
- **framework linked** → `NativeMNNRuntime` → displays the runtime version

Verify on an **iPhone 17 Pro Max** (A-series with SME2): launch the app, open
新增行程; the caption under 生成行程 should read `MNN <version>` instead of `MNN 未链接`.

## 4. Next

Issue #23 places the Qwen3.5-4B model; issue #24 implements `MNNLLMEngine`
(conforming to `LLMEngine`) on top of `NativeMNNRuntime`, replacing the
`"linked"` placeholder in `runtimeVersion()` with the real handle.
