import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createProviderRegistry } from '../src/providers.mjs';

test('registry exposes fliggy/qunar/meituan/flyai and injects the held key', async () => {
  const calls = [];
  const fetchQuote = async (provider, externalID, key) => {
    calls.push({ provider, externalID, key });
    return { priceCents: 43000 };
  };
  const registry = createProviderRegistry({
    keys: { fliggy: 'KEY_F', qunar: 'KEY_Q', meituan: 'KEY_M', flyai: 'KEY_A' },
    fetchQuote
  });

  const quote = await registry.fliggy.getQuote('SHA-KIX');
  assert.equal(quote.priceCents, 43000);
  assert.deepEqual(calls[0], { provider: 'fliggy', externalID: 'SHA-KIX', key: 'KEY_F' });
  assert.ok(registry.qunar && registry.meituan && registry.flyai);
});

test('registry passes structured provider refs to real adapters', async () => {
  const calls = [];
  const fetchQuote = async (provider, externalID, key, ref) => {
    calls.push({ provider, externalID, key, ref });
    return { priceCents: 129400 };
  };
  const registry = createProviderRegistry({
    keys: { flyai: 'KEY_A' },
    fetchQuote
  });
  const ref = {
    provider: 'flyai',
    externalID: 'SHA-TYO-20260701',
    kind: 'flight',
    query: { origin: '上海', destination: '东京', depDate: '2026-07-01' }
  };

  await registry.flyai.getQuote(ref);

  assert.deepEqual(calls[0], {
    provider: 'flyai',
    externalID: 'SHA-TYO-20260701',
    key: 'KEY_A',
    ref
  });
});

test('a provider without a configured key is rejected', () => {
  assert.throws(
    () => createProviderRegistry({ keys: { fliggy: 'KEY_F' }, fetchQuote: async () => ({}) }).qunar,
    /no key configured/
  );
});
