-- =============================================================================
-- Migration 0008 — freshness monitoring
-- =============================================================================
-- Medical guidance changes. These columns let a scheduled job flag a claim that
-- needs re-verification (its source page died, its verbatim quote is gone, or it
-- simply hasn't been checked in a long time). Flagged claims drop out of the
-- chatbot until a human re-confirms them in the review queue. Idempotent.
-- =============================================================================
alter table claims add column if not exists needs_review boolean not null default false;
alter table claims add column if not exists stale_reason text;
alter table claims add column if not exists last_freshness_check timestamptz;
create index if not exists claims_needs_review_idx on claims (needs_review) where needs_review;
