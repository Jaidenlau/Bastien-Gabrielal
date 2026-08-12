-- 0017_chat_history.sql — saved chatbot conversations for logged-in users
-- =============================================================================
-- Gives accounts a real purpose: your chats with the assistant are stored and
-- you can reopen past conversations. Anonymous visitors still chat, just without
-- saving. Idempotent.
-- =============================================================================
create table if not exists chat_sessions (
  id         uuid primary key default gen_random_uuid(),
  user_email text not null,
  title      text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists chat_sessions_user_idx on chat_sessions (user_email, updated_at desc);

create table if not exists chat_messages (
  id         uuid primary key default gen_random_uuid(),
  session_id uuid not null references chat_sessions(id) on delete cascade,
  role       text not null,               -- 'user' | 'assistant'
  content    text not null,
  sources    jsonb,
  created_at timestamptz not null default now()
);
create index if not exists chat_messages_session_idx on chat_messages (session_id, created_at);
