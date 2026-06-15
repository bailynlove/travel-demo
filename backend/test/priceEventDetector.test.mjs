import { test } from 'node:test';
import assert from 'node:assert/strict';
import { detectPriceEvent } from '../src/priceEventDetector.mjs';

test('belowTarget takes precedence when current reaches target', () => {
  assert.deepEqual(
    detectPriceEvent({ previousCents: 46000, currentCents: 44000, targetCents: 45000 }),
    { type: 'belowTarget', deltaCents: -2000 }
  );
});

test('drop when cheaper than before but still above target', () => {
  assert.deepEqual(
    detectPriceEvent({ previousCents: 46000, currentCents: 45500, targetCents: 40000 }),
    { type: 'drop', deltaCents: -500 }
  );
});

test('rise when more expensive', () => {
  assert.deepEqual(
    detectPriceEvent({ previousCents: 46000, currentCents: 47000, targetCents: 40000 }),
    { type: 'rise', deltaCents: 1000 }
  );
});

test('none when unchanged and above target', () => {
  assert.deepEqual(
    detectPriceEvent({ previousCents: 46000, currentCents: 46000, targetCents: 40000 }),
    { type: 'none', deltaCents: 0 }
  );
});

test('no target still reports drop', () => {
  assert.deepEqual(
    detectPriceEvent({ previousCents: 46000, currentCents: 45000, targetCents: null }),
    { type: 'drop', deltaCents: -1000 }
  );
});
