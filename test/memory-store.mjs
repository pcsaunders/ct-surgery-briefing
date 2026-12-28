// The same interface as lib/store.mjs, held in memory for tests and local use.
export function memoryStore() {
  const items = new Map(), fb = new Map(), runs = [];
  return {
    items, runs,
    async addItems(list) { let n = 0; for (const i of list) if (!items.has(i.id)) { items.set(i.id, { first_seen: new Date().toISOString(), ai_at: null, ai_score: null, ...i }); n++; } return n; },
    async putRecalls(list) { let n = 0; for (const i of list) { if (!items.has(i.id)) n++; items.set(i.id, { first_seen: new Date().toISOString(), ...items.get(i.id), ...i }); } return n; },
    async updateItem({ id, ...rest }) { Object.assign(items.get(id), rest); },
    async listItems(since) { return [...items.values()].filter((i) => i.entered >= since).map(({ abstract, ...i }) => i); },
    async itemsById(ids) { return ids.map((i) => items.get(i)).filter(Boolean); },
    async unassessed(since, min, limit) { return [...items.values()].filter((i) => i.kind === 'paper' && !i.ai_at && !i.excluded && i.entered >= since && i.base_score >= min).sort((a, b) => b.base_score - a.base_score).slice(0, limit); },
    async unassessedJournals(since, names) { return [...items.values()].filter((i) => i.kind === 'paper' && !i.ai_at && !i.excluded && i.abstract && i.entered >= since && names.some((n) => i.journal_abbr.startsWith(n))).sort((a, b) => b.entered.localeCompare(a.entered)); },
    async unquizzed(since, min, limit) { return [...items.values()].filter((i) => i.kind === 'paper' && !i.quiz && i.ai_at && !i.excluded && i.abstract && i.entered >= since && i.ai_score >= min).sort((a, b) => b.ai_score - a.ai_score).slice(0, limit); },
    async feedback() { return [...fb.values()]; },
    async setFeedback(item_id, action) { action ? fb.set(item_id, { ...fb.get(item_id), item_id, action }) : fb.delete(item_id); },
    async vaultItems(ids) { return ids.map((i) => items.get(i)).filter(Boolean); },
    async pendingVault() { return [...fb.values()].filter((f) => f.action === 'save' && !f.vaulted_at && f.item_id.startsWith('pm')).map((f) => f.item_id).slice(0, 20); },
    async markVaulted(ids) { for (const i of ids) if (fb.get(i)?.action === 'save') fb.get(i).vaulted_at = new Date().toISOString(); },
    async addRun(r) { runs.unshift(r); },
    async lastRuns() { return runs.slice(0, 20); },
  };
}
