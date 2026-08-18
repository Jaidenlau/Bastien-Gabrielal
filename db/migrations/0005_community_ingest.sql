-- =============================================================================
-- Migration 0005 — community ingestion provenance + volume, and run log
-- =============================================================================
-- Extends the community_signals layer so themes can be PRODUCED BY A PIPELINE
-- (not only hand-curated) and reviewed before they go public, and so the
-- intelligence dashboard has a volume number to rank by.
--   origin        — 'curated' (hand-written) | 'ingested' (pipeline)
--   review_status — 'published' | 'pending' | 'rejected' (only published shows publicly)
--   observed_count— estimated number of posts behind the theme (loudness)
--   ingested_at   — when the pipeline produced it
-- community_ingest_runs logs each pipeline run for provenance + a "last run" card.
-- Idempotent — safe to re-run.
-- =============================================================================

alter table community_signals add column if not exists origin text not null default 'curated';
alter table community_signals add column if not exists review_status text not null default 'published';
alter table community_signals add column if not exists observed_count int;
alter table community_signals add column if not exists ingested_at timestamptz;

-- Guard the review_status vocabulary (added separately so the alter stays idempotent).
do $cv$ begin
  alter table community_signals
    add constraint community_signals_review_status_chk
    check (review_status in ('published','pending','rejected'));
exception when duplicate_object then null; end $cv$;

create index if not exists community_signals_review_idx on community_signals (review_status, origin);

-- Backfill a loudness number for the hand-curated seed so the dashboard has data
-- to rank by, derived from how common each theme was tagged as. Only fills nulls.
update community_signals
   set observed_count = case prevalence
     when 'dominant' then 900 + (abs(hashtext(id::text)) % 600)
     when 'common'   then 300 + (abs(hashtext(id::text)) % 400)
     when 'emerging' then  60 + (abs(hashtext(id::text)) % 140)
     else 120 end
 where observed_count is null;

create table if not exists community_ingest_runs (
  id           uuid primary key default gen_random_uuid(),
  started_at   timestamptz not null default now(),
  finished_at  timestamptz,
  source_kind  text,                    -- 'file' | 'reddit' | 'sample'
  source_note  text,                    -- e.g. subreddits or filename
  raw_count    int not null default 0,  -- posts read in
  theme_count  int not null default 0,  -- themes produced
  published    int not null default 0,
  pending      int not null default 0,
  model        text,
  note         text
);
create index if not exists community_ingest_runs_time_idx on community_ingest_runs (started_at desc);
