// Heart Team Daily: journals, topics and the plain rules that sort a paper before AI reads it.
// The live site and /api/app keep their own rules in lib/rank.mjs.
import { journalKey } from '../brief.mjs';
import { journalTier } from '../rank.mjs';

// id is the short label in the app, abbr is PubMed's name.
export const JOURNALS = [
  ['Annals', 'Annals of Thoracic Surgery', 'Surgery', 'Ann Thorac Surg'],
  ['JTCVS', 'JTCVS', 'Surgery', 'J Thorac Cardiovasc Surg'],
  ['JTCVS Open', 'JTCVS Open', 'Surgery', 'JTCVS Open'],
  ['EJCTS', 'EJCTS', 'Surgery', 'Eur J Cardiothorac Surg'],
  ['JHLT', 'Journal of Heart and Lung Transplantation', 'Surgery', 'J Heart Lung Transplant'],
  ['JACC', 'JACC', 'Cardiology', 'J Am Coll Cardiol'],
  ['JAHA', 'Journal of the American Heart Association', 'Cardiology', 'J Am Heart Assoc'],
  ['Circulation', 'Circulation', 'Cardiology', 'Circulation'],
  ['EHJ', 'European Heart Journal', 'Cardiology', 'Eur Heart J'],
  ['JAMA Cardiology', 'JAMA Cardiology', 'Cardiology', 'JAMA Cardiol'],
  ['JACC Interventions', 'JACC: Cardiovascular Interventions', 'Cardiology', 'JACC Cardiovasc Interv'],
  ['JACC Heart Failure', 'JACC: Heart Failure', 'Cardiology', 'JACC Heart Fail'],
  ['EuroIntervention', 'EuroIntervention', 'Cardiology', 'EuroIntervention'],
  ['Heart Rhythm', 'Heart Rhythm', 'Cardiology', 'Heart Rhythm'],
  ['NEJM', 'New England Journal of Medicine', 'General', 'N Engl J Med'],
  ['Lancet', 'The Lancet', 'General', 'Lancet'],
  ['JAMA', 'JAMA', 'General', 'JAMA'],
].map(([id, name, group, abbr]) => ({ id, name, group, abbr }));
export const OTHER = { id: 'Other', name: 'All other journals in PubMed', group: 'General' };
const byAbbr = new Map(JOURNALS.map((j) => [j.abbr.toLowerCase(), j]));
export const journalOf = (abbr) => byAbbr.get(journalKey(abbr || '').toLowerCase()) || OTHER;

export const TOPICS = ['Aortic valve', 'Mitral and tricuspid', 'Coronary', 'Aorta', 'LVAD and shock', 'Heart failure and transplant',
  'Atrial fibrillation', 'EP and devices', 'Endocarditis', 'Prevention', 'Pulmonary embolism', 'Pulmonary hypertension', 'Imaging', 'Perioperative and ICU', 'Other'];

const TOPIC_RULES = [
  ['Endocarditis', /endocarditis/i],
  ['Pulmonary hypertension', /pulmonary (arterial |venous )?hypertension|chronic thromboembolic pulmonary|\bCTEPH\b|thromboendarterectomy|sotatercept|treprostinil|selexipag|riociguat/i],
  ['Pulmonary embolism', /pulmonary embol|venous thromboembol|deep vein/i],
  ['LVAD and shock', /\b(VA-?)?ECMO\b|\bECLS\b|\bECPR\b|extracorporeal (membrane|life|cardiopulmonary)|mechanical circulatory|ventricular assist|\bp?LVADs?\b|heartmate|impella|intra-?aortic balloon|cardiogenic shock|microaxial/i],
  ['Mitral and tricuspid', /mitral|tricuspid|\bTEER\b|\bTMV[RI]\b|\bTTV[RI]\b|edge-to-edge|mitraclip|triclip|annuloplasty/i],
  ['Aortic valve', /aortic (valve|stenosis|regurgitation|root enlargement)|\bTAV[RI]\b|\bSAVR\b|valve-in-valve|\bRoss\b|bicuspid/i],
  ['Aorta', /aortic (dissection|aneurysm|arch|root)|thoracic aort|thoracoabdominal|ascending aort|\bTEVAR\b|elephant trunk|valve-sparing|intramural hematoma|aortopathy/i],
  ['Atrial fibrillation', /atrial (fibrillation|flutter|appendage|arrhythmia)|cox-?maze|pulsed.field|pulmonary vein isolation/i],
  ['Coronary', /coronary|\bCABG\b|\bPCI\b|percutaneous coronary|myocardial infarction|\bSTEMI\b|acute coronary|left main|saphenous vein graft|angina|antiplatelet|stent/i],
  ['Heart failure and transplant', /heart failure|heart transplant|cardiac transplant|cardiomyopath|\bHF[pr]EF\b|donation after circulatory|normothermic regional|allograft|donor heart|amyloid|myectomy|myocarditis/i],
  ['EP and devices', /pacemaker|\bpacing\b|defibrillator|\bICDs?\b|ventricular (tachycardia|arrhythmia|fibrillation)|sudden cardiac|cardiac resynchron|\bablation\b|long QT|Brugada|conduction/i],
  ['Prevention', /cholesterol|\bLDL|lipoprotein|lipid|statin|PCSK9|hypertension|blood pressure|obesity|diabet|GLP-1|cardiovascular (risk|prevention|events)|exercise|smoking|physical activity/i],
  ['Perioperative and ICU', /cardiopulmonary bypass|cardiac surg|heart surgery|cardioplegi|sternal|sternotomy|vasopleg|delirium|patient blood management|acute kidney injury|intensive care/i],
  ['Imaging', /echocardiogra|magnetic resonance|computed tomograph|\bCMR\b|\bCCTA\b|\bPET\b|imaging|radiomic/i],
];
export function topicOf(title, abstract = '') {
  let best = ['Other', 0];
  for (const [topic, re] of TOPIC_RULES) {
    const score = (re.test(title) ? 6 : 0) + Math.min(4, (abstract.match(new RegExp(re.source, 'gi')) || []).length);
    if (score > best[1]) best = [topic, score];
  }
  return best[1] >= 3 ? best[0] : 'Other';
}

// Used only until AI has read the paper, so a day without AI still shows papers in sensible lists.
const BOTH = /aortic (valve|stenosis|regurgitation|dissection|aneurysm)|mitral|tricuspid|\bTAV[RI]\b|\bSAVR\b|\bTEER\b|transcatheter|\bCABG\b|coronary artery bypass|left main|multivessel|cardiogenic shock|\bECMO\b|extracorporeal|assist device|\bLVADs?\b|circulatory support|heart transplant|appendage|endocarditis/i;
export function audienceOf(p) {
  if (BOTH.test(p.title)) return 'both';
  return journalOf(p.journal_abbr).group === 'Surgery' || /surg|bypass|sternotomy|cardioplegi/i.test(p.title) ? 'surgery' : 'cardiology';
}

const TIER_POINTS = { A: 28, B: 22, C: 14, other: 4, low: -6 };
const DESIGN_POINTS = { Guideline: 30, RCT: 28, 'Meta-analysis': 17, Registry: 16, Cohort: 12, Review: 8, Other: 8, Editorial: -10, 'Case report': -20, 'Bench or animal': -14 };
// Cardiology journals that the live site's surgical list does not rate.
const STRONG = /^(EuroIntervention|Heart Rhythm|Europace|JACC Clin Electrophysiol|JACC Cardiovasc Imaging|Circ Arrhythm Electrophysiol|Eur J Prev Cardiol)$/i;
const FAMILY = /^(JACC |J Soc Cardiovasc Angiogr Interv|Circ |Eur Heart J |Eur J |J Cardiovasc Electrophysiol|J Am Soc Echocardiogr|Can J Cardiol|JAMA Netw Open)/i;
export function baseOf(p) {
  const abbr = journalKey(p.journal_abbr || '');
  const tier = STRONG.test(abbr) ? 'B' : journalTier(abbr) === 'other' && FAMILY.test(abbr) ? 'C' : journalTier(abbr);
  const d = DESIGN_POINTS[p.design] ?? 0, pts = d > 0 && (tier === 'other' || tier === 'low') ? d * 0.6 : d;
  return Math.max(0, Math.min(100, Math.round(18 + TIER_POINTS[tier] + pts + (p.topic === 'Other' ? -8 : 12))));
}

// Every study with an abstract from a named journal is read. From the rest of PubMed, only what the rules rank high enough.
export const OTHER_FLOOR = 52;
// General thoracic surgery that the live site's list of excluded subjects misses. Titles only: abstracts mention these in passing.
const THORACIC = /lung (adenocarcinoma|carcinoma|nodule|tumou?r|metastas|volume reduction)|pulmonary (nodule|resection|metastasectomy)|non-?small[- ]cell|\bNSCLC\b|mesothelioma|sublobar|wedge resection|ctDNA|tumou?r-informed|(canon|curriculum) of thoracic surgery|general thoracic/i;
export const isThoracic = (title) => THORACIC.test(title);
export function worthReading(p) {
  if (p.excluded || !p.abstract || ['Editorial', 'Case report', 'Bench or animal'].includes(p.design)) return false;
  return journalOf(p.journal_abbr) !== OTHER || p.base_score >= OTHER_FLOOR;
}

// One of PubMed's records, sorted by these rules instead of the live site's.
export function toHeart(p) {
  const { id, kind, pmid, doi, title, authors, journal, journal_abbr, pub_date, entered, pub_types, abstract, design, excluded, url } = p;
  const out = { id, kind, pmid, doi, title, authors, journal, journal_abbr, pub_date, entered, pub_types, abstract, design, excluded: excluded || isThoracic(title), url, topic: topicOf(title, abstract || '') };
  return { ...out, audience: audienceOf(out), base_score: baseOf(out), alert: null };
}

const DAY = 86400000;
const age = (d, now) => Math.max(0, Math.floor((now - Date.parse(d)) / DAY));
// The top of a list. No topic takes more than three places, and neither side's journals more than five of eight,
// because surgery journals publish most of the shared papers. The app runs the same rule on the device.
export function pickToday(items, now = Date.now(), { min = 5, max = 8, floor = 38, perTopic = 3, perGroup = 5, perShared = Infinity } = {}) {
  const pick = (window) => {
    const used = {}, out = [];
    const ranked = items.filter((i) => i.score >= floor && age(i.entered, now) <= window)
      .map((i) => ({ i, s: Math.round(100 * (i.score - 3 * age(i.entered, now))) }))
      .sort((a, b) => b.s - a.s || (a.i.id < b.i.id ? 1 : -1));
    for (const { i } of ranked) {
      if (out.length === max) break;
      const g = `g:${journalOf(i.journal_abbr).group}`, t = `t:${i.topic}`;
      if (i.audience === 'both' && (used.shared || 0) >= perShared) continue;
      if ((used[t] || 0) >= perTopic || (g !== 'g:General' && (used[g] || 0) >= perGroup)) continue;
      used[t] = (used[t] || 0) + 1; used[g] = (used[g] || 0) + 1;
      if (i.audience === 'both') used.shared = (used.shared || 0) + 1;
      out.push(i);
    }
    return out;
  };
  const fresh = pick(3);
  return fresh.length >= min ? fresh : pick(7);
}

// What each of the app's three tabs opens with. Surgery and Cardiology also show shared papers, so nobody has to read two tabs,
// but in at most five of the eight places, so that side's own papers are not crowded out.
export const pickFor = (items, audience, now) => audience === 'both' ? pickToday(items.filter((i) => i.audience === 'both'), now)
  : pickToday(items.filter((i) => i.audience === audience || i.audience === 'both'), now, { perGroup: Infinity, perShared: 5 });
