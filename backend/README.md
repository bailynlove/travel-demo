# Freego · 薄后端（无 LLM）

实现 ADR-0002：调度 + 官方 API proxy（key 托管）+ 价格采集 + 价格事件检测 + APNs 推送 + 同步。**永不跑 LLM** —— 推理 100% 在手机端 Qwen。

## 运行

```bash
cd backend
PORT=8787 TICK_MS=21600000 node src/server.mjs   # TICK_MS=0 关闭自动轮询
```

端点：
- `GET /health` → `{ ok: true }`
- `POST /tick` → 跑一轮采集段（采集→检测→推送），返回 `{ collected, pushes }`
- `POST /watch/refresh-now` → 手动刷新指定 WatchItem 的当前最低价 / 可订状态，写入 `manualRefresh` 记录并返回 `WatchDataBatch`
- `GET /sync?cursor=N` → 返回 cursor 之后的 PricePoint 增量 `{ points, cursor }`（手机按 cursor 拉同步）

## 测试

```bash
npm test        # node --test，零依赖（node:test）
```

32 个单测覆盖纯逻辑：价格事件检测、采集、手动刷新、同步游标、调度集成、APNs 格式化、provider 路由。`server.mjs` 是组合根（集成），由 smoke test 覆盖。

## 模块

| 文件 | 职责 | 测试 |
|---|---|---|
| `priceEventDetector.mjs` | belowTarget / drop / rise / none 判定 + 是否推送 | ✅ |
| `priceCollector.mjs` | 经 proxy 拉报价 → PricePoint | ✅ |
| `syncStore.mjs` | append-only + cursor 增量 | ✅ |
| `scheduler.mjs` | 采集段集成：collect→detect→sync→push | ✅ |
| `refreshNow.mjs` | 手动刷新当前最低价 / 可订状态 → WatchDataFile `manualRefresh` 记录 | ✅ |
| `apns.mjs` | 推送 payload 格式化 + 注入式发送 | ✅ |
| `providers.mjs` | 飞猪/去哪儿/美团 proxy，**唯一持 key 处** | ✅ |
| `syncApi.mjs` | `/sync` 纯逻辑 | ✅ |
| `server.mjs` | 组合根 + HTTP | smoke |

## 接真 API

把 `providers.createProviderRegistry({ keys, fetchQuote })` 的 `fetchQuote(provider, externalID, key)` 换成对各官方开放平台的真实 HTTP 调用即可；key 只存在于后端环境变量，手机永远看不到（PRD §2.3）。

### FlyAI 验证

FlyAI 先作为飞猪侧的快速验证 provider。正式 key 只放服务端环境变量，不写进仓库：

```bash
cd backend
npm install
export FLYAI_API_KEY="你的正式 key"
PROVIDER_MODE=flyai PORT=8787 TICK_MS=0 npm start
curl -X POST http://localhost:8787/tick
curl 'http://localhost:8787/sync?cursor=0'
```

`PROVIDER_MODE=flyai` 会使用内置的上海到东京示例 WatchItem。真实接入时，把 WatchItem 的 `providerRef` 写成结构化查询：

```json
{
  "provider": "flyai",
  "externalID": "SHA-TYO-20260701",
  "kind": "flight",
  "query": {
    "origin": "上海",
    "destination": "东京",
    "depDate": "2026-07-01",
    "sortType": 3
  }
}
```

酒店如果 FlyAI 返回 `¥2xx` 这类模糊价，后端会拒绝写入 PricePoint；只有精确价格才进入盯盘时间序列。
