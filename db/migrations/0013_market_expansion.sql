-- =============================================================================
-- Migration 0013 — Phase 4: market expansion (4 -> 8, China parked)
-- =============================================================================
-- Adds five markets to the enum and a market_meta table describing each market's
-- status, regulator, languages, halal requirement and currency. The ALTER TYPE
-- statements are intentionally OUTSIDE any transaction and precede every use of
-- the new values (Postgres requires a new enum value to be committed before use).
-- Idempotent: ADD VALUE IF NOT EXISTS + CREATE TABLE IF NOT EXISTS.
-- =============================================================================

alter type market add value if not exists 'CA';
alter type market add value if not exists 'BR';
alter type market add value if not exists 'ID';
alter type market add value if not exists 'PH';
alter type market add value if not exists 'SA';

create table if not exists market_meta (
  code      market primary key,
  label     text not null,
  region    text,
  status    text,              -- live / launching / parked
  regulator text,
  languages text,
  halal     boolean default false,   -- market where halal certification matters
  currency  text,
  flag      text,
  sort      int default 0
);

-- Whether a product is halal-friendly (matters for Indonesia & Saudi Arabia).
alter table products add column if not exists halal boolean default false;
