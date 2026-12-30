import { XMLParser } from 'fast-xml-parser';
import { baseScore, classifyDesign, classifyTopic, isExcluded, ruleAlert } from './rank.mjs';

const BASE = 'https://eutils.ncbi.nlm.nih.gov/entrez/eutils';
const tiab = (terms) => '(' + terms.map((t) => `"${t}"[tiab]`).join(' OR ') + ')';

const CARDIAC = tiab(['cardiac surgery', 'heart surgery', 'CABG', 'coronary artery bypass', 'aortic valve', 'mitral', 'tricuspid',
  'TAVR', 'TAVI', 'transcatheter', 'ventricular assist', 'mechanical circulatory support', 'ECMO', 'extracorporeal membrane oxygenation',
  'cardiogenic shock', 'heart transplantation', 'heart failure', 'aortic dissection', 'thoracic aortic', 'left main', 'revascularization']);

export const QUERIES = {
  coronary: tiab(['coronary artery bypass', 'CABG', 'surgical revascularization', 'off-pump', 'internal mammary artery', 'internal thoracic artery', 'radial artery graft']),
  valve: tiab(['aortic valve replacement', 'SAVR', 'mitral valve repair', 'mitral valve surgery', 'mitral valve replacement', 'tricuspid valve surgery', 'tricuspid valve repair', 'valve surgery', 'structural valve deterioration', 'Ross procedure', 'infective endocarditis', 'mitral regurgitation', 'tricuspid regurgitation', 'aortic stenosis']),
  transcatheter: tiab(['TAVR', 'TAVI', 'transcatheter aortic', 'transcatheter mitral', 'transcatheter tricuspid', 'edge-to-edge repair', 'TEER', 'MitraClip', 'TriClip', 'valve-in-valve', 'TMVR']),
  aortic: tiab(['aortic dissection', 'thoracic aortic aneurysm', 'ascending aorta', 'aortic arch surgery', 'arch replacement', 'aortic root replacement', 'elephant trunk', 'TEVAR', 'valve-sparing root']),
  mcs: tiab(['ECMO', 'extracorporeal membrane oxygenation', 'extracorporeal life support', 'mechanical circulatory support', 'ventricular assist device', 'LVAD', 'HeartMate', 'Impella', 'microaxial flow pump', 'cardiogenic shock']),
  hf: tiab(['heart transplantation', 'heart transplant', 'cardiac transplantation', 'normothermic regional perfusion', 'primary graft dysfunction', 'advanced heart failure', 'septal myectomy', 'surgical ventricular reconstruction']),
  arrhythmia: tiab(['Cox-maze', 'surgical ablation', 'left atrial appendage exclusion', 'left atrial appendage occlusion', 'hybrid ablation']),
  periop: tiab(['cardiac surgery', 'cardiopulmonary bypass', 'cardioplegia', 'sternal wound', 'vasoplegia']),
  journals: '("Ann Thorac Surg"[ta] OR "J Thorac Cardiovasc Surg"[ta] OR "Eur J Cardiothorac Surg"[ta] OR 1873-734X[is] OR 1010-7940[is] OR "JTCVS Open"[ta] OR "J Heart Lung Transplant"[ta])',
  major: `("N Engl J Med"[ta] OR "Lancet"[ta] OR "JAMA"[ta] OR "Circulation"[ta] OR "J Am Coll Cardiol"[ta] OR "Eur Heart J"[ta] OR "BMJ"[ta]) AND ${CARDIAC}`,
};

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let lastCall = 0;

async function eutils(path, params) {
  const body = new URLSearchParams({ db: 'pubmed', tool: 'ctsurgerybriefing', ...params });
  if (process.env.PUBMED_API_KEY) body.set('api_key', process.env.PUBMED_API_KEY);
  for (let attempt = 0; ; attempt++) {
    // NCBI allows three requests a second without a key.
    const wait = lastCall + 360 - Date.now();
    if (wait > 0) await sleep(wait);
    lastCall = Date.now();
    let res;
    try {
      res = await fetch(`${BASE}/${path}`, { method: 'POST', body, signal: AbortSignal.timeout(30000) });
    } catch (e) {
      if (attempt < 2) { await sleep(1000 * (attempt + 1)); continue; }
      throw new Error(`PubMed did not respond: ${e.message}`);
    }
    if (res.ok) {
      // A connection can also drop halfway through a long answer.
      try { return new Response(await res.text()); } catch (e) {
        if (attempt < 2) { await sleep(1000 * (attempt + 1)); continue; }
        throw new Error(`PubMed's answer was cut off: ${e.message}`);
      }
    }
    if (attempt < 2 && (res.status === 429 || res.status >= 500)) { await sleep(1000 * (attempt + 1)); continue; }
    throw new Error(`PubMed ${path} returned ${res.status}`);
  }
}

async function esearch(term, extra) {
  const res = await eutils('esearch.fcgi', { term, retmode: 'json', ...extra });
  const r = (await res.json())?.esearchresult;
  if (!r || r.ERROR) throw new Error(`PubMed search failed: ${r?.ERROR || 'no result'}`);
  return r.idlist || [];
}

export async function findNew(days, queries = QUERIES, retmax = 400) {
  const ids = new Set();
  for (const q of Object.values(queries)) {
    const found = await esearch(`${q} AND english[la]`, { retmax: String(retmax), datetype: 'edat', reldate: String(days) });
    found.forEach((i) => ids.add(i));
  }
  return [...ids];
}

// PubMed's own term mapping handles plain phrases, so search needs no AI and costs nothing.
export async function searchPapers(term, limit = 20) {
  return fetchPapers(await esearch(term, { retmax: String(limit), sort: 'relevance' }));
}

// PubMed's records for these DOIs. A paper it does not list yet is simply missing.
export async function papersByDoi(dois) {
  if (!dois.length) return [];
  const wanted = new Set(dois.map((d) => d.toLowerCase()));
  return (await fetchPapers(await esearch(dois.map((d) => `"${d}"[aid]`).join(' OR '), { retmax: '100' }))).filter((p) => wanted.has((p.doi || '').toLowerCase()));
}

export async function fetchPapers(pmids) {
  const out = [];
  for (let i = 0; i < pmids.length; i += 150) {
    const res = await eutils('efetch.fcgi', { id: pmids.slice(i, i + 150).join(','), retmode: 'xml' });
    out.push(...parsePubmedXml(await res.text()));
  }
  return out;
}

// Conflict statements and funders, read when a paper goes to the AI. They sit outside the
// abstract in PubMed, and some arrive days after the paper does.
export async function fetchDisclosures(pmids) {
  if (!pmids.length) return new Map();
  const res = await eutils('efetch.fcgi', { id: pmids.join(','), retmode: 'xml' });
  return parseDisclosures(await res.text());
}

export function parseDisclosures(xml) {
  const list = parser.parse(flatten(xml))?.PubmedArticleSet?.PubmedArticle ?? [];
  return new Map(list.map(({ MedlineCitation: med }) => {
    const funders = [...new Set([med?.Article?.GrantList?.Grant ?? []].flat().map((g) => text(g.Agency)).filter(Boolean))];
    const coi = [med?.CoiStatement ?? []].flat().map(text).filter(Boolean).join(' ');
    return [text(med?.PMID), [funders.length && `Funders: ${funders.join('; ')}.`, coi].filter(Boolean).join(' ').slice(0, 6000)];
  }).filter(([id, said]) => id && said));
}

const parser = new XMLParser({
  ignoreAttributes: false, attributeNamePrefix: '@_', parseTagValue: false, parseAttributeValue: false, processEntities: false,
  isArray: (name) => ['PubmedArticle', 'AbstractText', 'Author', 'PublicationType', 'ArticleId', 'PubMedPubDate', 'ELocationID'].includes(name),
});

const NAMED = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" };
export const decode = (s) => s.replace(/&(#x[0-9a-f]+|#\d+|amp|lt|gt|quot|apos);/gi, (_, e) =>
  e[0] !== '#' ? NAMED[e.toLowerCase()] : String.fromCodePoint(e[1].toLowerCase() === 'x' ? parseInt(e.slice(2), 16) : Number(e.slice(1))));

const text = (n) => {
  if (n == null) return '';
  const raw = typeof n === 'object' ? (n['#text'] ?? '') : n;
  return decode(String(raw)).replace(/\s+/g, ' ').trim();
};

// Italics and superscripts inside a title otherwise scramble its word order.
const flatten = (xml) => xml.replace(/<\/?(i|b|u|em|strong|sup|sub|mml:[a-z]+)(\s[^>]*)?\/?>/gi, '');

export function parsePubmedXml(xml) {
  const list = parser.parse(flatten(xml))?.PubmedArticleSet?.PubmedArticle ?? [];
  return list.map(parseArticle).filter(Boolean);
}

const MONTHS = { jan: 1, feb: 2, mar: 3, apr: 4, may: 5, jun: 6, jul: 7, aug: 8, sep: 9, oct: 10, nov: 11, dec: 12 };
function isoDate(d) {
  const y = text(d?.Year);
  if (!/^\d{4}$/.test(y)) return null;
  const mRaw = text(d.Month).toLowerCase();
  const m = MONTHS[mRaw.slice(0, 3)] || Number(mRaw) || 1;
  const day = Number(text(d.Day)) || 1;
  return `${y}-${String(m).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
}

function conclusionOf(parts, abstract) {
  const labelled = parts.find((p) => /conclusion|interpretation/i.test(p?.['@_Label'] || p?.['@_NlmCategory'] || ''));
  if (labelled) return text(labelled);
  if (!abstract) return null;
  // Protect "vs.", "et al." and decimals before splitting into sentences.
  const sentences = abstract.replace(/\b(vs|al|e\.g|i\.e|Fig|No)\./g, '$1\u0001').split(/(?<=[.!?])\s+(?=[A-Z])/).map((s) => s.replace(/\u0001/g, '.'));
  return sentences.slice(-2).join(' ');
}
const shorten = (s, max = 420) => !s || s.length <= max ? s : s.slice(0, s.lastIndexOf(' ', max)) + '…';

function parseArticle(entry) {
  const med = entry.MedlineCitation, art = med?.Article;
  const pmid = text(med?.PMID), title = text(art?.ArticleTitle).replace(/^\[|\]\.?$/g, '');
  if (!pmid || !title) return null;
  const pub_types = (art.PublicationTypeList?.PublicationType || []).map(text);
  if (pub_types.some((t) => /Erratum|Retraction Notice|Retraction of Publication/i.test(t))) return null;

  const parts = art.Abstract?.AbstractText || [];
  const abstract = parts.map((p) => {
    const label = p?.['@_Label'];
    return (label ? `${label}: ` : '') + text(p);
  }).join(' ').trim() || null;

  const authors = (art.AuthorList?.Author || []).map((a) =>
    a.CollectiveName ? text(a.CollectiveName) : [text(a.LastName), text(a.Initials)].filter(Boolean).join(' ')).filter(Boolean);
  const issue = art.Journal?.JournalIssue;
  const history = entry.PubmedData?.History?.PubMedPubDate || [];
  const entered = isoDate(history.find((d) => d['@_PubStatus'] === 'entrez') || history.find((d) => d['@_PubStatus'] === 'pubmed'))
    || new Date().toISOString().slice(0, 10);
  const doi = text((entry.PubmedData?.ArticleIdList?.ArticleId || []).find((a) => a['@_IdType'] === 'doi'))
    || text((art.ELocationID || []).find((a) => a['@_EIdType'] === 'doi')) || null;
  // Print issues are often dated months ahead; the online date is when it really appeared.
  const ed = Array.isArray(art.ArticleDate) ? art.ArticleDate[0] : art.ArticleDate;
  let pub_date = isoDate(ed) || isoDate(issue?.PubDate) || entered;
  if (pub_date > entered) pub_date = entered;

  const journal = text(art.Journal?.Title), journal_abbr = text(art.Journal?.ISOAbbreviation) || text(med.MedlineJournalInfo?.MedlineTA);
  const p = {
    id: `pm${pmid}`, kind: 'paper', pmid, doi, title, authors, journal, journal_abbr,
    volume: text(issue?.Volume) || null, issue: text(issue?.Issue) || null, pages: text(art.Pagination?.MedlinePgn) || null,
    pub_date, entered, pub_types, abstract, conclusion: shorten(conclusionOf(parts, abstract)),
    topic: classifyTopic(title, abstract || ''), design: classifyDesign(title, abstract || '', pub_types),
    excluded: isExcluded(title, journal), url: `https://pubmed.ncbi.nlm.nih.gov/${pmid}/`, tags: [],
  };
  p.base_score = baseScore(p);
  p.alert = ruleAlert(p);
  return p;
}
