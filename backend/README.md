# 旅人 · 薄后端（无 LLM）

实现 ADR-0002：调度 + 官方 API proxy（key 托管）+ 价格采集 + 价格事件检测 + APNs 推送 + 同步。**永不跑 LLM** —— 推理 100% 在手机端 Qwen。

## 运行

```bash
cd backend
PORT=8787 TICK_MS=21600000 node src/server.mjs   # TICK_MS=0 关闭自动轮询
```

端点：
- `GET /health` → `{ ok: true }`
- `POST /tick` → 跑一轮采集段（采集→检测→推送），返回 `{ collected, pushes }`
- `GET /sync?cursor=N` → 返回 cursor 之后的 PricePoint 增量 `{ points, cursor }`（手机按 cursor 拉同步）

## 测试

```bash
npm test        # node --test，零依赖（node:test）
```

17 个单测覆盖纯逻辑：价格事件检测、采集、同步游标、调度集成、APNs 格式化、provider 路由。`server.mjs` 是组合根（集成），由 smoke test 覆盖。

## 模块

| 文件 | 职责 | 测试 |
|---|---|---|
| `priceEventDetector.mjs` | belowTarget / drop / rise / none 判定 + 是否推送 | ✅ |
| `priceCollector.mjs` | 经 proxy 拉报价 → PricePoint | ✅ |
| `syncStore.mjs` | append-only + cursor 增量 | ✅ |
| `scheduler.mjs` | 采集段集成：collect→detect→sync→push | ✅ |
| `apns.mjs` | 推送 payload 格式化 + 注入式发送 | ✅ |
| `providers.mjs` | 飞猪/去哪儿/美团 proxy，**唯一持 key 处** | ✅ |
| `syncApi.mjs` | `/sync` 纯逻辑 | ✅ |
| `server.mjs` | 组合根 + HTTP | smoke |

## 接真 API

把 `providers.createProviderRegistry({ keys, fetchQuote })` 的 `fetchQuote(provider, externalID, key)` 换成对各官方开放平台的真实 HTTP 调用即可；key 只存在于后端环境变量，手机永远看不到（PRD §2.3）。
