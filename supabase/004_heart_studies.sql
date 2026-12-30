-- Papers found for the late-breaking studies of a meeting. New tables only; nothing existing changes.
create table if not exists public.heart_studies (
  id text primary key,                       -- meeting/study, as in lib/heart/studies-data.mjs
  doi text not null,
  title text not null,
  journal text not null,
  created timestamptz not null,              -- when the journal recorded the paper at Crossref
  item_id text,                              -- the paper in heart_items, once PubMed has it
  found_at timestamptz not null default now()
);
-- When a search last ran, so many readers at once start only one.
create table if not exists public.heart_checks (
  name text primary key,
  at timestamptz not null
);
insert into public.heart_checks (name, at) values ('studies', '2026-01-01') on conflict do nothing;

-- Only the site's server functions (service role) may read or write these.
alter table public.heart_studies enable row level security;
alter table public.heart_checks enable row level security;
revoke all on public.heart_studies, public.heart_checks from anon, authenticated;
grant select, insert, update, delete on public.heart_studies, public.heart_checks to service_role;
