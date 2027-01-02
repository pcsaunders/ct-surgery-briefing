// Puts version 1.0 in a review submission. Apple then says what is missing. Sends it only when SEND is true.
import { readFileSync } from 'node:fs';
import { credentials, token } from './apple.mjs';
const SEND = false;
const auth = { authorization: `Bearer ${token(credentials(process.env))}`, 'content-type': 'application/json' };
async function api(path, method = 'GET', body) {
  const res = await fetch(`https://api.appstoreconnect.apple.com/v1/${path}`, { method, headers: auth, body: body && JSON.stringify(body) });
  const out = await res.json().catch(() => ({}));
  if (!res.ok) {
    console.log(`Apple says no: ${method} ${path.split('?')[0]} ${res.status}`);
    for (const e of out.errors ?? []) {
      console.log(`- ${e.detail || e.title}`);
      for (const [where, list] of Object.entries(e.meta?.associatedErrors ?? {})) for (const x of list) console.log(`  - ${where.split('/')[2]}: ${x.detail || x.title}`);
    }
    return null;
  }
  return out.data ?? {};
}
const id = readFileSync(new URL('../Config/App.xcconfig', import.meta.url), 'utf8').match(/^APP_BUNDLE_ID *= *(\S+)$/m)[1];
const app = (await api(`apps?filter[bundleId]=${id}`)).find((a) => a.attributes.bundleId === id);
const ref = (type, x) => ({ data: { type, id: x } });
for (const kind of ['betaFeedbackCrashSubmissions', 'betaFeedbackScreenshotSubmissions']) console.log(`${kind}: ${(await api(`apps/${app.id}/${kind}?limit=50`))?.length}`);
const version = (await api(`apps/${app.id}/appStoreVersions`))[0];
console.log(`Version ${version.attributes.versionString}: ${version.attributes.appVersionState}`);
const open = (await api(`reviewSubmissions?filter[app]=${app.id}&filter[platform]=IOS`)).find((s) => s.attributes.state === 'READY_FOR_REVIEW');
const submission = open ?? await api('reviewSubmissions', 'POST', { data: { type: 'reviewSubmissions', attributes: { platform: 'IOS' }, relationships: { app: ref('apps', app.id) } } });
const items = await api(`reviewSubmissions/${submission.id}/items`) ?? [];
const item = items[0] ?? await api('reviewSubmissionItems', 'POST', { data: { type: 'reviewSubmissionItems', relationships: { reviewSubmission: ref('reviewSubmissions', submission.id), appStoreVersion: ref('appStoreVersions', version.id) } } });
if (!item) console.log('Not ready to send');
else if (!SEND) console.log('Everything is in place. Not sent.');
else {
  const sent = await api(`reviewSubmissions/${submission.id}`, 'PATCH', { data: { type: 'reviewSubmissions', id: submission.id, attributes: { submitted: true } } });
  console.log(`Submission: ${sent?.attributes?.state ?? 'not sent'}`);
}
