# CONTEXT — Freego 领域词汇表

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
- **Guide Result（攻略结果）** — 搜索返回的路线建议、攻略策略或背景信息。它可用于 Item Plan 选择和 Final Prose 说明，但默认不能直接成为 Stop；若其中包含明确地点，应先拆解或补搜为可落地项目。
- **采纳攻略资料** — 规划 Agent Loop 中被最终专辑采用的搜索资料；会沉淀为 Place / GuideCard 供后续 Trip 复用。未被采用的搜索候选不进入长期数据层。
- **完整专辑提交** — 结构化专辑生成 Skill 输出的专辑草稿经 Swift 构建为 TravelPlanAlbum 并通过校验后，Trip 与采纳攻略资料一起进入正式数据层；终止或失败不会保存半成品。

## 盯盘域 (Watch)

- **WatchPlan（盯盘计划）** — 从一个需要盯盘的 Trip 中抽取出的监控意图集合，描述要盯的 WatchItem、日期范围、平台偏好、频率与提醒口径。一个 WatchPlan 只归属一个 Trip，但可以包含多个 WatchItem；结构化 WatchPlan 是执行契约；`盯盘计划.md` 是给本地 LLM 与人类检查的可读导出，不是唯一真相源，也不等同于 PricePoint 时间序列。
- **WatchSetupStatus（盯盘流程状态）** — Trip 之外的一条盯盘流程状态线，表示用户是否已显式开启盯盘、是否需要生成 WatchPlan、是否已进入监控、暂停或结束。不要混入 TripStatus；用户可以只生成旅行计划而不启用盯盘。
- **Provider（平台来源）** — 可被盯盘工具查询的授权价格来源，例如已接入官方开放平台或联盟 API 的 OTA / 票务 / 本地生活平台。平台来源池应可扩展，但运行时只启用已拿到 API 或授权的数据源；避免把任意未授权爬取来源称作 Provider。
- **ProviderQuota（平台额度）** — Provider 对接口频率、日调用量、重试和并发的限制。高频盯盘只是用户可选的上限意图；实际调度必须受 ProviderQuota 约束，必要时降频、错峰或退避。
- **ProviderAdapter（平台适配器）** — 云端把 Freego 内部 ToolManifest 参数翻译为某个 Provider 官方 API / skill 调用、再把返回结果归一化为 PricePoint、ProviderResult 与 deep link 的适配层。FlyAI/Fliggy 可作为 P0 第一个 ProviderAdapter；本地模型不直接依赖 FlyAI 的工具名或参数名。
- **WatchCategory（盯盘类别）** — 用户在 App 中选择的盯盘大类，如交通、住宿、门票。本地模型把 WatchCategory 与 Trip 内容拆解为具体 WatchItem；工具执行时不直接盯模糊类别。P0 覆盖交通、住宿与门票。
- **WatchItem（盯盘对象）** — 一个可定价或可预约的预订标的（机票 / 住宿 / 门票 / 租车 / 火车…），带目标价、当前价、预约/开售信息、下单或预约 deep link、置信度；关联 Trip，可选关联 Stop。
  - 关键：跨 Trip 的标的（如往返机票、整段住宿）**不属于任何单一 Stop**，所以 WatchItem 是一等实体，不是 Stop 的字段。
  - 避免用 WatchItem 指整段旅行。去杭州的机票、杭州酒店、西湖门票分别是 WatchItem；「杭州旅行的盯盘集合」是 WatchPlan。
- **跨城交通候选（Intercity Transport Candidate）** — 起点与目的地不同时形成的可订交通候选，如机票、火车、长途车或租车；它应进入盯盘候选或交通段候选，但不要求每天作为 Stop 出现。城市内地铁、步行、打车等移动建议通常属于说明或 note，不强制成为 Stop。
- **MonitorJob（监控任务）** — 云端为单个 WatchItem 创建的定时采集任务，归属某个 WatchPlan。MonitorJob 持有实际调度频率、平台来源、日期窗口、退避状态与通知策略；一个 WatchPlan 可包含多个 MonitorJob。默认到 WatchItem 的出行/入住/游玩日期结束自动停止；用户手动暂停/结束或标记已下单也会停止对应任务。
- **ManualPriceRefresh（手动价格刷新）** — 用户在盯盘界面主动触发的一次当前最低价拉取，用于获得即时价格。它不同于 MonitorJob 的周期增量；详情页默认刷新当前 WatchItem，总览页可触发整个 WatchPlan 的逐项刷新；触发后刷新入口进入冷却倒计时，例如 60 秒内不可重复触发，以保护平台额度。
- **ReservationWindow（预约窗口）** — 门票或预约项目的可预约/开售时间范围，包含何时开放预约、可预约日期、售卖渠道与 deep link。不要把某景点的固定提前天数硬编码为领域规则；它应来自 Provider 或官方渠道。
- **DemandLevel（火爆程度）** — 对门票或预约项目紧张程度的分级表达，例如低/中/高/极高。可由库存、余票、售罄速度、历史抢票难度或平台信号综合得到，用于提醒策略与用户建议。
- **PricePoint（价格点）** — WatchItem 在某一时刻的价格快照（时间戳、价格、来源、采集方式）。**只追加**，累积成时间序列。定时采集与 ManualPriceRefresh 都会产生 PricePoint，但必须标记采集方式，如 `scheduled` 或 `manualRefresh`，避免后续趋势分析误判采样频率。
- **PriceTrend（价格走势）** — 由单个 WatchItem 的 PricePoint 序列形成的可视化趋势，通常以折线图展示历史价格、当前最低价与预测区间。Trip 总览可展示多个 WatchItem 的小趋势与建议摘要，但不要把不同品类价格混成一条总价曲线；PriceTrend 是展示概念，不是新的真相源。
- **AvailabilityPoint（可订性点）** — WatchItem 在某一时刻的预约/库存快照，记录开售时间、售卖状态、可预约日期、剩余库存、DemandLevel 与 booking channel。门票或预约项目若价格固定，也主要通过 AvailabilityPoint 盯盘；若价格也波动，则同时产生 PricePoint。
- **AvailabilityEvent（可订性事件）** — 一次值得记录或提醒的预约/库存变化，例如开售前提醒、状态变为可预约、无票变有票、热门日期释放、余量降低或 DemandLevel 升高。
- **PriceDataAvailability（价格数据可用性）** — 描述某个 WatchItem 当前可拿到的数据深度，例如有历史价格序列、只有当前报价、来源暂不可用或被平台额度限制。历史不足时 Prediction 必须降低置信度并说明原因。
- **WatchDataFile（盯盘数据文件）** — 云端结构化盯盘存储的 append-only 导出/同步产物，记录 PricePoint、AvailabilityPoint、PriceEvent、AvailabilityEvent 与通知判断结果。云端结构化存储是真相源；文件用于审计、增量同步和给本地模型读取，不承担唯一数据库职责。避免继续称作 PriceDataFile，除非只讨论旧称。
- **PriceEvent（价格事件）** — 一次值得被系统记录或提醒的价格变化，例如触达目标价、显著降价或快速上涨。是否通知用户由盯盘策略决定；预约与库存变化使用 AvailabilityEvent。
- **NotificationPolicy（提醒策略）** — 判断 PriceEvent 是否通知用户的规则集合。确定性事件优先由规则直接处理；只有小幅波动、连续趋势、临近出行等边界情况才交给云端模型结合 WatchPlan 判断。
- **Prediction（价格预测）** — 针对某 WatchItem 的未来价格**区间**（下界 / 上界）、**建议下单时间段**、**置信度**。端侧推理产物；按 PRD §2.4 必须区间 + 置信度 + 免责，禁止单点「神预测」与诱导措辞。
- **ForecastEngine（预测引擎）** — 可替换的价格趋势预测组件，读取 PricePoint 时间序列并产出 Prediction 所需的区间、分位数或趋势信号。产品不绑定单一模型；默认组合是专用时间序列预测、规则回退，以及本地/云端 LLM 解释。
- **PredictionRefresh（预测刷新）** — 本地模型对 WatchItem 的 Prediction 重新计算过程。默认只对有新 PricePoint / AvailabilityPoint 的 WatchItem 和用户当前查看项重算；总览页展示上次预测与新增数据摘要，避免每次打开 App 都全量重算。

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
- **定时盯盘 skill** — 两段式：端侧模型先把 WatchPlan 拆解为可执行的监控参数；云端按参数周期性采集 PricePoint，并判断 PriceEvent 是否需要通知；端侧模型在 App 打开或手动更新时读取价格序列产出 Prediction。对应 PRD §2 / §5。
- **ToolManifest（工具清单）** — 本地模型可调用工具的机器可读契约，定义工具名、参数、枚举、必填项与返回结构。可用 tools 介绍应由 ToolManifest 对应生成或维护，给本地模型与人类阅读。
- **快速模式** — 默认的规划 Agent 模式；会使用 Qwen 思考能力，把生成规划页面的信息整理成任务，经过搜索、攻略正文、结构化专辑生成等有界步骤产出 Trip。名称保留“快速”是产品入口语言，不表示非思考。
- **快速模式失败态（Fast Planning Failure）** — 快速模式未能满足协议、搜索或最低专辑结构时的终态；只保留对话失败状态与开发者诊断，不保存部分 Trip、部分专辑或草稿专辑。若未来需要草稿，应定义独立的 Draft Trip 生命周期。
- **深度搜索模式** — 暂时隐藏的增强规划模式；用于后续更长链路、更高等待容忍度的攻略搜集和对比优化。_Avoid_: 深度研究模式。
- **规划 Agent Loop** — 快速模式里的有界规划流程，由 Swift 拥有控制流，按固定步骤调用模型、搜索 skill 和专辑构建工具。自由探索式 agent loop 留给深度搜索模式。
- **快速规划阶段（Fast Planning Stage）** — 快速模式的固定阶段语言：`search_intent` 识别搜索意图，`search_execution` 补全/补搜/重试并执行搜索，`item_plan` 从候选中选择项目计划，`album_build` 由宿主构建并保存专辑，`final_prose` 解释已保存专辑。执行顺序中 `album_build` 先于 `final_prose`，因为已保存专辑是最终说明的事实来源；展示顺序可先显示最终说明，再显示专辑卡片。日志、测试、开发者诊断与 UI 状态应使用同一组阶段名。_Avoid_: guideSummary、albumGeneration 等旧阶段名。
- **步骤化过程展示（Step Trace Display）** — 旅人助手在生成中或生成后展示的阶段化过程视图，类似“已识别需求 / 任务规划 / 已执行任务”的折叠步骤。普通展示流式显示宿主事件与阶段摘要，如识别完成、正在检索、重试、已找到候选、正在确定项目和已生成专辑；成功结果区先显示最终说明，再显示专辑卡片，步骤化过程默认折叠。失败结果区显示产品化失败文案、可重试入口和停在失败阶段的步骤化过程。不原样展示模型 token、思考过程、JSON 或 tool 参数；开发者模式可展开原始 Search Task、provider 诊断、重试记录与模型协议输出。
- **搜索 Skill Proxy** — 薄后端上的纯数据工具适配层，负责执行 FlyAI 等搜索 skill 并返回结构化搜索结果；不运行 LLM，不负责攻略理解或规划推理。
- **搜索意图（Search Intent）** — 规划 Agent Loop 第一阶段端侧模型输出的轻量检索意图，只包含搜索词与可选类别。Swift 从 PlanningRequest 补齐目的地、天数、limit 与必要类别后形成可执行搜索项。_Avoid_: 让模型直接生成完整 Search Task。
- **搜索项（Search Task）** — 由宿主补全后的可执行搜索请求，含 query、destination、category、limit 等，交给搜索 Skill Proxy 执行。模型不直接调用网络、API key、endpoint 或 flypig CLI。`poi` 类搜索用于地点/餐厅/景点/日落点，`guide` 类搜索用于行程/路线/主题/攻略策略。
- **最低专辑结构（Minimum Album Shape）** — 快速模式生成专辑前必须满足的候选池下限：至少一个住宿候选、每天一到两个餐厅候选，以及每天至少一个非餐饮行程项目。节奏强度只影响非餐饮项目密度：休闲每天至少一个，中等每天至少两个，特种兵每天至少三个；不降低住宿和餐厅底线。若初次搜索不足，宿主应有界补搜；达到补搜上限仍不足时才失败。
- **可执行性约束（Feasibility Constraint）** — 快速模式对安全、开放时间、季节、预约、交通可达性等执行风险的约束。宿主可补充 safety / opening-hours 类搜索；Item Plan 不应选择明显不可执行或高风险项目，Final Prose 只能解释替代安排。若核心主题全部不可执行，快速模式失败并提示换主题。
- **主题相近降级（Theme-adjacent Fallback）** — 当强相关搜索结果不足以满足最低专辑结构时，快速模式可选择同目的地、同风格、可解释的通用项目作为替代。它用于补足结构而不乱填项目；若主题相近降级和有界补搜仍不足，快速模式失败。
- **项目计划（Item Plan）** — 规划 Agent Loop 在搜索结果之后形成的结构化候选选择，按天列出酒店、餐厅、景点、交通等候选项目。项目计划必须优先引用搜索结果的稳定 ID；短名称只作为搜索结果不足时的降级候选，需由宿主二次匹配或补搜后才能进入专辑。它不是完整行程文案，也不是专辑草稿。
- **决策式输出（Decision Prompt Output）** — 快速模式中模型输出的“请确认 / 是否使用 / Plan A / Tool Call 说明”等让用户决策的文本。它是协议违约，不是可展示的中间态；快速模式应失败并隐藏该正文，深度搜索或编辑流程才可以承载多轮确认。
- **专辑构建工具（Album Build Tool）** — 宿主执行的结构化工具，读取 PlanningRequest、搜索结果和项目计划，构建并保存 TravelPlanAlbum 与 Trip。模型可提供 title、subtitle、dayThemes 等表达性字段，但宿主以 PlanningRequest 和最低专辑结构为准修复或覆盖不合格值；selectedResultIds 必须严格来自搜索结果。模型不手写完整 AlbumDraft / TravelPlanAlbum。
- **最终说明（Final Prose）** — 专辑成功构建后，模型基于已保存专辑和项目计划生成的简洁用户可读说明；它不承担结构化数据生成职责，也不得新增专辑中不存在的具体酒店、餐厅、景点或交通项目。可包含通用提醒，但不能形成第二套规划。
- **开发者诊断输出（Developer Diagnostics）** — 开发者模式中可展示的内部失败细节，如失败的 Search Task、category、query、provider stderr 或 retry 过程。普通用户文案只表达产品化失败原因与重试建议，不直接展示后端命令或 provider 原始错误。
