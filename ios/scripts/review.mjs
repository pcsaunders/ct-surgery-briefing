// Sends one build to Apple's beta review for the outside testers' group. Prints nothing private.
import { readFileSync } from 'node:fs';
import { credentials, token } from './apple.mjs';

const VERSION = '93';
const WHATS_NEW = `New in this build:
- Meetings, under Journals: dates and deadlines of the major cardiology and cardiac surgery meetings, with reminders for the ones you follow, and late-breaking research with links as papers come out
- Dismiss an alert with its X
- Optional notifications for FDA Class I recalls, in Settings
- The Surgery and Cardiology tabs also show papers both sides share
- A pulmonary hypertension topic

Please tell us:
1. Are the top papers the right ones? What is missing, or ranked too high?
2. Are any summaries wrong or misleading? Tell us the paper's title.
3. Are the meetings you go to listed, and are the dates right?
4. Did anything break, look odd or feel slow?

To send feedback, take a screenshot in the app and share it as beta feedback. Never include patient information.`;

const auth = { authorization: `Bearer ${token(credentials(process.env))}`, 'content-type': 'application/json' };
async function api(path, method = 'GET', body) {
  const res = await fetch(`https://api.appstoreconnect.apple.com/v1/${path}`, { method, headers: auth, body: body && JSON.stringify(body) });
  const out = await res.json().catch(() => ({}));
  if (!res.ok) { console.log(`::error::${method} ${path.split('?')[0].split('/')[0]}: ${res.status} ${out.errors?.map((e) => e.detail || e.title).join('; ')}`); process.exit(1); }
  return out.data;
}
const id = readFileSync(new URL('../Config/App.xcconfig', import.meta.url), 'utf8').match(/^APP_BUNDLE_ID *= *(\S+)$/m)[1];
const app = (await api(`apps?filter[bundleId]=${id}`)).find((a) => a.attributes.bundleId === id);
const build = (await api(`builds?filter[app]=${app.id}&filter[version]=${VERSION}`)).find((b) => b.attributes.version === VERSION);
if (build?.attributes.processingState !== 'VALID') { console.log('::error::That build is not ready'); process.exit(1); }
const groups = (await api(`apps/${app.id}/betaGroups?limit=20`)).filter((g) => !g.attributes.isInternalGroup);
if (groups.length !== 1) { console.log(`::error::Expected one outside group, found ${groups.length}`); process.exit(1); }

const notes = await api(`builds/${build.id}/betaBuildLocalizations`);
const mine = notes.find((n) => n.attributes.locale === 'en-US');
if (mine) await api(`betaBuildLocalizations/${mine.id}`, 'PATCH', { data: { type: 'betaBuildLocalizations', id: mine.id, attributes: { whatsNew: WHATS_NEW } } });
else await api('betaBuildLocalizations', 'POST', { data: { type: 'betaBuildLocalizations', attributes: { locale: 'en-US', whatsNew: WHATS_NEW }, relationships: { build: { data: { type: 'builds', id: build.id } } } } });
console.log('What to Test is set');
await api(`betaGroups/${groups[0].id}/relationships/builds`, 'POST', { data: [{ type: 'builds', id: build.id }] });
console.log('The build is in the outside group');
const already = await api(`betaAppReviewSubmissions?filter[build]=${build.id}`);
const sent = already[0] ?? await api('betaAppReviewSubmissions', 'POST', { data: { type: 'betaAppReviewSubmissions', relationships: { build: { data: { type: 'builds', id: build.id } } } } });
console.log(`Build ${VERSION} review: ${sent.attributes.betaReviewState}`);
const detail = await api(`builds/${build.id}/buildBetaDetail`);
console.log(`Testers are notified: ${detail.attributes.autoNotifyEnabled}, external: ${detail.attributes.externalBuildState}`);
