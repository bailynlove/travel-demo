# 盯盘板块 issue 草稿

> 已发布到 GitHub Issues。AFK issue 使用 `ready-for-agent`，HITL issue 使用 `ready-for-human`。

## Published Issues

- #82 显式开启盯盘并生成 WatchPlan: https://github.com/bailynlove/travel-demo/issues/82
- #83 ToolManifest 驱动 history 模式写入首批 WatchData: https://github.com/bailynlove/travel-demo/issues/83
- #84 FlyAI/Fliggy ProviderAdapter 凭证与真实查询打通: https://github.com/bailynlove/travel-demo/issues/84
- #85 ForecastEngine 生成初始 Prediction 和单项 PriceTrend: https://github.com/bailynlove/travel-demo/issues/85
- #86 monitor 模式注册 MonitorJob 并同步 WatchDataFile 增量: https://github.com/bailynlove/travel-demo/issues/86
- #87 门票预约项目支持 ReservationWindow 和 DemandLevel: https://github.com/bailynlove/travel-demo/issues/87
- #88 NotificationPolicy 推送价格和可订性事件: https://github.com/bailynlove/travel-demo/issues/88
- #89 ManualPriceRefresh 立即刷新当前最低价并冷却 60 秒: https://github.com/bailynlove/travel-demo/issues/89
- #90 MonitorJob 生命周期和建议采纳历史闭环: https://github.com/bailynlove/travel-demo/issues/90

## 1. 显式开启盯盘并生成 WatchPlan

Label: `ready-for-agent`

### What to build

Allow the user to explicitly enable Watch for an existing Trip, choose WatchCategory values such as transportation, lodging, and tickets, and generate a structured WatchPlan plus a readable `盯盘计划.md`. The flow must keep WatchSetupStatus separate from TripStatus and let the user remove individual WatchItem candidates before confirming.

### Acceptance criteria

- [ ] A Trip can remain untracked even after a travel plan album is generated.
- [ ] Enabling Watch creates or updates WatchSetupStatus outside TripStatus.
- [ ] Selected WatchCategory values are decomposed into concrete WatchItem candidates for the Trip.
- [ ] The user can remove WatchItem candidates before confirming the WatchPlan.
- [ ] The confirmed WatchPlan can be exported as readable `盯盘计划.md` without making Markdown the truth source.

### Blocked by

None - can start immediately

## 2. ToolManifest 驱动 history 模式写入首批 WatchData

Label: `ready-for-agent`

### What to build

Create the first end-to-end history mode path from ToolManifest to local WatchData ingestion. The local model-facing tools description should come from the same contract as the executable tool schema, and a history call should return normalized PricePoint, AvailabilityPoint, and PriceDataAvailability for the WatchItems in a WatchPlan.

### Acceptance criteria

- [ ] A machine-readable ToolManifest defines the history tool name, required fields, enums, and return shape.
- [ ] A human/model-readable tools introduction can be generated or maintained from the ToolManifest.
- [ ] A history mode call returns normalized PricePoint and AvailabilityPoint records where available.
- [ ] History responses include PriceDataAvailability, including a clear historical-data-insufficient state.
- [ ] Returned WatchData is written to the local truth source and is visible to the Watch flow.

### Blocked by

- Draft issue 1: 显式开启盯盘并生成 WatchPlan

## 3. FlyAI/Fliggy ProviderAdapter 凭证与真实查询打通

Label: `ready-for-human`

### What to build

Make FlyAI/Fliggy the first ProviderAdapter for Watch. The app and local MNN should continue to speak the Freego ToolManifest, while the cloud adapter translates requests into FlyAI/Fliggy skill or API calls and normalizes the response into the Freego WatchData model.

### Acceptance criteria

- [ ] A human confirms the usable FlyAI/Fliggy credential, API, skill, or MCP access path for this repo.
- [ ] ProviderAdapter translates internal flight, lodging, and ticket parameters into FlyAI/Fliggy requests.
- [ ] ProviderAdapter normalizes returned price, availability, deep link, and booking channel fields.
- [ ] Provider failures produce structured availability or provider-unavailable states rather than breaking the Watch flow.
- [ ] The local model never depends directly on FlyAI tool names or parameter names.

### Blocked by

- Draft issue 2: ToolManifest 驱动 history 模式写入首批 WatchData

## 4. ForecastEngine 生成初始 Prediction 和单项 PriceTrend

Label: `ready-for-agent`

### What to build

Generate the first useful Prediction after history data arrives. ForecastEngine should produce a price range, suggested buy window, confidence, rationale, and required disclaimer, then expose a single-WatchItem PriceTrend that the UI can render as a line chart.

### Acceptance criteria

- [ ] ForecastEngine reads PricePoint sequences for one WatchItem and returns a Prediction with range, buy window, confidence, generated time, and disclaimer.
- [ ] Historical-data-insufficient inputs produce a lower-confidence Prediction with an explicit reason.
- [ ] Prediction output rejects banned claims such as guaranteed lowest price or certain price drops.
- [ ] A single WatchItem PriceTrend can display historical points, current lowest price, and prediction range.
- [ ] Trip-level Watch summary shows per-WatchItem trend summaries without merging different categories into one total-price curve.

### Blocked by

- Draft issue 2: ToolManifest 驱动 history 模式写入首批 WatchData

## 5. monitor 模式注册 MonitorJob 并同步 WatchDataFile 增量

Label: `ready-for-agent`

### What to build

Add the monitor mode path where local MNN produces monitor parameters from the WatchPlan and initial Prediction, cloud creates one MonitorJob per WatchItem, and the app pulls incremental WatchDataFile updates into local storage.

### Acceptance criteria

- [ ] ToolManifest defines monitor mode parameters including Provider, WatchItem, date window, frequency tier, and NotificationPolicy.
- [ ] Cloud creates independent MonitorJobs for WatchItems under the same WatchPlan.
- [ ] MonitorJob applies user-selected frequency tiers of every 12h, every 6h, and every 1h while respecting ProviderQuota.
- [ ] Cloud appends every scheduled refresh as PricePoint and/or AvailabilityPoint, and also appends PriceEvent, AvailabilityEvent, and notification decisions to WatchDataFile or equivalent append-only sync output.
- [ ] App sync pulls WatchData increments and updates local Watch views without full reload.

### Blocked by

- Draft issue 2: ToolManifest 驱动 history 模式写入首批 WatchData

## 6. 门票预约项目支持 ReservationWindow 和 DemandLevel

Label: `ready-for-agent`

### What to build

Support ticket and reservation WatchItems as first-class Watch items, including ReservationWindow, booking channels, sale state, available dates, and DemandLevel. Tickets should use AvailabilityPoint for reservation and inventory state, while still using PricePoint when price changes matter.

### Acceptance criteria

- [ ] Ticket or reservation WatchItems can store ReservationWindow, booking channels, sale state, available dates, and DemandLevel.
- [ ] AvailabilityPoint records reservation and inventory snapshots separately from PricePoint.
- [ ] Fixed-price but high-demand tickets can still be monitored through AvailabilityPoint.
- [ ] Provider-derived reservation windows are shown without hardcoding attraction-specific open-sale rules.
- [ ] Watch UI can show reservation status and booking link for a ticket WatchItem.

### Blocked by

- Draft issue 2: ToolManifest 驱动 history 模式写入首批 WatchData

## 7. NotificationPolicy 推送价格和可订性事件

Label: `ready-for-agent`

### What to build

Implement NotificationPolicy for both price and availability events. Deterministic events should push directly, while boundary events can be sent to the cloud model for judgment using WatchPlan context.

### Acceptance criteria

- [ ] Reaching target price and significant price drops create PriceEvents and eligible notifications.
- [ ] Reservation opening, sold-out to available, popular date release, and DemandLevel escalation create AvailabilityEvents and eligible notifications.
- [ ] Boundary events are passed through a cloud-model judgment path that can return notify or suppress with a reason.
- [ ] Push copy avoids guaranteed-lowest-price or guaranteed-booking claims.
- [ ] Push payloads include the relevant WatchItem and official deep link or booking channel when available.

### Blocked by

- Draft issue 5: monitor 模式注册 MonitorJob 并同步 WatchDataFile 增量
- Draft issue 6: 门票预约项目支持 ReservationWindow 和 DemandLevel

## 8. ManualPriceRefresh 立即刷新当前最低价并冷却 60 秒

Label: `ready-for-agent`

### What to build

Add ManualPriceRefresh so the user can request the current lowest price or latest availability state. The detail screen refreshes the current WatchItem, the summary can refresh the WatchPlan item by item, and refresh actions are rate-limited by a 60-second cooldown.

### Acceptance criteria

- [ ] Detail view refresh fetches only the current WatchItem by default.
- [ ] Summary view can refresh a WatchPlan by refreshing its WatchItems item by item.
- [ ] Refresh button enters a visible 60-second countdown after use.
- [ ] Manual refresh respects ProviderQuota and returns a clear throttled state if not allowed.
- [ ] Manual refresh writes new PricePoint or AvailabilityPoint records with collection method `manualRefresh`.

### Blocked by

- Draft issue 2: ToolManifest 驱动 history 模式写入首批 WatchData
- Draft issue 4: ForecastEngine 生成初始 Prediction 和单项 PriceTrend

## 9. MonitorJob 生命周期和建议采纳历史闭环

Label: `ready-for-agent`

### What to build

Close the Watch loop by stopping MonitorJobs at the right time and recording whether the user acted on a Prediction. MonitorJob should stop automatically at the relevant trip date, and also when the user pauses, ends, or marks a WatchItem as booked.

### Acceptance criteria

- [ ] MonitorJob stops automatically after the WatchItem travel, lodging, or visit date passes.
- [ ] User can pause or end monitoring for an individual WatchItem.
- [ ] Marking a WatchItem as booked stops its MonitorJob.
- [ ] Booking action records whether the user followed a recommendation and the actual transaction price when available.
- [ ] Recommendation adoption and actual price are searchable in the History layer for future reflection.

### Blocked by

- Draft issue 5: monitor 模式注册 MonitorJob 并同步 WatchDataFile 增量
