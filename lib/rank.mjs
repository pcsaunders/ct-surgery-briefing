// Topic, study design, scope and score. Plain rules, so the brief still ranks
// papers when the AI step is unavailable. Topic and design names match
// Literature Vault exactly.

export const TOPICS = ['Coronary', 'Valve surgery', 'Transcatheter valve', 'Aortic', 'MCS and ECMO',
  'Heart failure and transplant', 'Arrhythmia surgery', 'Perioperative and ICU', 'Quality and outcomes', 'Other'];
export const DESIGNS = ['RCT', 'Meta-analysis', 'Cohort', 'Registry', 'Review', 'Guideline', 'Case report',
  'Bench or animal', 'Editorial', 'Other'];

const TOPIC_RULES = [
  ['Transcatheter valve', /\bTAV[RI]\b|\bTEER\b|\bTMV[RI]\b|\bTTV[RI]\b|transcatheter (?!ablation|pulmonary|closure|arterial|embol)|(balloon|self)-expand\w+ valve|edge-to-edge|mitraclip|triclip|valve-in-valve|paravalvular leak closure/i],
  ['MCS and ECMO', /\bECMO\b|\bVA-?ECMO\b|\bECLS\b|\bECPR\b|extracorporeal (membrane|life|cardiopulmonary)|mechanical circulatory|ventricular assist|\bp?LVADs?\b|\bBiVAD\b|\bRVAD\b|heartmate|impella|tandemheart|intra-?aortic balloon|cardiogenic shock|microaxial/i],
  ['Heart failure and transplant', /heart transplant|cardiac transplant|heart failure|donation after circulatory|normothermic regional|cardiac allograft|primary graft dysfunction|donor heart|ventricular reconstruction|cardiomyopath|septal myectomy/i],
  ['Aortic', /aortic (dissection|aneurysm|arch|root)|thoracic aort|thoracoabdominal|ascending aort|\bTEVAR\b|elephant trunk|hemiarch|\bBentall\b|valve-sparing|intramural hematoma|aortopathy/i],
  ['Coronary', /coronary artery bypass|\bCABG\b|coronary (revascularization|surgery)|(internal (mammary|thoracic)|radial) artery|saphenous vein graft|off-pump|left main|multivessel|graft patency/i],
  ['Arrhythmia surgery', /cox-?maze|\bmaze\b|surgical ablation|left atrial appendage|hybrid ablation|epicardial ablation/i],
  ['Valve surgery', /aortic valve replacement|\bSAVR\b|(mitral|tricuspid|aortic) (valve|regurgitation|stenosis|repair)|valve (surgery|replacement|repair|deterioration)|bioprosthe|endocarditis|Ross procedure|annuloplasty|bicuspid|valvular/i],
  ['Quality and outcomes', /STS (score|database|risk|PROM)|risk (model|prediction|score)|surgeon volume|hospital volume|failure to rescue|public reporting|readmission|cost-effective|reimburse|workforce|surgical training|disparit/i],
  ['Perioperative and ICU', /cardiopulmonary bypass|cardiac surg|heart surgery|cardioplegi|postoperative atrial fibrillation|sternal|sternotomy|vasopleg|delirium|patient blood management|acute kidney injury/i],
];

const OUT_OF_SCOPE = /congenital|pa?ediatric|\bneonat|\binfants?\b|\bchild(ren)?\b|\bfetal\b|fontan|tetralogy|hypoplastic left|single ventricle|lung (cancer|transplant|resection)|lobectomy|segmentectomy|pneumonectomy|\bo?esophag(us|eal|ectomy)|mediastin(um|al mass|al tumou?r)|thym(oma|ectomy)|trache(al|obronch)|pleural|pneumothorax|pectus|abdominal aortic/i;
const ANIMAL = /\b(rats?|mice|mouse|murine|porcine|swine|ovine|sheep|canine|rabbits?|zebrafish)\b|in vitro|ex vivo model|computational fluid/i;

export function classifyTopic(title, abstract = '') {
  let best = ['Other', 0];
  for (const [topic, re] of TOPIC_RULES) {
    const all = new RegExp(re.source, 'gi');
    const score = (re.test(title) ? 6 : 0) + Math.min(4, (abstract.match(all) || []).length);
    if (score > best[1]) best = [topic, score];
  }
  return best[1] >= 3 ? best[0] : 'Other';
}

// Only the title is checked: abstracts often mention excluded groups in passing.
export function isExcluded(title, journal = '') {
  const t = `${title} ${/pediatr|paediatr|congenital/i.test(journal) ? 'pediatric' : ''}`;
  return OUT_OF_SCOPE.test(t);
}

export function classifyDesign(title, abstract = '', pubTypes = []) {
  const types = pubTypes.join('|');
  const t = title;
  if (/Practice Guideline|^Guideline|\|Guideline/i.test(types) || /\bguidelines?\b.*\b(for|on|of)\b|expert consensus|consensus (statement|document)|scientific statement|clinical practice guideline/i.test(t)) {
    return /adherence|compar|concordan|impact of|implementation|according to/i.test(t) ? 'Cohort' : 'Guideline';
  }
  if (/Case Reports/i.test(types) || /case report|case series|: a case|first-in-human case/i.test(t)) return 'Case report';
  if (/Editorial|Comment|Letter|News/i.test(types) || /^(commentary|reply|letter|invited|response to)\b/i.test(t)) return 'Editorial';
  if (/Meta-Analysis/i.test(types) || /meta-?\s?analy/i.test(t)) return 'Meta-analysis';
  const protocol = /\b(protocol|rationale and design|study design|design and rationale)\b/i.test(t) || /Trial Protocol/i.test(types);
  if (!protocol && (/Randomized Controlled Trial/i.test(types) || /randomi[sz]ed/i.test(t) && /trial|study|clinical/i.test(t)
    || /\bwere (centrally |then )?randomly assigned|\bwe randomly assigned|patients were randomi[sz]ed/i.test(abstract))) return 'RCT';
  if (ANIMAL.test(t)) return 'Bench or animal';
  if (/Review/i.test(types) || /\breview\b/i.test(t)) return 'Review';
  if (protocol) return 'Other';
  if (/\bregistr(y|ies)\b|national (database|inpatient)|STS database/i.test(`${t} ${abstract}`)) return 'Registry';
  if (/retrospective|cohort|consecutive patients|propensity|single-cent(er|re)|multicent(er|re)|prospective/i.test(`${t} ${abstract}`)) return 'Cohort';
  return 'Other';
}

const TIER_A = /^(n engl j med|lancet|jama|circulation|j am coll cardiol|eur heart j|nat med|bmj)$/i;
const TIER_B = /^(ann thorac surg|j thorac cardiovasc surg|eur j cardiothorac surg|j heart lung transplant|circ heart fail|circ cardiovasc interv|circ cardiovasc qual outcomes|jacc heart fail|jacc cardiovasc interv|jama cardiol|jama surg|eurointervention|asaio j|eur j heart fail|ann surg|lancet respir med|intensive care med)$/i;
const TIER_C = /^(j am heart assoc|jtcvs open|jtcvs tech|interdiscip cardiovasc thorac surg|artif organs|j card fail|perfusion|catheter cardiovasc interv|resuscitation|crit care med|crit care|jacc adv|am j cardiol|heart|am heart j|j cardiothorac vasc anesth|semin thorac cardiovasc surg|ann cardiothorac surg|am j transplant|transplantation|esc heart fail|struct heart|eur heart j acute cardiovasc care|jama netw open)$/i;
const LOW = /cureus|case rep/i;

const cleanJournal = (j = '') => j.replace(/\s*\([^)]*\)/g, '').replace(/\./g, '').trim();
export function journalTier(abbr) {
  const j = cleanJournal(abbr);
  return TIER_A.test(j) ? 'A' : TIER_B.test(j) ? 'B' : TIER_C.test(j) ? 'C' : LOW.test(j) ? 'low' : 'other';
}

const TIER_POINTS = { A: 25, B: 17, C: 10, other: 3, low: -6 };
const DESIGN_POINTS = { Guideline: 30, RCT: 28, 'Meta-analysis': 17, Registry: 16, Cohort: 12, Review: 8, Other: 5, Editorial: 0, 'Case report': -10, 'Bench or animal': -14 };
const TOPIC_POINTS = { 'MCS and ECMO': 20, 'Heart failure and transplant': 18, 'Transcatheter valve': 20, 'Valve surgery': 17, Coronary: 15, Aortic: 13, 'Quality and outcomes': 10, 'Arrhythmia surgery': 9, 'Perioperative and ICU': 9, Other: -12 };

const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));

// Heart failure drugs, pacing and genetics share the topic name but are not surgical.
const SURGICAL = /surg|transplant|assist device|\bp?LVADs?\b|circulatory support|\bECMO\b|extracorporeal|impella|cardiogenic shock|allograft|donor|normothermic|transcatheter|\bTEER\b|\bTAV[RI]\b|valve (repair|replacement)|bypass|dissection|aneurysm|cardioplegi|myectomy|perioperative|postoperative/i;
export const isMedical = (p) => !SURGICAL.test(p.title)
  && (['Heart failure and transplant', 'Quality and outcomes', 'Other'].includes(p.topic) || !SURGICAL.test(p.abstract || ''));

export function baseScore(p) {
  const { journal_abbr, design, topic, abstract, excluded } = p;
  const tier = journalTier(journal_abbr);
  // A strong design in an obscure journal is weaker evidence than the label suggests.
  const d = DESIGN_POINTS[design], designPts = d > 0 && (tier === 'other' || tier === 'low') ? d * 0.6 : d;
  let s = 10 + TIER_POINTS[tier] + designPts + TOPIC_POINTS[topic];
  if (isMedical(p)) s -= 22;
  if (!abstract && design !== 'Guideline') s -= 10;
  if (excluded) s -= 60;
  return clamp(Math.round(s), 0, 100);
}

// Rules may raise an alert on their own only for the clearest cases.
export function ruleAlert(p) {
  if (p.excluded || !p.abstract || p.topic === 'Other' || isMedical(p)) return null;
  const tier = journalTier(p.journal_abbr);
  if (p.design === 'Guideline' && (tier === 'A' || tier === 'B')) return 'New guideline or consensus statement';
  if (p.design === 'RCT' && tier === 'A') return 'Randomized trial in a major journal';
  return null;
}

// What Save and Skip teach it: small nudges by topic, design and journal.
export function learn(feedback, itemsById) {
  const counts = {};
  for (const f of feedback) {
    const it = itemsById.get(f.item_id);
    if (!it) continue;
    for (const key of features(it)) {
      counts[key] ||= { save: 0, skip: 0 };
      counts[key][f.action]++;
    }
  }
  const weights = {};
  for (const [k, c] of Object.entries(counts)) weights[k] = 8 * (c.save - c.skip) / (c.save + c.skip + 4);
  return weights;
}
const features = (it) => [`t:${it.topic}`, `d:${it.design}`, `j:${cleanJournal(it.journal_abbr).toLowerCase()}`];

export function finalScore(it, weights = {}) {
  const core = it.ai_score == null ? it.base_score : 0.35 * it.base_score + 0.65 * it.ai_score;
  const nudge = clamp(features(it).reduce((s, k) => s + (weights[k] || 0), 0), -12, 12);
  return clamp(core + nudge, 0, 100);
}

const DAY = 86400000;
export const ageDays = (d, now = Date.now()) => Math.max(0, Math.floor((now - Date.parse(d)) / DAY));

export function pickToday(items, now = Date.now(), { min = 5, max = 8, floor = 38, perTopic = 3 } = {}) {
  const pick = (window) => {
    const perT = {};
    return items
      .filter((i) => !i.excluded && i.score >= floor && ageDays(i.entered, now) <= window)
      .map((i) => ({ i, s: Math.round(100 * (i.score - 3 * ageDays(i.entered, now))) }))
      .sort((a, b) => b.s - a.s || (a.i.id < b.i.id ? 1 : -1)) // on a tie, the newer PubMed number first, as in the app
      .filter(({ i }) => (perT[i.topic] = (perT[i.topic] || 0) + 1) <= perTopic)
      .slice(0, max).map(({ i }) => i);
  };
  const fresh = pick(3);
  return fresh.length >= min ? fresh : pick(7);
}
