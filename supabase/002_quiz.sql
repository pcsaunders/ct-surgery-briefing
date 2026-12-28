-- Quiz questions for the app. null: not written yet. []: none passed the checks.
alter table public.brief_items add column if not exists quiz jsonb;
