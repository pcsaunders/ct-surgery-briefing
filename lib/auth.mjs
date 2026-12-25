import crypto from 'node:crypto';

// Production: a passcode sets a signed cookie. With no passcode configured,
// nobody is the owner, so saving, skipping, search and refresh stay shut.
// Preview: Vercel already requires the owner's Vercel login to open the page.
const COOKIE = 'brief_owner';
const YEAR = 365 * 86400;
const pass = () => (process.env.BRIEF_PASSCODE || '').trim();
const usable = () => pass().length >= 10;
const sign = (v) => crypto.createHmac('sha256', `${pass()}|${process.env.CRON_SECRET || ''}`).update(v).digest('hex');
const same = (a, b) => {
  const h = (s) => crypto.createHash('sha256').update(String(s)).digest();
  return crypto.timingSafeEqual(h(a), h(b));
};

export function isOwner(req) {
  if (process.env.VERCEL_ENV === 'preview') return true;
  if (!usable()) return false;
  const raw = (req.headers.cookie || '').split(/;\s*/).find((c) => c.startsWith(`${COOKIE}=`))?.slice(COOKIE.length + 1) || '';
  const [exp, mac] = raw.split('.');
  return !!mac && Number(exp) > Date.now() / 1000 && same(mac, sign(exp));
}

export const isCron = (req) => !!process.env.CRON_SECRET && same(req.headers.authorization || '', `Bearer ${process.env.CRON_SECRET}`);

export function loginCookie(given) {
  if (!usable() || !same(String(given || '').trim(), pass())) return null;
  const exp = String(Math.floor(Date.now() / 1000) + YEAR);
  return `${COOKIE}=${exp}.${sign(exp)}; Path=/; Max-Age=${YEAR}; HttpOnly; Secure; SameSite=Strict`;
}
