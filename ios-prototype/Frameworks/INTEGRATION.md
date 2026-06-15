# 接入本地 Qwen3.5-4B + Agent 框架（#23/#24 落地步骤）

> ⚠️ **device-only**：`Frameworks/MNN.framework/MNN` 只有 `arm64 + iOS device` 切片
> （`LC_VERSION_MIN_IPHONEOS`，无 simulator 切片）。链接后 **只能在真机 iPhone 上
> 构建/运行**，模拟器会链接失败。若要保留模拟器构建，需做成含 sim 切片的 `.xcframework`。

## A. 链接框架（#22）
1. Xcode → target TravellingPrototype → **General → Frameworks, Libraries** → 加 `Frameworks/MNN.framework`（Do Not Embed，**静态库 / static `ar archive`**）。
2. **Build Settings → Framework Search Paths** 加 `$(SRCROOT)/Frameworks`。
3. **Header Search Paths** 加 `$(SRCROOT)/Frameworks/MNN.framework/Headers`。
4. **关键：用自定义编译标志 `MNN_ENABLED` 作开关，不要用 `canImport(MNN)`。**
   该 framework **没有 module map**，`canImport(MNN)` 永远为 false，Swift 的 MNN 分支根本不会激活。
   只**对真机 SDK** 打开标志（模拟器无对应切片，见下）：
   - Build Settings → **Other Swift Flags** → `[sdk=iphoneos*]` 加 `-D MNN_ENABLED`
   - Build Settings → **Preprocessor Macros**（C/ObjC）→ `[sdk=iphoneos*]` 加 `MNN_ENABLED=1`
   因为是静态库，模拟器（标志关）时 `MNNLLMBridge.mm` 退化成 stub、不引用任何 MNN 符号，
   链接器不会从静态库里拉入设备切片 → 模拟器照常 build（走 `CannedLLMEngine`）。
   真机（标志开）→ `NativeMNNRuntime` 激活，新增行程页状态从 `MNN 未链接` 变 `MNN linked`。

> ⚠️ **不要用 fat framework 同时塞设备 + 模拟器的 arm64**：两个 arm64 切片只靠 platform tag
> 区分，`lipo` 区分不了，链接器会报 `building for 'iOS-simulator', but linking in object
> file built for 'iOS'`。要同时支持真机 + 模拟器必须用 **`.xcframework`**（见 §F）。

## B. 加入桥接代码（#24）
1. 把 `TravellingPrototype/MNNBridge/` 三个文件加入 target：
   - `MNNLLMBridge.h` / `MNNLLMBridge.mm`（Obj-C++ 包 `MNN::Transformer::Llm`）
   - `MNNLLMEngine.swift`（actor，符合 `LLMEngine` 异步 seam，转发 streaming + 解析 Hermes 工具调用）
2. 建 **bridging header**（`TravellingPrototype-Bridging-Header.h`）内容 `#import "MNNLLMBridge.h"`；Build Settings → **Objective-C Bridging Header** 指向它。
3. `.mm` 文件的 **Compile Sources** 确认参与编译；C++ 标准设 `c++17`。

## C. 放置模型（#23）
模型 ~2.6GB，**不要进 git**。两种方式择一：
- **调试**：把导出目录（`llm.mnn` `llm.mnn.weight` `config.json` `llm_config.json`
  `tokenizer.txt` `visual.mnn*`）作为 **folder reference**（蓝色）拖进 app bundle，（在Target->Build Pharses -> Copy Bundle Resources里加入，作为reference）。
  运行时路径 `Bundle.main.path(forResource:"Qwen3-5-4B/config.json")`。
- **生产**：首启按机型档位下载到 `Application Support/`，校验后再 `createLLM`。
`config.json` 已含 `backend_type:cpu, precision:low, sampler:mixed, enable_thinking:true`，
`MNNLLMBridge initWithConfigPath:` 传该 `config.json` 路径即可。

## D. 接入两个入口（#25/#26）
组合根（`PrototypeRoot`）里把引擎注入 `SkillRunner`：
```
let engine = MNNLLMEngine(configPath: <config.json 路径>)
let runner = SkillRunner(engine: engine)
```
- **生成行程（#25）**：`onGenerate` → 跑 `Skill.guideCollect`（深研工作流，thinking）
  经 `runner.run` 调引擎产出候选 → 经 `ToolRouter` 写库 → `ProductStore` 持久化 →
  player 渲染。深研是 Swift 拥有控制流、模型只在节点（ADR-0004）。
- **直接对话（#26）**：`ChatDock.onSend(text)` → 跑 `Skill.quickAssist(maxSteps:3)`
  （non-thinking）→ 引擎流式回复 → 模型若发 `<tool_call>` 由 `HermesToolCallParser`
  解析后过 `ToolRouter`（工具集 recall/search_history）→ streaming 渲染。

## Agent 框架全貌（已实现、已测）
```
ContextBuilder  ── 注入 bounded 记忆(偏好画像+Agent笔记) frozen block + 风格/行程
   │ system prompt
   ▼
SkillRunner ──(ModeSelector: 深研→thinking / 快速→non-thinking)──► LLMEngine
   │                                                                   │ MNNLLMEngine→MNN→Qwen
   │ 模型输出文本/<tool_call>                                            │ streaming tokens
   ▼                                                                   ▼
HermesToolCallParser ──► ToolRouter ──► ProductV1DomainStore / MemoryStore
                                            │ SwiftData 持久化 / FTS5 历史
                                            ▼
                                       reflect (trip 收尾把经验写回记忆)
```
所有非原生逻辑（ContextBuilder / SkillRunner / ModeSelector / HermesToolCallParser /
ToolRouter / MemoryStore / ReflectEngine / SwiftData 适配）都在 `TravellingPrototypeCore`
里有单测覆盖；唯一需真机验证的是 `MNNLLMBridge`/`MNNLLMEngine`。

## E. 真机验证（替代模拟器截图）
1. 选真机 + 开发者签名，Run（确认 `MNN_ENABLED` 对 iphoneos 已打开）。
2. 新增行程页底部应显示 `MNN linked`。
3. 点「生成行程」→ 控制台/进度应出现端侧 streaming；行程落 SwiftData 并渲染。
4. 「直接对话」输入问题 → 流式回复逐字出现。

## F. 想在模拟器里也跑模型？必须做 `.xcframework`
当前放进来的 `MNN.framework` 两个切片（arm64 + x86_64）**都带 `LC_VERSION_MIN_IPHONEOS`（iOS
设备平台）**，没有任何 iOS-**simulator** 切片——它是按 device SDK 编的，不是模拟器 SDK。
所以模拟器链接会失败（已用 §A.4 的标志绕开：模拟器不链接）。要在模拟器跑真模型：
1. 用 **iphonesimulator SDK** 重新编一份 MNN（ios-cmake：`-DPLATFORM=SIMULATORARM64`
   及 `SIMULATOR64`；或 `-DCMAKE_OSX_SYSROOT=iphonesimulator`），得到平台标 `IOSSIMULATOR`
   的 `arm64-sim`（+`x86_64-sim`）切片。
2. 与设备切片合并成 xcframework：
   ```bash
   xcodebuild -create-xcframework \
     -framework MNN-device.framework \
     -framework MNN-simulator.framework \
     -output MNN.xcframework
   ```
3. Xcode 用 `MNN.xcframework` 替换 `MNN.framework`，并对模拟器 SDK 也打开 `MNN_ENABLED`。
   （注意：模拟器无 SME2，且是 CPU 推理，4B 会很慢——仅适合功能联调。）
