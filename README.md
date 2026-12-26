# Cardiac Surgery Daily Brief

New papers from PubMed, FDA device recalls and news, ranked each day.

## How it works

| Part | What it does |
|---|---|
| `api/refresh.mjs` | Runs twice a day. Saves new papers, recalls and headlines, then asks Claude to assess the top 30 unread papers. |
| `api/brief.mjs` | Returns the ranked lists the page shows. |
| `api/feedback.mjs` | Records Save and Skip. Both adjust the ranking. |
| `api/search.mjs` | Searches PubMed directly. Uses no AI, and only the owner can use it. |
| `api/login.mjs` | Checks the owner passcode. |
| `lib/rank.mjs` | Topic, study design, scope and scoring rules. Edit this to change what ranks high. |
| `lib/pubmed.mjs` | PubMed searches and parsing. Edit `QUERIES` to change what is found. |

Papers are saved before the AI step, and each source fails on its own. If the API key stops working, the brief still updates and shows each abstract's own conclusion. After an outage it looks back up to 30 days to fill the gap.

## Settings in Vercel

| Name | Needed | Purpose |
|---|---|---|
| `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` | Yes | Database |
| `CRON_SECRET` | Yes | Lets only Vercel's schedule start an update |
| `BRIEF_PASSCODE` | For the live site | Owner sign-in, at least 10 characters. Without it, nobody can save, skip, search or update |
| `BRIEF_ANTHROPIC_KEY` | For AI summaries | Set a monthly spending limit on the key |
| `BRIEF_MODEL` | No | Defaults to `claude-opus-5-6` |
| `PUBMED_API_KEY` | No | Higher PubMed rate limit |

Preview deployments treat every visitor as the owner, so keep Vercel's deployment protection on.

## Database

Run `supabase/001_brief.sql` once. It adds three tables and leaves the old `feed_items` table alone.

## Development

`npm test` runs the tests. `npm run dev` serves the site at http://localhost:3000 with live PubMed data and no database.

## iPhone and iPad app

The app is in `ios/` and reads `/api/app`. Pull requests are built and tested on GitHub's Macs. Pushing to the `testflight` branch signs the app and sends it to Apple. That needs three GitHub Actions secrets from one App Store Connect team key with the Admin role: `APPLE_KEY` (the whole `.p8` file), `APPLE_KEY_ID` and `APPLE_ISSUER_ID`.
