# 0003 — Hermes 式两层 bounded 记忆 + FTS5 历史 + reflect

- 状态：Accepted
- 日期：2026-06-06
- 相关：[[0001]] 数据契约、[[0002]] 端侧推理
- 参考：Nous Hermes Agent Memory（https://hermes-agent.nousresearch.com/docs/user-guide/features/memory）

## 背景（约束力）

PRD §4 把「越用越懂你」的个性化反馈闭环定为护城河——需要跨 Trip 的用户记忆：从每次旅行的规划与旅途编辑/决策里提炼经验，帮助下次规划。约束：端侧 4B 上下文宝贵；手机上不宜跑重的向量库。

参考 Nous Hermes Agent 的记忆设计（用户指定）：两层 bounded 主动记忆（`USER.md` + `MEMORY.md`，字符上限，`§` 分隔 freeform，模型用 add/replace/remove 自维护、满了 consolidate）+ 无限 Session Search（SQLite FTS5 全文检索）+ 会话开始 frozen-snapshot 注入。

## 决策

- **偏好画像**（≈Hermes `USER.md`）：bounded、`§` 分隔 freeform，记耐久用户偏好。
- **Agent 笔记**（≈Hermes `MEMORY.md`）：bounded、`§` 分隔 freeform，记规划经验/约定。
- 两者经 `memory(add/replace/remove, target)` 工具维护；字符上限触发 consolidation（即经验提炼的自然机制）。
- **历史层**（≈Session Search）：每个 Trip 的 plan diff、盯盘建议采纳+实际成交价、打卡 diff，进 **SQLite FTS5**，按需 `search_history` 检索。
- **注入**：规划会话开始把两份 bounded 文件作 frozen system-prompt block 注入端侧 Qwen。
- **reflect skill**：Trip 收尾时读历史层 → 调 memory 工具把经验固化进两份文件（Hermes 没有、但 PRD §4 明确要的显式收尾环节）。

## 取舍

**接受**：偏好画像无结构化 frontmatter，UI 只能按行渲染（足够）；bounded 上限需要 consolidate 策略。
**换来**：注入 token 固定且小（端侧友好）；复用根决策已有的 SQLite FTS5、**免向量库**；`§` freeform 比 frontmatter 更适合 4B 自维护。

## 被否方案

- **向量库记忆**：召回更语义，但手机上重、且对小语料收益有限。
- **带 frontmatter 的结构化记忆条目**：UI 好分组，但 4B 维护多字段易出错、偏离 Hermes。
