// Lists what Apple has received: build number, processing state and TestFlight state. Nothing private is printed.
import { readFileSync } from 'node:fs';
import { credentials, token } from './apple.mjs';

const headers = { authorization: `Bearer ${token(credentials(process.env))}` };
const get = async (path) => {
  const res = await fetch(`https://api.appstoreconnect.apple.com/v1/${path}`, { headers });
  if (!res.ok) { console.log(`::error::Apple answered ${res.status}`); process.exit(1); }
  return res.json();
};
const id = readFileSync(new URL('../Config/App.xcconfig', import.meta.url), 'utf8').match(/^APP_BUNDLE_ID *= *(\S+)$/m)[1];
const app = (await get(`apps?filter[bundleId]=${id}`)).data.find((a) => a.attributes.bundleId === id);
if (!app) { console.log('::error::The app does not exist yet'); process.exit(1); }
const { data, included = [] } = await get(`builds?filter[app]=${app.id}&sort=-uploadedDate&limit=20&include=buildBetaDetail,betaAppReviewSubmission,preReleaseVersion`);
if (!data.length) console.log('No builds have arrived yet');
const of = (b, kind) => included.find((i) => i.id === b.relationships?.[kind]?.data?.id && i.type !== 'buildBetaDetails')?.attributes;
for (const b of data) {
  const beta = included.find((i) => i.id === b.relationships?.buildBetaDetail?.data?.id)?.attributes;
  console.log(`Build ${b.attributes.version}: ${b.attributes.processingState}, internal: ${beta?.internalBuildState ?? 'unknown'}, external: ${beta?.externalBuildState ?? 'unknown'}, review: ${of(b, 'betaAppReviewSubmission')?.betaReviewState ?? 'none'} ${of(b, 'betaAppReviewSubmission')?.submittedDate ?? ''}, version ${of(b, 'preReleaseVersion')?.version}, uploaded ${b.attributes.uploadedDate}`);
}
const groups = await get(`apps/${app.id}/betaGroups?limit=20`);
for (const g of groups.data) {
  const builds = (await get(`betaGroups/${g.id}/builds?limit=50`)).data.map((b) => b.attributes.version);
  console.log(`${g.attributes.isInternalGroup ? 'Internal' : 'External'} group: public link ${g.attributes.publicLinkEnabled ? 'on' : 'off'}, builds ${builds.join(', ') || 'none'}`);
}
// Says only whether the text that testers see mentions the old name or cardiology; the text itself is not printed.
const about = (text) => `${text ? `${text.length} characters` : 'empty'}, old name: ${/daily brief/i.test(text ?? '')}, cardiology: ${/cardiolog/i.test(text ?? '')}, old address: ${/cardiacsurgerydailybrief/i.test(text ?? '')}`;
for (const t of (await get(`apps/${app.id}/betaAppLocalizations`)).data) console.log(`Test description (${t.attributes.locale}): ${about(t.attributes.description)}`);
const notes = (await get(`apps/${app.id}/betaAppReviewDetail`)).data;
console.log(`Notes for the reviewer: ${about(notes.attributes.notes)}`);
