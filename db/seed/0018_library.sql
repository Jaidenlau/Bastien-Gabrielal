-- 0018_library.sql — per-user bookmarks + private notes (idempotent)
-- =============================================================================
-- Gives an account a "My Library": save any claim / competitor / opportunity,
-- and keep a private note on a claim ("ask my doctor about this"). Scoped to the
-- user's email; nothing is shared. Idempotent.
-- =============================================================================
create table if not exists saved_items (
  id          uuid primary key default gen_random_uuid(),
  user_email  text not null,
  entity_type text not null,               -- 'claim' | 'competitor' | 'need'
  entity_id   uuid not null,
  created_at  timestamptz not null default now(),
  unique (user_email, entity_type, entity_id)
);
create index if not exists saved_items_user_idx on saved_items (user_email, created_at desc);

create table if not exists claim_notes (
  id          uuid primary key default gen_random_uuid(),
  user_email  text not null,
  claim_id    uuid not null,
  body        text not null,
  updated_at  timestamptz not null default now(),
  unique (user_email, claim_id)
);
create index if not exists claim_notes_user_idx on claim_notes (user_email, updated_at desc);
