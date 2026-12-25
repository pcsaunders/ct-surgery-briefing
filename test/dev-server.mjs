// Runs the site locally with live PubMed data and an in-memory database.
import http from 'node:http';
import fs from 'node:fs';
import { makeHandlers } from '../lib/handlers.mjs';
import { memoryStore } from './memory-store.mjs';

process.env.VERCEL_ENV ||= 'preview';
const store = memoryStore(), handlers = makeHandlers(() => store);
http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  res.status = (c) => { res.statusCode = c; return res; };
  res.json = (o) => { res.setHeader('Content-Type', 'application/json'); res.end(JSON.stringify(o)); };
  const name = url.pathname.match(/^\/api\/(\w+)$/)?.[1];
  if (!name) { res.setHeader('Content-Type', 'text/html'); return res.end(fs.readFileSync(new URL('../index.html', import.meta.url))); }
  if (!handlers[name]) return res.status(404).json({ error: 'Not found' });
  let raw = ''; for await (const c of req) raw += c;
  try { req.body = raw ? JSON.parse(raw) : {}; } catch { req.body = {}; }
  handlers[name](req, res);
}).listen(process.env.PORT || 3000, () => console.log('http://localhost:' + (process.env.PORT || 3000)));
