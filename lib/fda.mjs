import { classifyTopic } from './rank.mjs';

const PRODUCTS = ['Impella', 'HeartMate', '"ventricular assist"', '"extracorporeal membrane"', 'oxygenator', 'CARDIOHELP', '"intra-aortic balloon"',
  '"transcatheter heart valve"', '"transcatheter aortic"', '"heart valve"', 'SAPIEN', 'Evolut', 'Navitor', 'MitraClip', 'TriClip', 'EVOQUE',
  'annuloplasty', 'AtriClip', '"thoracic stent graft"', '"cardiopulmonary bypass"', 'cardioplegia'];

const iso = (d) => /^\d{8}$/.test(d || '') ? `${d.slice(0, 4)}-${d.slice(4, 6)}-${d.slice(6)}` : null;

// FDA device recalls, Class I (the most serious) and Class II.
export async function fetchRecalls({ days = 60, now = new Date() } = {}) {
  const day = (d) => d.toISOString().slice(0, 10).replace(/-/g, '');
  const from = day(new Date(now - days * 86400000));
  const search = `product_description:(${PRODUCTS.join(' OR ')}) AND report_date:[${from} TO ${day(now)}]`;
  const res = await fetch(`https://api.fda.gov/device/enforcement.json?limit=100&sort=report_date:desc&search=${encodeURIComponent(search)}`,
    { signal: AbortSignal.timeout(20000) });
  if (res.status === 404) return []; // openFDA answers 404 when nothing matches
  if (!res.ok) throw new Error(`FDA returned ${res.status}`);
  return parseRecalls(await res.json());
}

export function parseRecalls(json) {
  const byEvent = new Map();
  for (const r of json?.results || []) {
    if (!/^Class I{1,2}$/.test(r.classification || '')) continue;
    // One recall is listed once per product model; show it once.
    const seen = byEvent.get(r.event_id);
    if (seen && !(r.classification === 'Class I' && seen.classification !== 'Class I')) continue;
    byEvent.set(r.event_id, r);
  }
  return [...byEvent.values()].map((r) => {
    const product = String(r.product_description || '').replace(/\s+/g, ' ').trim();
    const short = product.replace(/^((generic|brand|trade|product|device|common)( \/ \w+)? names?|product description)\s*[:;-]?\s*/i, '').split(/[.;:]| with the below| Generic Name| Model\/Catalog| Model Number| Catalog Number/i)[0].slice(0, 110).trim();
    const reason = String(r.reason_for_recall || '').replace(/\s+/g, ' ').trim();
    const classI = r.classification === 'Class I';
    const topic = classifyTopic(product);
    return {
      id: `fda_${r.event_id}`, kind: 'recall', title: `${r.classification} recall: ${short}`, authors: [],
      journal: String(r.recalling_firm || 'FDA'), journal_abbr: 'FDA', pub_date: iso(r.recall_initiation_date), entered: iso(r.report_date),
      topic, design: 'Other', pub_types: [r.classification], abstract: reason,
      conclusion: reason.length > 420 ? reason.slice(0, reason.lastIndexOf(' ', 420)) + '…' : reason,
      excluded: false, base_score: classI ? 90 : 45, alert: classI ? 'FDA Class I recall, the most serious type' : null, tags: ['recall'],
      url: `https://www.accessdata.fda.gov/scripts/cdrh/cfdocs/cfRes/res.cfm?start_search=1&event_id=${encodeURIComponent(r.event_id)}`,
    };
  }).filter((r) => r.entered);
}
