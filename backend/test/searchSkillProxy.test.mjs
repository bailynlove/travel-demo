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

test('configured search provider injects the FlyAI key and fails clearly when no key is configured', async () => {
  const calls = [];
  const provider = createConfiguredSearchProvider({
    env: { FLYAI_API_KEY: 'flyai-secret', FLYAI_SEARCH_ENDPOINT: 'https://flyai.example.test/search' },
    fetchSearch: async ({ endpoint, apiKey, request }) => {
      calls.push({ endpoint, apiKey, request });
      return [{ title: '西湖真实结果', snippet: '飞猪/FlyAI 返回的真实候选。', provider: 'flyai' }];
    }
  });

  const ok = await handleSearchSkillRequest({ provider }, { query: '杭州 西湖', destination: '杭州' });

  assert.equal(ok.status, 200);
  assert.deepEqual(calls, [{
    endpoint: 'https://flyai.example.test/search',
    apiKey: 'flyai-secret',
    request: { query: '杭州 西湖', destination: '杭州', category: 'guide', limit: 5 }
  }]);
  assert.equal(ok.body.llmInference, false);

  const missingKey = await handleSearchSkillRequest({
    provider: createConfiguredSearchProvider({ env: {}, fetchSearch: async () => [] })
  }, { query: '杭州 西湖' });

  assert.equal(missingKey.status, 503);
  assert.equal(missingKey.body.error, 'search_provider_not_configured');
  assert.equal(missingKey.body.llmInference, false);
});

test('normalizes real FlyAI response envelopes with optional commerce fields and provenance', async () => {
  const provider = createConfiguredSearchProvider({
    env: { FLIGGY_API_KEY: 'fliggy-secret' },
    fetchSearch: async () => ({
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
});

test('surfaces invalid provider credentials as a structured configuration error', async () => {
  const auth = new Error('invalid api key');
  auth.status = 401;
  const res = await handleSearchSkillRequest({ provider: async () => { throw auth; } }, { query: '杭州' });

  assert.equal(res.status, 401);
  assert.equal(res.body.error, 'search_provider_auth_failed');
  assert.equal(res.body.llmInference, false);
});
