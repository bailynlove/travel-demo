/**
 * Per-user append-only price store the phone pulls deltas from. Monotonic seq
 * acts as the sync cursor. In production this is a DB; the behaviour is the same.
 */
export function createSyncStore() {
  /** @type {Array<{ seq: number, type: string, data: Record<string, unknown> }>} */
  const records = [];
  let seq = 0;

  return {
    append(point) {
      return this.appendRecord({ type: 'PricePoint', data: point });
    },
    appendRecord(record) {
      seq += 1;
      records.push({ seq, ...record });
      return seq;
    },
    /** Points appended strictly after `sinceSeq`, plus the new cursor. */
    getDelta(sinceSeq) {
      const slice = records.filter((record) => record.seq > sinceSeq);
      const deltaRecords = slice.map(({ seq: _seq, ...rest }) => rest);
      const points = deltaRecords
        .filter((record) => record.type === 'PricePoint')
        .map((record) => record.data);
      return { points, records: deltaRecords, cursor: seq };
    }
  };
}
