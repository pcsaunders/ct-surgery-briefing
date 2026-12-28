import { fetchPapers, findNew } from './pubmed.mjs';
import { fetchRecalls } from './fda.mjs';
import { fetchNews } from './news.mjs';
import { assess, hasKey, MAX_JOURNAL_PER_RUN, MAX_PER_RUN } from './ai.mjs';
import { MAX_QUIZ_PER_RUN, writeQuizzes } from './quiz.mjs';
import { MAIN_JOURNALS, journalKey } from './brief.mjs';
import { vaultOn, vaultSync } from './vault.mjs';

const DAY = 86400000;
const isoDay = (t) => new Date(t).toISOString().slice(0, 10);

const live = { papers: async (days) => fetchPapers(await findNew(days)), recalls: fetchRecalls, news: fetchNews, assess, quiz: (papers) => hasKey() ? writeQuizzes(papers) : null };

// Papers are saved before the AI step, and each source fails on its own, so one
// bad key or one outage can't empty the brief again.
export async function runRefresh(store, trigger, src = live, now = Date.now()) {
  const began = Date.now();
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
      const n = await (name === 'fda' ? store.putRecalls(items) : store.addItems(items));
      sources[name] = { ok: true, found: items.length, added: n };
      added += n;
    } catch (e) {
      sources[name] = { ok: false, error: String(e.message || e).slice(0, 200) };
      errors.push(`${name}: ${sources[name].error}`);
    }
  }
  try {
    const top = await store.unassessed(isoDay(now - 14 * DAY), 35, MAX_PER_RUN);
    const picked = new Set(top.map((p) => p.id));
    // The Journals tab shows 30 days of the main journals, so its papers get a
    // summary whatever their rank. Without an abstract there is nothing to summarize.
    const shelf = (await store.unassessedJournals(isoDay(now - 30 * DAY), Object.keys(MAIN_JOURNALS)))
      .filter((p) => MAIN_JOURNALS[journalKey(p.journal_abbr)] && p.abstract && !picked.has(p.id)).slice(0, MAX_JOURNAL_PER_RUN);
    aiResult = await src.assess([...top, ...shelf]);
    for (const u of aiResult.updates) await store.updateItem(u);
  } catch (e) {
    aiResult = { status: 'failed', error: String(e.message || e).slice(0, 200), updates: [] };
  }
  if (aiResult.error) errors.push(`ai: ${aiResult.error}`);
  // Quizzes come last and only with time to spare: the update must finish within five minutes.
  if (src.quiz && Date.now() - began < 150000) {
    try {
      const quizzes = await src.quiz(await store.unquizzed(isoDay(now - 14 * DAY), 40, MAX_QUIZ_PER_RUN));
      if (quizzes) {
        for (const u of quizzes.updates) await store.updateItem(u);
        sources.quiz = { ok: !quizzes.error, papers: quizzes.updates.length, asked: quizzes.asked, kept: quizzes.kept, error: quizzes.error };
      }
    } catch (e) {
      sources.quiz = { ok: false, error: String(e.message || e).slice(0, 200) };
    }
    if (sources.quiz?.error) errors.push(`quiz: ${sources.quiz.error}`);
  }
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
