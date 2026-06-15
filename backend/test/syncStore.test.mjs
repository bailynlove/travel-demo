import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createSyncStore } from '../src/syncStore.mjs';

test('getDelta returns points appended after the cursor', () => {
  const store = createSyncStore();
  store.append({ watchItemID: 'flight', priceCents: 43200, timestamp: 't1' });
  store.append({ watchItemID: 'flight', priceCents: 43000, timestamp: 't2' });

  const first = store.getDelta(0);
  assert.equal(first.points.length, 2);
  assert.equal(first.cursor, 2);

  store.append({ watchItemID: 'hotel', priceCents: 186000, timestamp: 't3' });

  const second = store.getDelta(first.cursor);
  assert.equal(second.points.length, 1);
  assert.equal(second.points[0].watchItemID, 'hotel');
  assert.equal(second.cursor, 3);

  assert.equal(store.getDelta(second.cursor).points.length, 0);
});
