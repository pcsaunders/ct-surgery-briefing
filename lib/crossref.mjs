// Crossref, the registry where journals record a paper as they publish it, often a day or more before PubMed lists it.
const FIELDS = 'DOI,title,subtitle,author,created,container-title,type';
const plain = (s) => String(s || '').replace(/<[^>]+>/g, ' ').replace(/&amp;/g, '&').replace(/\s+/g, ' ').trim();

// Meeting abstracts are recorded by the thousand in the same journals: "TCT-306 ...", "Abstract 15263: ...", or a DOI
// with a number behind the paper's own, as in European Heart Journal supplements.
export const isMeetingAbstract = (w) => /suppl|^10\.1093\/\w+\/\w+\.\d+$/i.test(w.doi) || /^(abstract\b|[A-Z]{2,6}-\d+)/i.test(w.title);

export function toWork(i) {
  return { doi: String(i.DOI || '').toLowerCase(), title: plain([i.title?.[0], i.subtitle?.[0]].filter(Boolean).join(': ')), journal: plain(i['container-title']?.[0]),
    created: i.created?.['date-time'] || null, authors: (i.author || []).map((a) => plain(a.family || a.name)).filter(Boolean) };
}

// Everything these journals recorded from the day `since` on, up to `until`. Newest first, so a cut-off loses the oldest.
// A page can come back a few records short, so the total decides when to stop.
export async function recentWorks(issns, since, { get = fetch, most = 6000, until } = {}) {
  const out = [], filter = [...issns.map((i) => `issn:${i}`), `from-created-date:${since}`, ...(until ? [`until-created-date:${until}`] : []), 'type:journal-article'].join(',');
  for (let offset = 0, total = 1; offset < Math.min(total, most); offset += 1000) {
    const url = `https://api.crossref.org/works?${new URLSearchParams({ filter, select: FIELDS, sort: 'created', order: 'desc', rows: '1000', offset: String(offset) })}`;
    let res;
    for (let tries = 0; ; tries++) {
      res = await get(url, { headers: { 'user-agent': 'heart-literature/1.0' }, signal: AbortSignal.timeout(20000) });
      if (res.status !== 429 || tries >= 2) break;
      await new Promise((r) => setTimeout(r, 2000 * (tries + 1)));
    }
    if (!res.ok) throw new Error(`Crossref answered ${res.status}`);
    const { items, 'total-results': all } = (await res.json()).message;
    out.push(...items.map(toWork));
    total = all;
  }
  return out.filter((w) => w.doi && w.title && w.created && !isMeetingAbstract(w));
}
