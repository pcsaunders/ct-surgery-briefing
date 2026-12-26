// Gets the Apple account ready for an upload: registers the app's two identifiers and
// checks that the app exists in App Store Connect. Prints nothing private, since the logs are public.
import { createPrivateKey, sign } from 'node:crypto';
import { appendFileSync, readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const b64 = (v) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v)).toString('base64url');

export function token({ key, keyId, issuer }, now = Date.now()) {
  const iat = Math.floor(now / 1000);
  const text = `${b64({ alg: 'ES256', kid: keyId, typ: 'JWT' })}.${b64({ iss: issuer, iat, exp: iat + 900, aud: 'appstoreconnect-v1' })}`;
  return `${text}.${sign('sha256', Buffer.from(text), { key: createPrivateKey(key), dsaEncoding: 'ieee-p1363' }).toString('base64url')}`;
}

export function credentials(env) {
  const [key, keyId, issuer] = ['APPLE_KEY', 'APPLE_KEY_ID', 'APPLE_ISSUER_ID'].map((n) => (env[n] || '').trim());
  const missing = Object.entries({ APPLE_KEY: key, APPLE_KEY_ID: keyId, APPLE_ISSUER_ID: issuer }).filter(([, v]) => !v).map(([n]) => n);
  if (missing.length) throw new Error(`Add these secrets in GitHub first: ${missing.join(', ')}`);
  if (!/^-----BEGIN PRIVATE KEY-----[\s\S]+-----END PRIVATE KEY-----$/.test(key)) throw new Error('APPLE_KEY must be the whole .p8 file, including its BEGIN and END lines');
  return { key, keyId, issuer };
}

export async function prepare(creds, bundleId, name, get = fetch) {
  const api = async (path, body) => {
    const res = await get(`https://api.appstoreconnect.apple.com/v1/${path}`, {
      method: body ? 'POST' : 'GET', body: body && JSON.stringify(body),
      headers: { authorization: `Bearer ${token(creds)}`, 'content-type': 'application/json' },
    });
    if (res.status === 401) throw new Error('Apple did not accept the key. Check that all three secrets belong to the same key');
    const out = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(`Apple answered ${res.status}: ${out.errors?.map((e) => e.detail || e.title).join('; ') || 'no details'}`);
    return out.data;
  };
  let team;
  for (const [identifier, label] of [[bundleId, name], [`${bundleId}.widget`, `${name} Widget`]]) {
    // Apple's filter also returns longer identifiers, so look for the exact one.
    let found = (await api(`bundleIds?filter[identifier]=${identifier}&limit=200`)).find((b) => b.attributes.identifier === identifier);
    found ??= await api('bundleIds', { data: { type: 'bundleIds', attributes: { identifier, name: label, platform: 'IOS' } } });
    team = found.attributes.seedId;
  }
  const app = (await api(`apps?filter[bundleId]=${bundleId}`)).find((a) => a.attributes.bundleId === bundleId);
  return { team, app: app?.attributes.name || null };
}

if (import.meta.url === pathToFileURL(process.argv[1] || '').href) {
  try {
    const config = readFileSync(new URL('../Config/App.xcconfig', import.meta.url), 'utf8');
    const setting = (n) => config.match(new RegExp(`^${n} *= *(.*)$`, 'm'))[1].trim();
    const { team, app } = await prepare(credentials(process.env), setting('APP_BUNDLE_ID'), setting('HOME_NAME'));
    console.log(`::add-mask::${team}`);
    console.log('The key works and both identifiers are registered.');
    if (!app) throw new Error(`Next, create the app in App Store Connect with the identifier ${setting('APP_BUNDLE_ID')}, then run this again`);
    console.log(`Found the app: ${app}`);
    if (process.env.GITHUB_ENV) appendFileSync(process.env.GITHUB_ENV, `APPLE_TEAM=${team}\n`);
  } catch (e) {
    console.log(`::error::${e.message}`);
    process.exit(1);
  }
}
