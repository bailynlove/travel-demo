# 0009 — 预订结果必须由用户显式确认

- 状态：Accepted
- 日期：2026-06-21
- 相关：[[0006]] 云端 ForecastEngine 承担盯盘价格预测；[[0008]] 盯盘总价只展示可核验快照；[[0010]] 预订后观察必须显式开启且弱提醒

OfficialChannelAction / deep link 点击只表示用户去官方渠道查看，不等于已预订，也不能自动产生 GuidanceOutcome。只有用户点击「我已预订」并确认 Provider、ConcreteOffer 与 ActualBookedPrice 后，Freego 才记录 BookingConfirmation、停止对应 MonitorJob，并把 GuidanceOutcome 写入历史层用于偏好与预测评估。这样牺牲了一点自动归因便利，但避免把误触、比价查看或平台外成交误当成建议采纳，也减少订单隐私和平台授权风险。
