import { recentWorks } from '../crossref.mjs';
import { fetchRecalls, PRODUCTS } from '../fda.mjs';
import { fetchDisclosures, fetchPapers, findNew, papersByDoi, QUERIES } from '../pubmed.mjs';
import { assessHeart } from './ai.mjs';
import { JOURNALS, OTHER, journalOf, topicOf, toHeart, worthReading } from './rules.mjs';
import { findStudyPapers, linkStudyPapers } from './studies.mjs';

const DAY = 86400000;
const isoDay = (t) => new Date(t).toISOString().slice(0, 10);
export const MAX_PER_RUN = 100;

const HEART = '(' + ['cardi*', 'heart', 'coronary', 'myocardial', 'atrial', 'ventricular', 'aortic', 'mitral', 'tricuspid', 'valve', 'hypertension',
  '"blood pressure"', 'cholesterol', 'lipoprotein', '"pulmonary embolism"', 'antiplatelet', 'anticoagulation', 'pacemaker', 'defibrillator'].map((t) => `${t}[ti]`).join(' OR ') + ')';
const STRONG = '(randomized controlled trial[pt] OR meta-analysis[pt] OR guideline[pt] OR randomized[ti] OR randomised[ti] OR "meta-analysis"[ti] OR guideline*[ti])';
// The surgery searches of the live site, plus everything new in the cardiology journals, plus strong heart studies anywhere else.
export const HEART_QUERIES = {
  ...QUERIES,
  cardiology: '(' + JOURNALS.filter((j) => j.group === 'Cardiology').map((j) => `"${j.abbr}"[ta]`).join(' OR ') + ')',
  general: `("N Engl J Med"[ta] OR "Lancet"[ta] OR "JAMA"[ta] OR "BMJ"[ta]) AND ${HEART}`,
  elsewhere: `${HEART} AND ${STRONG}`,
};
const HEART_PRODUCTS = [...PRODUCTS, 'pacemaker', '"implantable cardioverter"', '"pacing lead"', '"defibrillation lead"', '"coronary stent"', '"drug-eluting stent"', '"ablation catheter"', 'WATCHMAN', 'Amulet'];

const live = { find: (days) => findNew(days, HEART_QUERIES, 1500), papers: fetchPapers, recalls: () => fetchRecalls({ products: HEART_PRODUCTS }), disclosures: fetchDisclosures, byDoi: papersByDoi, works: recentWorks };

// Reads nothing from the live brief and writes only to its own tables. Papers are stored before the AI step.
// Vercel stops a run at 300 seconds. No new group is sent to AI after the first 120, and one group takes at most 170.
export async function runHeartRefresh(store, trigger, { src = live, deep = false, reading = 120000, now = Date.now() } = {}) {
  const started_at = new Date(now).toISOString(), clock = Date.now(), sources = {}, errors = [];
  const first = !(await store.lastRuns()).some((r) => r.ok);
  let added = 0, ai = { status: 'not_needed' };
  const step = async (name, run) => {
    try { sources[name] = { ok: true, ...await run() }; } catch (e) {
      sources[name] = { ok: false, error: String(e.message || e).slice(0, 200) };
      errors.push(`${name}: ${sources[name].error}`);
    }
  };
  await step('pubmed', async () => {
    // Abstracts can reach PubMed days after the title, so one run a day looks back three weeks.
    const found = await src.find(first ? 30 : deep ? 21 : 4);
    const known = await store.known(found.map((i) => `pm${i}`));
    const fresh = found.filter((i) => !known.has(`pm${i}`));
    let n = 0;
    // Stored group by group, so a dropped connection costs one group, not the run.
    for (let i = 0; i < fresh.length; i += 150) n += await store.addItems((await src.papers(fresh.slice(i, i + 150))).map(toHeart).filter(worthReading));
    added += n;
    return { found: found.length, added: n };
  });
  await step('fda', async () => {
    const items = (await src.recalls()).map((r) => {
      const { id, kind, title, authors, journal, journal_abbr, pub_date, entered, pub_types, abstract, conclusion, excluded, base_score, alert, url } = r;
      return { id, kind, title, authors, journal, journal_abbr, pub_date, entered, pub_types, abstract, design: 'Other', excluded, base_score, alert, url,
        notice: conclusion, audience: 'both', topic: topicOf(`${title} ${conclusion}`) };
    });
    const n = await store.putRecalls(items);
    added += n;
    return { found: items.length, added: n };
  });
  // Late-breaking studies of a meeting. A failure here never fails the run.
  let studied = [];
  await step('studies', async () => {
    // Papers already found are linked even when Crossref does not answer.
    const result = await findStudyPapers(store, { now, works: src.works || (async () => []) }).catch((e) => e);
    studied = await linkStudyPapers(store, src.byDoi || (async () => []));
    if (result instanceof Error) throw result;
    return result;
  });
  await step('ai', async () => {
    const waiting = await store.unassessed(isoDay(now - 30 * DAY));
    // Papers from the last two weeks can lead a list, so they go first, best first.
    const recent = (p) => p.entered >= isoDay(now - 14 * DAY);
    const lead = await store.unreadById(studied), taken = new Set(lead.map((p) => p.id));
    const batch = [...lead, ...waiting.filter((p) => !taken.has(p.id)).filter((p) => recent(p) || journalOf(p.journal_abbr) !== OTHER)
      .sort((a, b) => recent(b) - recent(a) || b.base_score - a.base_score)].slice(0, MAX_PER_RUN);
    let said = new Map();
    try { said = await src.disclosures(batch.map((p) => p.id.slice(2))); } catch (e) { errors.push(`disclosures: ${String(e.message || e).slice(0, 200)}`); }
    ai = await (src.assess || assessHeart)(batch.map((p) => ({ ...p, disclosures: said.get(p.id.slice(2)) })), store.updateItem, { until: clock + reading });
    if (ai.error) errors.push(`ai: ${ai.error}`);
    return { waiting: waiting.length, read: ai.done };
  });
  const run = { started_at, finished_at: new Date().toISOString(), trigger, ok: sources.pubmed.ok, added, ai_status: sources.ai.ok ? ai.status : 'failed',
    sources, error: errors.join('; ') || null };
  await store.addRun(run);
  return run;
}
