import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { assessHeart, toUpdate } from '../lib/heart/ai.mjs';
import { buildHeartFeed } from '../lib/heart/feed.mjs';
import { makeHeartHandlers } from '../lib/heart/handlers.mjs';
import { runHeartRefresh } from '../lib/heart/refresh.mjs';
import { isMeetingAbstract, toWork } from '../lib/crossref.mjs';
import { checkDuringMeeting, paperFor } from '../lib/heart/studies.mjs';
import { MEETINGS, meetingsFrom } from '../lib/heart/meetings.mjs';
import { audienceOf, journalOf, pickFor, pickToday, toHeart, topicOf, worthReading } from '../lib/heart/rules.mjs';
import { heartMemory } from './heart-store.mjs';

const NOW = Date.parse('2026-12-29T12:00:00Z');
const sample = JSON.parse(readFileSync(new URL('./heart-items.json', import.meta.url)));
const paper = (id, more = {}) => ({ id: `pm${id}`, kind: 'paper', pmid: String(id), doi: null, title: `Statins and lipid levels ${id}`, authors: ['A B'], journal: 'Circulation',
  journal_abbr: 'Circulation', pub_date: '2026-12-28', entered: '2026-12-28', pub_types: [], abstract: 'SECRET ABSTRACT cholesterol', design: 'RCT', excluded: false,
  url: `https://pubmed.ncbi.nlm.nih.gov/${id}/`, conclusion: 'SECRET CONCLUSION', tags: [], ...more });
const answer = (id, more = {}) => ({ id, audience: 'both', topic: 'Coronary', design: 'RCT', finding: 'It worked.', limits: 'Small.', for_surgeon: 'S.', for_cardiologist: 'C.', n: '', score: 80,
  mostly_randomized: true, practice_changing: true, in_scope: true, ...more });

test('papers are sorted by subject, not by journal', () => {
  assert.equal(audienceOf({ title: 'Left main disease: stenting or bypass', journal_abbr: 'J Am Heart Assoc' }), 'both');
  assert.equal(audienceOf({ title: 'Sternotomy closure technique', journal_abbr: 'J Am Heart Assoc' }), 'surgery');
  assert.equal(audienceOf({ title: 'Lipoprotein(a) and risk', journal_abbr: 'Circulation' }), 'cardiology');
  assert.equal(topicOf('Transcatheter Tricuspid Valve Replacement'), 'Mitral and tricuspid');
  assert.equal(topicOf('Outcomes after TAVI'), 'Aortic valve');
  assert.equal(topicOf('Left atrial appendage closure'), 'Atrial fibrillation');
});

test('pulmonary hypertension has its own topic', () => {
  for (const t of ['Sotatercept reduces post-capillary pulmonary vascular resistance in pulmonary arterial hypertension.', 'Real world experience of inhaled treprostinil for pulmonary hypertension associated with interstitial lung disease.',
    'Pulmonary thromboendarterectomy with moderate hypothermia']) assert.equal(topicOf(t), 'Pulmonary hypertension', t);
  assert.equal(topicOf('Resistant hypertension and blood pressure targets'), 'Prevention');
  assert.equal(topicOf('Reduced-dose thrombolysis for acute pulmonary embolism'), 'Pulmonary embolism');
});

test('general thoracic papers stay out, and heart papers with similar words stay in', () => {
  const kept = (title) => worthReading(toHeart(paper(1, { title, journal_abbr: 'Ann Thorac Surg' })));
  for (const t of ['Patterns of Recurrence Risk After Sublobar Resection in Spread Through Air Spaces Positive Lung Adenocarcinoma', 'The Canon of Thoracic Surgery: A guide to Foundational Evidence for Trainees.',
    'Clinical Performance of a Tumor-Informed Whole Genome-Based ctDNA Assay for Predicting Recurrence in Early-Stage Resectable Disease']) assert.ok(!kept(t), t);
  for (const t of ['Long-term risk of dementia after open thoracic aortic surgery', 'The American Association for Thoracic Surgery/The Society of Thoracic Surgeons expert consensus on aortic stenosis',
    'Inhaled treprostinil for pulmonary hypertension associated with interstitial lung disease']) assert.ok(kept(t), t);
});

test('an unread paper on an unrecognized subject waits for AI, and a stored thoracic paper leaves the feed', async () => {
  const row = (id, more) => ({ ...toHeart(paper(id)), finding: 'F', ...more });
  const store = heartMemory([row(1), row(2, { topic: 'Other', ai_at: null }), row(3, { topic: 'Other', ai_at: '2026-12-29' }), row(4, { title: 'Lung adenocarcinoma margins', ai_at: '2026-12-29' })]);
  assert.deepEqual((await buildHeartFeed(store, NOW)).items.map((i) => i.id).sort(), ['pm1', 'pm3']);
});

test('the side tabs mix in shared papers but keep room for their own', () => {
  const row = (i, audience, score) => ({ id: `pm${i}`, audience, topic: `T${i}`, journal_abbr: 'JTCVS Open', entered: '2026-12-29', score });
  const list = [...Array.from({ length: 9 }, (_, i) => row(i, 'both', 90 - i)), ...Array.from({ length: 4 }, (_, i) => row(i + 10, 'surgery', 50 - i)), row(20, 'cardiology', 95)];
  const got = pickFor(list, 'surgery', NOW);
  assert.deepEqual([got.length, got.filter((i) => i.audience === 'both').length, got.filter((i) => i.audience === 'surgery').length], [8, 5, 3]);
  assert.ok(pickFor(list, 'both', NOW).every((i) => i.audience === 'both'));
});

test('every meeting is complete, in order, and leaves the feed after it ends', () => {
  const day = /^20\d\d-\d\d-\d\d$/;
  assert.equal(new Set(MEETINGS.map((m) => m.id)).size, MEETINGS.length);
  for (const m of MEETINGS) {
    assert.ok(day.test(m.start) && day.test(m.end) && day.test(m.checked) && m.start <= m.end, m.id);
    assert.ok(Date.parse(m.end) - Date.parse(m.start) < 7 * 86400000 && m.url.startsWith('https://') && ['both', 'surgery', 'cardiology'].includes(m.side), m.id);
    assert.equal(new Set(m.deadlines.map((d) => d.label)).size, m.deadlines.length, m.id);
    for (const d of m.deadlines) assert.ok(day.test(d.date) && Number.isFinite(Date.parse(d.date)) && d.date < m.start, `${m.id} ${d.label}`);
  }
  const at = (d) => meetingsFrom(Date.parse(d)).map((m) => m.id);
  assert.equal(at('2026-12-29').length, MEETINGS.length);
  assert.ok(at('2027-03-12').includes('crt-2027') && !at('2027-03-20').includes('crt-2027'), 'a week');
  assert.ok(at('2027-03-20').includes('sts-2027') && at('2027-12-20').includes('sts-2027') && !at('2028-01-05').includes('sts-2027'), 'eleven months with late-breaking research');
});

const STS = MEETINGS.find((m) => m.id === 'sts-2027'), study = (id) => STS.studies.find((s) => s.id === `sts-2027/${id}`);
const work = (title, more = {}) => ({ doi: '10.1/x', title, journal: 'The Annals of Thoracic Surgery', created: '2027-01-28T20:00:00Z', authors: ['One', 'Two', 'Three', 'Four'], ...more });

test('every late-breaking study is complete and falls on a day of its meeting', () => {
  const all = MEETINGS.flatMap((m) => (m.studies || []).map((s) => [m, s]));
  assert.equal(new Set(all.map(([, s]) => s.id)).size, all.length);
  for (const [m, s] of all) {
    assert.ok(s.day >= m.start && s.day <= m.end && Number.isFinite(Date.parse(s.at)) && s.title && s.words.length && s.id.startsWith(`${m.id}/`), s.id);
    assert.ok(m.program?.startsWith('https://'), m.id);
  }
});

test('a paper is matched only when the match is safe', () => {
  const rapid = study('rapidlink'), beta = study('beta-blocker-cabg');
  assert.equal(paperFor(rapid, [work('Early results of the RAPIDLINK device')]).paper.doi, '10.1/x');
  assert.deepEqual(paperFor(beta, [work('Beta-Blockers and Coronary Artery Bypass')]), { unsure: ['10.1/x'] });
  assert.ok(paperFor(beta, [work('Preoperative Beta-Blockers Before Coronary Bypass', { authors: ['One', 'Two', 'Three', 'Paone'] })]).paper, 'the presenter is an author');
  assert.ok(paperFor(beta, [work('Beta-Blockers before Coronary-Artery Bypass', { journal: 'New England Journal of Medicine' })]).paper);
  assert.ok(paperFor(beta, [work('Beta-Blockers before Coronary-Artery Bypass', { journal: 'New England Journal of Medicine' })], true).unsure, 'weeks later the journal alone is not enough');
  assert.deepEqual(paperFor(rapid, [work('RAPIDLINK: one giant leap', { authors: ['Solo'] })]), {}, 'an editorial');
  assert.deepEqual(paperFor(rapid, [work('The RAPIDLINK trial: rationale and design')]), {}, 'a design paper');
  assert.deepEqual(paperFor(rapid, [work('RAPIDLINK at one year'), work('RAPIDLINK sub-study', { doi: '10.1/y' })]), { unsure: ['10.1/x', '10.1/y'] });
  assert.deepEqual(paperFor(rapid, [work('A drapidlinked title')]), {}, 'whole words only');
  const raw = (DOI, title) => isMeetingAbstract(toWork({ DOI, title: [title] }));
  assert.ok(raw('10.1016/j.jacc.2026.09.401', 'TCT-306 Physiology') && raw('10.1161/circ.154.suppl_1.15263', 'Evidence') && raw('10.1093/eurheartj/ehag785.2749', 'PIONEER IV'));
  assert.ok(!raw('10.1093/eurheartj/ehag785', 'A trial') && !raw('10.1056/NEJMoa2607326', 'TAVR in Patients'));
});

test('during a meeting one reader in 15 minutes starts a search, and a paper waits for its session', async () => {
  const store = heartMemory([]), before = Date.parse('2027-01-28T18:00:00Z'), after = Date.parse('2027-01-28T23:00:00Z');
  let searches = 0;
  const works = async () => { searches++; return [work('The RAPIDLINK trial', { created: '2027-01-28T12:00:00Z' })]; };
  await checkDuringMeeting(store, { now: Date.parse('2027-01-20'), works });
  assert.equal(searches, 0, 'no meeting is on');
  await checkDuringMeeting(store, { now: before, works });
  await checkDuringMeeting(store, { now: before + 60000, works });
  assert.equal(searches, 1);
  const shown = async (now) => (await buildHeartFeed(store, now)).meetings.find((m) => m.id === 'sts-2027').studies.find((s) => s.id === 'sts-2027/rapidlink');
  assert.deepEqual([(await shown(before)).doi, (await shown(before)).out], [null, null]);
  assert.deepEqual([(await shown(after)).doi, (await shown(after)).out, (await shown(after)).item], ['10.1/x', '2027-01-28T22:30:00Z', null], 'out when the session began');
  await checkDuringMeeting(store, { now: after, works: async () => { throw new Error('down'); } });
});

test('a paper found for a study is summarized and joins the feed, however old', async () => {
  const store = heartMemory([]), now = Date.parse('2027-01-30T12:00:00Z');
  await store.addRun({ ok: true, finished_at: '2027-01-29T12:00:00Z' });
  const src = { find: async () => [], papers: async () => [], recalls: async () => [], disclosures: async () => new Map(), works: async () => [work('The RAPIDLINK trial', { doi: '10.1/AbC'.toLowerCase() })],
    byDoi: async (dois) => dois.map(() => paper(77, { doi: '10.1/AbC', entered: '2026-12-01' })), assess: (list, save) => assessHeart(list, save, { hasKey: true, call: async (l) => l.map((p) => answer(p.id)) }) };
  const run = await runHeartRefresh(store, 'schedule', { src, now });
  assert.equal(run.sources.studies.found, 1);
  const feed = await buildHeartFeed(store, now);
  assert.equal(feed.meetings.find((m) => m.id === 'sts-2027').studies.find((s) => s.id.endsWith('rapidlink')).item, 'pm77');
  assert.equal(feed.items.find((i) => i.id === 'pm77').summary, 'It worked.');
  store.listStudies = async () => { throw new Error('no table'); };
  assert.equal((await buildHeartFeed(store, now)).version, 2, 'the brief goes out without the late-breaking table');
});

test('journal names match with a place name or dots, and nothing else does', () => {
  assert.equal(journalOf('Lancet (London, England)').id, 'Lancet');
  assert.equal(journalOf('JACC Heart Fail').id, 'JACC Heart Failure');
  assert.equal(journalOf('Circulation Research').id, 'Other');
});

test('papers without an abstract, case reports and pediatric papers are not collected', () => {
  assert.ok(worthReading(toHeart(paper(1))));
  for (const bad of [{ abstract: null }, { design: 'Case report' }, { excluded: true }, { journal_abbr: 'Unknown J', design: 'Cohort' }]) assert.ok(!worthReading(toHeart(paper(1, bad))), JSON.stringify(bad));
});

test('a refresh stores papers, reads them, and keeps going when the AI step fails', async () => {
  const src = { find: async () => ['1', '2'], papers: async (ids) => ids.map((i) => paper(i)), recalls: async () => { throw new Error('FDA down'); }, disclosures: async () => new Map([['1', 'Funders: X.']]) };
  const seen = [];
  src.assess = (list, save, opts) => assessHeart(list, save, { ...opts, hasKey: true, call: async (l) => { seen.push(...l); return l.map((p) => answer(p.id)); } });
  const store = heartMemory();
  const run = await runHeartRefresh(store, 'test', { src, now: NOW });
  assert.equal(run.ok, true);
  assert.equal(run.ai_status, 'ok');
  assert.match(run.error, /FDA down/);
  assert.equal(seen[0].disclosures, 'Funders: X.');
  assert.equal(store.items.get('pm1').finding, 'It worked.');
  src.find = async () => ['1', '2', '3'];
  src.papers = async (ids) => { assert.deepEqual(ids, ['3']); return ids.map((i) => paper(i)); };
  src.assess = (list, save, opts) => assessHeart(list, save, { ...opts, hasKey: true, call: async () => { throw new Error('AI down'); } });
  assert.equal((await runHeartRefresh(store, 'test', { src, now: NOW })).ai_status, 'failed');
  assert.ok((await buildHeartFeed(store, NOW)).items.some((i) => i.id === 'pm3'));
});

test('no new group is sent to AI once the time is used up', async () => {
  let calls = 0;
  const r = await assessHeart([paper(1)], async () => {}, { hasKey: true, until: 0, call: async () => { calls++; return []; } });
  assert.deepEqual([calls, r.done], [0, 0]);
});

test('only shared papers get two lines, and both or neither', () => {
  const p = paper(1);
  assert.equal(toUpdate(p, answer('pm1')).for_surgeon, 'S.');
  assert.equal(toUpdate(p, answer('pm1', { audience: 'surgery' })).for_surgeon, null);
  assert.equal(toUpdate(p, answer('pm1', { for_cardiologist: '' })).for_surgeon, null);
});

test('the practice label needs randomized evidence or a guideline', () => {
  const p = paper(1), label = (more) => toUpdate(p, answer('pm1', more)).alert;
  assert.equal(label({}), 'Could change practice');
  assert.equal(label({ mostly_randomized: false }), null);
  assert.equal(label({ design: 'Cohort' }), null);
  assert.equal(label({ design: 'Guideline', practice_changing: false }), 'New guideline or consensus statement');
  assert.equal(label({ in_scope: false }), null);
});

test('the shared list is not all surgery journals', () => {
  const list = Array.from({ length: 12 }, (_, i) => ({ id: `pm${i + 10}`, topic: `T${i}`, journal_abbr: i < 9 ? 'JTCVS Open' : 'Circulation', entered: '2026-12-29', score: 90 - i }));
  const from = pickToday(list, NOW).map((i) => i.journal_abbr);
  assert.equal(from.filter((j) => j === 'JTCVS Open').length, 5);
  assert.equal(from.length, 8);
});

test('the feed carries no abstracts or run errors, and every journal it names can be switched off', async () => {
  const store = heartMemory(sample.map((i) => ({ ...i, abstract: 'SECRET ABSTRACT', pmid: 'SECRET' })));
  store.addRun({ ok: true, finished_at: '2026-12-29T09:07:00Z', error: 'SECRET ERROR' });
  const feed = await buildHeartFeed(store, NOW), ids = new Set(feed.journals.map((j) => j.id));
  assert.equal(feed.version, 2);
  assert.ok(!JSON.stringify(feed).includes('SECRET'));
  assert.equal(feed.items.length, sample.length - 1, 'all but the paper from TCT, which only its meeting brings in');
  assert.ok(feed.items.every((i) => i.kind === 'recall' ? i.shelf === null && i.notice : ids.has(i.shelf)));
  assert.equal(feed.journals.filter((j) => j.group === 'Cardiology').length, 9);
});

test('the refresh route needs the schedule key, and the feed route is cacheable', async () => {
  const run = async (name, req) => {
    const res = { headers: {}, setHeader(k, v) { this.headers[k] = v; }, status(c) { this.code = c; return this; }, json(b) { this.body = b; } };
    await makeHeartHandlers(() => heartMemory(sample))[name]({ method: 'GET', headers: {}, url: '/', ...req }, res);
    return res;
  };
  assert.equal((await run('refresh')).code, 401);
  const ok = await run('feed');
  assert.equal(ok.code, 200);
  assert.match(ok.headers['Cache-Control'], /s-maxage=900/);
  assert.equal((await run('feed', { method: 'POST' })).code, 405);
});
