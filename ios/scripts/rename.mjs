// Sets the name and subtitle on the app's App Store Connect record, then reads them back.
import { readFileSync } from 'node:fs';
import { credentials, token } from './apple.mjs';

const NAME = 'Heart Team Daily', SUBTITLE = 'Cardiac Surgery & Cardiology';
try {
  const creds = credentials(process.env);
  const id = readFileSync(new URL('../Config/App.xcconfig', import.meta.url), 'utf8').match(/^APP_BUNDLE_ID *= *(.*)$/m)[1].trim();
  const api = async (path, method = 'GET', body) => {
    const res = await fetch(`https://api.appstoreconnect.apple.com/v1/${path}`, { method, body: body && JSON.stringify(body),
      headers: { authorization: `Bearer ${token(creds)}`, 'content-type': 'application/json' } });
    const out = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(`Apple answered ${res.status} to ${method} ${path.split('/')[0]}: ${out.errors?.map((e) => e.detail || e.title).join('; ') || 'no details'}`);
    return out.data;
  };
  const app = (await api(`apps?filter[bundleId]=${id}`)).find((a) => a.attributes.bundleId === id);
  const infos = await api(`apps/${app.id}/appInfos`);
  console.log('States:', infos.map((i) => i.attributes.state || i.attributes.appStoreState).join(', '));
  const info = infos.find((i) => !/READY_FOR_(SALE|DISTRIBUTION)|REPLACED/.test(i.attributes.state || i.attributes.appStoreState));
  if (!info) throw new Error('No editable version of the app record');
  const list = await api(`appInfos/${info.id}/appInfoLocalizations`);
  for (const l of list) {
    console.log(`Before (${l.attributes.locale}): ${l.attributes.name} / ${l.attributes.subtitle || 'no subtitle'}`);
    await api(`appInfoLocalizations/${l.id}`, 'PATCH', { data: { type: 'appInfoLocalizations', id: l.id, attributes: { name: NAME, subtitle: SUBTITLE } } });
  }
  for (const l of await api(`appInfos/${info.id}/appInfoLocalizations`)) console.log(`After (${l.attributes.locale}): ${l.attributes.name} / ${l.attributes.subtitle}`);
} catch (e) {
  console.log(`::error::${e.message}`);
  process.exit(1);
}
