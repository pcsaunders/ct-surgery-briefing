import { MAIN_JOURNALS, dedupe, journalKey } from './brief.mjs';
import { ageDays, finalScore } from './rank.mjs';

const DAY = 86400000;

// The public feed for the iPhone and iPad app. The app ranks on the device, so this
// is one neutral list: nobody's saves or skips affect it or appear in it.
// It never carries publishers' text (abstracts or their conclusions) or news headlines.
export async function buildAppFeed(store, now = Date.now()) {
  const since = new Date(now - 60 * DAY).toISOString().slice(0, 10);
  const [items, runs] = await Promise.all([store.listItems(since), store.lastRuns()]);
  const live = dedupe(items.filter((i) => !i.excluded && i.kind !== 'news').map((i) => ({ ...i, score: finalScore(i) })));
  const shelf = (i) => MAIN_JOURNALS[journalKey(i.journal_abbr)] || null;
  const papers = live.filter((i) => i.kind === 'paper');
  const recent = papers.filter((i) => ageDays(i.entered, now) <= 14).sort((a, b) => b.score - a.score).slice(0, 200);
  const journals = papers.filter((i) => shelf(i) && ageDays(i.entered, now) <= 30)
    .sort((a, b) => b.entered.localeCompare(a.entered) || b.score - a.score).slice(0, 150);
  const recalls = live.filter((i) => i.kind === 'recall' && ageDays(i.entered, now) <= 60);
  const lastOk = runs.find((r) => r.ok);
  return {
    version: 1,
    updated: lastOk?.finished_at || null,
    items: [...new Map([...recent, ...journals, ...recalls].map((i) => [i.id, i])).values()].map((i) => ({
      id: i.id, kind: i.kind, title: i.title,
      authors: i.authors.length > 3 ? [...i.authors.slice(0, 3), 'et al.'] : i.authors,
      journal: i.kind === 'recall' ? i.journal : i.journal_abbr || i.journal, shelf: i.kind === 'paper' ? shelf(i) : null,
      published: i.pub_date || null, entered: i.entered, topic: i.topic, design: i.design, sample: i.n || null,
      why: i.why || null, summary: i.takeaway || null, limits: i.limits || null, quiz: i.quiz?.length ? i.quiz : null, alert: i.alert || null,
      // FDA notices are government text, so the wording itself can be shown.
      notice: i.kind === 'recall' ? i.conclusion || null : null,
      url: i.url, doi: i.doi || null, score: Math.round(i.score * 100) / 100,
    })),
  };
}
