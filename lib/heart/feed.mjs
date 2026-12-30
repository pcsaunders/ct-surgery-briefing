import { dedupe } from '../brief.mjs';
import { ageDays, finalScore } from '../rank.mjs';
import { meetingsFrom } from './meetings.mjs';
import { studiesFor } from './studies.mjs';
import { JOURNALS, OTHER, isThoracic, journalOf } from './rules.mjs';

const DAY = 86400000, PER_LIST = 90, PER_JOURNAL = 40;

// The feed of Heart Team Daily. Like /api/app it is one neutral list for every reader, without publishers' text:
// topics, journals and ranking are chosen on the device, so the lists run deeper than one screen shows.
export async function buildHeartFeed(store, now = Date.now()) {
  const [rows, runs] = await Promise.all([store.listItems(new Date(now - 60 * DAY).toISOString().slice(0, 10)), store.lastRuns()]);
  // The late-breaking pages are an extra: if their table cannot be read, the brief still goes out.
  const found = await store.listStudies().catch((e) => { console.error('Late-breaking studies:', e); return []; });
  const have = new Set(rows.map((i) => i.id)), studied = new Set(found.map((r) => r.item_id).filter(Boolean));
  rows.push(...await store.itemsById([...studied].filter((id) => !have.has(id))));
  const live = dedupe(rows.filter((i) => !i.excluded).map((i) => ({ ...i, score: finalScore(i), from: journalOf(i.journal_abbr) })));
  const byScore = (a, b) => b.score - a.score || (a.id < b.id ? 1 : -1);
  // Until AI has read it, a paper is listed only if it comes from a named journal and the rules recognize its subject as cardiac.
  const papers = live.filter((i) => i.kind === 'paper' && !isThoracic(i.title) && (i.ai_at || (i.from !== OTHER && i.topic !== 'Other'))).sort(byScore);
  const recent = papers.filter((i) => ageDays(i.entered, now) <= 14);
  const picked = [
    ...['both', 'surgery', 'cardiology'].flatMap((a) => recent.filter((i) => i.audience === a).slice(0, PER_LIST)),
    ...JOURNALS.flatMap((j) => papers.filter((i) => i.from === j && ageDays(i.entered, now) <= 30).slice(0, PER_JOURNAL)),
    ...live.filter((i) => i.kind === 'recall'),
    ...live.filter((i) => studied.has(i.id) && i.finding),
  ], listed = new Set(picked.map((i) => i.id));
  return {
    version: 2,
    updated: runs.find((r) => r.ok)?.finished_at || null,
    meetings: meetingsFrom(now).map((m) => ({ ...m, studies: m.studies ? studiesFor(m, found, listed, now) : null })), // builds from before the meetings list ignore this
    journals: [...JOURNALS, OTHER].map(({ id, name, group }) => ({ id, name, group })),
    items: [...new Map(picked.map((i) => [i.id, i])).values()].map((i) => ({
      id: i.id, kind: i.kind, title: i.title, authors: i.authors.length > 3 ? [...i.authors.slice(0, 3), 'et al.'] : i.authors,
      journal: i.kind === 'recall' ? i.journal : i.journal_abbr || i.journal, shelf: i.kind === 'recall' ? null : i.from.id,
      published: i.pub_date || null, entered: i.entered, audience: i.audience, topic: i.topic, design: i.design, sample: i.n || null,
      summary: i.finding || null, limits: i.limits || null, forSurgeon: i.for_surgeon || null, forCardiologist: i.for_cardiologist || null,
      alert: i.alert || null, notice: i.kind === 'recall' ? i.notice || null : null, // government text, so the wording can be shown
      url: i.url, doi: i.doi || null, score: Math.round(i.score * 100) / 100,
    })),
  };
}
