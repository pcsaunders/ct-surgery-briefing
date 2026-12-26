import { buildAppFeed } from './app-feed.mjs';
import { buildBrief } from './brief.mjs';
import { runRefresh } from './refresh.mjs';
import { fetchPapers, searchPapers } from './pubmed.mjs';
import { isCron, isOwner, loginCookie } from './auth.mjs';
import { fail, guard, isJsonPost } from './http.mjs';
import { vaultOn, vaultSync } from './vault.mjs';

export const makeHandlers = (getStore, src) => ({
  brief: guard(async (req, res) => {
    if (req.method !== 'GET') return fail(res, 405, 'Method not allowed');
    res.status(200).json(await buildBrief(getStore(), isOwner(req)));
  }),

  app: guard(async (req, res) => {
    if (req.method !== 'GET') return fail(res, 405, 'Method not allowed');
    const feed = await buildAppFeed(getStore());
    // The same for every reader, so one copy can serve them all for 15 minutes.
    res.setHeader('Cache-Control', 'public, max-age=0, s-maxage=900, stale-while-revalidate=3600');
    res.status(200).json(feed);
  }),

  refresh: guard(async (req, res) => {
    const cron = req.method === 'GET' && isCron(req);
    // A preview has no schedule, so opening the address also works there.
    const preview = process.env.VERCEL_ENV === 'preview' && req.method === 'GET';
    if (!cron && !preview && !(isJsonPost(req) && isOwner(req))) return fail(res, 401, 'Not allowed');
    const store = getStore();
    if (!cron) {
      const [last] = await store.lastRuns();
      if (last?.ok && Date.now() - Date.parse(last.finished_at) < 5 * 60000) return fail(res, 429, 'Updated less than five minutes ago.');
    }
    const run = await runRefresh(store, cron ? 'schedule' : 'manual', src);
    if (run.error) console.error('Refresh problem:', run.error);
    res.status(run.ok ? 200 : 500).json({ ok: run.ok, added: run.added, ai: run.ai_status, error: run.error });
  }),

  feedback: guard(async (req, res) => {
    if (!isJsonPost(req)) return fail(res, 405, 'Method not allowed');
    if (!isOwner(req)) return fail(res, 401, 'Sign in first.');
    const { id, action } = req.body || {};
    if (!/^(pm\d{1,9}|fda_\d{1,9}|news_[0-9a-f]{16})$/.test(id || '') || !['save', 'skip', null].includes(action)) return fail(res, 400, 'Bad request');
    const store = getStore();
    if (action && !(await store.itemsById([id])).length) {
      // A search result that isn't in the brief yet.
      const [paper] = id.startsWith('pm') ? await fetchPapers([id.slice(2)]) : [];
      if (!paper) return fail(res, 404, 'Paper not found');
      await store.addItems([paper]);
    }
    await store.setFeedback(id, action);
    // The Save is already stored; the vault copy is best effort and retried at the next update.
    let vault = 'off';
    if (action === 'save' && id.startsWith('pm') && vaultOn()) {
      try { vault = (await vaultSync(store, [id], src?.vault)).get(id) || 'pending'; }
      catch (e) { console.error('Vault:', e.message); vault = 'pending'; }
    }
    res.status(200).json({ ok: true, vault });
  }),

  search: guard(async (req, res) => {
    if (!isJsonPost(req)) return fail(res, 405, 'Method not allowed');
    if (!isOwner(req)) return fail(res, 401, 'Sign in to search.');
    const q = String(req.body?.q || '').trim();
    if (q.length < 2 || q.length > 300) return fail(res, 400, 'Enter a search of 2 to 300 characters.');
    const store = getStore();
    const papers = await searchPapers(q);
    const acts = new Map((await store.feedback()).map((f) => [f.item_id, f.action]));
    res.status(200).json({ papers: papers.map(({ abstract, excluded, base_score, pub_types, alert, ...p }) => ({
      ...p, authors: p.authors.length > 3 ? [...p.authors.slice(0, 3), 'et al.'] : p.authors, action: acts.get(p.id) || null })) });
  }),

  login: guard(async (req, res) => {
    if (!isJsonPost(req)) return fail(res, 405, 'Method not allowed');
    await new Promise((r) => setTimeout(r, 700)); // slows down guessing
    const cookie = loginCookie(req.body?.passcode);
    if (!cookie) return fail(res, 401, 'That passcode did not work.');
    res.setHeader('Set-Cookie', cookie);
    res.status(200).json({ ok: true });
  }),
});
