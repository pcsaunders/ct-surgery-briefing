import { fetchPapers, findNew } from './pubmed.mjs';
import { fetchRecalls } from './fda.mjs';
import { fetchNews } from './news.mjs';
import { assess, MAX_PER_RUN } from './ai.mjs';
import { vaultOn, vaultSync } from './vault.mjs';

const DAY = 86400000;
const isoDay = (t) => new Date(t).toISOString().slice(0, 10);

const live = { papers: async (days) => fetchPapers(await findNew(days)), recalls: fetchRecalls, news: fetchNews, assess };

// Papers are saved before the AI step, and each source fails on its own, so one
// bad key or one outage can't empty the brief again.
export async function runRefresh(store, trigger, src = live, now = Date.now()) {
  const started_at = new Date(now).toISOString();
  const lastOk = (await store.lastRuns()).find((r) => r.ok);
  // After an outage, look back far enough to fill the gap.
  const gap = lastOk ? Math.ceil((now - Date.parse(lastOk.started_at)) / DAY) : 14;
  const days = Math.min(30, Math.max(3, gap + 2));

  const sources = {}, errors = [];
  let added = 0, aiResult = { status: 'not_needed', updates: [] };
  for (const [name, get] of [['pubmed', () => src.papers(days)], ['fda', () => src.recalls()], ['news', () => src.news()]]) {
    try {
      const items = await get();
      const n = await store.addItems(items);
      sources[name] = { ok: true, found: items.length, added: n };
      added += n;
    } catch (e) {
      sources[name] = { ok: false, error: String(e.message || e).slice(0, 200) };
      errors.push(`${name}: ${sources[name].error}`);
    }
  }
  try {
    aiResult = await src.assess(await store.unassessed(isoDay(now - 14 * DAY), 35, MAX_PER_RUN));
    for (const u of aiResult.updates) await store.updateItem(u);
  } catch (e) {
    aiResult = { status: 'failed', error: String(e.message || e).slice(0, 200), updates: [] };
  }
  if (aiResult.error) errors.push(`ai: ${aiResult.error}`);
  // Saves that did not reach the vault earlier get another try.
  if (vaultOn()) {
    try {
      const pending = await store.pendingVault();
      sources.vault = { ok: true, pending: pending.length, sent: pending.length ? (await vaultSync(store, pending, src.vault)).size : 0 };
    } catch (e) {
      sources.vault = { ok: false, error: String(e.message || e).slice(0, 200) };
      errors.push(`vault: ${sources.vault.error}`);
    }
  }

  const run = { started_at, finished_at: new Date().toISOString(), trigger, ok: sources.pubmed.ok, added, ai_status: aiResult.status,
    sources, error: errors.join('; ') || null };
  await store.addRun(run);
  return run;
}
