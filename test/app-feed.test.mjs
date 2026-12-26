import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { buildAppFeed } from '../lib/app-feed.mjs';
import { makeHandlers } from '../lib/handlers.mjs';
import { memoryStore } from './memory-store.mjs';
import { makeFixtures } from '../ios/scripts/make-fixtures.mjs';

const NOW = Date.parse('2026-12-26T12:00:00Z');
const sample = JSON.parse(readFileSync(new URL('./sample-items.json', import.meta.url)));
const filled = async () => {
  const store = memoryStore();
  await store.addItems(sample.map((i) => ({ ...i, abstract: 'SECRET ABSTRACT', conclusion: i.kind === 'recall' ? i.conclusion : 'SECRET CONCLUSION' })));
  await store.addItems([{ ...sample[0], id: 'news_0123456789abcdef', kind: 'news', title: 'SECRET HEADLINE' }]);
  store.addRun({ ok: true, finished_at: '2026-12-26T09:07:00Z', error: 'SECRET ERROR' });
  return store;
};

test('the app feed carries no abstracts, conclusions, headlines or run errors', async () => {
  const feed = await buildAppFeed(await filled(), NOW);
  assert.ok(!JSON.stringify(feed).includes('SECRET'));
  assert.equal(feed.items.length, sample.length);
  assert.ok(feed.items.find((i) => i.kind === 'recall').notice);
  assert.ok(feed.items.every((i) => i.kind === 'recall' || i.notice === null));
});

test("the app feed ignores the site owner's saves and skips", async () => {
  const plain = await buildAppFeed(await filled(), NOW), store = await filled();
  await store.setFeedback(sample[0].id, 'skip');
  await store.setFeedback(sample[1].id, 'save');
  assert.deepEqual(await buildAppFeed(store, NOW), plain);
});

test('the app route is GET only and cacheable, and errors are not cached', async () => {
  const run = async (method, getStore) => {
    const res = { headers: {}, setHeader(k, v) { this.headers[k] = v; }, status(c) { this.code = c; return this; }, json(b) { this.body = b; } };
    await makeHandlers(getStore).app({ method, headers: {} }, res);
    return res;
  };
  const store = await filled();
  const ok = await run('GET', () => store);
  assert.equal(ok.code, 200);
  assert.match(ok.headers['Cache-Control'], /s-maxage=900/);
  assert.equal((await run('POST', () => store)).code, 405);
  const bad = await run('GET', () => { throw new Error('boom'); });
  assert.equal(bad.code, 500);
  assert.equal(bad.headers['Cache-Control'], 'no-store');
});

test('the iOS test data matches the ranking rules on the site', async () => {
  for (const [name, text] of Object.entries(await makeFixtures())) {
    assert.equal(readFileSync(new URL(`../ios/${name}`, import.meta.url), 'utf8'), text, `${name} is out of date: run node ios/scripts/make-fixtures.mjs`);
  }
});

test('a refused first call to the database is tried again, other errors are not', async () => {
  const { patientFetch } = await import('../lib/store.mjs');
  let calls = 0;
  const refuse = (times, message) => patientFetch(async () => ++calls <= times
    ? new Response(JSON.stringify({ message }), { status: 401 }) : new Response('[]'), 1);
  assert.equal((await refuse(2, 'JWT issued at future')('u')).status, 200);
  assert.equal(calls, 3);
  calls = 0;
  const res = await refuse(9, 'Invalid API key')('u');
  assert.deepEqual([res.status, calls, (await res.json()).message], [401, 1, 'Invalid API key']);
  calls = 0;
  assert.equal((await refuse(99, 'JWT issued at future')('u')).status, 401);
  assert.equal(calls, 4);
});
