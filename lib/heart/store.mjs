import { connect } from '../store.mjs';

const LIST_COLS = 'id,kind,doi,title,authors,journal,journal_abbr,pub_date,entered,audience,topic,design,notice,excluded,base_score,ai_score,finding,limits,for_surgeon,for_cardiologist,n,alert,ai_at,url';
const UNREAD_COLS = 'id,title,journal,journal_abbr,pub_types,abstract,entered,base_score,excluded';

export function heartStore() {
  const { db, pages, must } = connect();
  const items = () => db.from('heart_items'), runs = () => db.from('heart_runs');
  return {
    async known(ids) {
      const out = new Set();
      for (let i = 0; i < ids.length; i += 300) must(await items().select('id').in('id', ids.slice(i, i + 300))).forEach((r) => out.add(r.id));
      return out;
    },
    async addItems(list) { // existing rows are left alone, so AI notes survive
      let added = 0;
      for (let i = 0; i < list.length; i += 200) added += must(await items().upsert(list.slice(i, i + 200), { onConflict: 'id', ignoreDuplicates: true }).select('id')).length;
      return added;
    },
    async putRecalls(list) {
      if (!list.length) return 0;
      const known = must(await items().select('id').in('id', list.map((i) => i.id))).length;
      must(await items().upsert(list, { onConflict: 'id' }));
      return list.length - known;
    },
    updateItem: async ({ id, ...rest }) => must(await items().update(rest).eq('id', id)),
    listItems: (since) => pages(() => items().select(LIST_COLS).gte('entered', since).order('id')),
    unassessed: (since) => pages(() => items().select(UNREAD_COLS)
      .eq('kind', 'paper').is('ai_at', null).eq('excluded', false).gte('entered', since).order('id')),
    // Late-breaking studies of a meeting.
    itemsById: async (ids) => ids.length ? must(await items().select(LIST_COLS).in('id', ids)) : [],
    unreadById: async (ids) => ids.length ? must(await items().select(UNREAD_COLS).in('id', ids).is('ai_at', null).eq('excluded', false)) : [],
    listStudies: async () => must(await db.from('heart_studies').select('*').order('id')),
    addStudies: async (list) => must(await db.from('heart_studies').upsert(list, { onConflict: 'id', ignoreDuplicates: true })),
    linkStudy: async (id, item_id) => must(await db.from('heart_studies').update({ item_id }).eq('id', id)),
    claimCheck: async (name, before, at) => must(await db.from('heart_checks').update({ at }).eq('name', name).lt('at', before).select('name')).length > 0,
    addRun: async (run) => must(await runs().insert(run)),
    lastRuns: async () => must(await runs().select('*').order('id', { ascending: false }).limit(20)),
  };
}
