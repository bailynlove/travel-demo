/**
 * Provider proxy registry — the ONLY place official keys live (never the phone).
 * `fetchQuote(provider, externalID, key)` is injected so the real HTTP client to
 * 飞猪/去哪儿/美团 open platforms (or a fake) is swappable. See ADR-0002 / PRD §2.3.
 */
const SUPPORTED = ['fliggy', 'qunar', 'meituan'];

export function createProviderRegistry({ keys, fetchQuote }) {
  const make = (provider) => ({
    async getQuote(externalID) {
      const key = keys[provider];
      if (!key) throw new Error(`provider ${provider}: no key configured`);
      return fetchQuote(provider, externalID, key);
    }
  });

  const registry = {};
  for (const provider of SUPPORTED) {
    Object.defineProperty(registry, provider, {
      enumerable: true,
      get() {
        if (!keys[provider]) throw new Error(`provider ${provider}: no key configured`);
        return make(provider);
      }
    });
  }
  return registry;
}

export { SUPPORTED as SUPPORTED_PROVIDERS };
