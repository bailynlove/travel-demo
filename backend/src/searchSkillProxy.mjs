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
    return jsonResult(failure.status, compactObject({
      error: failure.error,
      message: String(err?.message ?? err),
      llmInference: false,
      details: providerFailureDetailsFor(err)
    }));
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
    const command = optionalString(env?.FLYAI_CLI_PATH) ?? 'flyai';
    const args = flyAIArgsFor(request, env);
    try {
      return await runFlyAI({
        command,
        args,
        env,
        request
      });
    } catch (err) {
      if (err?.code === 'ENOENT' || /not configured|no api key|missing api key/i.test(String(err?.message ?? err))) {
        throw new SearchProviderConfigurationError('FlyAI CLI is not installed or configured');
      }
      decorateFlyAIError(err, { command, args, request });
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

async function defaultRunFlyAI({ command, args, env, request }) {
  try {
    const { stdout } = await execFileAsync(command, args, {
      env: { ...process.env, ...env },
      timeout: Number(env?.FLYAI_CLI_TIMEOUT_MS ?? 30_000),
      maxBuffer: 1024 * 1024 * 5
    });
    return parseFlyAIJSON(stdout);
  } catch (err) {
    decorateFlyAIError(err, { command, args, request });
    throw err;
  }
}

function decorateFlyAIError(err, { command, args, request }) {
  if (!err || typeof err !== 'object') return;
  err.flyAICommand ??= command;
  err.flyAIArgs ??= args;
  err.flyAISubcommand ??= Array.isArray(args) ? args[0] : undefined;
  err.flyAIRequest ??= request;
  err.flyAIExitCode ??= exitCodeFor(err);
  err.flyAIStderr ??= optionalString(err.stderr);
  err.flyAIStdout ??= optionalString(err.stdout);
}

function providerFailureDetailsFor(err) {
  return compactObject({
    exitCode: err?.flyAIExitCode ?? exitCodeFor(err),
    stderr: optionalString(err?.flyAIStderr) ?? optionalString(err?.stderr),
    stdout: optionalString(err?.flyAIStdout) ?? optionalString(err?.stdout),
    command: optionalString(err?.flyAICommand) ?? commandFromErrorMessage(err),
    subcommand: optionalString(err?.flyAISubcommand),
    category: optionalString(err?.flyAIRequest?.category),
    query: optionalString(err?.flyAIRequest?.query)
  });
}

function exitCodeFor(err) {
  const exitCode = Number(err?.exitCode ?? err?.status ?? err?.code);
  return Number.isInteger(exitCode) ? exitCode : undefined;
}

function commandFromErrorMessage(err) {
  const message = optionalString(err?.message);
  const match = message?.match(/Command failed:\s+(\S+)/);
  return match?.[1];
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
  const query = sanitizeSearchText(String(body?.query ?? ''));
  if (!query) return null;
  return {
    query,
    destination: sanitizeSearchText(optionalString(body?.destination) ?? '') || undefined,
    category: optionalString(body?.category) ?? 'guide',
    limit: clampLimit(body?.limit)
  };
}

/// Collapses all whitespace (including newlines, tabs, and other control chars)
/// in a search query/destination into single spaces, so the FlyAI CLI always
/// receives a single-line argument. The model sometimes emits malformed
/// multi-line "思考过程" around the search-task JSON; an embedded newline in a
/// CLI argument breaks the invocation ("Command failed: flyai … --query …\n").
function sanitizeSearchText(text) {
  // Replace control chars (incl. newlines/tabs) with a space, then collapse
  // all whitespace runs to a single space and trim. Keeps the query content
  // intact but guarantees a single-line CLI argument.
  return String(text ?? '')
    .replace(/[\x00-\x1F\x7F]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function normalizeResults(results) {
  const items = resultItems(results);
  return items.map((rawItem, index) => {
    const item = unwrapResultItem(rawItem);
    return compactObject({
      id: optionalString(item?.id) ?? optionalString(item?.itemId) ?? optionalString(item?.externalID) ?? `result-${index + 1}`,
      title: optionalString(item?.title) ?? optionalString(item?.name) ?? '未命名结果',
      url: optionalString(item?.url) ?? optionalString(item?.link) ?? optionalString(item?.deepLink) ?? optionalString(item?.jumpUrl),
      snippet: optionalString(item?.snippet) ?? optionalString(item?.summary) ?? optionalString(item?.description) ?? '',
      source: sourceFor(item),
      price: priceFor(item),
      location: locationFor(item),
      rating: optionalNumber(item?.rating) ?? optionalNumber(item?.star),
      rawProvenance: provenanceFor(item, index)
    });
  });
}

function resultItems(results) {
  if (Array.isArray(results)) return results;
  if (Array.isArray(results?.results)) return results.results;
  if (Array.isArray(results?.items)) return results.items;
  if (Array.isArray(results?.list)) return results.list;
  if (Array.isArray(results?.data?.results)) return results.data.results;
  if (Array.isArray(results?.data?.items)) return results.data.items;
  if (Array.isArray(results?.data?.itemList)) return results.data.itemList;
  if (Array.isArray(results?.data?.list)) return results.data.list;
  const dataText = optionalString(results?.data);
  if (dataText) return textItems([dataText]);
  const contentItems = contentTextItems(results);
  if (contentItems.length > 0) return contentItems;
  return [];
}

function unwrapResultItem(item) {
  if (item?.info && typeof item.info === 'object' && !Array.isArray(item.info)) {
    return {
      ...item.info,
      id: item.info.id ?? item.id,
      itemId: item.info.itemId ?? item.itemId,
      externalID: item.info.externalID ?? item.externalID,
      source: item.info.source ?? item.source,
      provider: item.info.provider ?? item.provider
    };
  }
  return item;
}

function contentTextItems(results) {
  const content = Array.isArray(results?.content)
    ? results.content
    : Array.isArray(results?.result?.content)
      ? results.result.content
      : [];
  return textItems(content.map((item) => item?.text ?? item?.content));
}

function textItems(textValues) {
  return textValues.flatMap((value, index) => {
    const text = optionalString(value);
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
  const provider = sourceFor(item);
  const externalID = optionalString(item?.externalID) ?? optionalString(item?.itemId) ?? optionalString(item?.id);
  if (!provider && !externalID) return undefined;
  return compactObject({
    provider: provider ?? 'unknown',
    externalID: externalID ?? `result-${index + 1}`
  });
}

function sourceFor(item) {
  return optionalString(item?.source)
    ?? optionalString(item?.provider)
    ?? (String(item?.jumpUrl ?? item?.url ?? '').includes('feizhu.com') ? 'fliggy' : 'unknown');
}

function priceFor(item) {
  const price = optionalPlainObject(item?.price);
  if (price) return price;
  const ticketPrice = optionalString(item?.ticketInfo?.price);
  if (ticketPrice) return compactObject({ display: ticketPrice, amount: priceAmount(ticketPrice), currency: 'CNY' });
  const textPrice = optionalString(item?.price);
  if (textPrice) return compactObject({ display: textPrice, amount: priceAmount(textPrice) });
  return undefined;
}

function locationFor(item) {
  const location = optionalPlainObject(item?.location);
  if (location) return location;
  const address = optionalString(item?.address);
  const lat = optionalNumber(item?.lat) ?? optionalNumber(item?.latitude);
  const lng = optionalNumber(item?.lng) ?? optionalNumber(item?.longitude);
  if (!address && lat === undefined && lng === undefined) return undefined;
  return compactObject({ address, lat, lng });
}

function priceAmount(value) {
  const match = String(value).match(/[0-9]+(?:\.[0-9]+)?/);
  return match ? Number(match[0]) : undefined;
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
