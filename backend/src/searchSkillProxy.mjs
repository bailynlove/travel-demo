/**
 * Search Skill Proxy for the thin no-LLM backend. It normalizes provider output
 * from FlyAI-style search skills into the app's planning-loop shape.
 */
export async function handleSearchSkillRequest({ provider }, body) {
  const request = normalizeRequest(body);
  if (!request) {
    return jsonResult(400, {
      error: 'invalid_search_request',
      message: 'query is required',
      llmInference: false
    });
  }

  try {
    const results = await provider(request);
    return jsonResult(200, {
      llmInference: false,
      results: normalizeResults(results)
    });
  } catch (err) {
    if (err instanceof SearchProviderConfigurationError) {
      return jsonResult(503, {
        error: 'search_provider_not_configured',
        message: err.message,
        llmInference: false
      });
    }
    const failure = providerFailureFor(err);
    return jsonResult(failure.status, {
      error: failure.error,
      message: String(err?.message ?? err),
      llmInference: false
    });
  }
}

function providerFailureFor(err) {
  const code = optionalString(err?.code)?.toUpperCase();
  const status = Number(err?.status ?? err?.statusCode);
  if (status === 429) {
    return { status: 429, error: 'search_provider_rate_limited' };
  }
  if (status === 401 || status === 403) {
    return { status, error: 'search_provider_auth_failed' };
  }
  if (code === 'ETIMEDOUT' || code === 'TIMEOUT' || status === 408 || status === 504) {
    return { status: 504, error: 'search_provider_timeout' };
  }
  return { status: 502, error: 'search_provider_failed' };
}

export class SearchProviderConfigurationError extends Error {
  constructor(message) {
    super(message);
    this.name = 'SearchProviderConfigurationError';
  }
}

export function createConfiguredSearchProvider({
  env = process.env,
  fetchSearch = defaultFetchSearch
} = {}) {
  return async (request) => {
    const apiKey = firstEnv(env, ['FLYAI_API_KEY', 'FLIGGY_API_KEY', 'ALIBABA_FLYAI_API_KEY']);
    if (!apiKey) {
      throw new SearchProviderConfigurationError('FlyAI/Fliggy search api key is not configured');
    }
    const endpoint = firstEnv(env, ['FLYAI_SEARCH_ENDPOINT', 'FLIGGY_SEARCH_ENDPOINT'])
      ?? 'https://api.flyai.alibaba.com/v1/skills/travel/search';
    return fetchSearch({ endpoint, apiKey, request });
  };
}

export function createDemoSearchProvider() {
  return async (task) => [
    {
      id: `demo-${slug(task.destination || task.query)}`,
      title: task.destination ? `${task.destination}攻略线索` : task.query,
      url: 'https://example.test/travel-search',
      snippet: `围绕「${task.query}」整理的演示搜索结果。`,
      source: 'demo'
    }
  ];
}

async function defaultFetchSearch({ endpoint, apiKey, request }) {
  const response = await fetch(endpoint, {
    method: 'POST',
    headers: {
      'authorization': `Bearer ${apiKey}`,
      'content-type': 'application/json'
    },
    body: JSON.stringify({
      query: request.query,
      destination: request.destination,
      category: request.category,
      limit: request.limit
    })
  });
  if (!response.ok) {
    const error = new Error(`FlyAI search failed: HTTP ${response.status}`);
    error.status = response.status;
    throw error;
  }
  return response.json();
}

function normalizeRequest(body) {
  const query = String(body?.query ?? '').trim();
  if (!query) return null;
  return {
    query,
    destination: optionalString(body?.destination),
    category: optionalString(body?.category) ?? 'guide',
    limit: clampLimit(body?.limit)
  };
}

function normalizeResults(results) {
  const items = resultItems(results);
  return items.map((item, index) => compactObject({
    id: optionalString(item?.id) ?? optionalString(item?.itemId) ?? optionalString(item?.externalID) ?? `result-${index + 1}`,
    title: optionalString(item?.title) ?? optionalString(item?.name) ?? '未命名结果',
    url: optionalString(item?.url) ?? optionalString(item?.link) ?? optionalString(item?.deepLink),
    snippet: optionalString(item?.snippet) ?? optionalString(item?.summary) ?? optionalString(item?.description) ?? '',
    source: optionalString(item?.source) ?? optionalString(item?.provider) ?? 'unknown',
    price: optionalPlainObject(item?.price),
    location: optionalPlainObject(item?.location),
    rating: optionalNumber(item?.rating),
    rawProvenance: provenanceFor(item, index)
  }));
}

function resultItems(results) {
  if (Array.isArray(results)) return results;
  if (Array.isArray(results?.results)) return results.results;
  if (Array.isArray(results?.items)) return results.items;
  if (Array.isArray(results?.list)) return results.list;
  if (Array.isArray(results?.data?.results)) return results.data.results;
  if (Array.isArray(results?.data?.items)) return results.data.items;
  if (Array.isArray(results?.data?.list)) return results.data.list;
  return [];
}

function provenanceFor(item, index) {
  const provider = optionalString(item?.provider) ?? optionalString(item?.source);
  const externalID = optionalString(item?.externalID) ?? optionalString(item?.itemId) ?? optionalString(item?.id);
  if (!provider && !externalID) return undefined;
  return compactObject({
    provider: provider ?? 'unknown',
    externalID: externalID ?? `result-${index + 1}`
  });
}

function optionalString(value) {
  if (value === undefined || value === null) return undefined;
  const text = String(value).trim();
  return text ? text : undefined;
}

function optionalNumber(value) {
  const number = Number(value);
  return Number.isFinite(number) ? number : undefined;
}

function optionalPlainObject(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return undefined;
  return value;
}

function compactObject(object) {
  return Object.fromEntries(
    Object.entries(object).filter(([, value]) => value !== undefined)
  );
}

function clampLimit(value) {
  const parsed = Number(value ?? 5);
  if (!Number.isFinite(parsed)) return 5;
  return Math.max(1, Math.min(10, Math.trunc(parsed)));
}

function firstEnv(env, names) {
  for (const name of names) {
    const value = optionalString(env?.[name]);
    if (value) return value;
  }
  return undefined;
}

function slug(value) {
  return String(value)
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9\u4e00-\u9fff]+/g, '-')
    .replace(/^-|-$/g, '') || 'search';
}

function jsonResult(status, body) {
  return { status, body };
}
