import test from 'node:test';
import assert from 'node:assert/strict';
import { baseScore, classifyDesign, classifyTopic, finalScore, isExcluded, learn, pickToday, ruleAlert } from '../lib/rank.mjs';
import { parseDisclosures, parsePubmedXml } from '../lib/pubmed.mjs';
import { fetchRecalls, parseRecalls } from '../lib/fda.mjs';
import { parseNews } from '../lib/news.mjs';
import { assess } from '../lib/ai.mjs';
import { runRefresh } from '../lib/refresh.mjs';
import { buildBrief } from '../lib/brief.mjs';
import { makeHandlers } from '../lib/handlers.mjs';
import { memoryStore } from './memory-store.mjs';

const NOW = Date.parse('2026-12-25T12:00:00Z');
const paper = (n, over = {}) => {
  const p = { id: `pm${n}`, kind: 'paper', pmid: String(n), title: `LVAD outcomes study ${n}`, authors: ['A B'], journal: 'ASAIO', journal_abbr: 'ASAIO J', pub_date: '2026-12-24', entered: '2026-12-24',
    topic: 'MCS and ECMO', design: 'Cohort', pub_types: [], abstract: 'LVAD text', conclusion: 'It worked.', excluded: false, alert: null, tags: [], url: 'https://pubmed.ncbi.nlm.nih.gov/1/', ...over };
  return { ...p, base_score: over.base_score ?? baseScore(p) };
};

test('scope: thoracic and congenital are out, look-alikes stay in', () => {
  assert.ok(isExcluded('Robotic lobectomy versus open surgery'));
  assert.ok(isExcluded('Fontan completion in adults'));
  assert.ok(!isExcluded('Transesophageal echocardiography during mitral repair'));
  assert.ok(!isExcluded('Alternative-access TAVR in patients with peripheral artery disease'));
});

test('topic and design', () => {
  assert.equal(classifyTopic('Impella 5.5 in cardiogenic shock'), 'MCS and ECMO');
  assert.equal(classifyTopic('Transcatheter edge-to-edge repair for mitral regurgitation'), 'Transcatheter valve');
  assert.equal(classifyTopic('Surgical aortic valve replacement at 20 years'), 'Valve surgery');
  assert.equal(classifyDesign('A meta analysis of five randomized trials'), 'Meta-analysis');
  assert.equal(classifyDesign('Design and rationale of the X randomized trial'), 'Other');
  assert.equal(classifyDesign('Adherence to guidelines for ECMO'), 'Cohort');
});

test('a major trial outranks a case report, and drug trials raise no alert', () => {
  const rct = { title: 'TAVR versus surgery', design: 'RCT', topic: 'Transcatheter valve', journal_abbr: 'N Engl J Med', abstract: 'x' };
  assert.ok(baseScore(rct) > baseScore({ ...rct, design: 'Case report', journal_abbr: 'Cureus' }) + 40);
  assert.ok(ruleAlert(rct));
  assert.equal(ruleAlert({ ...rct, title: 'A new diuretic in heart failure', topic: 'Heart failure and transplant' }), null);
});

test('Save and Skip move the ranking', () => {
  const a = paper(1), items = new Map([[a.id, a]]);
  assert.ok(finalScore(paper(2), learn([{ item_id: 'pm1', action: 'save' }], items)) > finalScore(paper(2)));
  assert.ok(finalScore(paper(2), learn([{ item_id: 'pm1', action: 'skip' }], items)) < finalScore(paper(2)));
});

test('Today: at most 8 papers and 3 per topic', () => {
  const items = Array.from({ length: 30 }, (_, i) => ({ ...paper(i, { topic: ['MCS and ECMO', 'Aortic', 'Coronary', 'Valve surgery'][i % 4] }), score: 60 }));
  const t = pickToday(items, NOW);
  assert.equal(t.length, 8);
  assert.ok(t.filter((p) => p.topic === 'Aortic').length <= 3);
});

test('PubMed parsing keeps word order, symbols, DOI and papers without abstracts', () => {
  const xml = `<PubmedArticleSet><PubmedArticle><MedlineCitation><PMID>5</PMID><Article><Journal><JournalIssue><PubDate><Year>2027</Year><Month>Mar</Month></PubDate></JournalIssue><Title>Annals</Title><ISOAbbreviation>Ann Thorac Surg</ISOAbbreviation></Journal>
  <ArticleTitle>Effect of <i>S. aureus</i> on LVAD &amp; graft &#x2265;1 year</ArticleTitle><Abstract><AbstractText Label="RESULTS">Many.</AbstractText><AbstractText Label="CONCLUSIONS">It mattered (P&lt;0.05).</AbstractText></Abstract></Article></MedlineCitation>
  <PubmedData><History><PubMedPubDate PubStatus="entrez"><Year>2026</Year><Month>12</Month><Day>24</Day></PubMedPubDate></History><ArticleIdList><ArticleId IdType="doi">10.1/x</ArticleId></ArticleIdList></PubmedData></PubmedArticle>
  <PubmedArticle><MedlineCitation><PMID>6</PMID><Article><ArticleTitle>First use of Impella</ArticleTitle></Article></MedlineCitation></PubmedArticle></PubmedArticleSet>`;
  const [a, b] = parsePubmedXml(xml);
  assert.equal(a.title, 'Effect of S. aureus on LVAD & graft ≥1 year');
  assert.equal(a.conclusion, 'It mattered (P<0.05).');
  assert.equal(a.doi, '10.1/x');
  assert.equal(a.pub_date, '2026-12-24'); // a March 2027 issue date must not float to the top
  assert.equal(b.abstract, null);
});

test('one FDA recall listed under many models appears once', () => {
  const r = { classification: 'Class I', event_id: '9', product_description: 'Impella Controller, Packaged. Primary', reason_for_recall: 'Fault', recall_initiation_date: '20260918', report_date: '20261104', recalling_firm: 'Abiomed' };
  const out = parseRecalls({ results: [r, { ...r }, { ...r, event_id: '10', classification: 'Class II' }] });
  assert.equal(out.length, 2);
  assert.ok(out[0].alert && !out[1].alert);
});

test('news keeps known outlets, on-topic headlines and recent stories only', () => {
  const item = (t, host, d = '24 Dec 2026') => `<item><title>${t} - Outlet</title><link>https://news.google.com/a</link><pubDate>Thu, ${d} 10:00:00 GMT</pubDate><source url="https://${host}">Outlet</source></item>`;
  const out = parseNews(`<rss><channel>${item('TAVR at 10 years', 'www.tctmd.com')}${item('Local man has CABG', 'nottctmd.com')}${item('New diabetes pill', 'www.healio.com')}${item('Old TAVR story', 'www.tctmd.com', '02 Jul 2026')}</channel></rss>`, NOW);
  assert.deepEqual(out.map((n) => n.title), ['TAVR at 10 years']);
});

test('a recall lists every device in it, including ones the search did not match, and stays current', async () => {
  const row = (product_description, classification = 'Class I') => ({ classification, event_id: '99778', product_description, reason_for_recall: 'Fault', report_date: '20261104', recalling_firm: 'Abiomed' });
  const found = [row('Automated Impella Controller, Packaged. Primary user control')];
  const all = [...found, row('Impella Optical Controller, Packaged. Primary'), row('Impella Optical Controller, Packaged. Other lot'), row('Generic Name: TREO\u00c2\u00bf  Generic Name: TREO System  Software Version: N/A', 'Class II')];
  const asked = [];
  const [r] = await fetchRecalls({ get: async (q) => { asked.push(q); return asked.length === 1 ? found : all; } });
  assert.match(asked[1], /^event_id:\(99778\)$/);
  assert.equal(r.title, 'Class I recall, 3 devices: Automated Impella Controller, Impella Optical Controller, TREO (Class II)');
  assert.equal(r.conclusion, 'Devices: Automated Impella Controller; Impella Optical Controller; TREO (Class II).\n\nReason: Fault');
  const store = memoryStore();
  assert.equal(await store.putRecalls(parseRecalls({ results: found })), 1);
  assert.equal(await store.putRecalls([r]), 0);
  assert.equal(store.items.get('fda_99778').title, r.title);
});

test('a recall is named after the product, not the FDA field label', () => {
  const [r] = parseRecalls({ results: [{ classification: 'Class II', event_id: '1', product_description: 'Generic Name: Thoracic Stent Graft. Model 1', reason_for_recall: 'x', report_date: '20261216' }] });
  assert.equal(r.title, 'Class II recall: Thoracic Stent Graft');
});

const src = (over = {}) => ({ papers: async () => [paper(1), paper(2)], recalls: async () => [], news: async () => [], disclosures: async () => new Map(), assess: async () => ({ status: 'no_key', updates: [] }), ...over });

test('a rejected API key no longer stops the brief', async () => {
  const store = memoryStore();
  const bad = Object.assign(new Error('invalid x-api-key'), { status: 401 });
  const run = await runRefresh(store, 'test', src({ assess: (p) => assess(p, async () => { throw bad; }, true) }), NOW);
  assert.equal(run.ok, true);
  assert.equal(run.ai_status, 'failed');
  const b = await buildBrief(store, true, NOW);
  assert.equal(b.today.length, 2);
  assert.equal(b.status.detail, 'ai: The API key was rejected');
});

test('one failed source leaves the rest working, and a PubMed failure is reported', async () => {
  const store = memoryStore();
  assert.equal((await runRefresh(store, 'test', src({ news: async () => { throw new Error('down'); } }), NOW)).ok, true);
  assert.equal((await runRefresh(store, 'test', src({ papers: async () => { throw new Error('down'); } }), NOW)).ok, false);
  assert.equal((await buildBrief(store, false, NOW)).status.failed, true);
});

test('after an outage it looks back over the gap', async () => {
  const store = memoryStore(); let asked;
  await store.addRun({ ok: true, started_at: '2026-12-15T12:00:00Z', finished_at: '2026-12-15T12:01:00Z' });
  await runRefresh(store, 'test', src({ papers: async (d) => { asked = d; return []; } }), NOW);
  assert.equal(asked, 12);
});

test('AI cannot raise an alert without an abstract or on mostly nonrandomized evidence', async () => {
  const say = (id, design, mostly_randomized) => ({ id, takeaway: 't', limits: '', why: 'w', n: '', topic: 'Coronary', design, tags: [], score: 90, mostly_randomized, practice_changing: true, in_scope: true });
  const old = 'Could change practice';
  const r = await assess([paper(1, { abstract: null, alert: old }), paper(2, { alert: old }), paper(3), paper(4), paper(5, { alert: old })],
    async () => [say('pm1', 'Guideline', false), say('pm2', 'Meta-analysis', false), say('pm3', 'Meta-analysis', true), say('pm4', 'RCT', true), say('pm5', 'RCT', false)], true);
  assert.deepEqual(r.updates.map((u) => u.alert), [null, null, old, old, null]);
});

test('AI answers for unknown papers are ignored, and only strong designs can raise alerts', async () => {
  const a = (id, design) => ({ id, takeaway: 't', limits: '', why: 'w', n: '', topic: 'Aortic', design, tags: [], score: 150, mostly_randomized: true, practice_changing: true, in_scope: true });
  const r = await assess([paper(1), paper(2)], async () => [a('pm1', 'RCT'), a('pm2', 'Cohort'), a('pm99', 'RCT')], true);
  assert.deepEqual(r.updates.map((u) => [u.id, u.alert, u.ai_score]), [['pm1', 'Could change practice', 100], ['pm2', null, 100]]);
});

test('visitors cannot save, search or refresh, and never see saves', async () => {
  const env = { ...process.env };
  Object.assign(process.env, { VERCEL_ENV: 'production', BRIEF_PASSCODE: 'long-enough-passcode', CRON_SECRET: 'c' });
  const store = memoryStore(), h = makeHandlers(() => store, src());
  const hit = async (name, { method = 'POST', headers = {}, body = {} } = {}) => {
    const out = { headers: {} };
    const res = { setHeader: (k, v) => out.headers[k] = v, status: (c) => (out.code = c, res), json: (o) => (out.body = o, res) };
    await h[name]({ method, headers: { 'content-type': 'application/json', ...headers }, body }, res);
    return out;
  };
  await store.addItems([paper(1)]); await store.setFeedback('pm1', 'save');
  for (const n of ['feedback', 'search', 'refresh']) assert.equal((await hit(n, { body: { id: 'pm1', action: 'save', q: 'tavr' } })).code, 401, n);
  assert.equal((await hit('refresh', { method: 'GET' })).code, 401);
  assert.equal((await hit('refresh', { method: 'GET', headers: { authorization: 'Bearer c' } })).code, 200);
  const pub = (await hit('brief', { method: 'GET' })).body;
  assert.deepEqual([pub.owner, pub.saved.length], [false, 0]);
  assert.ok(!JSON.stringify(pub).includes('"action":"save"'));
  assert.equal((await hit('login', { body: { passcode: 'wrong' } })).code, 401);
  const cookie = (await hit('login', { body: { passcode: 'long-enough-passcode' } })).headers['Set-Cookie'].split(';')[0];
  assert.equal((await hit('brief', { method: 'GET', headers: { cookie } })).body.owner, true);
  assert.equal((await hit('brief', { method: 'GET', headers: { cookie: cookie + 'x' } })).body.owner, false);
  assert.equal((await hit('feedback', { headers: { cookie }, body: { id: 'pm1', action: 'skip' } })).code, 200);
  delete process.env.BRIEF_PASSCODE;
  assert.equal((await hit('login', { body: { passcode: '' } })).code, 401);
  process.env = env;
});

test('brief groups recent papers by topic for the topic filter', async () => {
  const { memoryStore } = await import('./memory-store.mjs');
  const { buildBrief } = await import('../lib/brief.mjs');
  const store = memoryStore(), now = Date.parse('2026-12-25T12:00:00Z');
  const paper = (id, topic, entered) => ({ id, kind: 'paper', title: 'Paper ' + id, authors: [], journal: 'J', journal_abbr: 'J', pub_date: entered, entered, topic, design: 'Cohort', base_score: 50, excluded: false });
  await store.addItems([paper('pm1', 'Aortic', '2026-12-24'), paper('pm2', 'Aortic', '2026-11-01'), paper('pm3', 'Coronary', '2026-12-20')]);
  const b = await buildBrief(store, false, now);
  assert.deepEqual(Object.keys(b.topics), ['Coronary', 'Aortic']);
  assert.deepEqual(b.topics.Aortic.map((p) => p.id), ['pm1']);
});

test('a Save goes to the vault once the token is set, and a vault outage never loses the Save', async () => {
  const env = { ...process.env };
  Object.assign(process.env, { VERCEL_ENV: 'production', BRIEF_PASSCODE: 'long-enough-passcode', CRON_SECRET: 'c' });
  delete process.env.BRIEF_VAULT_TOKEN;
  const sent = []; let up = true;
  const fetchFn = async (url, o) => {
    if (!up) throw new Error('down');
    const body = JSON.parse(o.body); sent.push({ url, auth: o.headers.authorization, body });
    return { ok: true, status: 200, json: async () => ({ results: body.papers.map((p) => ({ id: p.id === 'pm2' ? 'my3other' : p.id, status: p.id === 'pm2' ? 'exists' : 'added' })) }) };
  };
  const store = memoryStore(), h = makeHandlers(() => store, { ...src(), vault: { fetchFn } });
  const hit = async (name, { method = 'POST', headers = {}, body = {} } = {}) => {
    const out = { headers: {} };
    const res = { setHeader: (k, v) => out.headers[k] = v, status: (c) => (out.code = c, res), json: (o) => (out.body = o, res) };
    await h[name]({ method, headers: { 'content-type': 'application/json', ...headers }, body }, res);
    return out;
  };
  await store.addItems([paper(1, { alert: 'Randomized trial', tags: ['LVAD'], volume: '12' }), paper(2), paper(3), { ...paper(4), id: 'fda_4', kind: 'recall' }]);
  const cookie = (await hit('login', { body: { passcode: 'long-enough-passcode' } })).headers['Set-Cookie'].split(';')[0];
  const save = (id, action = 'save') => hit('feedback', { headers: { cookie }, body: { id, action } });

  assert.equal((await save('pm1')).body.vault, 'off');
  assert.equal(sent.length, 0);

  process.env.BRIEF_VAULT_TOKEN = 'tok';
  assert.equal((await save('pm1')).body.vault, 'added');
  const rec = sent[0].body.papers[0];
  assert.equal(sent[0].auth, 'Bearer tok');
  assert.deepEqual([rec.id, rec.pmid, rec.status, rec.priority, rec.verified, rec.readAt, rec.note, rec.year, rec.volume, rec.tags[0], rec.abstract],
    ['pm1', '1', 'unread', 3, true, null, '', '2026', '12', 'lvad', 'LVAD text']);
  assert.equal((await save('pm2')).body.vault, 'exists');
  assert.equal((await save('pm3', 'skip')).body.vault, 'off');
  assert.equal((await save('fda_4')).body.vault, 'off');
  assert.equal(sent.length, 2);

  up = false;
  const r = await save('pm3');
  assert.deepEqual([r.code, r.body.vault], [200, 'pending']);
  assert.deepEqual(await store.pendingVault(), ['pm3']);
  up = true;
  const run = await runRefresh(store, 'manual', { ...src(), vault: { fetchFn } }, NOW);
  assert.deepEqual([run.sources.vault.sent, (await store.pendingVault()).length], [1, 0]);
  const brief = (await hit('brief', { method: 'GET', headers: { cookie } })).body;
  assert.equal(brief.saved.filter((p) => p.in_vault).length, 3);
  assert.ok(!JSON.stringify((await hit('brief', { method: 'GET' })).body).includes('"in_vault":true'));
  process.env = env;
});

test('main journal papers get a summary whatever their rank, on top of the usual batch', async () => {
  const store = memoryStore(); let asked;
  const p = (n, over) => paper(n, { base_score: 5, abstract: 'Text', entered: '2026-12-05', journal_abbr: 'JTCVS Open', ...over });
  await store.addItems([
    p(1), p(2, { journal_abbr: 'Ann Thorac Surg (Neth)' }), p(3, { base_score: 50, entered: '2026-12-24' }),
    p(4, { journal_abbr: 'Ann Thorac Surg Short Rep' }), p(5, { abstract: null }), p(6, { entered: '2026-11-01' }),
    p(7, { excluded: true }), p(8, { ai_at: '2026-12-20T00:00:00Z' }), p(9, { journal_abbr: 'Cureus' }),
    ...Array.from({ length: 40 }, (_, i) => p(100 + i, { base_score: 60, entered: '2026-12-24', journal_abbr: 'Circulation' })),
    ...Array.from({ length: 30 }, (_, i) => p(200 + i, { entered: '2026-12-04' })),
  ]);
  await runRefresh(store, 'test', src({ papers: async () => [], assess: async (l) => { asked = l.map((x) => x.id); return { status: 'ok', updates: [] }; } }), NOW);
  assert.equal(asked.length, 50);
  assert.equal(new Set(asked).size, 50);
  assert.equal(asked.slice(0, 30).every((id) => /^pm1\d\d$/.test(id)), true);
  assert.deepEqual(asked.slice(30, 33).sort(), ['pm1', 'pm2', 'pm3']);
  assert.equal(asked.slice(33).every((id) => /^pm2\d\d$/.test(id)), true);
});

test('company ties reach the AI, and a failed lookup does not stop the summaries', async () => {
  const xml = `<PubmedArticleSet><PubmedArticle><MedlineCitation><PMID>1</PMID><Article><ArticleTitle>A</ArticleTitle><GrantList><Grant><Agency>Abbott</Agency></Grant></GrantList></Article><CoiStatement>B.C. is employed by <i>Abbott</i> &amp; Co.</CoiStatement></MedlineCitation></PubmedArticle>
  <PubmedArticle><MedlineCitation><PMID>2</PMID><Article><ArticleTitle>B</ArticleTitle></Article></MedlineCitation></PubmedArticle></PubmedArticleSet>`;
  const said = parseDisclosures(xml);
  assert.deepEqual([...said], [['1', 'Funders: Abbott. B.C. is employed by Abbott & Co.']]);
  let asked;
  const assessSpy = async (l) => { asked = new Map(l.map((p) => [p.id, p.disclosures])); return { status: 'ok', updates: [] }; };
  await runRefresh(memoryStore(), 'test', src({ disclosures: async () => said, assess: assessSpy }), NOW);
  assert.deepEqual([asked.get('pm1'), asked.get('pm2')], [said.get('1'), undefined]);
  const run = await runRefresh(memoryStore(), 'test', src({ disclosures: async () => { throw new Error('down'); }, assess: assessSpy }), NOW);
  assert.deepEqual([asked.size, run.ai_status, run.error], [2, 'ok', null]);
});
