import { execFile } from 'node:child_process';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);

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
  const message = String(err?.message ?? err).toLowerCase();
  if (status === 429 || message.includes('429') || message.includes('rate limit')) {
    return { status: 429, error: 'search_provider_rate_limited' };
  }
  if (status === 401 || status === 403 || message.includes('unauthorized') || message.includes('invalid api key') || message.includes('forbidden')) {
    return { status: status === 403 ? 403 : 401, error: 'search_provider_auth_failed' };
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
  runFlyAI = defaultRunFlyAI
} = {}) {
  return async (request) => {
    try {
      return await runFlyAI({
        command: optionalString(env?.FLYAI_CLI_PATH) ?? 'flyai',
        args: flyAIArgsFor(request, env),
        env,
        request
      });
    } catch (err) {
      if (err?.code === 'ENOENT' || /not configured|no api key|missing api key/i.test(String(err?.message ?? err))) {
        throw new SearchProviderConfigurationError('FlyAI CLI is not installed or configured');
      }
      throw err;
    }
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

async function defaultRunFlyAI({ command, args, env }) {
  const { stdout } = await execFileAsync(command, args, {
    env: { ...process.env, ...env },
    timeout: Number(env?.FLYAI_CLI_TIMEOUT_MS ?? 30_000),
    maxBuffer: 1024 * 1024 * 5
  });
  return parseFlyAIJSON(stdout);
}

function flyAIArgsFor(request, env) {
  const searchCommand = optionalString(env?.FLYAI_SEARCH_COMMAND) ?? 'auto';
  if (searchCommand !== 'auto') {
    return [searchCommand, '--query', request.query];
  }
  if (request.category === 'poi' && request.destination) {
    return ['search-poi', '--city-name', request.destination, '--keyword', request.query];
  }
  if (request.category === 'guide') {
    return ['ai-search', '--query', request.query];
  }
  return ['keyword-search', '--query', request.query];
}

function parseFlyAIJSON(stdout) {
  const text = String(stdout ?? '').trim();
  if (!text) return [];
  try {
    return JSON.parse(text);
  } catch {
    const objectStart = text.indexOf('{');
    const objectEnd = text.lastIndexOf('}');
    if (objectStart >= 0 && objectEnd > objectStart) {
      return JSON.parse(text.slice(objectStart, objectEnd + 1));
    }
    const arrayStart = text.indexOf('[');
    const arrayEnd = text.lastIndexOf(']');
    if (arrayStart >= 0 && arrayEnd > arrayStart) {
      return JSON.parse(text.slice(arrayStart, arrayEnd + 1));
    }
    throw new Error('FlyAI CLI did not return JSON');
  }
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
  const contentItems = contentTextItems(results);
  if (contentItems.length > 0) return contentItems;
  return [];
}

function contentTextItems(results) {
  const content = Array.isArray(results?.content)
    ? results.content
    : Array.isArray(results?.result?.content)
      ? results.result.content
      : [];
  return content.flatMap((item, index) => {
    const text = optionalString(item?.text ?? item?.content);
    if (!text) return [];
    const embedded = parseEmbeddedJSON(text);
    if (embedded) {
      const nested = resultItems(embedded);
      if (nested.length > 0) return nested;
    }
    const [titleLine, ...rest] = text.split(/\r?\n/).map((line) => line.trim()).filter(Boolean);
    return [{
      id: `flyai-text-${index + 1}`,
      title: titleLine ?? `FlyAI 搜索结果 ${index + 1}`,
      snippet: rest.join('\n') || titleLine || '',
      source: 'flyai',
      provider: 'flyai'
    }];
  });
}

function parseEmbeddedJSON(text) {
  try {
    return JSON.parse(text);
  } catch {
    const objectStart = text.indexOf('{');
    const objectEnd = text.lastIndexOf('}');
    if (objectStart >= 0 && objectEnd > objectStart) {
      try { return JSON.parse(text.slice(objectStart, objectEnd + 1)); } catch {}
    }
    const arrayStart = text.indexOf('[');
    const arrayEnd = text.lastIndexOf(']');
    if (arrayStart >= 0 && arrayEnd > arrayStart) {
      try { return JSON.parse(text.slice(arrayStart, arrayEnd + 1)); } catch {}
    }
    return undefined;
  }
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
