# 0006 — 云端 ForecastEngine 承担盯盘价格预测

- 状态：Accepted
- 日期：2026-06-20
- 相关：[[0005]] 本地 MNN 编排 + 云端模型协同盯盘；[[0007]] 默认用可比集合最低价走势展示盯盘；[[0008]] 盯盘总价只展示可核验快照；[[0009]] 预订结果必须由用户显式确认

盯盘价格预测由云端 ForecastEngine 承担主路径，端侧 MNN/Qwen 继续负责 WatchPlan 拆解、工具编排、预测解释、页面建议和规则兜底。这样可以使用 Chronos-2、Moirai 2.0、TimesFM 等时间序列 foundation model 处理往年价格、近期 7-14 天走势、库存/余量、出行倒计时、节假日、房型/舱位等协变量，换取更高预测质量；代价是放弃“预测完全端侧运行”的旧边界，并需要在云端维护模型评估、版本管理和不确定性校准。

ForecastEngine 的价格序列输入只能来自通过 PricePointWriteGuard 的 ExactQuote / PricePoint；起价、模糊价、需跳转后确认的价格和无法定位具体项目的 QuoteCandidate 只能作为 PriceDataAvailability 或降级原因影响置信度，不得当作历史价格点参与训练、预测或曲线展示。Provider 历史均价、用户搜索均值和往年同日聚合值必须归为 HistoricalReference，只能作为协变量或展示参考；相似航线 / 商圈 / 季节性等信号归为 ColdStartPrior，只能支撑 ColdStartPrediction。

ForecastEngine 必须读取 WatchItem 的 trendMode：`comparableSetMin` 预测的是同一 ComparableSet 内最低可订精确价，`pinnedOffer` 预测的是用户钉住的单个 ConcreteOffer。两种序列不能混用或不加说明地合并。

ForecastEngine 不直接产出“买/不买”CTA；它输出区间、买入时间段、置信度和理由。端侧 MNN/Qwen 再按 PRD §2.4.1 把它解释为四档 DecisionGuidance，保留帮助型语气和不确定性说明。
