-- Heart Team Daily (surgery and cardiology). New tables only: the live site and
-- /api/app keep reading brief_items, which this does not touch.
create table if not exists public.heart_items (
  id text primary key,                       -- pm<PMID> or fda_<event>
  kind text not null check (kind in ('paper','recall')),
  pmid text, doi text,
  title text not null,
  authors jsonb not null default '[]',
  journal text, journal_abbr text,
  pub_date date,
  entered date not null,                     -- when PubMed or FDA listed it
  audience text not null check (audience in ('both','surgery','cardiology')),
  topic text not null,
  design text not null default 'Other',
  pub_types jsonb not null default '[]',
  abstract text,                             -- for the AI step only, never sent to readers
  notice text,                               -- FDA wording
  excluded boolean not null default false,
  base_score int not null default 0,
  ai_score int,
  finding text, limits text, n text,
  for_surgeon text, for_cardiologist text,   -- shared papers only
  alert text,
  ai_at timestamptz,
  url text not null,
  first_seen timestamptz not null default now()
);
create index if not exists heart_items_entered on public.heart_items (entered desc);

create table if not exists public.heart_runs (
  id bigint generated always as identity primary key,
  started_at timestamptz not null,
  finished_at timestamptz not null default now(),
  trigger text not null,
  ok boolean not null,
  added int not null default 0,
  ai_status text not null,
  sources jsonb not null default '{}',
  error text
);

-- Only the site's server functions (service role) may read or write these.
alter table public.heart_items enable row level security;
alter table public.heart_runs enable row level security;
revoke all on public.heart_items, public.heart_runs from anon, authenticated;
grant select, insert, update, delete on public.heart_items, public.heart_runs to service_role;
