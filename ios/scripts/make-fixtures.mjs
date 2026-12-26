// Writes the demo feed and the expected rankings that the iOS tests check against,
// from the site's own code, so the app and the site cannot drift apart unnoticed.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { buildAppFeed } from '../../lib/app-feed.mjs';
import { finalScore, learn, pickToday } from '../../lib/rank.mjs';
import { memoryStore } from '../../test/memory-store.mjs';

const NOW = Date.parse('2026-12-26T12:00:00Z');

export async function makeFixtures() {
  const sample = JSON.parse(readFileSync(new URL('../../test/sample-items.json', import.meta.url)));
  const store = memoryStore();
  await store.addItems(sample);
  store.addRun({ ok: true, finished_at: '2026-12-26T09:07:00Z' });
  const feed = await buildAppFeed(store, NOW);
  const byId = new Map(sample.map((i) => [i.id, i]));
  const papers = sample.filter((i) => i.kind === 'paper');
  const cases = [[], [['pm43236748', 'save'], ['pm43216786', 'save'], ['pm43187137', 'skip']], [['pm43196872', 'skip'], ['pm43181303', 'skip'], ['pm43240854', 'save']]]
    .map((acts) => {
      const weights = learn(acts.map(([item_id, action]) => ({ item_id, action })), byId);
      const scored = papers.map((i) => ({ ...i, score: finalScore(i, weights) }));
      return { actions: Object.fromEntries(acts), scores: Object.fromEntries(scored.map((i) => [i.id, i.score])), today: pickToday(scored, NOW).map((i) => i.id) };
    });
  return {
    'App/Demo/demo-feed.json': JSON.stringify(feed, null, 1) + '\n',
    'Tests/ranking-cases.json': JSON.stringify(cases, null, 1) + '\n',
  };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  for (const [name, text] of Object.entries(await makeFixtures())) writeFileSync(new URL(`../${name}`, import.meta.url), text);
}
