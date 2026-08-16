-- =============================================================================
-- Migration 0004 — community_signals (the "community voice" layer)
-- =============================================================================
-- A DELIBERATELY SEPARATE layer from `claims`. Claims are verified truth; this
-- table holds what real people say on forums and social platforms (Reddit,
-- Instagram, Facebook, TikTok, What to Expect, 宝宝树, 小红书, Mumsnet, …).
-- Every row is a PARAPHRASED theme (never an individual's post, no PII) and
-- carries an evidence verdict measured against our verified base:
--   supported | mixed | contradicted | unverified (= no verified entry yet).
-- Nothing here is presented as fact; it is the demand/sentiment signal, and the
-- `unverified` pile is literally our "what to verify next" queue.
-- Idempotent — safe to re-run.
-- =============================================================================

create table if not exists community_signals (
  id                 uuid primary key default gen_random_uuid(),
  belief             text not null,                 -- the belief/question as people express it (paraphrased)
  summary            text,                          -- the gist of what's being said
  market             market,                        -- null = cross-market
  topic_domain       topic_domain,
  life_stage         life_stage,
  platforms          text[] not null default '{}',  -- where it shows up
  prevalence         text check (prevalence in ('dominant','common','emerging')),
  sentiment          text,                          -- optional mood: anxious, divided, reassured…
  verdict            text not null default 'unverified'
                       check (verdict in ('supported','mixed','contradicted','unverified')),
  evidence_note      text,                          -- what our verified evidence says, in plain words
  linked_claim_id    uuid,                          -- soft link to a verified claim (no FK; like embeddings.entity_id)
  example_paraphrase text,                          -- a paraphrased, de-identified representative sentiment
  sort               int not null default 100,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);

create index if not exists community_signals_filter_idx
  on community_signals (market, verdict, topic_domain);

drop trigger if exists community_signals_updated_at on community_signals;
create trigger community_signals_updated_at before update on community_signals
  for each row execute function set_updated_at();
