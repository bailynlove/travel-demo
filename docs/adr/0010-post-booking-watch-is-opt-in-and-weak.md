# 0010 — 预订后观察必须显式开启且弱提醒

- 状态：Accepted
- 日期：2026-06-21
- 相关：[[0009]] 预订结果必须由用户显式确认

BookingConfirmation 创建后，普通 MonitorJob 默认停止，Freego 不继续用普通降价提醒刺激用户后悔。只有当 BookingConfirmation 有 FlexibleBookingTerms，且用户显式开启 PostBookingWatch 时，系统才低频观察可退差价或更优可退方案；触发 PostBookingOpportunity 也必须基于可核验 ExactQuote、扣除退改成本后的净收益和仍有效的可退改窗口。这个选择牺牲了一点“省钱提醒”的存在感，但保护用户免受预订后焦虑，也避免把不可退改项目误导成还能优化。
