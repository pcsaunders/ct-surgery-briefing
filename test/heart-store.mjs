// The same interface as lib/heart/store.mjs, held in memory for tests.
export function heartMemory(list = []) {
  const items = new Map(list.map((i) => [i.id, { ai_at: null, ai_score: null, ...i }])), runs = [], studies = new Map(), checks = new Map([['studies', '']]);
  return {
    items, runs, studies,
    async known(ids) { return new Set(ids.filter((i) => items.has(i))); },
    async addItems(l) { let n = 0; for (const i of l) if (!items.has(i.id)) { items.set(i.id, { ai_at: null, ai_score: null, ...i }); n++; } return n; },
    async putRecalls(l) { let n = 0; for (const i of l) { if (!items.has(i.id)) n++; items.set(i.id, { ...items.get(i.id), ...i }); } return n; },
    async updateItem({ id, ...rest }) { Object.assign(items.get(id), rest); },
    async listItems(since) { return [...items.values()].filter((i) => i.entered >= since).map(({ abstract, ...i }) => i); },
    async unassessed(since) { return [...items.values()].filter((i) => i.kind === 'paper' && !i.ai_at && !i.excluded && i.entered >= since); },
    async itemsById(ids) { return ids.map((i) => items.get(i)).filter(Boolean).map(({ abstract, ...i }) => i); },
    async unreadById(ids) { return ids.map((i) => items.get(i)).filter((i) => i && !i.ai_at && !i.excluded); },
    async listStudies() { return [...studies.values()]; },
    async addStudies(l) { for (const s of l) if (!studies.has(s.id)) studies.set(s.id, { item_id: null, ...s }); },
    async linkStudy(id, item_id) { studies.get(id).item_id = item_id; },
    async claimCheck(name, before, at) { if (!(checks.get(name) < before)) return false; checks.set(name, at); return true; },
    async addRun(r) { runs.unshift(r); },
    async lastRuns() { return runs.slice(0, 20); },
  };
}
