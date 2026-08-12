-- 0019_source_queue.sql — admin-submitted candidate sources (idempotent)
-- =============================================================================
-- Lets the owners add authoritative source URLs from the admin dashboard without
-- editing the repo. The ingestion pipeline / employee can pull queued URLs into
-- the registry. Idempotent.
-- =============================================================================
create table if not exists source_queue (
  id         uuid primary key default gen_random_uuid(),
  url        text not null unique,
  publisher  text,
  market     text,
  note       text,
  status     text not null default 'queued',   -- queued | added | rejected
  added_by   text,
  created_at timestamptz not null default now()
);
create index if not exists source_queue_status_idx on source_queue (status, created_at desc);
