/**
 * APNs push formatting + delivery. The `sender` is injected so the real APNs HTTP/2
 * client (or a fake, in tests) is swappable. No LLM. See ADR-0002.
 */

const yuan = (cents) => `¥${Math.round(cents / 100)}`;

/** @param {{ watchItemID: string, title: string, type: string, deltaCents: number, priceCents: number }} push */
export function formatApnsPayload(push) {
  let body;
  switch (push.type) {
    case 'belowTarget':
      body = `已到目标价 ${yuan(push.priceCents)}，可考虑下单`;
      break;
    case 'drop':
      body = `价格下降 ↓${yuan(Math.abs(push.deltaCents))}，现 ${yuan(push.priceCents)}`;
      break;
    default:
      body = `价格更新：${yuan(push.priceCents)}`;
  }
  return {
    watchItemID: push.watchItemID,
    type: push.type,
    aps: { alert: { title: push.title, body }, sound: 'default' }
  };
}

export function createApnsGateway({ sender }) {
  return {
    async send(push) {
      const payload = formatApnsPayload(push);
      await sender(payload);
      return payload;
    }
  };
}
