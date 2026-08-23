-- =============================================================================
-- Migration 0006 — source registry controls
-- =============================================================================
-- Lets the team own the editorial policy — "which publishers we trust" — from a
-- screen. `enabled` marks whether a source is still trusted; the ingest console
-- warns before adding claims from a disabled one. Idempotent.
-- =============================================================================
alter table sources add column if not exists enabled boolean not null default true;
create index if not exists sources_enabled_idx on sources (enabled);
