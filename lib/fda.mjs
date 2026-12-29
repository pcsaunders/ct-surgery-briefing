import { classifyTopic } from './rank.mjs';

export const PRODUCTS = ['Impella', 'HeartMate', '"ventricular assist"', '"extracorporeal membrane"', 'oxygenator', 'CARDIOHELP', '"intra-aortic balloon"',
  '"transcatheter heart valve"', '"transcatheter aortic"', '"heart valve"', 'SAPIEN', 'Evolut', 'Navitor', 'MitraClip', 'TriClip', 'EVOQUE',
  'annuloplasty', 'AtriClip', '"thoracic stent graft"', '"cardiopulmonary bypass"', 'cardioplegia'];

const iso = (d) => /^\d{8}$/.test(d || '') ? `${d.slice(0, 4)}-${d.slice(4, 6)}-${d.slice(6)}` : null;

async function query(search) {
  const res = await fetch(`https://api.fda.gov/device/enforcement.json?limit=1000&sort=report_date:desc&search=${encodeURIComponent(search)}`,
    { signal: AbortSignal.timeout(20000) });
  if (res.status === 404) return []; // openFDA answers 404 when nothing matches
  if (!res.ok) throw new Error(`FDA returned ${res.status}`);
  return (await res.json()).results || [];
}

// FDA device recalls, Class I (the most serious) and Class II.
export async function fetchRecalls({ days = 60, now = new Date(), get = query, products = PRODUCTS } = {}) {
  const day = (d) => d.toISOString().slice(0, 10).replace(/-/g, '');
  const from = day(new Date(now - days * 86400000));
  const matches = await get(`product_description:(${products.join(' OR ')}) AND report_date:[${from} TO ${day(now)}]`);
  // The search finds only devices whose own text matches, so ask again for everything in each recall.
  const ids = [...new Set(matches.map((r) => r.event_id).filter((id) => /^\d+$/.test(id || '')))];
  const all = [];
  for (let i = 0; i < ids.length; i += 25) all.push(...await get(`event_id:(${ids.slice(i, i + 25).join(' OR ')})`));
  return parseRecalls({ results: all });
}

const LABEL = String.raw`(?:(?:generic|brand|trade|product|proprietary|device|common)(?: \/ \w+)? names?|product descriptions?)`;
const NEXT_FIELD = new RegExp(String.raw`[.;:]|,? (?:with the below|${LABEL}\b|software version|(?:model|catalog|part|item|reference)(?:\/(?:catalog|model))? (?:numbers?|no\b))`, 'i');

// The device's name: the start of FDA's description, without field labels, packaging or symbols that arrive garbled.
export function deviceName(description) {
  const text = String(description || '').replace(/[ÂÃ]?[¿®™©]|�/g, '').trim().replace(/\s{2,}|\n/g, ', ').replace(/\s+/g, ' ')
    .replace(new RegExp(`^${LABEL}\\s*[:;-]?,?\\s*`, 'i'), '');
  return text.split(NEXT_FIELD)[0].replace(/,\s*packaged$/i, '').replace(/[\s,]+$/, '').slice(0, 110).trim();
}

export function parseRecalls(json) {
  const byEvent = new Map();
  for (const r of json?.results || []) {
    if (!/^Class I{1,2}$/.test(r.classification || '')) continue;
    if (!byEvent.has(r.event_id)) byEvent.set(r.event_id, []);
    byEvent.get(r.event_id).push(r);
  }
  return [...byEvent.values()].map((rows) => {
    // The most serious class leads, then the newest notice, so a device added later brings the recall back up.
    rows.sort((a, b) => a.classification.length - b.classification.length || String(b.report_date).localeCompare(String(a.report_date)));
    const r = rows[0], names = new Map();
    for (const x of rows) {
      const name = deviceName(x.product_description) || 'Device not named';
      if (!names.has(name)) names.set(name, x.classification === r.classification ? name : `${name} (${x.classification})`);
    }
    const devices = [...names.values()].sort((a, b) => a.localeCompare(b));
    const reason = String(r.reason_for_recall || '').replace(/\s+/g, ' ').trim();
    const classI = r.classification === 'Class I';
    const many = devices.length > 1 ? `, ${devices.length} devices` : '';
    const more = devices.length > 3 ? ` and ${devices.length - 3} more` : '';
    return {
      id: `fda_${r.event_id}`, kind: 'recall', title: `${r.classification} recall${many}: ${devices.slice(0, 3).join(', ')}${more}`, authors: [],
      journal: String(r.recalling_firm || 'FDA'), journal_abbr: 'FDA', pub_date: iso(r.recall_initiation_date), entered: iso(r.report_date),
      topic: classifyTopic(rows.map((x) => x.product_description).join(' ')), design: 'Other', pub_types: [r.classification], abstract: reason,
      conclusion: `${devices.length > 1 ? 'Devices' : 'Device'}: ${devices.join('; ')}.\n\nReason: ${reason.length > 420 ? reason.slice(0, reason.lastIndexOf(' ', 420)) + '…' : reason || 'not given'}`,
      excluded: false, base_score: classI ? 90 : 45, alert: classI ? 'FDA Class I recall, the most serious type' : null, tags: ['recall'],
      url: `https://www.accessdata.fda.gov/scripts/cdrh/cfdocs/cfRes/res.cfm?start_search=1&event_id=${encodeURIComponent(r.event_id)}`,
    };
  }).filter((r) => r.entered);
}
