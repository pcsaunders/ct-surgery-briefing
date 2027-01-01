// Reads what App Store Connect still needs before a submission. Changes nothing, and prints no contact details.
import { readFileSync } from 'node:fs';
import { credentials, token } from './apple.mjs';
const auth = { authorization: `Bearer ${token(credentials(process.env))}` };
const api = async (path) => {
  const res = await fetch(`https://api.appstoreconnect.apple.com/${path.startsWith('v') ? path : `v1/${path}`}`, { headers: auth });
  const out = await res.json().catch(() => ({}));
  if (!res.ok) { console.log(`  (${res.status} ${out.errors?.[0]?.title} ${out.errors?.[0]?.detail ?? ''})`); return null; }
  return out.data ?? null;
};
const show = (name, v) => console.log(`${name}: ${JSON.stringify(v)}`);
const id = readFileSync(new URL('../Config/App.xcconfig', import.meta.url), 'utf8').match(/^APP_BUNDLE_ID *= *(\S+)$/m)[1];
const app = (await api(`apps?filter[bundleId]=${id}`)).find((a) => a.attributes.bundleId === id);
show('app', app.attributes); show('app links', Object.keys(app.relationships));
for (const i of await api(`apps/${app.id}/appInfos`)) {
  show('info', i.attributes); show('info links', Object.keys(i.relationships));
  show('category', (await api(`appInfos/${i.id}/primaryCategory`))?.id); show('second category', (await api(`appInfos/${i.id}/secondaryCategory`))?.id);
  show('age rating', (await api(`appInfos/${i.id}/ageRatingDeclaration`))?.attributes);
  for (const l of await api(`appInfos/${i.id}/appInfoLocalizations`)) show('info text', l.attributes);
}
for (const v of await api(`apps/${app.id}/appStoreVersions`)) {
  show('version', v.attributes); show('version links', Object.keys(v.relationships));
  show('build', (await api(`appStoreVersions/${v.id}/build`))?.attributes?.version);
  for (const l of await api(`appStoreVersions/${v.id}/appStoreVersionLocalizations`)) {
    show('version text', l.attributes);
    for (const s of await api(`appStoreVersionLocalizations/${l.id}/appScreenshotSets`)) show('screenshots', [s.attributes.screenshotDisplayType, (await api(`appScreenshotSets/${s.id}/appScreenshots`)).length]);
  }
  const r = await api(`appStoreVersions/${v.id}/appStoreReviewDetail`);
  show('review details filled', r && Object.fromEntries(Object.entries(r.attributes).map(([k, x]) => [k, typeof x === 'boolean' ? x : Boolean(x)])));
}
show('prices', (await api(`apps/${app.id}/appPriceSchedule`))?.id && (await api(`appPriceSchedules/${app.id}/manualPrices?include=appPricePoint`))?.length);
show('availability', (await api(`apps/${app.id}/appAvailabilityV2`))?.attributes);
show('countries', (await api(`v2/appAvailabilities/${app.id}/territoryAvailabilities?limit=200&include=territory`))?.filter((t) => t.attributes.available).map((t) => t.relationships.territory?.data?.id ?? 'one'));
for (const b of (await api(`builds?filter[app]=${app.id}&sort=-uploadedDate&limit=4`)) ?? []) show('uploaded build', [b.attributes.version, b.attributes.processingState]);
for (const s of (await api(`reviewSubmissions?filter[app]=${app.id}`)) ?? []) show('submission', s.attributes);
