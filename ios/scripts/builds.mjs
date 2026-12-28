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
const { data, included = [] } = await get(`builds?filter[app]=${app.id}&sort=-uploadedDate&limit=5&include=buildBetaDetail`);
if (!data.length) console.log('No builds have arrived yet');
for (const b of data) {
  const beta = included.find((i) => i.id === b.relationships?.buildBetaDetail?.data?.id)?.attributes;
  console.log(`Build ${b.attributes.version}: ${b.attributes.processingState}, internal testing: ${beta?.internalBuildState ?? 'unknown'}, uploaded ${b.attributes.uploadedDate}`);
}
