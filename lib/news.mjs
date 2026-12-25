import crypto from 'node:crypto';
import { XMLParser } from 'fast-xml-parser';
import { classifyTopic, isExcluded } from './rank.mjs';
import { decode } from './pubmed.mjs';

// Short queries on purpose: Google ignores the date limit when a query gets complicated.
const QUERIES = ['TAVR', 'TEER OR TMVR', 'LVAD OR Impella', 'ECMO', '"heart transplant"', '"cardiac surgery"', '"mitral valve" OR "tricuspid valve"',
  'CABG OR "aortic dissection"', 'site:tctmd.com', 'site:cardiovascularbusiness.com'];
// The old site took every outlet Google returned, which was mostly noise.
const SITES = ['tctmd.com', 'cardiovascularbusiness.com', 'medscape.com', 'healio.com', 'medpagetoday.com', 'cardiovascularnews.com', 'citoday.com',
  'ctsnet.org', 'dicardiology.com', 'fiercebiotech.com', 'medtechdive.com', 'massdevice.com', 'statnews.com', 'acc.org', 'heart.org', 'sts.org',
  'fda.gov', 'cms.gov', 'reuters.com', 'vascularnews.com', 'consultqd.clevelandclinic.org', 'managedhealthcareexecutive.com', 'medicaldevice-network.com',
  'beckershospitalreview.com', 'anesthesiologynews.com'];
const MAX_AGE = 10; // days

export async function fetchNews({ limit = 30 } = {}) {
  const results = await Promise.allSettled(QUERIES.map(async (q) => {
    const res = await fetch(`https://news.google.com/rss/search?q=${encodeURIComponent(`${q} when:${MAX_AGE}d`)}&hl=en-US&gl=US&ceid=US:en`, { signal: AbortSignal.timeout(20000) });
    if (!res.ok) throw new Error(`Google News returned ${res.status}`);
    return parseNews(await res.text());
  }));
  if (results.every((r) => r.status === 'rejected')) throw results[0].reason;
  const byId = new Map(results.flatMap((r) => r.value || []).map((n) => [n.id, n]));
  return [...byId.values()].sort((a, b) => b.entered.localeCompare(a.entered)).slice(0, limit);
}

const known = (url) => { try { const h = new URL(url).hostname; return SITES.some((s) => h === s || h.endsWith(`.${s}`)); } catch { return false; } };

export function parseNews(xml, now = Date.now()) {
  const parsed = new XMLParser({ ignoreAttributes: false, parseTagValue: false, processEntities: false, isArray: (n) => n === 'item' }).parse(xml);
  const items = parsed?.rss?.channel?.item;
  if (!items) { if (!parsed?.rss?.channel) throw new Error('Google News sent an unreadable feed'); return []; }
  const seen = new Set(), out = [];
  for (const it of items) {
    const raw = decode(decode(String(it.title ?? ''))).trim(), url = decode(String(it.link ?? '')).trim();
    const source = decode(String(it.source?.['#text'] ?? '')).trim() || raw.slice(raw.lastIndexOf(' - ') + 3);
    const title = raw.endsWith(` - ${source}`) ? raw.slice(0, -source.length - 3) : raw;
    const date = new Date(it.pubDate);
    const topic = classifyTopic(title);
    if (!title || !/^https:\/\//.test(url) || isNaN(date) || now - date > MAX_AGE * 86400000 || !known(it.source?.['@_url']) || topic === 'Other' || isExcluded(title)) continue;
    const key = title.toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 60);
    if (seen.has(key)) continue;
    seen.add(key);
    const day = date.toISOString().slice(0, 10);
    out.push({
      id: 'news_' + crypto.createHash('sha1').update(key).digest('hex').slice(0, 16), kind: 'news', title, authors: [],
      journal: source, journal_abbr: source, pub_date: day, entered: day, topic, design: 'Other', pub_types: [], abstract: null,
      conclusion: null, excluded: false, base_score: 30, alert: null, tags: [], url,
    });
  }
  return out;
}
