import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { assessHeart, toUpdate } from '../lib/heart/ai.mjs';
import { buildHeartFeed } from '../lib/heart/feed.mjs';
import { makeHeartHandlers } from '../lib/heart/handlers.mjs';
import { runHeartRefresh } from '../lib/heart/refresh.mjs';
import { audienceOf, journalOf, pickToday, toHeart, topicOf, worthReading } from '../lib/heart/rules.mjs';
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
  assert.equal(feed.items.length, sample.length);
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
