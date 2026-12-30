// Sets the TestFlight feedback email, then reads it back. Never prints another address: these logs are public.
import { readFileSync } from 'node:fs';
import { credentials, token } from './apple.mjs';

const EMAIL = 'hello@heartteamdaily.com';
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
  const state = (l) => `${l.attributes.locale}: ${l.attributes.feedbackEmail === EMAIL ? EMAIL : l.attributes.feedbackEmail ? 'another address' : 'empty'}`;
  const app = (await api(`apps?filter[bundleId]=${id}`)).find((a) => a.attributes.bundleId === id);
  const list = await api(`apps/${app.id}/betaAppLocalizations`);
  if (!list.length) throw new Error('No TestFlight test information yet');
  for (const l of list) {
    console.log('Before', state(l));
    await api(`betaAppLocalizations/${l.id}`, 'PATCH', { data: { type: 'betaAppLocalizations', id: l.id, attributes: { feedbackEmail: EMAIL } } });
  }
  for (const l of await api(`apps/${app.id}/betaAppLocalizations`)) console.log('After', state(l));
} catch (e) {
  console.log(`::error::${e.message}`);
  process.exit(1);
}
