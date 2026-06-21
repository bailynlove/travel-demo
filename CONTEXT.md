# CONTEXT — 旅人 (Travelling) 领域词汇表

> 本文件是**词汇表**，只定义领域概念，不含实现细节。实现决策见 `docs/adr/`。
> 由 `/grill-with-docs` 在概念被确认时逐条沉淀。

## 行程域 (Itinerary)

- **Trip（一次旅行）** — 从出发地出发、经若干途径点、抵达一个或多个目的地的完整行程，带风格标签集与日期范围。是规划、盯盘、记忆的顶层聚合根。
- **Day（行程日）** — Trip 中的一个自然日，归属某城市与当日主题。
- **Stop（停留点）** — 某个 Day 内的一次停留，是「景点 / 餐厅 / 住宿 / 交通段」之一；带计划时间、时长、预算与当日排序；引用一个 Place。
  - 避免用「地点」泛指 Stop——「地点」指 Place（见下）。Stop 是「某次旅行某天对某 Place 的一次安排」。
- **Place（POI，地点）** — 一个真实地点的规范条目（名称、坐标、类别、来源引用），独立于任何一次 Trip，可被不同 Trip / Stop 复用。
  - Place 与 Stop 生命周期不同：清水寺这个 Place 长期存在；「关西游第 2 天 09:00 去清水寺」是一个 Stop。

## 攻略域 (Guide)

- **GuideCard（攻略卡）** — 关于某个 **Place** 的攻略内容：贴士、最佳时间、必体验、来源链接、可信度评分、是否已核实。是「攻略搜集 skill」的产物，挂在 Place 上（不挂 Stop，以便跨 Trip 复用）。
- **采纳攻略资料** — 规划 Agent Loop 中被最终专辑采用的搜索资料；会沉淀为 Place / GuideCard 供后续 Trip 复用。未被采用的搜索候选不进入长期数据层。
- **完整专辑提交** — 结构化专辑生成 Skill 输出的专辑草稿经 Swift 构建为 TravelPlanAlbum 并通过校验后，Trip 与采纳攻略资料一起进入正式数据层；终止或失败不会保存半成品。

## 盯盘域 (Watch)

- **WatchItem（盯盘对象）** — 一个可定价的预订标的（机票 / 住宿 / 门票 / 租车 / 火车…），带目标价、当前价、下单 deep link、置信度；关联 Trip，可选关联 Stop。
  - 关键：跨 Trip 的标的（如往返机票、整段住宿）**不属于任何单一 Stop**，所以 WatchItem 是一等实体，不是 Stop 的字段。
- **PricePoint（价格点）** — WatchItem 在某一时刻的价格快照（时间戳、价格、来源）。**只追加**，累积成时间序列。是「定时盯盘 skill」的产物。
- **Prediction（价格预测）** — 针对某 WatchItem 的未来价格**区间**（下界 / 上界）、**建议下单时间段**、**置信度**。端侧推理产物；按 PRD §2.4 必须区间 + 置信度 + 免责，禁止单点「神预测」与诱导措辞。

## 记忆域 (Memory)

> 采用 Nous Hermes Agent 记忆范式：两层 bounded 主动记忆 + 无限可检索历史。

- **Memory（记忆）** — 跨 Trip 的用户记忆，是护城河（PRD §4）。由两层主动记忆 + 一层历史构成。
- **偏好画像（Preference Profile）** — 字符上限、`§` 分隔的 freeform 文本，记录耐久的用户旅行偏好（如 `不吃辣`、`每天步行≤2万步`）。模型自维护（增 / 改 / 删）。等价 Hermes `USER.md`。
- **Agent 笔记（Agent Notes）** — 字符上限、`§` 分隔的 freeform 文本，记录规划经验与约定（如 `关西交通用 ICOCA`）。等价 Hermes `MEMORY.md`。
- **历史层（History / Episodic）** — 无限、可全文检索（FTS5）的原始记录：每个 Trip 的 plan diff、盯盘建议采纳与实际成交价、打卡 diff。等价 Hermes Session Search。
- **plan diff（规划变更）** — 用户把规划里 A 改成 B 的一次记录，是核心反馈信号（PRD §4 场景一）。
- **reflect（经验提炼）** — Trip 结束时读历史层、把经验固化进偏好画像 / Agent 笔记的收尾过程，实现「越用越懂你」。

## 流程与模式 (Process & Modes)

- **攻略搜集 skill** — 出发前的深度研究流程：端侧模型编排检索官方 API、评可信度、按风格匹配，产出 GuideCard 与行程骨架（Trip/Day/Stop/Place）。对应 PRD §5.1。
- **定时盯盘 skill** — 两段式：服务器侧对 WatchItem 周期性采集 PricePoint（无 LLM）+ 端侧模型读序列产出 Prediction。对应 PRD §2 / §5。
- **快速模式** — 默认的规划 Agent 模式；会使用 Qwen 思考能力，把生成规划页面的信息整理成任务，经过搜索、攻略正文、结构化专辑生成等有界步骤产出 Trip。名称保留“快速”是产品入口语言，不表示非思考。
- **深度搜索模式** — 暂时隐藏的增强规划模式；用于后续更长链路、更高等待容忍度的攻略搜集和对比优化。_Avoid_: 深度研究模式。
- **规划 Agent Loop** — 快速模式里的有界规划流程，由 Swift 拥有控制流，按固定步骤调用模型、搜索 skill 和结构化专辑生成 skill。自由探索式 agent loop 留给深度搜索模式。
- **搜索 Skill Proxy** — 薄后端上的纯数据工具适配层，负责执行 FlyAI 等搜索 skill 并返回结构化搜索结果；不运行 LLM，不负责攻略理解或规划推理。
- **搜索项（Search Task）** — 规划 Agent Loop 第一阶段端侧模型输出的结构化搜索任务载荷（含 query、destination、category、limit 等），交给搜索 Skill Proxy 执行。模型只产出搜索项，不直接调用网络、API key、endpoint 或 flypig CLI。`poi` 类搜索用于地点/餐厅/景点/日落点，`guide` 类搜索用于行程/路线/主题/攻略策略。
- **结构化专辑生成 Skill** — 端侧内置的 Prompt Skill，读取 PlanningRequest、攻略正文和采纳攻略资料，要求 Qwen 输出 compact AlbumDraft；Swift 再构建完整 TravelPlanAlbum。草稿 / 专辑 JSON 不作为聊天正文展示，只用于生成专辑卡片和 Trip 数据。
- **攻略正文摘要** — 规划 Agent Loop 中第二次模型调用生成的用户可读攻略内容，展示在旅人助手气泡中；它不同于内部的 AlbumDraft / TravelPlanAlbum 结构化数据。
