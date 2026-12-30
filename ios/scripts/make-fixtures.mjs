// Writes the demo feed and the expected rankings that the iOS tests check against,
// from the site's own code, so the app and the site cannot drift apart unnoticed.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { buildHeartFeed } from '../../lib/heart/feed.mjs';
import { pickFor } from '../../lib/heart/rules.mjs';
import { finalScore, learn } from '../../lib/rank.mjs';
import { heartMemory } from '../../test/heart-store.mjs';

export const NOW = Date.parse('2026-12-29T12:00:00Z');

export async function makeFixtures() {
  // Real papers, but with listing dates moved to the days before the demo so every list is full.
  const sample = JSON.parse(readFileSync(new URL('../../test/heart-items.json', import.meta.url)));
  const store = heartMemory(sample);
  store.addRun({ ok: true, finished_at: '2026-12-29T09:07:00Z' });
  // The papers found for TCT 2026, one of them with its summary in the brief.
  const studies = JSON.parse(readFileSync(new URL('../../test/heart-studies.json', import.meta.url)));
  await store.addStudies(studies.map((s) => ({ ...s, item_id: sample.find((i) => i.doi === s.doi)?.id || null })));
  const feed = await buildHeartFeed(store, NOW);
  const byId = new Map(sample.map((i) => [i.id, i]));
  const papers = sample.filter((i) => i.kind === 'paper');
  const cases = [[], [['pm43074161', 'save'], ['pm43187131', 'save'], ['pm43187139', 'skip']], [['pm43218208', 'skip'], ['pm43251119', 'skip'], ['pm43222017', 'save']]]
    .map((acts) => {
      const weights = learn(acts.map(([item_id, action]) => ({ item_id, action })), byId);
      const scored = papers.map((i) => ({ ...i, score: finalScore(i, weights) }));
      return { actions: Object.fromEntries(acts), scores: Object.fromEntries(scored.map((i) => [i.id, i.score])),
        today: Object.fromEntries(['both', 'surgery', 'cardiology'].map((a) => [a, pickFor(scored, a, NOW).map((i) => i.id)])) };
    });
  return {
    'App/Demo/demo-feed.json': JSON.stringify(feed, null, 1) + '\n',
    // Comes with the app, for as long as the site sends no meetings. No summaries, since those come with the brief.
    'App/meetings.json': JSON.stringify(feed.meetings.map((m) => ({ ...m, studies: m.studies?.map((s) => ({ ...s, item: null })) || null })), null, 1) + '\n',
    'Tests/ranking-cases.json': JSON.stringify(cases, null, 1) + '\n',
  };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  for (const [name, text] of Object.entries(await makeFixtures())) writeFileSync(new URL(`../${name}`, import.meta.url), text);
}
