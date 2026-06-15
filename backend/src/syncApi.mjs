/**
 * Sync endpoint logic, transport-free so it is unit-testable. The HTTP server
 * (server.mjs) adapts requests into this. The phone pulls deltas since its cursor.
 */
export function handleSyncRequest({ syncStore }, query) {
  const cursor = Number.parseInt(query?.cursor ?? '0', 10);
  const safeCursor = Number.isFinite(cursor) && cursor >= 0 ? cursor : 0;
  const delta = syncStore.getDelta(safeCursor);
  return { status: 200, body: delta };
}
