// The same interface as lib/heart/store.mjs, held in memory for tests.
export function heartMemory(list = []) {
  const items = new Map(list.map((i) => [i.id, { ai_at: null, ai_score: null, ...i }])), runs = [];
  return {
    items, runs,
    async known(ids) { return new Set(ids.filter((i) => items.has(i))); },
    async addItems(l) { let n = 0; for (const i of l) if (!items.has(i.id)) { items.set(i.id, { ai_at: null, ai_score: null, ...i }); n++; } return n; },
    async putRecalls(l) { let n = 0; for (const i of l) { if (!items.has(i.id)) n++; items.set(i.id, { ...items.get(i.id), ...i }); } return n; },
    async updateItem({ id, ...rest }) { Object.assign(items.get(id), rest); },
    async listItems(since) { return [...items.values()].filter((i) => i.entered >= since).map(({ abstract, ...i }) => i); },
    async unassessed(since) { return [...items.values()].filter((i) => i.kind === 'paper' && !i.ai_at && !i.excluded && i.entered >= since); },
    async addRun(r) { runs.unshift(r); },
    async lastRuns() { return runs.slice(0, 20); },
  };
}
