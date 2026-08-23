-- =============================================================================
-- Migration 0009 — API keys (the public API + embeddable widget)
-- =============================================================================
-- Other software (a mobile app, a partner's portal, the embed widget) calls the
-- public API with a key. We store only a hash of the key; the plaintext is shown
-- once at creation. Idempotent.
-- =============================================================================
create table if not exists api_keys (
  id           uuid primary key default gen_random_uuid(),
  key_hash     text not null unique,
  key_prefix   text not null,                  -- shown in the UI, e.g. "vk_live_ab12cd34"
  label        text,
  kind         text not null default 'server', -- 'server' | 'embed'
  owner_email  text,
  call_count   bigint not null default 0,
  last_used_at timestamptz,
  revoked      boolean not null default false,
  created_at   timestamptz not null default now()
);
create index if not exists api_keys_active_idx on api_keys (key_hash) where not revoked;
