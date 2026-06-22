import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createConfiguredSearchProvider, handleSearchSkillRequest } from '../src/searchSkillProxy.mjs';

test('normalizes search skill provider results without running LLM inference', async () => {
  const calls = [];
  const provider = async (task) => {
    calls.push(task);
    return [
      {
        id: 'west-lake',
        title: '西湖',
        url: 'https://example.test/west-lake',
        snippet: '杭州经典湖区，适合慢游。',
        source: 'flyai'
      }
    ];
  };

  const res = await handleSearchSkillRequest({ provider }, {
    query: '杭州 西湖 慢游',
    destination: '杭州',
    category: 'poi',
    limit: 3
  });

  assert.equal(res.status, 200);
  assert.equal(calls.length, 1);
  assert.deepEqual(calls[0], {
    query: '杭州 西湖 慢游',
    destination: '杭州',
    category: 'poi',
    limit: 3
  });
  assert.equal(res.body.results.length, 1);
  assert.deepEqual(res.body.results[0], {
    id: 'west-lake',
    title: '西湖',
    url: 'https://example.test/west-lake',
    snippet: '杭州经典湖区，适合慢游。',
    source: 'flyai',
    rawProvenance: {
      provider: 'flyai',
      externalID: 'west-lake'
    }
  });
  assert.equal(res.body.llmInference, false);
});

test('returns structured provider failures for the app to handle', async () => {
  const res = await handleSearchSkillRequest({
    provider: async () => {
      throw new Error('provider timeout');
    }
  }, {
    query: '杭州 美食',
    destination: '杭州',
    category: 'guide'
  });

  assert.equal(res.status, 502);
  assert.equal(res.body.error, 'search_provider_failed');
  assert.equal(res.body.message, 'provider timeout');
  assert.equal(res.body.llmInference, false);
});

test('returns FlyAI CLI diagnostics with provider failures', async () => {
  const provider = createConfiguredSearchProvider({
    env: {},
    runFlyAI: async () => {
      const error = new Error('Command failed: flyai ai-search --query 杭州 两天行程');
      error.exitCode = 2;
      error.stderr = 'missing provider credentials';
      throw error;
    }
  });

  const res = await handleSearchSkillRequest({ provider }, {
    query: '杭州 两天行程',
    destination: '杭州',
    category: 'guide'
  });

  assert.equal(res.status, 502);
  assert.equal(res.body.error, 'search_provider_failed');
  assert.deepEqual(res.body.details, {
    exitCode: 2,
    stderr: 'missing provider credentials',
    command: 'flyai',
    subcommand: 'ai-search',
    category: 'guide',
    query: '杭州 两天行程'
  });
});

test('rejects invalid search requests before provider execution', async () => {
  let called = false;
  const res = await handleSearchSkillRequest({
    provider: async () => {
      called = true;
      return [];
    }
  }, {
    destination: '杭州'
  });

  assert.equal(called, false);
  assert.equal(res.status, 400);
  assert.equal(res.body.error, 'invalid_search_request');
  assert.equal(res.body.llmInference, false);
});

test('configured search provider invokes the FlyAI CLI and fails clearly when CLI is unavailable', async () => {
  const calls = [];
  const provider = createConfiguredSearchProvider({
    env: {},
    runFlyAI: async ({ command, args, request }) => {
      calls.push({ command, args, request });
      return [{ title: '西湖真实结果', snippet: '飞猪/FlyAI 返回的真实候选。', provider: 'flyai' }];
    }
  });

  const ok = await handleSearchSkillRequest({ provider }, { query: '杭州 西湖', destination: '杭州' });

  assert.equal(ok.status, 200);
  assert.deepEqual(calls, [{
    command: 'flyai',
    args: ['ai-search', '--query', '杭州 西湖'],
    request: { query: '杭州 西湖', destination: '杭州', category: 'guide', limit: 5 }
  }]);
  assert.equal(ok.body.llmInference, false);

  const missingCLI = await handleSearchSkillRequest({
    provider: createConfiguredSearchProvider({
      env: {},
      runFlyAI: async () => {
        const error = new Error('spawn flyai ENOENT');
        error.code = 'ENOENT';
        throw error;
      }
    })
  }, { query: '杭州 西湖' });

  assert.equal(missingCLI.status, 503);
  assert.equal(missingCLI.body.error, 'search_provider_not_configured');
  assert.equal(missingCLI.body.llmInference, false);
});

test('routes POI searches to FlyAI search-poi with city and keyword', async () => {
  const calls = [];
  const provider = createConfiguredSearchProvider({
    env: {},
    runFlyAI: async ({ command, args }) => {
      calls.push({ command, args });
      return [];
    }
  });

  const res = await handleSearchSkillRequest({ provider }, {
    query: '杭州 西湖',
    destination: '杭州',
    category: 'poi'
  });

  assert.equal(res.status, 200);
  assert.deepEqual(calls, [{
    command: 'flyai',
    args: ['search-poi', '--city-name', '杭州', '--keyword', '杭州 西湖']
  }]);
});

test('normalizes real FlyAI response envelopes with optional commerce fields and provenance', async () => {
  const provider = createConfiguredSearchProvider({
    env: {},
    runFlyAI: async () => ({
      data: {
        items: [
          {
            itemId: 'fliggy-west-lake-ticket',
            name: '西湖游船票',
            link: 'https://fliggy.example.test/west-lake-ticket',
            summary: '飞猪实时票务候选，适合下午安排。',
            provider: 'fliggy',
            price: { amount: 88, currency: 'CNY' },
            location: { city: '杭州', address: '西湖风景名胜区' },
            rating: 4.7
          }
        ]
      }
    })
  });

  const res = await handleSearchSkillRequest({ provider }, {
    query: '杭州 西湖 游船票',
    destination: '杭州',
    category: 'ticket'
  });

  assert.equal(res.status, 200);
  assert.deepEqual(res.body.results, [{
    id: 'fliggy-west-lake-ticket',
    title: '西湖游船票',
    url: 'https://fliggy.example.test/west-lake-ticket',
    snippet: '飞猪实时票务候选，适合下午安排。',
    source: 'fliggy',
    price: { amount: 88, currency: 'CNY' },
    location: { city: '杭州', address: '西湖风景名胜区' },
    rating: 4.7,
    rawProvenance: {
      provider: 'fliggy',
      externalID: 'fliggy-west-lake-ticket'
    }
  }]);
});

test('normalizes FlyAI POI itemList results', async () => {
  const res = await handleSearchSkillRequest({
    provider: async () => ({
      data: {
        itemList: [
          {
            id: '1874',
            name: '西湖风景名胜区',
            jumpUrl: 'https://a.feizhu.com/02c7uP',
            description: '西湖古称“钱塘湖”，适合慢游。',
            address: '浙江省杭州市西湖区龙井路1号',
            category: '山湖田园',
            latitude: '30.222741',
            longitude: '120.121303'
          }
        ]
      }
    })
  }, {
    query: '西湖',
    destination: '杭州',
    category: 'poi'
  });

  assert.equal(res.status, 200);
  assert.deepEqual(res.body.results, [{
    id: '1874',
    title: '西湖风景名胜区',
    url: 'https://a.feizhu.com/02c7uP',
    snippet: '西湖古称“钱塘湖”，适合慢游。',
    source: 'fliggy',
    location: {
      address: '浙江省杭州市西湖区龙井路1号',
      lat: 30.222741,
      lng: 120.121303
    },
    rawProvenance: {
      provider: 'fliggy',
      externalID: '1874'
    }
  }]);
});

test('normalizes FlyAI keyword itemList info results', async () => {
  const res = await handleSearchSkillRequest({
    provider: async () => ({
      data: {
        itemList: [
          {
            info: {
              jumpUrl: 'https://a.feizhu.com/40qw1w',
              price: null,
              star: '4',
              title: '柏林火车东站 Moxy 酒店'
            }
          }
        ]
      }
    })
  }, {
    query: 'things to do in Tokyo',
    category: 'guide'
  });

  assert.equal(res.status, 200);
  assert.deepEqual(res.body.results, [{
    id: 'result-1',
    title: '柏林火车东站 Moxy 酒店',
    url: 'https://a.feizhu.com/40qw1w',
    snippet: '',
    source: 'fliggy',
    rating: 4,
    rawProvenance: {
      provider: 'fliggy',
      externalID: 'result-1'
    }
  }]);
});

test('normalizes FlyAI MCP text content into search results', async () => {
  const res = await handleSearchSkillRequest({
    provider: async () => ({
      result: {
        content: [
          {
            type: 'text',
            text: '西湖慢游攻略\n清晨从断桥走到苏堤，人少，适合休闲节奏。'
          }
        ]
      }
    })
  }, {
    query: '杭州 西湖 慢游 攻略',
    destination: '杭州',
    category: 'guide'
  });

  assert.equal(res.status, 200);
  assert.deepEqual(res.body.results, [{
    id: 'flyai-text-1',
    title: '西湖慢游攻略',
    snippet: '清晨从断桥走到苏堤，人少，适合休闲节奏。',
    source: 'flyai',
    rawProvenance: {
      provider: 'flyai',
      externalID: 'flyai-text-1'
    }
  }]);
});

test('normalizes FlyAI ai-search data text into a search result', async () => {
  const res = await handleSearchSkillRequest({
    provider: async () => ({
      data: '## 杭州精选景点推荐\n\n**[西湖风景名胜区](https://a.feizhu.com/1UNeJJ)**\n- 亮点：世界文化遗产，免费游览'
    })
  }, {
    query: '杭州 西湖 慢游 攻略',
    destination: '杭州',
    category: 'guide'
  });

  assert.equal(res.status, 200);
  assert.deepEqual(res.body.results, [{
    id: 'flyai-text-1',
    title: '## 杭州精选景点推荐',
    snippet: '**[西湖风景名胜区](https://a.feizhu.com/1UNeJJ)**\n- 亮点：世界文化遗产，免费游览',
    source: 'flyai',
    rawProvenance: {
      provider: 'flyai',
      externalID: 'flyai-text-1'
    }
  }]);
});

test('normalizes FlyAI text content that embeds a JSON result envelope', async () => {
  const res = await handleSearchSkillRequest({
    provider: async () => ({
      content: [
        {
          type: 'text',
          text: '{"items":[{"itemId":"west-lake","name":"西湖","summary":"杭州经典湖区","provider":"fliggy"}]}'
        }
      ]
    })
  }, {
    query: '西湖',
    destination: '杭州',
    category: 'poi'
  });

  assert.equal(res.status, 200);
  assert.equal(res.body.results[0].id, 'west-lake');
  assert.equal(res.body.results[0].title, '西湖');
  assert.equal(res.body.results[0].source, 'fliggy');
});

test('surfaces provider timeout and rate limit as distinct structured errors', async () => {
  const timeout = new Error('request timed out');
  timeout.code = 'ETIMEDOUT';
  const timeoutRes = await handleSearchSkillRequest({ provider: async () => { throw timeout; } }, { query: '杭州' });

  assert.equal(timeoutRes.status, 504);
  assert.equal(timeoutRes.body.error, 'search_provider_timeout');
  assert.equal(timeoutRes.body.llmInference, false);

  const rateLimit = new Error('too many requests');
  rateLimit.status = 429;
  const rateLimitRes = await handleSearchSkillRequest({ provider: async () => { throw rateLimit; } }, { query: '杭州' });

  assert.equal(rateLimitRes.status, 429);
  assert.equal(rateLimitRes.body.error, 'search_provider_rate_limited');
  assert.equal(rateLimitRes.body.llmInference, false);

  const cliRateLimit = new Error('MCP HTTP 429: Rate limit exceeded');
  const cliRateLimitRes = await handleSearchSkillRequest({ provider: async () => { throw cliRateLimit; } }, { query: '杭州' });

  assert.equal(cliRateLimitRes.status, 429);
  assert.equal(cliRateLimitRes.body.error, 'search_provider_rate_limited');
  assert.equal(cliRateLimitRes.body.llmInference, false);
});

test('surfaces invalid provider credentials as a structured configuration error', async () => {
  const auth = new Error('invalid api key');
  auth.status = 401;
  const res = await handleSearchSkillRequest({ provider: async () => { throw auth; } }, { query: '杭州' });

  assert.equal(res.status, 401);
  assert.equal(res.body.error, 'search_provider_auth_failed');
  assert.equal(res.body.llmInference, false);
});

// #122 — release-readiness: the /search response must never echo provider
// credentials back to the iOS app, even when the backend env carries a real
// FlyAI apikey. The key lives in the FlyAI CLI config, not the response body.
test('search response never leaks the FlyAI apikey or credential fields', async () => {
  const secret = 'sk-flyai-super-secret-do-not-leak';
  const provider = createConfiguredSearchProvider({
    env: { FLYAI_CLI_PATH: 'flyai', FLYAI_API_KEY: secret },
    runFlyAI: async ({ env }) => {
      // The provider seam forwards env to the CLI but must not embed the key
      // in any value that could be normalized into the response.
      return [
        {
          id: 'gz-food',
          title: '广州美食漫步',
          snippet: '西关老字号轻食。',
          source: 'fliggy'
        }
      ];
    }
  });

  const res = await handleSearchSkillRequest(
    { provider },
    { query: '广州 美食', destination: '广州', category: 'poi', limit: 3 }
  );

  assert.equal(res.status, 200);
  const body = JSON.stringify(res.body);
  assert.equal(body.includes(secret), false, 'response body must not contain the apikey');
  assert.equal(body.toLowerCase().includes('apikey'), false, 'response body must not contain an apiKey field');
  assert.equal(body.includes('FLYAI_API_KEY'), false, 'response body must not echo the env var name');
});

// Bugfix — a model-produced search task whose query spans multiple lines (the
// model emitted malformed multi-line "思考过程" around the JSON) must not reach
// the FlyAI CLI verbatim. Newlines/control chars in a CLI argument break the
// invocation ("Command failed: flyai ai-search --query …\n"). The proxy
// collapses all whitespace to single spaces so the CLI always gets one line.
test('sanitizes newlines and control chars in the query before invoking the FlyAI CLI', async () => {
  const seenArgs = [];
  const provider = createConfiguredSearchProvider({
    env: { FLYAI_CLI_PATH: 'flyai' },
    runFlyAI: async ({ args }) => {
      seenArgs.push(args);
      return [{ id: 'gz-food', title: '广州美食', snippet: '西关轻食。', source: 'flyai' }];
    }
  });

  const res = await handleSearchSkillRequest(
    { provider },
    {
      query: '2天1夜的杭州西湖周边日落观景点\n及休闲午餐推荐，适合情侣和素食者的行程规划\n',
      destination: '杭州',
      category: 'guide',
      limit: 2
    }
  );

  assert.equal(res.status, 200, 'search must succeed, not fail with providerFailed');
  assert.equal(seenArgs.length, 1);
  for (const arg of seenArgs[0]) {
    assert.equal(arg.includes('\n'), false, `CLI arg must not contain a newline: ${JSON.stringify(arg)}`);
    assert.equal(arg.includes('\r'), false, `CLI arg must not contain a carriage return: ${JSON.stringify(arg)}`);
  }
  // The query arg is the last element for a guide task: ['ai-search', '--query', <query>]
  const queryArg = seenArgs[0][seenArgs[0].length - 1];
  assert.equal(queryArg, '2天1夜的杭州西湖周边日落观景点 及休闲午餐推荐，适合情侣和素食者的行程规划');
});

test('sanitizes newlines in the destination for poi search-poi args', async () => {
  const seenArgs = [];
  const provider = createConfiguredSearchProvider({
    env: { FLYAI_CLI_PATH: 'flyai' },
    runFlyAI: async ({ args }) => {
      seenArgs.push(args);
      return [{ id: 'west-lake', title: '西湖', snippet: '湖区慢游。', source: 'flyai' }];
    }
  });

  const res = await handleSearchSkillRequest(
    { provider },
    { query: '西湖 慢游', destination: '杭\n州', category: 'poi', limit: 3 }
  );

  assert.equal(res.status, 200);
  // poi args: ['search-poi', '--city-name', <destination>, '--keyword', <query>]
  const destinationArg = seenArgs[0][2];
  assert.equal(destinationArg, '杭 州', 'destination newline collapsed to a single space');
  for (const arg of seenArgs[0]) {
    assert.equal(arg.includes('\n'), false);
  }
});
