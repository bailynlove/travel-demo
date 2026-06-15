import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createProviderRegistry } from '../src/providers.mjs';

test('registry exposes fliggy/qunar/meituan and injects the held key', async () => {
  const calls = [];
  const fetchQuote = async (provider, externalID, key) => {
    calls.push({ provider, externalID, key });
    return { priceCents: 43000 };
  };
  const registry = createProviderRegistry({
    keys: { fliggy: 'KEY_F', qunar: 'KEY_Q', meituan: 'KEY_M' },
    fetchQuote
  });

  const quote = await registry.fliggy.getQuote('SHA-KIX');
  assert.equal(quote.priceCents, 43000);
  assert.deepEqual(calls[0], { provider: 'fliggy', externalID: 'SHA-KIX', key: 'KEY_F' });
  assert.ok(registry.qunar && registry.meituan);
});

test('a provider without a configured key is rejected', () => {
  assert.throws(
    () => createProviderRegistry({ keys: { fliggy: 'KEY_F' }, fetchQuote: async () => ({}) }).qunar,
    /no key configured/
  );
});
