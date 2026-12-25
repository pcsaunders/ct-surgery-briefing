import crypto from 'node:crypto';
import { XMLParser } from 'fast-xml-parser';
import { classifyTopic, isExcluded } from './rank.mjs';
import { decode } from './pubmed.mjs';

const QUERY = '(TAVR OR TEER OR LVAD OR ECMO OR Impella OR CABG OR "heart transplant" OR "aortic dissection" OR "cardiac surgery" OR "heart valve" OR "mitral valve" OR "tricuspid valve" OR "structural heart")';

// The old site took every outlet Google returned, which was mostly noise.
const OUTLETS = /tctmd|cardiovascular business|medscape|healio|cardiovascular news|cardiac interventions|cardiothoracic surgical|cardiology advisor|dic|diagnostic and interventional|medpage|fierce|medtech ?dive|mass ?device|stat( news)?$|^stat\b|reuters|modern healthcare|becker|american college of cardiology|acc\.org|american heart association|society of thoracic surgeons|aats|fda|cms|tctap|pcronline|vascular news|endpoints|biospace|new york times|wall street journal|associated press|ap news|npr/i;

export async function fetchNews({ days = 4, limit = 30 } = {}) {
  const url = `https://news.google.com/rss/search?q=${encodeURIComponent(`${QUERY} when:${days}d`)}&hl=en-US&gl=US&ceid=US:en`;
  const res = await fetch(url, { signal: AbortSignal.timeout(20000) });
  if (!res.ok) throw new Error(`Google News returned ${res.status}`);
  return parseNews(await res.text()).slice(0, limit);
}

export function parseNews(xml) {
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
    if (!title || !/^https:\/\//.test(url) || isNaN(date) || !OUTLETS.test(source) || topic === 'Other' || isExcluded(title)) continue;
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
