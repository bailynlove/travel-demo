# Freego · Agent 与数据架构（工程落地稿）

> 这份是「长什么样、怎么搭」的落地稿，给工程同学看。
> 「为什么这么选」见 `docs/adr/0001–0005`；领域词汇见根目录 `CONTEXT.md`。
> 注意：ADR-0005 已取代 ADR-0002 的「后端永不跑 LLM」旧约束；盯盘现在采用本地 MNN 编排 + 云端模型协同判断边界事件。
> 现状基线：`ios-prototype/` 目前只有 UI 皮 + 一份硬编码 `TripNowMock.kansai`，**无任何持久层**。本稿描述要补的数据层与 Agent 层。

---

## 0. 一张图

```
┌─ 云端协同后端（Provider + 调度 + 边界判断）─┐        ┌─ iPhone（17 Pro Max）· MNN 端侧编排 ─────────┐
│ Scheduler (cron 每 N 小时)                 │        │ Qwen3.5-4B  (MNN-LLM · HQQ 4bit · SME2)        │
│   └─► API Proxy (持飞猪/去哪儿/美团官方 key)│◄─取数──│   ▲ ToolRouter 解析 <tool_call>                 │
│         └─► 写 WatchData ─┐                │  proxy │   │                                            │
│   Event 检测/云端模型判断 ─┼─► APNs         │──推送─►│ SkillRunner ┬ 攻略搜集(深研/思考)               │
│   Sync API  ◄─────────────┼── 拉同步        │◄─同步──│             ├ 盯盘·拆解/预测(思考)               │
└────────────────────────────┘               │        │             ├ 快速模式(受限 ReAct ≤3 步)        │
                                             │        │             └ reflect(trip 收尾)               │
                                             │        │ ContextBuilder(记忆注入) · ModeSelector        │
                                             │        │   │ 工具写                                     │
                                             │        │   ▼                                            │
                                             │        │ SwiftData(真相源) ──@Query──► SwiftUI          │
                                             │        │ memory/*.§ + audit/*.jsonl(文件)               │
                                             └────────┘ └────────────────────────────────────────────┘
```

参与方职责一句话：**手机负责拆解、编排与解释；云端负责可靠调度、Provider key、数据采集与边界通知判断；文件只存记忆、审计与 WatchDataFile。**

---

## 1. 数据模型（SwiftData）

新建 SPM 模块或在 `FreegoPrototypeCore` 内加 `@Model` 实体。**这些是真相源**；现有的 `TripNowTrip/Day/Stop` 等 presentation 结构降级为「从这些实体投影出来的 view model」。

```swift
import SwiftData

// ── 行程域 ─────────────────────────────────────────────
@Model final class Trip {
    @Attribute(.unique) var id: UUID
    var title: String
    var subtitle: String
    var origin: String
    var destinations: [String]          // 目的地（可多）
    var waypoints: [String]             // 途径点
    var startDate: Date
    var endDate: Date
    var styleTags: StyleTags            // 见下，规划风格
    var status: TripStatus              // draft / planning / confirmed / inProgress / finished
    @Relationship(deleteRule: .cascade) var days: [Day]
    @Relationship(deleteRule: .cascade) var watchItems: [WatchItem]
}

@Model final class Day {
    @Attribute(.unique) var id: UUID
    var index: Int                      // 第几天，0-based
    var date: Date
    var city: String
    var theme: String
    @Relationship(deleteRule: .cascade) var stops: [Stop]
    var trip: Trip?
}

@Model final class Stop {
    @Attribute(.unique) var id: UUID
    var order: Int                      // 当日顺序
    var kind: StopKind                  // attraction/restaurant/lodging/transport
    var plannedStart: Date?
    var plannedDurationMin: Int?
    var budgetCents: Int?
    @Relationship var place: Place?     // 引用，不级联删（Place 可跨 Trip 复用）
    @Relationship var watchItem: WatchItem?   // 可选：该 Stop 关联的盯盘标的（如门票）
    var checkIn: CheckIn?               // 核心功能3 回填
    var day: Day?
}

// ── 攻略域 ─────────────────────────────────────────────
@Model final class Place {              // POI：跨 Trip 复用的规范地点
    @Attribute(.unique) var id: UUID
    var name: String
    var category: String
    var lat: Double
    var lng: Double
    var sourceRefs: [SourceRef]         // 来源（哪个平台、外部 id、deep-link）
    @Relationship(deleteRule: .cascade) var guides: [GuideCard]
}

@Model final class GuideCard {          // 攻略搜集 skill 的产物，挂 Place
    @Attribute(.unique) var id: UUID
    var tips: String
    var bestTime: String?
    var mustTry: [String]
    var trustScore: Double              // 0–1，端侧模型评
    var isVerified: Bool
    var styleMatch: Double              // 与本 Trip 风格匹配度
    var source: SourceRef
    var place: Place?
}

// ── 盯盘域 ─────────────────────────────────────────────
@Model final class WatchItem {          // 盯盘对象：一等实体（跨 Trip 标的不属于单一 Stop）
    @Attribute(.unique) var id: UUID
    var kind: WatchKind                 // flight/train/coach/carRental/lodging/ticket
    var title: String
    var targetPriceCents: Int?
    var currentPriceCents: Int?
    var deepLink: URL?
    var providerRef: SourceRef          // 哪个平台 + 外部 id（供后端调度拉价）
    var isActive: Bool                  // 是否在盯
    @Relationship(deleteRule: .cascade) var pricePoints: [PricePoint]
    var prediction: Prediction?
    var trip: Trip?
}

@Model final class PricePoint {         // 只追加；后端采集段写入，端侧只读
    var ts: Date
    var priceCents: Int
    var source: String
    var watchItem: WatchItem?
}

@Model final class Prediction {         // 端侧预测段产物（PRD §2.4 护栏）
    var lowCents: Int
    var highCents: Int
    var buyWindowStart: Date
    var buyWindowEnd: Date
    var confidence: Confidence          // low/medium/high
    var generatedAt: Date
    var disclaimer: String              // 强制免责文案
    var watchItem: WatchItem?
}

// ── 记忆镜像（只读投影，供「我的偏好」UI；真相是文件，见 §4）─────
@Model final class PreferenceMirror { var line: String; var updatedAt: Date }
```

值类型（`StyleTags`、`SourceRef`、`CheckIn`、各 enum）用 `Codable` struct/enum，随实体内联存储。

**索引**：`PricePoint(watchItem, ts)`、`GuideCard.place`、`Stop(day, order)` 建索引——盯盘图表与行程渲染是热路径。

**审计旁路**：每次工具写库，同时 append 一行到 `audit/*.jsonl`（见 ADR-0001）。这就是 PRD 说的「数据文件」，用于 demo、diff、灾难重建库。

---

## 2. Agent 框架（Swift 薄壳压 MNN）

四个组件，全在端侧。详见 ADR-0004。

```swift
protocol LLMEngine {                    // MNN-LLM 的 Swift 封装
    func generate(_ prompt: Prompt, mode: ThinkMode, tools: [ToolSpec]) -> LLMResponse
}

final class SkillRunner {               // 跑 skill：深研=工作流，快速=受限 ReAct
    func run(_ skill: Skill, _ input: SkillInput) async throws -> SkillOutput
}

final class ToolRouter {                // 解析 Hermes <tool_call> JSON，分发到三桶
    func execute(_ call: ToolCall) async throws -> ToolResult
}

final class ContextBuilder {            // 组 system prompt：注入 bounded 记忆 frozen block
    func build(for skill: Skill, trip: Trip?) -> Prompt
}

enum ModeSelector { static func mode(for skill: Skill) -> ThinkMode }  // 思考/非思考
```

**Skill 是声明式 bundle**：

```swift
struct Skill {
    let id: String                      // "guide-collect" / "watch-predict" / "quick-assist" / "reflect"
    let mode: ThinkMode                 // .thinking / .nonThinking
    let allowedTools: [String]          // 限定本 skill 能调的工具子集
    let controlFlow: ControlFlow        // .workflow(steps) | .boundedReAct(maxSteps)
    let outputSchema: JSONSchema
    let systemPromptTemplate: String
}
```

---

## 3. 工具目录

三桶。深研工作流里由 Swift 直接调；快速模式由模型经 `<tool_call>` 调（仅 `allowedTools` 子集）。

| 桶 | 工具 | 签名（要点） | 落点 |
|---|---|---|---|
| **数据** | `searchGuide` | `(query, domain) -> [RawGuide]` | →proxy→官方 API |
| | `fetchPlaceDetails` | `(placeRef) -> RawPlace` | →proxy |
| | `getPriceHistory` | `(watchItemId) -> [PricePoint]` | 本地库（后端已同步） |
| | `getQuote` | `(watchItemId) -> Quote` | →proxy（实时报价） |
| | `getDeepLink` | `(watchItemId) -> URL` | →proxy |
| **本地写** | `upsertPlace` / `upsertStop` | upsert 进 SwiftData | 本地库 |
| | `writeGuideCard` | 校验+写 GuideCard | 本地库 |
| | `createWatchItem` | 建标的并向后端注册调度 | 本地库 + 后端 |
| | `writePrediction` | 写 Prediction（强制护栏字段） | 本地库 |
| | `recordPlanDiff` / `recordCheckIn` | 写历史层（FTS5） | 本地库 |
| **记忆** | `memory` | `(action: add/replace/remove, target: user/agent, text, old_text?)` | 文件 §4 |
| | `search_history` | `(query) -> [HistoryHit]` | SQLite FTS5 |
| | `recall` | `(query) -> [MemoryHit]` | 文件 + FTS5 |

**工具校验在 ToolRouter 层**：schema 不合即让模型重试（4B 关键护栏）。

---

## 4. 记忆子系统（详见 ADR-0003）

文件真相 + DB 镜像/历史。

```
App 沙盒/Documents/
├── memory/
│   ├── preference.§      # 偏好画像（≈Hermes USER.md），bounded ~500 tok，§ 分隔
│   └── agent-notes.§     # Agent 笔记（≈Hermes MEMORY.md），bounded ~800 tok
└── audit/
    └── 2026-06-*.jsonl   # 工具写入审计 + 数据文件
```

- **写**：`memory(add/replace/remove)`；超上限触发 consolidation（合并近似 §）。
- **历史层**：plan diff / 采纳记录 / 打卡 diff 进 SwiftData，建 **FTS5** 虚表，`search_history` 全文检索。
- **注入**：`ContextBuilder` 在规划会话开始，把两份 `.§` 作 frozen block 拼进 system prompt；混合线性注意力撑长上下文（PRD §5.3）。
- **reflect skill**：Trip 收尾触发，读历史层 → 调 memory 工具固化经验。

---

## 5. 攻略搜集 skill（深研 / 思考）

`controlFlow = .workflow`，Swift 拥有控制流，模型只在节点。

```
入口：CreateScreen「生成行程」→ 组 PlanningRequest
      { origin, destinations[], waypoints[], styleTags, freeText, memorySnapshot }

for domain in [restaurant, lodging, attraction]:
    for round in 1...maxRounds:                 # 有界
        q     = model.formulateQuery(domain, ctx)        # 模型
        raw   = tool.searchGuide(q, domain)              # →proxy→官方API
        cards = model.extractTrustScoreStyleMatch(raw)   # 模型：抽取+评可信度+风格匹配
        tool.writeGuideCard(cards); tool.upsertPlace(...)
        if coverageEnough(domain): break

# 行程编排
stops = pathSolver.optimize(places, waypoints)           # 确定性求解器
stops = model.breakTies(stops)                           # 模型只裁决并列
tool.upsertStop(stops...) ; tool.writeTrip/Day(...)
```

产出：整棵 `Trip→Day→Stop→Place→GuideCard` 进库 + 审计 JSONL。深研慢但前台「AI 正在规划」可等（PRD §5.1），配进度 UI；后端可并行预拉候选数据给工具提速。

---

## 6. 定时盯盘 skill（两段）

**采集段（云端 cron + ProviderAdapter + 可选云端模型）**

```
每 N 小时，对每个 MonitorJob：
  result = providerAdapter.fetch(job)           # 持 key / 调 FlyAI 等官方 skill
  写 PricePoint / AvailabilityPoint
  if 规则命中或云端模型判断需提醒：APNs 推送 + 标记 PriceEvent / AvailabilityEvent
端侧打开/前台时经 Sync API 拉增量到 SwiftData
```

**预测段（端侧，思考）**

```
app 打开或同步后：
  series = tool.getPriceHistory(watchItemId)
  pred   = model.predict(series)                # 输出区间+买入时段+置信度
  tool.writePrediction(pred)                    # ToolRouter 强制 §2.4 护栏：
                                                #   必须区间+置信度+免责；
                                                #   禁「稳赚/必降/保证最低价」（拒绝则重试）
```

**WatchPlan 生成**：用户显式开启盯盘后，端侧 MNN 从 Trip 和用户选择的 WatchCategory 拆出 WatchItem，生成结构化 WatchPlan 和 `盯盘计划.md`，再按 WatchItem 向云端注册 MonitorJob。

---

## 7. 后端（详见 ADR-0005）

| 端点/任务 | 职责 |
|---|---|
| `Scheduler` (cron) | 周期触发 MonitorJob |
| `ProviderAdapter` | 持官方 key，翻译 Freego ToolManifest 到 FlyAI/Fliggy 等官方 skill/API |
| `WatchData Writer` | 采集 PricePoint / AvailabilityPoint，并 append WatchDataFile |
| `NotificationPolicy` | 规则优先，云端模型处理边界事件 |
| `APNs` | 价格 / 可订性事件推送 |
| `Sync API` | 端侧拉 WatchData 增量 |

云端允许在盯盘通知边界判断中使用模型；端侧 MNN 仍负责 WatchPlan 拆解、ForecastEngine 解释与用户可见的决策建议。

---

## 8. MNN / Qwen 部署

| 项 | 方案 |
|---|---|
| 模型 | Qwen3.5-4B，HQQ 4-bit（~2.59GB） |
| 运行时 | MNN-LLM，iOS，CPU + Metal；`MNN_BUILD_MINI` 降包体 |
| 加速 | **SME2**（A17 Pro+；17 Pro Max 满足）→ Prefill 翻倍/Decode +20–30%；非 SME2 机型回退 i8mm |
| 双模 | 一模型，思考(深研)/非思考(快速) 切 sampler + system prompt |
| 分发 | 首启按机型档位**按需下载**（4B/2B/0.8B，PRD §6.5），不打进二进制 |
| 上下文 | bounded 记忆(~1.3k tok)作 frozen block 注入；混合线性注意力撑长上下文 |
| 导出 | `transformers/llm/export` 转 MNN 格式 |

---

## 9. UI 接线（现有皮怎么连）

- `CreateScreen`（`FreegoPrototypeApp.swift:1693`）：加「生成行程」动作 → 组 `PlanningRequest`（用现有 chips：节奏/主题/交通/住宿/人数/预算 + 路线卡 + 自由文本）→ 跑攻略搜集 skill。
- `TripNowRoutePlayer` / `TripAlbumOverlay`：数据源从 `TripNowMock.kansai` 切到 `@Query` 出来的 `Trip`，presentation 结构由实体投影。
- 盯盘页：读 `WatchItem.pricePoints` 画曲线 + `Prediction`（带护栏文案）。
- 「我的偏好」：读 `PreferenceMirror`（或直接读 `preference.§` 按行渲染成 chip）。

---

## 10. 待定 TODO（实现期再定，非架构分叉）

- `PlanningRequest` 精确 schema + `CreateScreen`「生成行程」入口（现无触发）
- GuideCard **可信度加权算法**（PRD §11 标的 🟡：推荐数+可信度+风格匹配+顺路度）
- WatchItem 从 Stops/交通段**抽取规则**
- 模型首启**下载 CDN + 档位检测**；**Sync 协议**细节
- §2.4 预测**护栏文案**定稿
- consolidation 策略（记忆超上限时怎么合并）
```
