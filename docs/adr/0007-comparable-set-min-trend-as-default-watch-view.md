# 0007 — 默认用可比集合最低价走势展示盯盘

- 状态：Accepted
- 日期：2026-06-20
- 相关：[[0006]] 云端 ForecastEngine 承担盯盘价格预测

WatchItem 默认绑定一个 ComparableSet，并以 ComparableSetMinTrend 展示同一可比集合内的最低可订精确价走势。每个曲线点必须来自通过 PricePointWriteGuard 的 ExactQuote，并保留当时的 ConcreteOffer 身份，例如具体航班时间/舱位、酒店/房型/入住晚数或门票票种。这样用户默认看到的是“这个方案口径下现在怎么订最合适”，而不是被迫先选定某一家酒店或某一趟航班。

当用户点击「只盯这个」时，WatchItem 切换为 PinnedOfferTrend，只跟踪该 ConcreteOffer 的 PricePoint。代价是 ComparableSetMinTrend 的曲线点可能来自不同 ConcreteOffer，因此 UI 和 ForecastEngine 必须明确口径：默认预测的是集合最低可订精确价，不能伪装成同一具体标的的历史走势；钉住后才预测单个具体可订项。
