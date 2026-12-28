import { createClient } from '@supabase/supabase-js';

const LIST_COLS = 'id,kind,pmid,doi,title,authors,journal,journal_abbr,pub_date,entered,topic,design,conclusion,excluded,base_score,ai_score,takeaway,limits,why,n,quiz,tags,alert,ai_at,url,first_seen';
const must = ({ data, error }) => { if (error) throw new Error(`Database: ${error.message}`); return data; };

// The first call after a quiet spell can be refused because Supabase's own clocks
// disagree for a moment. Nothing has run at that point, so asking again is safe.
export const patientFetch = (get = fetch, wait = 1000) => async (url, options) => {
  for (let tries = 0; ; tries++) {
    const res = await get(url, options);
    if (res.status !== 401 || tries >= 3 || !(await res.clone().text()).includes('JWT issued at future')) return res;
    await new Promise((r) => setTimeout(r, wait));
  }
};

export function supabaseStore() {
  const { SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY } = process.env;
  if (!SUPABASE_URL || !SUPABASE_SERVICE_ROLE_KEY) throw new Error('Database settings are missing');
  const db = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, { auth: { persistSession: false }, global: { fetch: patientFetch() } });
  const pages = async (make) => { // the API returns at most 1,000 rows a call
    const out = [];
    for (let from = 0; ; from += 1000) {
      const rows = must(await make().range(from, from + 999));
      out.push(...rows);
      if (rows.length < 1000) return out;
    }
  };
  return {
    async addItems(items) { // existing rows are left alone, so AI notes survive
      let added = 0;
      for (let i = 0; i < items.length; i += 200) {
        added += must(await db.from('brief_items').upsert(items.slice(i, i + 200), { onConflict: 'id', ignoreDuplicates: true }).select('id')).length;
      }
      return added;
    },
    // FDA can add devices to a recall it already published, so recalls are kept current.
    async putRecalls(items) {
      if (!items.length) return 0;
      const known = must(await db.from('brief_items').select('id').in('id', items.map((i) => i.id))).length;
      must(await db.from('brief_items').upsert(items, { onConflict: 'id' }));
      return items.length - known;
    },
    updateItem: async ({ id, ...rest }) => must(await db.from('brief_items').update(rest).eq('id', id)),
    listItems: (since) => pages(() => db.from('brief_items').select(LIST_COLS).gte('entered', since).order('id')),
    itemsById: async (ids) => ids.length ? must(await db.from('brief_items').select(LIST_COLS).in('id', ids.slice(0, 300))) : [],
    unassessed: async (since, min, limit) => must(await db.from('brief_items').select('id,title,journal,pub_types,abstract,alert,excluded')
      .eq('kind', 'paper').is('ai_at', null).eq('excluded', false).gte('entered', since).gte('base_score', min)
      .order('base_score', { ascending: false }).order('entered', { ascending: false }).limit(limit)),
    // A prefix match, since PubMed can add a place name after the journal; the caller checks the exact name.
    unassessedJournals: async (since, names) => must(await db.from('brief_items').select('id,title,journal,journal_abbr,pub_types,abstract,alert,excluded')
      .eq('kind', 'paper').is('ai_at', null).eq('excluded', false).gte('entered', since).not('abstract', 'is', null)
      .or(names.map((n) => `journal_abbr.ilike."${n}%"`).join(',')).order('entered', { ascending: false }).order('id').limit(300)),
    // Papers worth reading that have a summary but no quiz yet.
    unquizzed: async (since, min, limit) => must(await db.from('brief_items').select('id,title,abstract')
      .eq('kind', 'paper').is('quiz', null).not('ai_at', 'is', null).not('abstract', 'is', null).eq('excluded', false).gte('entered', since).gte('ai_score', min)
      .order('ai_score', { ascending: false }).order('entered', { ascending: false }).limit(limit)),
    feedback: async () => must(await db.from('brief_feedback').select('*').order('at', { ascending: false }).limit(300)),
    setFeedback: async (item_id, action) => action
      ? must(await db.from('brief_feedback').upsert({ item_id, action, at: new Date().toISOString() }))
      : must(await db.from('brief_feedback').delete().eq('item_id', item_id)),
    vaultItems: async (ids) => ids.length ? must(await db.from('brief_items').select(`${LIST_COLS},abstract,pub_types,volume,issue,pages`).in('id', ids)) : [],
    pendingVault: async () => must(await db.from('brief_feedback').select('item_id').eq('action', 'save').is('vaulted_at', null).like('item_id', 'pm%').order('at').limit(20)).map((r) => r.item_id),
    markVaulted: async (ids) => ids.length ? must(await db.from('brief_feedback').update({ vaulted_at: new Date().toISOString() }).in('item_id', ids).eq('action', 'save')) : [],
    addRun: async (run) => must(await db.from('brief_runs').insert(run)),
    lastRuns: async () => must(await db.from('brief_runs').select('*').order('id', { ascending: false }).limit(20)),
  };
}
