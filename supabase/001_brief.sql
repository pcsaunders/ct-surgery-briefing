-- Tables for version 2 of the brief. They sit beside feed_items, which the
-- old site still reads and which this migration does not touch.
create table if not exists public.brief_items (
  id text primary key,                       -- pm<PMID>, fda_<event>, news_<hash>
  kind text not null check (kind in ('paper','recall','news')),
  pmid text, doi text,
  title text not null,
  authors jsonb not null default '[]',
  journal text, journal_abbr text,
  volume text, issue text, pages text,
  pub_date date,
  entered date not null,                     -- when PubMed, FDA or the outlet listed it
  topic text not null,
  design text not null default 'Other',
  pub_types jsonb not null default '[]',
  abstract text,
  conclusion text,                           -- taken word for word from the abstract
  excluded boolean not null default false,   -- thoracic, congenital, pediatric, animal
  base_score int not null default 0,
  ai_score int,
  takeaway text, limits text, why text, n text,
  tags jsonb not null default '[]',
  alert text,                                -- reason it is an alert, or null
  ai_at timestamptz,
  url text not null,
  first_seen timestamptz not null default now()
);
create index if not exists brief_items_entered on public.brief_items (entered desc);

create table if not exists public.brief_feedback (
  item_id text primary key references public.brief_items(id) on delete cascade,
  action text not null check (action in ('save','skip')),
  at timestamptz not null default now(),
  vaulted_at timestamptz                     -- when the Literature Vault confirmed it holds the paper
);

create table if not exists public.brief_runs (
  id bigint generated always as identity primary key,
  started_at timestamptz not null,
  finished_at timestamptz not null default now(),
  trigger text not null,
  ok boolean not null,
  added int not null default 0,
  ai_status text not null,                   -- ok, partial, failed, no_key, not_needed
  sources jsonb not null default '{}',
  error text
);

-- Only the site's server functions (service role) may read or write these.
alter table public.brief_items enable row level security;
alter table public.brief_feedback enable row level security;
alter table public.brief_runs enable row level security;
revoke all on public.brief_items, public.brief_feedback, public.brief_runs from anon, authenticated;
grant select, insert, update, delete on public.brief_items, public.brief_feedback, public.brief_runs to service_role;
