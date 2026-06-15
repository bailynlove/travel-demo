/**
 * Per-user append-only price store the phone pulls deltas from. Monotonic seq
 * acts as the sync cursor. In production this is a DB; the behaviour is the same.
 */
export function createSyncStore() {
  /** @type {Array<{ seq: number } & Record<string, unknown>>} */
  const points = [];
  let seq = 0;

  return {
    append(point) {
      seq += 1;
      points.push({ seq, ...point });
      return seq;
    },
    /** Points appended strictly after `sinceSeq`, plus the new cursor. */
    getDelta(sinceSeq) {
      const slice = points.filter((p) => p.seq > sinceSeq).map(({ seq: _seq, ...rest }) => rest);
      return { points: slice, cursor: seq };
    }
  };
}
