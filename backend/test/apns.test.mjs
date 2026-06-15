import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createApnsGateway, formatApnsPayload } from '../src/apns.mjs';

test('formats a belowTarget push into an APNs payload', () => {
  const payload = formatApnsPayload({ watchItemID: 'flight', title: '上海 → 大阪', type: 'belowTarget', deltaCents: -2000, priceCents: 43000 });
  assert.equal(payload.watchItemID, 'flight');
  assert.equal(payload.aps.alert.title, '上海 → 大阪');
  assert.match(payload.aps.alert.body, /目标价/);
});

test('drop push body mentions the decrease', () => {
  const payload = formatApnsPayload({ watchItemID: 'flight', title: '上海 → 大阪', type: 'drop', deltaCents: -500, priceCents: 45500 });
  assert.match(payload.aps.alert.body, /↓|降/);
});

test('gateway delegates the formatted payload to the sender', async () => {
  const sent = [];
  const gw = createApnsGateway({ sender: async (p) => { sent.push(p); } });
  const payload = await gw.send({ watchItemID: 'flight', title: '上海 → 大阪', type: 'belowTarget', deltaCents: -2000, priceCents: 43000 });
  assert.equal(sent.length, 1);
  assert.equal(sent[0], payload);
});
