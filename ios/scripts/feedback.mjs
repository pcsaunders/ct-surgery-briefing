// Collects what testers sent with their screenshots, encrypted, because this repository's runs are public. Leaves out names and addresses.
import { createCipheriv, publicEncrypt, randomBytes } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { credentials, token } from './apple.mjs';
const PUBLIC = `-----BEGIN PUBLIC KEY-----
MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAtVZLZU8/Gjycki+x4Oog
zMkqlGFSJRFPDOdcVPrVW5/o6cdWvxcZbY/9L1lQH42ElgkrTfJazaf9zO2GnEoe
nUeUJUay4QMBUYhj7WNPeZoT+UDoDD+8+V2gIo5TI7nN13lXMVc4BNBfp6t2oYCU
2wrZNdjazt+aIWzVZWsNhhWqgkHRRmqUBrn6supKYQB4krSLKQR96mHP4Dl9TAFR
Df/ygn6BR0EaNtaOpSaXI6vEJRsODaDGoyVe9KpFhvO1A5yLBtWh95eMZ4PeGmUb
Zp2aoO5yFPcWWLsupRtSxFW10aF2IZYBUQPUar5PTFXK/J9tMciECjLmIxTo3C/J
Oy0VLAQwag6gVCoc2Mm2lwawFKOzbnbRvwrjOsK06Rktoh1pCM0rt9lB2XllJlUh
nmwZydAudUPxtJRzITXVmPo9xLVsLW1CEVDroYxJIO3Cgb174rX4zeuIqfCQOAsY
JJO5E67OUl9r+CT0hJX2a5l6+kKxIU1J2AFbBWN4EbHJAgMBAAE=
-----END PUBLIC KEY-----`;
const auth = { authorization: `Bearer ${token(credentials(process.env))}` };
const api = async (path) => (await (await fetch(`https://api.appstoreconnect.apple.com/v1/${path}`, { headers: auth })).json()).data;
const id = readFileSync(new URL('../Config/App.xcconfig', import.meta.url), 'utf8').match(/^APP_BUNDLE_ID *= *(\S+)$/m)[1];
const app = (await api(`apps?filter[bundleId]=${id}`)).find((a) => a.attributes.bundleId === id);
const all = [];
for (const f of await api(`apps/${app.id}/betaFeedbackScreenshotSubmissions?limit=50`)) {
  const { createdDate, comment, deviceModel, osVersion, screenshots } = f.attributes, pictures = [];
  for (const s of screenshots ?? []) pictures.push(Buffer.from(await (await fetch(s.url)).arrayBuffer()).toString('base64'));
  const build = await api(`betaFeedbackScreenshotSubmissions/${f.id}/build`);
  all.push({ createdDate, comment, deviceModel, osVersion, build: build?.attributes?.version, pictures });
}
const key = randomBytes(32), iv = randomBytes(12), c = createCipheriv('aes-256-gcm', key, iv);
const body = Buffer.concat([c.update(JSON.stringify(all)), c.final()]);
writeFileSync('feedback.json', JSON.stringify({ key: publicEncrypt(PUBLIC, key).toString('base64'), iv: iv.toString('base64'), tag: c.getAuthTag().toString('base64'), body: body.toString('base64') }));
console.log(`${all.length} notes collected`);
