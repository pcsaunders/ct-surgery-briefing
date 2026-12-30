// Late-breaking research of a meeting: the studies a society announced, entered by hand, and the papers found for them.
// Headings are in our own words. Nothing is read from a society's site by the server.
import { recentWorks } from '../crossref.mjs';
import { MEETINGS } from './meetings.mjs';
import { toHeart } from './rules.mjs';

const DAY = 86400000, MINUTE = 60000;
// The journals of the brief, and the others that publish trials with a meeting. Crossref files some under the print number only.
export const ISSNS = ['0028-4793', '1533-4406', '0140-6736', '1474-547X', '0098-7484', '1538-3598', '0959-8138', '1756-1833', '0735-1097', '1558-3597', '0009-7322', '1524-4539', '0195-668X', '1522-9645',
  '2380-6583', '2380-6591', '1936-8798', '1876-7605', '2213-1779', '2213-1787', '2772-963X', '2047-9980', '1774-024X', '1969-6213', '1547-5271', '1556-3871', '1941-7640', '1941-7632', '1941-3289', '1941-3297',
  '2772-9303', '0003-4975', '1552-6259', '0022-5223', '1097-685X', '2666-2736', '1010-7940', '1873-734X', '1053-2498', '1557-3117'];

export const words = (s) => ` ${s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/['\u2019]/g, '').replace(/[^a-z0-9]+/g, ' ').trim()} `;
const holds = (title, all) => words(all).trim().split(' ').every((w) => title.includes(` ${w} `));
// Comments, corrections and the design papers that carry a trial's name before its results do.
const isComment = (w) => w.authors.length < 4 || /^10\.1056\/nejm[ecp]/.test(w.doi) || /^(reply|editorial|correction|erratum|commentary|letter)\b|rationale|study design|design of|protocol\b/i.test(w.title);
// These publish few papers a week, so the subject alone settles it. They often leave the trial's name out of the title.
const SELECTIVE = /^(new england journal of medicine|the lancet|jama)$/i;

// The paper for a study: { paper } when the match is safe to show, { unsure } when a person has to look, or {}.
// An editorial can carry the trial's name, but not a trial's list of authors.
// Safe means one candidate, and the trial's name in its title, the presenter among its authors, or a journal above.
// Weeks after the meeting (`late`) the journal is no longer enough: another group's paper on the subject could be the only match.
export function paperFor(study, works, late = false) {
  if (study.doi) return { paper: works.find((w) => w.doi === study.doi) };
  let found = [...new Map(works.filter((w) => !isComment(w) && study.words.some((all) => holds(words(w.title), all))).map((w) => [w.doi, w])).values()];
  const named = (w) => (study.trial && words(w.title).includes(words(study.trial))) || (study.author && w.authors.some((a) => words(a).endsWith(words(study.author))));
  if (found.some(named)) found = found.filter(named);
  if (found.length === 1 && (named(found[0]) || (!late && SELECTIVE.test(found[0].journal)))) return { paper: found[0] };
  return found.length ? { unsure: found.map((w) => w.doi) } : {};
}

const watched = (now, before, after) => MEETINGS.filter((m) => m.studies?.length && now >= Date.parse(m.start) - before * DAY && now <= Date.parse(m.end) + after * DAY);

// Looks for the papers of a meeting, from ten days before it, since a record can come early, to half a year after it,
// since some papers follow late.
// Every search looks back three days and they run several times a day, so nothing falls between two of them.
export async function findStudyPapers(store, { now = Date.now(), before = 10, after = 180, works = recentWorks } = {}) {
  let found = 0;
  const unsure = {};
  let list; // one search serves every meeting
  for (const meeting of watched(now, before, after)) {
    const have = new Set((await store.listStudies()).map((r) => r.id)), open = meeting.studies.filter((s) => !have.has(s.id));
    if (!open.length) continue;
    list ||= await works(ISSNS, new Date(now - 3 * DAY).toISOString().slice(0, 10));
    const rows = [], late = now > Date.parse(meeting.end) + 21 * DAY;
    for (const s of open) {
      const { paper: w, unsure: maybe } = paperFor(s, list, late);
      if (w) rows.push({ id: s.id, doi: w.doi, title: w.title, journal: w.journal, created: w.created });
      if (maybe) unsure[s.id] = maybe.slice(0, 5);
    }
    if (rows.length) await store.addStudies(rows);
    found += rows.length;
  }
  return { found, ...(Object.keys(unsure).length && { unsure }) };
}

// Adds PubMed's record to the brief for each paper found, so AI can summarize it. Returns the ids of the papers linked.
export async function linkStudyPapers(store, byDoi) {
  const rows = await store.listStudies(), open = rows.filter((r) => !r.item_id);
  const papers = new Map((open.length ? await byDoi(open.map((r) => r.doi)) : []).filter((p) => p.abstract).map((p) => [p.doi.toLowerCase(), p]));
  for (const r of open.filter((o) => papers.has(o.doi))) {
    const paper = toHeart(papers.get(r.doi));
    await store.addItems([paper]);
    await store.linkStudy(r.id, paper.id);
    r.item_id = paper.id;
  }
  return rows.map((r) => r.item_id).filter(Boolean);
}

// Called when a reader opens the app during a meeting: at most one search in 15 minutes, whoever asks. Never throws.
export async function checkDuringMeeting(store, { now = Date.now(), works } = {}) {
  try {
    if (!watched(now, 0, 2).length || !await store.claimCheck('studies', new Date(now - 15 * MINUTE).toISOString(), new Date(now).toISOString())) return;
    await findStudyPapers(store, { now, before: 0, after: 2, ...(works && { works }) });
  } catch (e) { console.error('Late-breaking check failed:', e); }
}

// What the app shows. A journal's record can appear before the session, so a paper stays hidden until its session starts.
export function studiesFor(meeting, rows, listed, now) {
  const byId = new Map(rows.map((r) => [r.id, r]));
  return meeting.studies.map(({ id, trial, title, day, at }) => {
    const row = now >= Date.parse(at) ? byId.get(id) : null;
    const out = row && new Date(Math.max(Date.parse(row.created), Date.parse(at))).toISOString().replace('.000Z', 'Z');
    return { id, trial, title, day, at, doi: row?.doi || null, journal: row?.journal || null, out: out || null, item: row && listed.has(row.item_id) ? row.item_id : null };
  });
}
