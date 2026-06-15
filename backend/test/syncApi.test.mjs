import { test } from 'node:test';
import assert from 'node:assert/strict';
import { handleSyncRequest } from '../src/syncApi.mjs';
import { createSyncStore } from '../src/syncStore.mjs';

test('returns delta and cursor for a given query cursor', () => {
  const syncStore = createSyncStore();
  syncStore.append({ watchItemID: 'flight', priceCents: 43000, timestamp: 't1' });
  syncStore.append({ watchItemID: 'hotel', priceCents: 186000, timestamp: 't2' });

  const res = handleSyncRequest({ syncStore }, { cursor: '0' });
  assert.equal(res.status, 200);
  assert.equal(res.body.points.length, 2);
  assert.equal(res.body.cursor, 2);

  const res2 = handleSyncRequest({ syncStore }, { cursor: String(res.body.cursor) });
  assert.equal(res2.body.points.length, 0);
});

test('missing cursor defaults to 0 (full sync)', () => {
  const syncStore = createSyncStore();
  syncStore.append({ watchItemID: 'flight', priceCents: 43000, timestamp: 't1' });
  const res = handleSyncRequest({ syncStore }, {});
  assert.equal(res.body.points.length, 1);
});
