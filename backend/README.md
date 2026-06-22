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
- `POST /search` → Search Skill Proxy：把规划 Agent Loop 的结构化搜索任务转成 FlyAI CLI 调用，归一化后返回 `{ llmInference: false, results: [...] }`。**永不跑 LLM**，手机端不持有任何 provider 凭据。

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

## Search Skill Proxy（`POST /search`）

规划 Agent Loop 第一个模型节点只输出结构化搜索任务，手机端把任务 POST 到 `/search`，后端用 FlyAI CLI 执行搜索并归一化。后端是唯一持 provider 凭据的地方；手机端永远不接触 apikey（PRD §2.3 / ADR-0002）。

### 环境变量

| 变量 | 默认 | 说明 |
|---|---|---|
| `FLYAI_CLI_PATH` | `flyai` | FlyAI CLI 可执行文件路径。未安装或不可执行时返回 `503 search_provider_not_configured`，**不会回退 demo 数据**。 |
| `FLYAI_SEARCH_COMMAND` | `auto` | 搜索子命令。`auto` 按 category 选：`poi`+destination → `search-poi --city-name <dst> --keyword <query>`；`guide` → `ai-search --query <query>`；其余 → `keyword-search`。设为具体命令则固定用 `<命令> --query <query>`。 |
| `FLYAI_CLI_TIMEOUT_MS` | `30000` | 单次 CLI 调用超时，超时返回 `504 search_provider_timeout`。 |
| `FLYAI_API_KEY` | — | 正式 key。**只供 FlyAI CLI 自身配置使用（`.flyai/config.json`），不写进仓库、不出现在 `/search` 响应里。** 缺失/无效返回 `401 search_provider_auth_failed`。 |
| `PORT` / `HOST` / `TICK_MS` | `8787` / `0.0.0.0` / `0` | HTTP 监听与采集轮询（`/search` 与轮询无关）。 |

上游 429 / 401·403 / 超时 / 其他错误分别映射为 `search_provider_rate_limited` / `search_provider_auth_failed` / `search_provider_timeout` / `search_provider_failed`，手机端可据此区分「空结果」与「provider 故障」。所有响应都带 `llmInference: false`。

### 配置并启动

```bash
cd backend
npm install
# 正式 key 只放服务端，不写进仓库；FlyAI CLI 读自己的 .flyai/config.json
export FLYAI_API_KEY="你的正式 key"
PORT=8787 TICK_MS=0 npm start
```

### Smoke test（真实飞猪数据端到端）

1. 启动后端（见上）。`curl http://localhost:8787/health` 应返回 `{ "ok": true }`。
2. 直接打 `/search`，确认拿到真实归一化结果（非 demo）：

   ```bash
   curl -X POST http://localhost:8787/search \
     -H 'Content-Type: application/json' \
     -d '{"query":"广州西关美食漫步 老字号轻食","destination":"广州","category":"poi","limit":3}'
   ```

   预期 `200`，`llmInference: false`，`results[*].source` 为 `fliggy`/`flyai`（真实 provider 标记），**不是** `demo`。
3. 未配置 key 时打 `/search`，应返回 `503 search_provider_not_configured`（而非 demo 数据）。
4. iOS 端：快速模式生成一次规划，会话气泡应出现真实搜索驱动的攻略正文与专辑；`StaticSearchSkillProxyClient` 仅用于测试/离线 fixture，默认接线走 `BackendSearchSkillProxyClient`（`FreegoPrototypeApp.swift`）。

### 真实数据 vs demo fixture 的判别（发布清单）

- `createDemoSearchProvider()` **从未在 `server.mjs` 接线**，只在测试里使用。生产路径恒为 `createConfiguredSearchProvider`。
- `/search` 结果的 `source` 字段：真实飞猪数据为 `fliggy`（`jumpUrl`/`url` 含 `feizhu.com`）或 `flyai`；demo fixture 才是 `source: "demo"`。发布前确认线上响应里没有 `source: "demo"`。
- 后端 53 个单测全部用注入的 fake `runFlyAI` / fake provider fixture，**不依赖真实 key**，CI 可在无凭据环境跑通。
- `POST /search uses FlyAI CLI provider and does not fall back to demo data when CLI is unavailable` 锁死「CLI 不可用即报错，不回退 demo」。

### 不泄露 key 的核验

- `/search` 响应只含归一化字段（id/title/url/snippet/source/price/location/rating/rawProvenance），**永不**回传 `apiKey` / `FLYAI_API_KEY`。`search response never leaks the FlyAI apikey` 单测锁死。
- 手机端 `BackendSearchSkillProxyClient` 请求体只含 query/destination/category/limit，`SearchSkillProxyTests` 断言请求体中 `apiKey` 为 nil。
- 发布前可全局搜一遍：`grep -rn "FLYAI_API_KEY\|apiKey" ios-prototype/FreegoPrototype/` 应只在测试/无关处出现，正式 bundle 与日志不得包含。

