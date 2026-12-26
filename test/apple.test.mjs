import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import { credentials, prepare, token } from '../ios/scripts/apple.mjs';

const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
const key = privateKey.export({ type: 'pkcs8', format: 'pem' });
const creds = { key, keyId: 'K1', issuer: 'I1' };

test('the Apple token is signed the way Apple checks it', () => {
  const [h, p, s] = token(creds, 1_800_000_000_000).split('.');
  assert.ok(verify('sha256', Buffer.from(`${h}.${p}`), { key: publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(s, 'base64url')));
  assert.deepEqual(JSON.parse(Buffer.from(h, 'base64url')), { alg: 'ES256', kid: 'K1', typ: 'JWT' });
  assert.deepEqual(JSON.parse(Buffer.from(p, 'base64url')), { iss: 'I1', iat: 1_800_000_000, exp: 1_800_000_900, aud: 'appstoreconnect-v1' });
});

test('missing or partial secrets are named', () => {
  assert.throws(() => credentials({ APPLE_KEY: key }), /APPLE_KEY_ID, APPLE_ISSUER_ID/);
  assert.throws(() => credentials({ APPLE_KEY: 'abc', APPLE_KEY_ID: 'a', APPLE_ISSUER_ID: 'b' }), /whole \.p8 file/);
  assert.equal(credentials({ APPLE_KEY: `${key}\n`, APPLE_KEY_ID: ' a\n', APPLE_ISSUER_ID: 'b' }).keyId, 'a');
});

test('identifiers are registered once, and a missing app is reported', async () => {
  const ids = [{ attributes: { identifier: 'x.app.other', seedId: 'T' } }], apps = [], made = [];
  const get = async (url, o) => {
    if (o.method === 'POST') { const a = JSON.parse(o.body).data.attributes; made.push(a.identifier); const b = { attributes: { ...a, seedId: 'T' } }; ids.push(b); return Response.json({ data: b }, { status: 201 }); }
    return Response.json({ data: url.includes('/apps?') ? apps : ids });
  };
  assert.deepEqual(await prepare(creds, 'x.app', 'Brief', get), { team: 'T', app: null });
  apps.push({ attributes: { bundleId: 'x.app', name: 'Cardiac' } });
  assert.deepEqual(await prepare(creds, 'x.app', 'Brief', get), { team: 'T', app: 'Cardiac' });
  assert.deepEqual(made, ['x.app', 'x.app.widget']);
  await assert.rejects(prepare(creds, 'x.app', 'Brief', async () => new Response('', { status: 401 })), /did not accept the key/);
});
