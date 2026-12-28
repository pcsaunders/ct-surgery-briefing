import { TOPICS, ageDays, finalScore, learn, pickToday } from './rank.mjs';

const DAY = 86400000;
export const MAIN_JOURNALS = { 'Ann Thorac Surg': 'Annals', 'J Thorac Cardiovasc Surg': 'JTCVS', 'Eur J Cardiothorac Surg': 'EJCTS', 'JTCVS Open': 'JTCVS Open' };
export const journalKey = (j = '') => j.replace(/\s*\([^)]*\)/g, '').replace(/\./g, '').trim();

// Joint guidelines are often published in two journals at once; keep the higher-ranked copy.
export function dedupe(items) {
  const best = new Map();
  for (const i of items) {
    const key = i.kind + i.title.toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 90);
    if (!best.has(key) || best.get(key).score < i.score) best.set(key, i);
  }
  return [...best.values()];
}

export async function buildBrief(store, owner, now = Date.now()) {
  const since = new Date(now - 60 * DAY).toISOString().slice(0, 10);
  const [items, feedback, runs] = await Promise.all([store.listItems(since), store.feedback(), store.lastRuns()]);
  const byId = new Map(items.map((i) => [i.id, i]));
  const older = await store.itemsById(feedback.map((f) => f.item_id).filter((id) => !byId.has(id)));
  older.forEach((i) => byId.set(i.id, i));

  const weights = learn(feedback, byId);
  const acts = new Map(feedback.map((f) => [f.item_id, f]));
  const view = (i) => {
    const { excluded, base_score, ai_score, first_seen, ai_at, quiz, ...rest } = i;
    // Only the owner's own view shows what was saved or skipped.
    const f = owner ? acts.get(i.id) : null;
    return { ...rest, authors: i.authors.length > 3 ? [...i.authors.slice(0, 3), 'et al.'] : i.authors, by_ai: !!ai_at, action: f?.action || null, in_vault: !!f?.vaulted_at };
  };
  const live = dedupe(items.filter((i) => !i.excluded && acts.get(i.id)?.action !== 'skip')
    .map((i) => ({ ...i, score: finalScore(i, weights) })));
  const papers = live.filter((i) => i.kind === 'paper');
  const byScore = (a, b) => b.score - a.score;
  const byDate = (a, b) => b.entered.localeCompare(a.entered) || byScore(a, b);
  const strip = (l) => l.map(({ score, ...i }) => view(i));

  const alerts = live.filter((i) => i.alert && ageDays(i.entered, now) <= (i.kind === 'recall' ? 60 : 14)).sort(byDate).slice(0, 6);
  const alertIds = new Set(alerts.map((i) => i.id));
  const today = pickToday(papers.filter((i) => !alertIds.has(i.id)), now);
  const week = papers.filter((i) => ageDays(i.entered, now) <= 7).sort(byScore).slice(0, 12);
  const journals = papers.filter((i) => MAIN_JOURNALS[journalKey(i.journal_abbr)] && ageDays(i.entered, now) <= 30).sort(byDate).slice(0, 120)
    .map((i) => ({ ...i, shelf: MAIN_JOURNALS[journalKey(i.journal_abbr)] }));
  // For the topic filter: the best recent papers in each topic.
  const recent = papers.filter((i) => ageDays(i.entered, now) <= 14).sort(byScore);
  const topics = Object.fromEntries(TOPICS.map((t) => [t, strip(recent.filter((i) => i.topic === t).slice(0, 12))]).filter(([, l]) => l.length));
  const news = live.filter((i) => i.kind === 'news' && ageDays(i.entered, now) <= 10).sort(byDate).slice(0, 30);
  const saved = owner ? feedback.filter((f) => f.action === 'save' && byId.has(f.item_id)).map((f) => view(byId.get(f.item_id))) : [];

  const lastOk = runs.find((r) => r.ok), last = runs[0];
  return {
    owner, today: strip(today), alerts: strip(alerts), week: strip(week), journals: strip(journals), news: strip(news), saved, topics,
    status: {
      updated: lastOk?.finished_at || null,
      stale: !lastOk || now - Date.parse(lastOk.finished_at) > 30 * 3600000,
      failed: !!last && !last.ok,
      ai: last?.ai_status || null,
      // Error text can name internals, so only the owner sees it.
      detail: owner ? last?.error || null : null,
    },
  };
}
