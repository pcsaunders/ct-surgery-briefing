// Sends saved papers to the Literature Vault. Off until BRIEF_VAULT_TOKEN is
// set, and a failure here never stops a Save: the next update tries again.
const DEFAULT_URL = 'https://epigcrbreypejrmivwmo.supabase.co/functions/v1/brief-add';
const TOPICS = ['Coronary', 'Valve surgery', 'Transcatheter valve', 'Aortic', 'MCS and ECMO', 'Heart failure and transplant', 'Arrhythmia surgery', 'Perioperative and ICU', 'Quality and outcomes', 'Other'];
const DESIGNS = ['RCT', 'Meta-analysis', 'Cohort', 'Registry', 'Review', 'Guideline', 'Case report', 'Bench or animal', 'Editorial', 'Other'];

export const vaultOn = () => !!process.env.BRIEF_VAULT_TOKEN;
const str = (v) => v == null ? '' : String(v);

// One brief paper in the vault's record format.
export function toVault(p, now = Date.now()) {
  const authors = Array.isArray(p.authors) ? p.authors.map(str) : [];
  const year = str(p.pub_date).slice(0, 4);
  return {
    id: p.id, pmid: str(p.pmid), doi: str(p.doi), title: str(p.title), abstract: str(p.abstract).slice(0, 20000), journal: str(p.journal),
    authors, authorsShort: authors.length > 1 ? `${authors[0].split(' ')[0]} et al.` : str(authors[0]).split(' ')[0],
    year, pubDate: str(p.pub_date), volume: str(p.volume), issue: str(p.issue), pages: str(p.pages),
    topic: TOPICS.includes(p.topic) ? p.topic : 'Other', design: DESIGNS.includes(p.design) ? p.design : 'Other',
    n: str(p.n), takeaway: str(p.takeaway).slice(0, 1500), limits: str(p.limits).slice(0, 1500), note: '',
    tags: Array.isArray(p.tags) ? p.tags.slice(0, 5).map((t) => str(t).toLowerCase()) : [], types: Array.isArray(p.pub_types) ? p.pub_types : [], files: [],
    verified: true, fromCapture: false, priority: p.alert ? 3 : 2, status: 'unread', addedAt: now, readAt: null,
  };
}

// Returns a map of the brief's id -> 'added' | 'exists' | 'deleted' | 'invalid'. Throws when the vault can't be reached.
// The vault answers in the order sent and may use its own id, so results are matched by position.
export async function sendToVault(papers, { fetchFn = fetch, timeout = 6000 } = {}) {
  if (!papers.length) return new Map();
  const res = await fetchFn(process.env.BRIEF_VAULT_URL || DEFAULT_URL, {
    method: 'POST', signal: AbortSignal.timeout(timeout),
    headers: { 'content-type': 'application/json', authorization: `Bearer ${process.env.BRIEF_VAULT_TOKEN}` },
    body: JSON.stringify({ papers: papers.map((p) => toVault(p)) }),
  });
  if (!res.ok) throw new Error(`Vault answered ${res.status}`);
  const out = new Map();
  const results = (await res.json()).results || [];
  papers.forEach((p, i) => { if (['added', 'exists', 'deleted', 'invalid'].includes(results[i]?.status)) out.set(p.id, results[i].status); });
  return out;
}

// Sends the given saved papers and records which ones the vault now holds.
export async function vaultSync(store, ids, opt) {
  const papers = (await store.vaultItems(ids.slice(0, 20))).filter((p) => p.kind === 'paper' && /^\d+$/.test(p.pmid || ''));
  const results = await sendToVault(papers, opt);
  if (results.size) await store.markVaulted([...results.keys()]);
  return results;
}
