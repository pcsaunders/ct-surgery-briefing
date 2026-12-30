import { isCron, isOwner } from '../auth.mjs';
import { fail, guard, isJsonPost } from '../http.mjs';
import { buildHeartFeed } from './feed.mjs';
import { runHeartRefresh } from './refresh.mjs';
import { checkDuringMeeting } from './studies.mjs';

export const makeHeartHandlers = (getStore, src) => ({
  feed: guard(async (req, res) => {
    if (req.method !== 'GET') return fail(res, 405, 'Method not allowed');
    const store = getStore();
    await checkDuringMeeting(store, { works: src && (src.works || (async () => [])) }); // does nothing unless a meeting is on
    const feed = await buildHeartFeed(store);
    res.setHeader('Cache-Control', 'public, max-age=0, s-maxage=900, stale-while-revalidate=3600');
    res.status(200).json(feed);
  }),

  refresh: guard(async (req, res) => {
    const cron = req.method === 'GET' && isCron(req), preview = process.env.VERCEL_ENV === 'preview' && req.method === 'GET';
    if (!cron && !preview && !(isJsonPost(req) && isOwner(req))) return fail(res, 401, 'Not allowed');
    const store = getStore();
    if (!cron) {
      const [last] = await store.lastRuns();
      if (last?.ok && Date.now() - Date.parse(last.finished_at) < 5 * 60000) return fail(res, 429, 'Updated less than five minutes ago.');
    }
    const run = await runHeartRefresh(store, cron ? 'schedule' : 'manual', { deep: /[?&]deep=1/.test(req.url || ''), ...(src && { src }) });
    if (run.error) console.error('Heart Team refresh problem:', run.error);
    res.status(run.ok ? 200 : 500).json({ ok: run.ok, added: run.added, ai: run.ai_status, error: run.error });
  }),
});
