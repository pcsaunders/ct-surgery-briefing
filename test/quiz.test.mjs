import test from 'node:test';
import assert from 'node:assert/strict';
import { sound, writeQuizzes } from '../lib/quiz.mjs';
import { runRefresh } from '../lib/refresh.mjs';
import { buildBrief } from '../lib/brief.mjs';
import { buildAppFeed } from '../lib/app-feed.mjs';
import { memoryStore } from './memory-store.mjs';

const NOW = Date.parse('2026-12-26T12:00:00Z');
const paper = { id: 'pm1', kind: 'paper', title: 'LVAD approach', authors: [], journal: 'JTCVS', journal_abbr: 'JTCVS', entered: '2026-12-25', pub_date: '2026-12-25', topic: 'MCS and ECMO', design: 'Cohort',
  pub_types: [], abstract: 'We studied 4,119 patients.  Right ventricular failure was lower with thoracotomy (odds ratio, 0.52). Survival at 2 years was comparable.', base_score: 50, ai_score: 70, ai_at: '2026-12-25T00:00:00Z', takeaway: 't', excluded: false, tags: [], url: 'https://pubmed.ncbi.nlm.nih.gov/1/' };
const good = { question: 'What differed between approaches?', options: ['Right ventricular failure, odds ratio 0.52', 'Survival at 2 years', 'Neither'], answer: 0, explain: 'Right ventricular failure was lower with thoracotomy.', quote: 'Right ventricular failure was lower with thoracotomy (odds ratio, 0.52)' };

test('a question needs real evidence, known numbers and three different options', () => {
  assert.ok(sound(good, paper));
  assert.ok(sound({ ...good, explain: 'Among 4119 patients, failure was lower.' }, paper));
  assert.ok(sound({ ...good, explain: 'Among 84,011 patients, failure was lower.' }, { ...paper, abstract: `${paper.abstract} Among 84 011 patients.` }));
  assert.ok(!sound({ ...good, quote: 'Mortality was lower with thoracotomy' }, paper));
  assert.ok(!sound({ ...good, explain: 'Failure fell by 48%.' }, paper));
  assert.ok(!sound({ ...good, options: ['Neither', 'neither ', 'Survival'] }, paper));
  assert.ok(!sound({ ...good, answer: 3 }, paper));
});

test('only questions the second, blind check agrees with are kept, and evidence text is not stored', async () => {
  let seen;
  const second = { ...good, question: 'Second?' };
  const r = await writeQuizzes([paper], {
    write: async () => [{ id: 'pm1', questions: [good, second] }],
    check: async (qs) => { seen = qs; return [{ key: 'pm1-0', answer: qs[0].options.indexOf(good.options[0]) }, { key: 'pm1-1', answer: -1 }]; } });
  assert.ok(!('answer' in seen[0]));
  assert.equal(r.asked, 2);
  assert.equal(r.kept, 1);
  const [q] = r.updates[0].quiz;
  assert.deepEqual(Object.keys(q), ['question', 'options', 'answer', 'explain']);
  assert.equal(q.options[q.answer], good.options[0]);
});

test('a failed call leaves the paper for next time, and a paper with no good question is not retried', async () => {
  const down = await writeQuizzes([paper], { write: async () => { throw new Error('down'); } });
  assert.deepEqual([down.updates, down.error], [[], 'down']);
  const none = await writeQuizzes([paper], { write: async () => [{ id: 'pm1', questions: [{ ...good, quote: 'made up passage' }] }] });
  assert.deepEqual(none.updates, [{ id: 'pm1', quiz: [] }]);
});

test('an update stores quizzes for the app only, and a quiz failure does not stop it', async () => {
  const store = memoryStore();
  await store.addItems([paper]);
  const src = { papers: async () => [], recalls: async () => [], news: async () => [], assess: async () => ({ status: 'ok', updates: [] }) };
  const bad = await runRefresh(store, 'test', { ...src, quiz: async () => { throw new Error('down'); } }, NOW);
  assert.equal(bad.ok, true);
  assert.match(bad.error, /quiz: down/);
  await runRefresh(store, 'test', { ...src, quiz: async (papers) => ({ asked: 1, kept: 1, updates: papers.map((p) => ({ id: p.id, quiz: [{ question: 'Q?', options: ['a', 'b', 'c'], answer: 1, explain: 'E' }] })) }) }, NOW);
  assert.equal((await buildAppFeed(store, NOW)).items[0].quiz[0].answer, 1);
  assert.ok(!JSON.stringify(await buildBrief(store, true, NOW)).includes('"quiz"'));
  assert.equal((await store.unquizzed('2026-12-01', 40, 30)).length, 0);
});
