// Fills in the App Store listing: text, category, age rating, price, countries, screenshots and the note to the reviewer.
// Does not submit, and never prints or changes the reviewer's contact details.
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import { credentials, token } from './apple.mjs';

const BUILD = '103';
const KEYWORDS = 'TAVR,LVAD,ECMO,CABG,TEER,mitral,valve,EP,transplant,journal,papers,research,meetings,recall,surgeon';
const PROMO = 'New Cardiac Surgery and Cardiology papers, ranked every day. One line for the surgeon, one for the cardiologist. Plus meeting deadlines and late-breaking research.';
const DESCRIPTION = `New papers for the whole heart team, ranked every day.

Heart Team Daily goes through new papers in PubMed and puts the ones most worth your time first, for cardiac surgeons and cardiologists. Each summarized paper shows the main finding with its key numbers, the limits, and links to PubMed and the journal. Papers both sides care about also say what they mean for the surgeon and for the cardiologist.

• Heart Team: the papers a surgeon and a cardiologist would both discuss
• Specialty: a ranked list for Cardiac Surgery and one for Cardiology
• Alerts: studies that could change practice and FDA recalls of heart devices, with optional notifications for Class I recalls
• Topics and journals: choose what ranks higher and which journals to draw from
• Meetings: dates and deadlines of major Cardiology and Cardiac Surgery meetings, with reminders for the ones you follow
• Late-breaking research: selected studies announced for a meeting, with links as their papers come out
• Saved: your papers and notes, readable offline
• Widgets for the home and lock screens

Save what you want to read and skip what you don’t, and the ranking adjusts on your device.

No account. No ads. No tracking. Your saves and notes stay on your device.

For physicians and other health professionals. Summaries are written by AI from the abstract only and can be wrong. Check the source before acting on anything here. Not medical advice. Not affiliated with or endorsed by any journal, society, PubMed or the FDA.`;
const NOTE = `This is a reading tool for cardiac surgeons, cardiologists and other health professionals. It is not a medical device. It does not diagnose, treat, calculate doses or collect health information. No sign-in is needed.

It does not republish articles or abstracts. It ranks new papers, shows a short original summary of each one that has been summarized, and links to the source. Summaries are written by AI from the abstract only and are labeled that way. For a summarized paper, AI also supplies about two thirds of the ranking score, sorts it by topic and study type, and picks the “Could change practice” alerts. Fixed rules set the rest, and recall alerts follow the FDA’s own class. Settings > How it works says this, and AI alerts are labeled in the app.

To see what the app does on the device:
1. Heart Team: swipe a paper to save or skip it. The ranking adjusts on the device.
2. Open a paper, tap Save, and type a note.
3. Turn on Airplane Mode and open Saved. The paper and note are still there.
4. Meetings: follow a meeting to get reminders of its deadlines on the device.
5. Add the Heart Team Daily widget to the home or lock screen.`;
// A reading app full of medical information, with no web browsing, chat or posts inside it.
const RATING = { advertising: false, alcoholTobaccoOrDrugUseOrReferences: 'NONE', contests: 'NONE', datingAndRelationships: false, gambling: false, gamblingSimulated: 'NONE',
  gunsOrOtherWeapons: 'NONE', healthOrWellnessTopics: true, lootBox: false, medicalOrTreatmentInformation: 'FREQUENT_OR_INTENSE', messagingAndChat: false, parentalControls: false,
  profanityOrCrudeHumor: 'NONE', ageAssurance: false, sexualContentGraphicAndNudity: 'NONE', sexualContentOrNudity: 'NONE', sharedLocation: false, socialMedia: false, socialMediaAgeRestricted: false,
  horrorOrFearThemes: 'NONE', matureOrSuggestiveThemes: 'NONE', unrestrictedWebAccess: false, userGeneratedContent: false, violenceCartoonOrFantasy: 'NONE',
  violenceRealisticProlongedGraphicOrSadistic: 'NONE', violenceRealistic: 'NONE' };

const auth = { authorization: `Bearer ${token(credentials(process.env))}`, 'content-type': 'application/json' };
let failed = 0;
async function api(path, method = 'GET', body) {
  const res = await fetch(`https://api.appstoreconnect.apple.com/${/^v\d/.test(path) ? path : `v1/${path}`}`, { method, headers: auth, body: body && JSON.stringify(body) });
  const out = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(`${method} ${path.split('?')[0]}: ${res.status} ${out.errors?.map((e) => `${e.detail || e.title}${e.source?.pointer ? ` (${e.source.pointer})` : ''}`).join('; ')}`);
  return out.data;
}
// One failed part must not stop the others.
async function part(name, run) { try { await run(); console.log(`ok: ${name}`); } catch (e) { failed += 1; console.log(`::error::${name}: ${e.message}`); } }
const patch = (type, id, attributes, relationships) => api(`${type}/${id}`, 'PATCH', { data: { type, id, attributes, relationships } });
const ref = (type, id) => ({ data: { type, id } });

const bundle = readFileSync(new URL('../Config/App.xcconfig', import.meta.url), 'utf8').match(/^APP_BUNDLE_ID *= *(\S+)$/m)[1];
const app = (await api(`apps?filter[bundleId]=${bundle}`)).find((a) => a.attributes.bundleId === bundle);
const info = (await api(`apps/${app.id}/appInfos`)).find((i) => i.attributes.state === 'PREPARE_FOR_SUBMISSION');
const version = (await api(`apps/${app.id}/appStoreVersions`)).find((v) => v.attributes.appVersionState === 'PREPARE_FOR_SUBMISSION');
if (!info || !version) { console.log('::error::The version is not open for changes'); process.exit(1); }
const text = (await api(`appStoreVersions/${version.id}/appStoreVersionLocalizations`)).find((l) => l.attributes.locale === 'en-US');

await part('text', () => patch('appStoreVersionLocalizations', text.id, { description: DESCRIPTION, keywords: KEYWORDS, promotionalText: PROMO, marketingUrl: 'https://heartteamdaily.com', supportUrl: 'https://heartteamdaily.com/support.html' }));
await part('privacy link', async () => { for (const l of await api(`appInfos/${info.id}/appInfoLocalizations`)) await patch('appInfoLocalizations', l.id, { privacyPolicyUrl: 'https://heartteamdaily.com/privacy.html' }); });
await part('category', () => patch('appInfos', info.id, undefined, { primaryCategory: ref('appCategories', 'MEDICAL') }));
await part('age rating', async () => { const a = await api(`appInfos/${info.id}/ageRatingDeclaration`); await patch('ageRatingDeclarations', a.id, RATING); });
await part('release by hand', () => patch('appStoreVersions', version.id, { releaseType: 'MANUAL' }));
await part('third-party content', () => patch('apps', app.id, { contentRightsDeclaration: 'USES_THIRD_PARTY_CONTENT' }));
await part('reviewer note', async () => {
  const old = await api(`appStoreVersions/${version.id}/appStoreReviewDetail`).catch(() => null);
  // Apple takes no change to the note until the contact details are there.
  if (old && !old.attributes.contactEmail) return console.log('the note waits for the contact details');
  if (old) await patch('appStoreReviewDetails', old.id, { notes: NOTE, demoAccountRequired: false });
  else await api('appStoreReviewDetails', 'POST', { data: { type: 'appStoreReviewDetails', attributes: { notes: NOTE, demoAccountRequired: false }, relationships: { appStoreVersion: ref('appStoreVersions', version.id) } } });
});
await part('free', async () => {
  const points = await api(`apps/${app.id}/appPricePoints?filter[territory]=USA&limit=50`);
  const free = points.find((p) => Number(p.attributes.customerPrice) === 0);
  await api('appPriceSchedules', 'POST', { data: { type: 'appPriceSchedules', relationships: { app: ref('apps', app.id), baseTerritory: ref('territories', 'USA'), manualPrices: { data: [{ type: 'appPrices', id: '${price}' }] } } },
    included: [{ type: 'appPrices', id: '${price}', attributes: { startDate: null }, relationships: { appPricePoint: ref('appPricePoints', free.id) } }] });
});
await part('United States only', async () => {
  if (await api(`apps/${app.id}/appAvailabilityV2`).catch(() => null)) return console.log('countries were already set');
  // Apple wants every country listed, with the others switched off.
  const all = (await api('territories?limit=200')).map((t) => t.id), key = (t) => '${' + t + '}';
  await api('v2/appAvailabilities', 'POST', { data: { type: 'appAvailabilities', attributes: { availableInNewTerritories: false }, relationships: { app: ref('apps', app.id), territoryAvailabilities: { data: all.map((t) => ({ type: 'territoryAvailabilities', id: key(t) })) } } },
    included: all.map((t) => ({ type: 'territoryAvailabilities', id: key(t), attributes: { available: t === 'USA' }, relationships: { territory: ref('territories', t) } })) });
});
for (const [folder, display] of [['iPhone', 'APP_IPHONE_67'], ['iPad', 'APP_IPAD_PRO_3GEN_129']]) await part(`screenshots ${folder}`, async () => {
  const dir = new URL(`../listing/${folder}/`, import.meta.url), names = readdirSync(dir).sort();
  const sets = await api(`appStoreVersionLocalizations/${text.id}/appScreenshotSets`);
  const set = sets.find((s) => s.attributes.screenshotDisplayType === display)
    ?? await api('appScreenshotSets', 'POST', { data: { type: 'appScreenshotSets', attributes: { screenshotDisplayType: display }, relationships: { appStoreVersionLocalization: ref('appStoreVersionLocalizations', text.id) } } });
  const have = await api(`appScreenshotSets/${set.id}/appScreenshots`);
  if (have.length === names.length && have.every((h, i) => h.attributes.sourceFileChecksum === createHash('md5').update(readFileSync(new URL(names[i], dir))).digest('hex'))) return console.log('already there');
  for (const h of have) await fetch(`https://api.appstoreconnect.apple.com/v1/appScreenshots/${h.id}`, { method: 'DELETE', headers: auth });
  for (const name of names) {
    const file = readFileSync(new URL(name, dir));
    const shot = await api('appScreenshots', 'POST', { data: { type: 'appScreenshots', attributes: { fileName: name, fileSize: file.length }, relationships: { appScreenshotSet: ref('appScreenshotSets', set.id) } } });
    for (const o of shot.attributes.uploadOperations) {
      const up = await fetch(o.url, { method: o.method, headers: Object.fromEntries(o.requestHeaders.map((h) => [h.name, h.value])), body: file.subarray(o.offset, o.offset + o.length) });
      if (!up.ok) throw new Error(`upload of ${name}: ${up.status}`);
    }
    await patch('appScreenshots', shot.id, { uploaded: true, sourceFileChecksum: createHash('md5').update(file).digest('hex') });
  }
});
await part(`build ${BUILD}`, async () => {
  const build = (await api(`builds?filter[app]=${app.id}&filter[version]=${BUILD}`)).find((b) => b.attributes.version === BUILD);
  if (build?.attributes.processingState !== 'VALID') throw new Error(`not ready: ${build?.attributes.processingState ?? 'not there'}`);
  await api(`appStoreVersions/${version.id}/relationships/build`, 'PATCH', ref('builds', build.id));
});
if (failed) process.exitCode = 1;
