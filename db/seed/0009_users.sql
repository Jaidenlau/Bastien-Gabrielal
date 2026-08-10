-- =============================================================================
-- 0009_users.sql — simple accounts for the login/sign-up gate (idempotent)
-- =============================================================================
begin;
create table if not exists users (
  id         uuid primary key,
  email      text unique not null,
  pass_hash  text not null,
  created_at timestamptz not null default now()
);
commit;
