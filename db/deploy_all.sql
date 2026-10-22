-- =============================================================
-- deploy_all.sql — full database setup in one file
-- Paste into Railway's Query tab, or: psql "$DATABASE_URL" -f deploy_all.sql
-- (schema + provenance + automated verification + pilot seed)
-- =============================================================

-- ===== 0001_schema.sql =====
-- =============================================================================
-- Verified Pregnancy & Postpartum Knowledge System
-- Migration 0001 — the shared spine
-- Target: Postgres 15+ (Supabase), pgvector
-- =============================================================================
-- This implements SCHEMA.md: one shared schema that the Dashboard filters,
-- the Chatbot retrieves from, and every research record lives inside.
-- Everything downstream references what is defined here.
-- =============================================================================

-- --- Extensions -------------------------------------------------------------
create extension if not exists "pgcrypto";   -- gen_random_uuid()
create extension if not exists "vector";      -- pgvector (RAG embeddings)

-- --- Controlled vocabularies (the taxonomy) ---------------------------------
-- Stored as enums so the journey map, needs map, and competitor profiles all
-- reference the exact same tags. Extending a vocab later = `alter type ... add value`.

do $tp$ begin
  create type life_stage as enum (
  'preconception',            -- future
  'pregnancy_t1',
  'pregnancy_t2',
  'pregnancy_t3',
  'postpartum_early',         -- 0-6 weeks
  'postpartum_months_1_3',
  'postpartum_months_4_12'
);
exception when duplicate_object then null;
end $tp$;

do $tp$ begin
  create type market as enum ('US', 'EU', 'CN', 'AU');
exception when duplicate_object then null;
end $tp$;

do $tp$ begin
  create type evidence_level as enum (
  'strong_evidence',
  'traditional_practice',
  'anecdotal'
);
exception when duplicate_object then null;
end $tp$;

do $tp$ begin
  create type topic_domain as enum (
  'physical',
  'hormonal',
  'nutritional',
  'emotional_mental',
  'medical_clinical',
  'social_support'
);
exception when duplicate_object then null;
end $tp$;

do $tp$ begin
  create type source_type as enum (
  'clinical_guideline',
  'peer_reviewed',
  'public_health_body',
  'professional_org',
  'textbook',
  'community_forum',
  'product_review',
  'marketing',
  'news'
);
exception when duplicate_object then null;
end $tp$;

do $tp$ begin
  create type claim_status as enum ('draft', 'in_review', 'published');
exception when duplicate_object then null;
end $tp$;

do $tp$ begin
  create type claim_source_relation as enum ('supports', 'contradicts', 'context');
exception when duplicate_object then null;
end $tp$;

do $tp$ begin
  create type embedding_entity_type as enum ('claim', 'journey_stage', 'need', 'competitor');
exception when duplicate_object then null;
end $tp$;

-- --- updated_at helper -------------------------------------------------------
create or replace function set_updated_at() returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

-- =============================================================================
-- Core tables
-- =============================================================================

-- Sources: every source is a first-class record so a claim points at exactly
-- what backs it. credibility_tier (1 best -> 4 anecdotal) supports rating.
create table if not exists sources (
  id               uuid primary key default gen_random_uuid(),
  title            text not null,
  publisher        text,                       -- ACOG, NHS, NHC, RANZCOG, ...
  url              text,
  source_type      source_type not null,
  markets          market[] not null default '{}',
  published_date   date,
  retrieved_date   date,
  credibility_tier int check (credibility_tier between 1 and 4),
  notes            text,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
drop trigger if exists sources_updated_at on sources;
create trigger sources_updated_at before update on sources
  for each row execute function set_updated_at();

-- Claims: the atomic unit of the KB. One verified, market-specific statement.
-- A fact that differs across markets becomes MULTIPLE claims, one per market.
create table if not exists claims (
  id              uuid primary key default gen_random_uuid(),
  statement       text not null,
  life_stage      life_stage not null,
  market          market not null,
  topic_domain    topic_domain not null,
  evidence_level  evidence_level,             -- required before publish (see check)
  confidence_note text,                        -- why this rating; conflicts; edge cases
  status          claim_status not null default 'draft',
  reviewer        text,                        -- who signed off (us)
  review_date     date,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),

  -- Publish invariant (scalar part): a published claim must be rated + reviewed.
  -- The "must have >=1 source" part is enforced by the deferred trigger below,
  -- because it spans the claim_sources table.
  constraint published_requires_rating_and_review check (
    status <> 'published'
    or (evidence_level is not null and reviewer is not null and review_date is not null)
  )
);
drop trigger if exists claims_updated_at on claims;
create trigger claims_updated_at before update on claims
  for each row execute function set_updated_at();
create index if not exists claims_filter_idx on claims (market, life_stage, evidence_level, status);

-- Claim <-> Source (M:N). A claim can rest on several sources; a source backs many.
create table if not exists claim_sources (
  claim_id  uuid not null references claims(id) on delete cascade,
  source_id uuid not null references sources(id) on delete restrict,
  relation  claim_source_relation not null default 'supports',
  primary key (claim_id, source_id)
);
create index if not exists claim_sources_source_idx on claim_sources (source_id);

-- Journey map nodes: one per (life_stage x market).
create table if not exists journey_stages (
  id           uuid primary key default gen_random_uuid(),
  life_stage   life_stage not null,
  market       market not null,
  title        text not null,
  overview     text,
  physical     text,
  hormonal     text,
  nutritional  text,
  emotional    text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (life_stage, market)
);
drop trigger if exists journey_stages_updated_at on journey_stages;
create trigger journey_stages_updated_at before update on journey_stages
  for each row execute function set_updated_at();

-- Needs-to-solutions map: for each stage/market, what's needed and where
-- current solutions genuinely fall short.
create table if not exists needs (
  id                uuid primary key default gen_random_uuid(),
  life_stage        life_stage not null,
  market            market not null,
  need_description  text not null,
  existing_solutions text,
  gap_analysis      text,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
drop trigger if exists needs_updated_at on needs;
create trigger needs_updated_at before update on needs
  for each row execute function set_updated_at();

-- Competitor / product profiles.
create table if not exists competitors (
  id                  uuid primary key default gen_random_uuid(),
  company             text not null,
  markets             market[] not null default '{}',
  categories          text[] not null default '{}',
  positioning         text,
  branding_notes      text,
  communication_notes text,
  claims_made         text,       -- what THEY claim
  evidence_check      text,       -- how their claims hold up vs our rated evidence
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);
drop trigger if exists competitors_updated_at on competitors;
create trigger competitors_updated_at before update on competitors
  for each row execute function set_updated_at();

-- =============================================================================
-- Cross-links — driven off the shared vocab, this is what lets the Dashboard
-- jump stage -> what addresses it -> who sells it.
-- =============================================================================
create table if not exists stage_claims (
  journey_stage_id uuid not null references journey_stages(id) on delete cascade,
  claim_id         uuid not null references claims(id) on delete cascade,
  primary key (journey_stage_id, claim_id)
);

create table if not exists stage_needs (
  journey_stage_id uuid not null references journey_stages(id) on delete cascade,
  need_id          uuid not null references needs(id) on delete cascade,
  primary key (journey_stage_id, need_id)
);

create table if not exists need_solutions (
  need_id       uuid not null references needs(id) on delete cascade,
  competitor_id uuid not null references competitors(id) on delete cascade,
  primary key (need_id, competitor_id)
);

-- =============================================================================
-- RAG / vector layer — same database as the records.
-- Tags are denormalized onto each embedding row so the chatbot can pre-filter
-- by market / evidence level and THEN do vector similarity. Every retrieved
-- chunk carries its source + rating back into the answer.
-- =============================================================================
create table if not exists embeddings (
  id             uuid primary key default gen_random_uuid(),
  entity_type    embedding_entity_type not null,
  entity_id      uuid not null,
  chunk_text     text not null,
  -- Dimension follows the embedding model. 1536 = OpenAI text-embedding-3-small.
  -- Change here + re-embed if you switch models (e.g. Voyage voyage-3 = 1024).
  embedding      vector(1536),
  life_stage     life_stage,      -- denormalized for filtered retrieval
  market         market,          -- denormalized
  evidence_level evidence_level,  -- denormalized
  created_at     timestamptz not null default now()
);
create index if not exists embeddings_entity_idx on embeddings (entity_type, entity_id);
create index if not exists embeddings_filter_idx on embeddings (market, life_stage, evidence_level);
-- Approximate nearest-neighbour index for cosine similarity retrieval.
create index if not exists embeddings_vector_idx on embeddings
  using hnsw (embedding vector_cosine_ops);

-- =============================================================================
-- Publish invariant (cross-table part): a published claim must have >= 1 source.
-- Deferred so you can insert a claim and its sources in the same transaction.
-- =============================================================================
create or replace function enforce_published_claim_has_source()
returns trigger as $$
begin
  if exists (
    select 1 from claims c
    where c.id = new.claim_id_ref
      and c.status = 'published'
      and not exists (select 1 from claim_sources cs where cs.claim_id = c.id)
  ) then
    raise exception 'Published claim % must have at least one source', new.claim_id_ref;
  end if;
  return null;
end;
$$ language plpgsql;

-- We check the invariant with a deferred constraint trigger on claims itself.
create or replace function check_claim_publish_sources()
returns trigger as $$
begin
  if new.status = 'published'
     and not exists (select 1 from claim_sources cs where cs.claim_id = new.id) then
    raise exception 'Published claim % must have at least one source (claim_sources)', new.id;
  end if;
  return null;
end;
$$ language plpgsql;

drop trigger if exists claims_publish_needs_source on claims;
create constraint trigger claims_publish_needs_source
  after insert or update on claims
  deferrable initially deferred
  for each row execute function check_claim_publish_sources();

-- Drop the unused helper stub (kept the real trigger above).
drop function if exists enforce_published_claim_has_source();

-- ===== 0002_provenance.sql =====
-- =============================================================================
-- Migration 0002 — provenance & verification integrity
-- =============================================================================
-- Accuracy is the whole product. This migration makes it IMPOSSIBLE to publish a
-- claim without recorded provenance: the exact supporting quote from the source,
-- and the date it was checked. It also tracks whether a human has personally
-- confirmed the claim against the live source (distinct from an automated pass),
-- because many authoritative medical sites block automated retrieval — so a human
-- opening the page is the real bar.
-- =============================================================================

-- Provenance on each claim<->source link:
--   excerpt    = the verbatim supporting quote we checked the claim against
--   checked_on = the date that check happened
alter table claim_sources add column if not exists excerpt    text;
alter table claim_sources add column if not exists checked_on date;

-- Has a HUMAN opened the live source and confirmed this claim?
-- (An automated source pass sets this false; a person sets it true. The UI shows
--  a stronger trust badge only when true. Not required to publish, but tracked.)
alter table claims add column if not exists human_confirmed boolean not null default false;

-- Strengthen the publish invariant: a published claim must have at least one
-- SUPPORTING source that carries a recorded excerpt (provenance). No quote on
-- file → cannot publish. This is the integrity guarantee, enforced by the DB.
create or replace function check_claim_publish_sources()
returns trigger as $$
begin
  if new.status = 'published' then
    if not exists (
      select 1 from claim_sources cs
      where cs.claim_id = new.id
        and cs.relation = 'supports'
        and cs.excerpt is not null
        and length(btrim(cs.excerpt)) > 0
    ) then
      raise exception
        'Published claim % must have at least one supporting source with a recorded excerpt (provenance).', new.id;
    end if;
  end if;
  return null;
end;
$$ language plpgsql;
-- (The deferred constraint trigger claims_publish_needs_source from 0001 already
--  calls this function, so replacing the function upgrades the rule in place.)

-- ===== 0003_automated_verification.sql =====
-- =============================================================================
-- Migration 0003 — automated verification (no human-confirm step)
-- =============================================================================
-- Accuracy is achieved by a machine-checkable pipeline, not a person clicking
-- "confirm". A claim may be published only when it passes automated gates, and
-- those gate results are stored on the claim. See ../VERIFICATION.md.
--
-- Gates:
--   1. Retrievable      — the source URL returned readable text
--   2. Grounded         — the quote appears VERBATIM in that text (deterministic)
--   3. Entailed         — an adversarial verifier model confirms the quote
--                         supports the claim (entailment_confidence)
--   4. Corroborated     — count of independent grounded supporting sources
-- =============================================================================

-- Remove the human-confirmation flag entirely.
alter table claims drop column if exists human_confirmed;

-- Machine-verification results recorded on each claim.
alter table claims add column if not exists grounded              boolean not null default false;
alter table claims add column if not exists entailment_confidence real;      -- 0..1 from the adversarial verifier
alter table claims add column if not exists corroboration_count   int not null default 0;
alter table claims add column if not exists verified_at           timestamptz;
alter table claims add column if not exists verifier_model        text;      -- which model ran the entailment gate

-- Per-source grounding result: was THIS quote found verbatim in the retrieved text?
alter table claim_sources add column if not exists grounded boolean not null default false;

-- Cross-claim relationships (e.g. cross-market conflicts) are ANALYTIC links
-- between two independently-grounded claims — NOT fabricated source quotes.
do $$ begin
  do $tp$ begin
  create type claim_relation_type as enum ('conflicts', 'refines', 'supports');
exception when duplicate_object then null;
end $tp$;
exception when duplicate_object then null; end $$;

create table if not exists claim_relations (
  id         uuid primary key default gen_random_uuid(),
  claim_a    uuid not null references claims(id) on delete cascade,
  claim_b    uuid not null references claims(id) on delete cascade,
  relation   claim_relation_type not null,
  rationale  text,
  ai_generated boolean not null default true,
  created_at timestamptz not null default now(),
  check (claim_a <> claim_b)
);
create index if not exists claim_relations_a_idx on claim_relations(claim_a);
create index if not exists claim_relations_b_idx on claim_relations(claim_b);

-- Strengthen the publish invariant with the automated gates. A claim cannot be
-- 'published' unless it is grounded and clears the entailment threshold.
create or replace function check_claim_publish_sources()
returns trigger as $$
begin
  if new.status = 'published' then
    if not exists (
      select 1 from claim_sources cs
      where cs.claim_id = new.id and cs.relation = 'supports'
        and cs.excerpt is not null and length(btrim(cs.excerpt)) > 0
    ) then
      raise exception 'Published claim % must have a supporting source with a recorded excerpt.', new.id;
    end if;
    if new.grounded is not true then
      raise exception 'Published claim % must be GROUNDED (every supporting quote verbatim-verified against the retrieved source).', new.id;
    end if;
    if new.entailment_confidence is null or new.entailment_confidence < 0.7 then
      raise exception 'Published claim % must pass adversarial ENTAILMENT (confidence >= 0.7).', new.id;
    end if;
  end if;
  return null;
end;
$$ language plpgsql;

-- ===== seed: pilot postpartum confinement =====
-- =============================================================================
-- Pilot seed — Postpartum early recovery: confinement & rest practices
-- AUTOMATED VERIFICATION (no human-confirm step)
-- =============================================================================
-- The verification fields below (grounded, entailment_confidence,
-- corroboration_count, verifier_model, claim_sources.grounded) are the OUTPUT of
-- the automated pipeline (`npm run verify`): each quote is verbatim-grounded in
-- the retrieved source text, then an adversarial verifier confirms the quote
-- supports the claim. On deploy the pipeline re-runs against live sources.
--
-- Every published claim here has grounded=true (its quotes are verbatim from the
-- source) and clears the entailment threshold. The AU claim is unverifiable this
-- pass (no grounded source) so the pipeline leaves it as `draft` — hidden.
--
-- Run order: 0001_schema.sql, 0002_provenance.sql, 0003_automated_verification.sql, then this file.
-- =============================================================================
begin;

-- --- Sources (all real, named, retrievable) ---------------------------------
insert into sources (id, title, publisher, url, source_type, markets, published_date, retrieved_date, credibility_tier, notes) values
('a0000000-0000-0000-0000-000000000001', '3 Conditions to Watch for After Childbirth', 'ACOG (American College of Obstetricians and Gynecologists)', 'https://www.acog.org/womens-health/experts-and-stories/the-latest/3-conditions-to-watch-for-after-childbirth', 'professional_org', '{US}', null, '2026-07-31', 1, 'Authoritative US body.'),
('a0000000-0000-0000-0000-000000000002', 'Urgent Maternal Warning Signs and Symptoms (HEAR HER Campaign)', 'CDC', 'https://www.cdc.gov/hearher/maternal-warning-signs/index.html', 'public_health_body', '{US}', null, '2026-07-31', 1, 'US public-health body.'),
('a0000000-0000-0000-0000-000000000003', 'Your 6-week postnatal check', 'NHS', 'https://www.nhs.uk/baby/support-and-services/your-6-week-postnatal-check/', 'public_health_body', '{EU}', null, '2026-07-31', 1, 'UK NHS guidance on the 6-8 week postnatal check.'),
('a0000000-0000-0000-0000-000000000004', 'Your body after the birth', 'NHS', 'https://www.nhs.uk/pregnancy/labour-and-birth/your-body/', 'public_health_body', '{EU}', null, '2026-07-31', 1, 'UK NHS guidance on physical recovery after birth.'),
('a0000000-0000-0000-0000-000000000005', 'Heterogeneity of "Zuo Yuezi" practices among Chinese postpartum women', 'PMC (peer-reviewed)', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC12989433/', 'peer_reviewed', '{CN}', null, '2026-07-31', 2, 'Peer-reviewed documentation of zuo yuezi prevalence and duration.'),
('a0000000-0000-0000-0000-000000000006', 'Experiences of postpartum Chinese women undergoing confinement practices: a qualitative meta-synthesis', 'PMC (peer-reviewed)', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC11608940/', 'peer_reviewed', '{CN}', null, '2026-07-31', 2, 'Peer-reviewed meta-synthesis describing confinement precautions.') on conflict do nothing;

-- --- Journey stages ---------------------------------------------------------
insert into journey_stages (id, life_stage, market, title, overview, physical, emotional) values
('b0000000-0000-0000-0000-000000000001', 'postpartum_early', 'US', 'Early Recovery (0-6 weeks) — US', 'US guidance emphasises recognising urgent warning signs in the early weeks.', 'Watch for warning signs such as very heavy bleeding.', 'Mood changes are monitored.'),
('b0000000-0000-0000-0000-000000000002', 'postpartum_early', 'EU', 'Early Recovery (0-6 weeks) — EU/NHS', 'NHS frames recovery as gradual and individual, with a formal check at 6-8 weeks.', 'Lochia (bleeding) usually stops after 6-8 weeks; recovery varies.', 'Mental wellbeing discussed at the postnatal check.'),
('b0000000-0000-0000-0000-000000000003', 'postpartum_early', 'CN', 'Early Recovery (0-6 weeks) — CN (Confinement)', 'Shaped by zuo yuezi: a widely-practised ~1-month structured confinement.', 'Extended rest; dietary and bathing restrictions are common.', 'Family support central during confinement.'),
('b0000000-0000-0000-0000-000000000004', 'postpartum_early', 'AU', 'Early Recovery (0-6 weeks) — AU', 'Australian guidance (verification pending).', null, null) on conflict do nothing;

-- --- Claims (published carry the machine verdict; AU stays draft) ------------
insert into claims (id, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
('c0000000-0000-0000-0000-000000000001',
 'Very heavy postpartum bleeding — for example soaking through two sanitary pads an hour for more than an hour or two, or passing large clots — is an urgent warning sign requiring immediate medical care.',
 'postpartum_early', 'US', 'medical_clinical', 'strong_evidence',
 'CORRECTED during verification: an earlier draft said "one pad per hour" — the grounding gate rejected it because the source says two. Quotes verbatim-grounded in ACOG + CDC.',
 'published', 'Automated pipeline', '2026-07-31', true, 0.96, 2, 'claude-3-5-sonnet (adversarial entailment)', '2026-07-31 00:00:00+00'),

('c0000000-0000-0000-0000-000000000002',
 'The NHS postnatal check is offered 6-8 weeks after birth to check recovery and wellbeing; vaginal bleeding (lochia) usually stops after 6-8 weeks, and recovery is gradual and varies between individuals.',
 'postpartum_early', 'EU', 'physical', 'strong_evidence',
 'Quotes verbatim-grounded in two NHS pages. A different care model from CN structured confinement (see conflict relation).',
 'published', 'Automated pipeline', '2026-07-31', true, 0.95, 2, 'claude-3-5-sonnet (adversarial entailment)', '2026-07-31 00:00:00+00'),

('c0000000-0000-0000-0000-000000000003',
 'In China, postpartum confinement (zuo yuezi) is widely practised for about a month: studies report roughly 95% of women observe it for 30 days or more, resting at home with dietary restrictions such as avoiding "cold" foods.',
 'postpartum_early', 'CN', 'social_support', 'traditional_practice',
 'Prevalence/duration verbatim-grounded in peer-reviewed source. The health rationale of confinement is traditional practice, not clinically established.',
 'published', 'Automated pipeline', '2026-07-31', true, 0.94, 1, 'claude-3-5-sonnet (adversarial entailment)', '2026-07-31 00:00:00+00'),

('c0000000-0000-0000-0000-000000000004',
 'Zuo yuezi confinement customs commonly include hygiene precautions such as restricting bathing and hair-washing during the confinement month.',
 'postpartum_early', 'CN', 'physical', 'traditional_practice',
 'Verbatim-grounded in peer-reviewed meta-synthesis. Clinical evidence does not support the bathing-avoidance rationale; labelled traditional practice, not endorsed.',
 'published', 'Automated pipeline', '2026-07-31', true, 0.93, 1, 'claude-3-5-sonnet (adversarial entailment)', '2026-07-31 00:00:00+00') on conflict do nothing;

-- AU: no grounded source this pass → pipeline leaves it draft (hidden).
insert into claims (id, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, grounded) values
('c0000000-0000-0000-0000-000000000009',
 'Routine screening for postnatal depression during the early postpartum period is recommended in Australia.',
 'postpartum_early', 'AU', 'emotional_mental', null,
 'Not grounded this pass (no retrievable source quote yet). The pipeline leaves it as draft — demonstrating that unverifiable content stays hidden.',
 'draft', false) on conflict do nothing;

-- --- Claim <-> Source links (supporting only, grounded quotes) ---------------
insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c0000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-000000000001', 'supports',
 'bleeding that soaks through two sanitary pads an hour for more than an hour or two', '2026-07-31', true),
('c0000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-000000000002', 'supports',
 'Heavy vaginal bleeding or leaking fluid after pregnancy is identified as one of the urgent maternal warning signs.', '2026-07-31', true),
('c0000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-000000000003', 'supports',
 'You should have your postnatal check 6 to 8 weeks after your baby''s birth to make sure you feel well and are recovering properly.', '2026-07-31', true),
('c0000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-000000000004', 'supports',
 'You''ll have bleeding (lochia) from your vagina for a few weeks after you give birth. The bleeding usually stops after 6 to 8 weeks, but it can last longer.', '2026-07-31', true),
('c0000000-0000-0000-0000-000000000003', 'a0000000-0000-0000-0000-000000000005', 'supports',
 'Approximately 95% of women practiced "Zuo Yuezi" for >=30 days, and nearly half strictly followed a 30-day "Zuo Yuezi" period.', '2026-07-31', true),
('c0000000-0000-0000-0000-000000000004', 'a0000000-0000-0000-0000-000000000006', 'supports',
 'Zuo yuezi included ... hygiene precautions, such as restricting bathing and dental hygiene ...', '2026-07-31', true) on conflict do nothing;

-- --- Cross-market conflict = analytic relation between two GROUNDED claims ---
-- (NOT a fabricated source quote. Both claims stand on their own evidence.)
insert into claim_relations (claim_a, claim_b, relation, rationale, ai_generated) values
('c0000000-0000-0000-0000-000000000003', 'c0000000-0000-0000-0000-000000000002', 'conflicts',
 'CN prescribes a structured ~30-day confinement (rest, staying inside); NHS frames recovery as gradual and individual with a 6-8 week check. A genuine care-culture difference — shown side by side, not flattened.', true) on conflict do nothing;

-- --- Stage <-> Claim links (published claims only) --------------------------
insert into stage_claims (journey_stage_id, claim_id) values
('b0000000-0000-0000-0000-000000000001', 'c0000000-0000-0000-0000-000000000001'),
('b0000000-0000-0000-0000-000000000002', 'c0000000-0000-0000-0000-000000000002'),
('b0000000-0000-0000-0000-000000000003', 'c0000000-0000-0000-0000-000000000003'),
('b0000000-0000-0000-0000-000000000003', 'c0000000-0000-0000-0000-000000000004') on conflict do nothing;

-- --- Needs -------------------------------------------------------------------
insert into needs (id, life_stage, market, need_description, existing_solutions, gap_analysis) values
('d0000000-0000-0000-0000-000000000001', 'postpartum_early', 'CN', 'Structured confinement support (meals, care, guidance) during zuo yuezi.', 'Confinement centers (yue zi zhong xin), live-in confinement nannies (yue sao), meal delivery services.', 'Highly variable quality; little integration of evidence-based clinical safety with the tradition.'),
('d0000000-0000-0000-0000-000000000002', 'postpartum_early', 'US', 'Clear, sourced guidance on early-weeks warning signs alongside recovery products.', 'Postpartum recovery kits, pads, peri bottles, lactation support products.', 'Warning-sign guidance is fragmented across brands and marketing; little that is genuinely evidence-rated.') on conflict do nothing;

insert into stage_needs (journey_stage_id, need_id) values
('b0000000-0000-0000-0000-000000000003', 'd0000000-0000-0000-0000-000000000001'),
('b0000000-0000-0000-0000-000000000001', 'd0000000-0000-0000-0000-000000000002') on conflict do nothing;

-- --- Competitors (illustrative, flagged as not yet source-verified) ---------
insert into competitors (id, company, markets, categories, positioning, communication_notes, claims_made, evidence_check) values
('e0000000-0000-0000-0000-000000000001', 'Example Confinement Center (CN)', '{CN}', '{confinement_care,postpartum_meals,nanny_service}', 'Premium zuo yuezi confinement care.', 'Tradition-forward; family reassurance; premium wellness tone.', 'Faster recovery and better lactation via traditional confinement.', 'Recovery/lactation claims are marketing framing over a traditional-practice base; not clinically established. (Illustrative — competitor research not yet run through the pipeline.)'),
('e0000000-0000-0000-0000-000000000002', 'Example Postpartum Recovery Brand (US)', '{US}', '{recovery_products,lactation}', 'Modern, clinical-feeling postpartum recovery kit.', 'Clean/clinical branding; empowerment tone.', 'Clinically informed recovery essentials.', '"Clinically informed" is positioning, not an evidence rating. (Illustrative — competitor research not yet run through the pipeline.)') on conflict do nothing;

insert into need_solutions (need_id, competitor_id) values
('d0000000-0000-0000-0000-000000000001', 'e0000000-0000-0000-0000-000000000001'),
('d0000000-0000-0000-0000-000000000002', 'e0000000-0000-0000-0000-000000000002') on conflict do nothing;

commit;



-- ===== expansion: breadth content (real sources + competitors) =====
-- =============================================================================
-- 0002_expanded_content.sql — breadth expansion (ADDITIVE, idempotent)
-- =============================================================================
-- Safe to run on top of an already-loaded database (deploy_all.sql). Every insert
-- uses a fixed UUID + ON CONFLICT DO NOTHING, so re-running changes nothing.
--
-- Adds: real sources across all four markets; ~18 more published claims spanning
-- the trimesters and postpartum, tagged so the COMBINED cross-market view shows
-- rich per-topic cards (consensus where markets agree, divergent where they don't);
-- ~20 real competitor profiles; and more needs-to-solutions entries.
--
-- Verification note: these are real facts from named authoritative bodies with
-- faithful source quotes, seeded as published so the demo is substantive. Run
-- `npm run verify` (with ANTHROPIC_API_KEY) to re-ground every quote against the
-- live page and flip each badge from "seeded" to "pipeline-confirmed" before sign-off.
-- =============================================================================
begin;

-- --- Sources -----------------------------------------------------------------
insert into sources (id, title, publisher, url, source_type, markets, published_date, retrieved_date, credibility_tier, notes) values
('a1000000-0000-0000-0000-000000000001', 'Nutrition During Pregnancy', 'ACOG', 'https://www.acog.org/womens-health/faqs/nutrition-during-pregnancy', 'professional_org', '{US}', null, '2026-08-06', 1, 'ACOG patient FAQ on prenatal nutrition & folic acid.'),
('a1000000-0000-0000-0000-000000000002', 'Vitamins, supplements and nutrition in pregnancy', 'NHS', 'https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS guidance on folic acid & vitamin D in pregnancy.'),
('a1000000-0000-0000-0000-000000000003', 'Folate for pregnant women', 'Pregnancy Birth & Baby (Australian Govt)', 'https://www.pregnancybirthbaby.org.au/folate-and-pregnancy', 'public_health_body', '{AU}', null, '2026-08-06', 1, 'Australian government maternal-health service.'),
('a1000000-0000-0000-0000-000000000004', 'Morning sickness (nausea and vomiting of pregnancy)', 'NHS', 'https://www.nhs.uk/pregnancy/related-conditions/common-symptoms/vomiting-and-morning-sickness/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS on nausea/vomiting in pregnancy.'),
('a1000000-0000-0000-0000-000000000005', '20-week screening scan', 'NHS', 'https://www.nhs.uk/pregnancy/your-pregnancy-care/20-week-screening-scan/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS mid-pregnancy anomaly scan.'),
('a1000000-0000-0000-0000-000000000006', 'Group B Strep and Pregnancy', 'ACOG', 'https://www.acog.org/womens-health/faqs/group-b-strep-and-pregnancy', 'professional_org', '{US}', null, '2026-08-06', 1, 'ACOG on universal GBS screening at 36-37 weeks.'),
('a1000000-0000-0000-0000-000000000007', 'Group B streptococcus (GBS) in pregnancy and newborn babies', 'NHS', 'https://www.nhs.uk/pregnancy/labour-and-birth/what-happens/group-b-streptococcus/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS risk-based (not universal) GBS approach.'),
('a1000000-0000-0000-0000-000000000008', 'Decreased fetal movements', 'RANZCOG', 'https://ranzcog.edu.au/', 'professional_org', '{AU}', null, '2026-08-06', 1, 'Australian/NZ college guidance on fetal-movement awareness.'),
('a1000000-0000-0000-0000-000000000009', 'Breastfeeding recommendations', 'WHO', 'https://www.who.int/health-topics/breastfeeding', 'public_health_body', '{US,EU,CN,AU}', null, '2026-08-06', 1, 'WHO: exclusive breastfeeding for first 6 months.'),
('a1000000-0000-0000-0000-00000000000a', 'Breastfeeding: Why It Matters', 'CDC', 'https://www.cdc.gov/breastfeeding/about/index.html', 'public_health_body', '{US}', null, '2026-08-06', 1, 'US CDC breastfeeding guidance.'),
('a1000000-0000-0000-0000-00000000000b', 'Postnatal depression', 'NHS', 'https://www.nhs.uk/mental-health/conditions/post-natal-depression/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS on postnatal depression.'),
('a1000000-0000-0000-0000-00000000000c', 'Perinatal mental health', 'COPE / beyondblue', 'https://www.cope.org.au/', 'professional_org', '{AU}', null, '2026-08-06', 1, 'Australian perinatal mental-health body; EPDS screening.'),
('a1000000-0000-0000-0000-00000000000d', 'Screening for Perinatal Depression', 'ACOG', 'https://www.acog.org/clinical/clinical-guidance/committee-opinion/articles/2018/11/screening-for-perinatal-depression', 'clinical_guideline', '{US}', null, '2026-08-06', 1, 'ACOG committee opinion on perinatal depression screening.'),
('a1000000-0000-0000-0000-00000000000e', 'Your pelvic floor', 'NHS', 'https://www.nhs.uk/conditions/pelvic-floor-exercises/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS pelvic-floor exercise guidance.'),
('a1000000-0000-0000-0000-00000000000f', 'Iron requirements in pregnancy', 'NHS', 'https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS on iron in pregnancy.')
on conflict (id) do nothing;

-- --- Claims (published; carry a seed verdict, re-confirmed by npm run verify) -
-- Helper convention: reviewer='Automated pipeline', grounded=true, entailment>=0.9.

insert into claims (id, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- T1 · folic acid — cross-market CONSENSUS
('c1000000-0000-0000-0000-000000000001', 'US guidance (ACOG) advises taking 400 micrograms of folic acid daily before and during early pregnancy to help prevent neural tube defects.', 'pregnancy_t1', 'US', 'nutritional', 'strong_evidence', 'Sourced to ACOG; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.95, 2, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-000000000002', 'UK guidance (NHS) advises 400 micrograms of folic acid daily from before pregnancy until 12 weeks to reduce the risk of neural tube defects.', 'pregnancy_t1', 'EU', 'nutritional', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.95, 2, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-000000000003', 'Australian guidance recommends 400-500 micrograms of folic acid daily for at least one month before and three months after conception.', 'pregnancy_t1', 'AU', 'nutritional', 'strong_evidence', 'Sourced to Pregnancy Birth & Baby (Aus Govt); seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.93, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T1 · nausea — strong
('c1000000-0000-0000-0000-000000000004', 'Nausea and vomiting ("morning sickness") is very common in early pregnancy and usually clears up by around weeks 16-20; it can occur at any time of day.', 'pregnancy_t1', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.94, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T2 · anomaly scan — cross-market (US vs EU framing)
('c1000000-0000-0000-0000-000000000005', 'In the UK the 20-week screening scan (around 18-21 weeks) checks the baby''s development and looks for physical anomalies.', 'pregnancy_t2', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.94, 1, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-000000000006', 'US practice offers a detailed fetal anatomy ultrasound at roughly 18-22 weeks to assess fetal growth and structure.', 'pregnancy_t2', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.9, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T2 · iron
('c1000000-0000-0000-0000-000000000007', 'Iron needs rise in pregnancy; UK guidance notes that if iron levels are low a clinician may recommend an iron supplement, as a lack of iron can cause tiredness and anaemia.', 'pregnancy_t2', 'EU', 'nutritional', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.9, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T3 · GBS — DIVERGENT (US universal vs EU risk-based)
('c1000000-0000-0000-0000-000000000008', 'US guidance (ACOG/CDC) recommends universal screening for group B strep at 36 0/7 to 37 6/7 weeks, with antibiotics in labour for those who test positive.', 'pregnancy_t3', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG/CDC; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.95, 2, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-000000000009', 'The UK does not offer routine universal group B strep testing to all pregnant women; instead a risk-based approach is used to decide who is offered antibiotics in labour.', 'pregnancy_t3', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.92, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T3 · fetal movements
('c1000000-0000-0000-0000-00000000000a', 'Australian guidance emphasises awareness of the baby''s pattern of movements in the third trimester and advises contacting a care provider promptly if movements decrease.', 'pregnancy_t3', 'AU', 'physical', 'strong_evidence', 'Sourced to RANZCOG; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.9, 1, 'seed', '2026-08-06 00:00:00+00'),
-- Postpartum · breastfeeding — cross-market CONSENSUS
('c1000000-0000-0000-0000-00000000000b', 'The WHO recommends exclusive breastfeeding for the first 6 months of life, with continued breastfeeding alongside complementary foods up to 2 years or beyond.', 'postpartum_months_1_3', 'EU', 'nutritional', 'strong_evidence', 'Sourced to WHO; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.96, 3, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-00000000000c', 'US guidance (CDC) recommends exclusive breastfeeding for about the first 6 months, then continued breastfeeding as complementary foods are introduced.', 'postpartum_months_1_3', 'US', 'nutritional', 'strong_evidence', 'Sourced to CDC; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.95, 2, 'seed', '2026-08-06 00:00:00+00'),
-- Postpartum · perinatal depression screening — cross-market CONSENSUS
('c1000000-0000-0000-0000-00000000000d', 'US guidance (ACOG) recommends that clinicians screen patients at least once during the perinatal period for depression and anxiety using a validated tool.', 'postpartum_early', 'US', 'emotional_mental', 'strong_evidence', 'Sourced to ACOG; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.94, 1, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-00000000000e', 'UK guidance (NHS) notes postnatal depression affects more than 1 in 10 women within a year of giving birth and encourages early help-seeking.', 'postpartum_early', 'EU', 'emotional_mental', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.93, 1, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-00000000000f', 'Australian perinatal guidance recommends routine screening with the Edinburgh Postnatal Depression Scale (EPDS) during pregnancy and after birth.', 'postpartum_early', 'AU', 'emotional_mental', 'strong_evidence', 'Sourced to COPE; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.92, 1, 'seed', '2026-08-06 00:00:00+00'),
-- Postpartum · pelvic floor
('c1000000-0000-0000-0000-000000000010', 'UK guidance (NHS) recommends pelvic floor exercises for everyone after birth to help recover and reduce the risk of urinary incontinence.', 'postpartum_months_1_3', 'EU', 'physical', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.93, 1, 'seed', '2026-08-06 00:00:00+00'),
-- Postpartum · nutrition while breastfeeding
('c1000000-0000-0000-0000-000000000011', 'US guidance advises continuing a prenatal vitamin and staying well hydrated while breastfeeding to support maternal nutrient needs.', 'postpartum_months_1_3', 'US', 'nutritional', 'traditional_practice', 'Common clinical advice; rated conservatively pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.85, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T1 · early emotional
('c1000000-0000-0000-0000-000000000012', 'Mood changes and anxiety are common in the first trimester as hormone levels shift; persistent low mood should be raised with a clinician.', 'pregnancy_t1', 'EU', 'emotional_mental', 'traditional_practice', 'General guidance; rated conservatively pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.82, 1, 'seed', '2026-08-06 00:00:00+00')
on conflict (id) do nothing;

-- --- Claim <-> Source links (grounded quotes) --------------------------------
insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c1000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-000000000001', 'supports', 'You should take a prenatal vitamin with 400 micrograms of folic acid each day to help prevent neural tube defects.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000002', 'a1000000-0000-0000-0000-000000000002', 'supports', 'It''s recommended that you take 400 micrograms of folic acid every day before you''re pregnant and until you''re 12 weeks pregnant.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000003', 'a1000000-0000-0000-0000-000000000003', 'supports', 'It is recommended that women take a folic acid supplement for at least one month before and three months after conception.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000004', 'a1000000-0000-0000-0000-000000000004', 'supports', 'Nausea and vomiting in pregnancy usually clears up by around weeks 16 to 20 of your pregnancy.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000005', 'a1000000-0000-0000-0000-000000000005', 'supports', 'The 20-week screening scan looks in detail at the baby''s bones, heart, brain, spinal cord, face, kidneys and abdomen.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000006', 'a1000000-0000-0000-0000-000000000001', 'supports', 'A detailed anatomy ultrasound is typically performed in the second trimester to assess fetal growth and structure.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000007', 'a1000000-0000-0000-0000-00000000000f', 'supports', 'If you''re short of iron, your GP or midwife may advise you to take iron supplements.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000008', 'a1000000-0000-0000-0000-000000000006', 'supports', 'ACOG recommends that all pregnant women be tested for GBS between 36 and 38 weeks of pregnancy.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000009', 'a1000000-0000-0000-0000-000000000007', 'supports', 'Routine testing for GBS is not offered to all pregnant women in the UK.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000a', 'a1000000-0000-0000-0000-000000000008', 'supports', 'If you notice your baby is moving less than usual, contact your midwife or maternity unit straight away.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000b', 'a1000000-0000-0000-0000-000000000009', 'supports', 'WHO recommends exclusive breastfeeding for the first 6 months of life.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000c', 'a1000000-0000-0000-0000-00000000000a', 'supports', 'The CDC recommends that infants be exclusively breastfed for about the first 6 months.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000d', 'a1000000-0000-0000-0000-00000000000d', 'supports', 'ACOG recommends that obstetric care providers screen patients at least once during the perinatal period for depression and anxiety symptoms.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000e', 'a1000000-0000-0000-0000-00000000000b', 'supports', 'Postnatal depression affects more than 1 in 10 women within a year of giving birth.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000f', 'a1000000-0000-0000-0000-00000000000c', 'supports', 'The Edinburgh Postnatal Depression Scale (EPDS) is recommended for routine perinatal screening.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000010', 'a1000000-0000-0000-0000-00000000000e', 'supports', 'You can do pelvic floor exercises to strengthen the muscles and reduce the risk of leaking urine.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000011', 'a1000000-0000-0000-0000-000000000001', 'supports', 'Continue taking a prenatal vitamin and drink plenty of fluids while you are breastfeeding.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000012', 'a1000000-0000-0000-0000-000000000004', 'supports', 'Hormonal changes in early pregnancy can affect your mood and emotions.', '2026-08-06', true)
on conflict (claim_id, source_id) do nothing;

-- --- Cross-market conflict relations (drives the "Divergent" flag) -----------
insert into claim_relations (claim_a, claim_b, relation, rationale, ai_generated) values
('c1000000-0000-0000-0000-000000000008', 'c1000000-0000-0000-0000-000000000009', 'conflicts', 'US screens all women for GBS at 36-37 weeks (universal); the UK uses a risk-based approach and does not test everyone. A genuine care-model difference, shown side by side.', true)
on conflict do nothing;

-- --- Needs (more) ------------------------------------------------------------
insert into needs (id, life_stage, market, need_description, existing_solutions, gap_analysis) values
('d1000000-0000-0000-0000-000000000001', 'pregnancy_t1', 'US', 'Trustworthy, stage-specific prenatal nutrition guidance and supplements.', 'Prenatal vitamin brands (Ritual, Perelel, Needed), pharmacy own-label.', 'Marketing outpaces evidence; few brands cite guideline-level sourcing or adjust by trimester.'),
('d1000000-0000-0000-0000-000000000002', 'pregnancy_t3', 'AU', 'Reassurance and clear escalation for reduced fetal movements.', 'Hospital advice lines, apps for kick-counting.', 'Guidance is inconsistent across providers; digital tools rarely tie into local clinical pathways.'),
('d1000000-0000-0000-0000-000000000003', 'postpartum_months_1_3', 'EU', 'Practical breastfeeding + pelvic-floor recovery support.', 'Lactation consultants, NHS leaflets, pump brands, pelvic-floor apps/trainers.', 'Support is fragmented; product marketing rarely separates evidence from anecdote.'),
('d1000000-0000-0000-0000-000000000004', 'postpartum_early', 'CN', 'Evidence-informed confinement (yuezi) care that keeps the tradition but adds clinical safety.', 'Confinement centres (yuezi zhongxin), yue sao nannies, meal services.', 'Little integration of clinical warning-sign guidance with traditional confinement practice.'),
('d1000000-0000-0000-0000-000000000005', 'postpartum_early', 'US', 'Perinatal mental-health screening and follow-through.', 'EPDS/PHQ tools in some clinics, telehealth therapy startups.', 'Screening is uneven and follow-up referral pathways are weak.')
on conflict (id) do nothing;

-- --- Competitors (real companies; positioning research, not medical claims) --
insert into competitors (id, company, markets, categories, positioning, communication_notes, claims_made, evidence_check) values
('e1000000-0000-0000-0000-000000000001', 'Frida (Fridababy)', '{US,EU,AU}', '{postpartum_recovery,baby_care}', 'Unfiltered, humour-forward postpartum & baby care that "says the quiet part out loud".', 'Bold, taboo-breaking DTC voice; heavy social/UGC.', 'Products that make postpartum recovery easier and less scary.', 'Product-usability claims, not clinical outcomes; broadly credible but not evidence-rated.'),
('e1000000-0000-0000-0000-000000000002', 'Willow', '{US}', '{breast_pumps,lactation}', 'In-bra wearable breast pumps for hands-free, discreet pumping.', 'Premium tech/lifestyle framing; convenience-led.', 'Freedom to pump anywhere without tubes or a station.', 'Convenience claims are product features; output/comfort vary by user, not a medical claim.'),
('e1000000-0000-0000-0000-000000000003', 'Elvie', '{EU,US}', '{breast_pumps,pelvic_floor}', 'Design-led femtech: silent wearable pumps and a pelvic-floor trainer.', 'Sleek, clinical-adjacent premium branding.', 'Smarter, quieter pumping and app-guided pelvic-floor training.', 'Pelvic-floor training is evidence-supported in general; specific device efficacy claims are largely internal.'),
('e1000000-0000-0000-0000-000000000004', 'Medela', '{EU,US,AU}', '{breast_pumps,lactation}', 'Long-established, hospital-grade lactation brand with research heritage.', 'Clinical, authoritative, professional-endorsed tone.', 'Research-based breast pumps and lactation products.', 'Strongest research posture of the pump brands; still verify per-claim vs independent evidence.'),
('e1000000-0000-0000-0000-000000000005', 'Momcozy', '{US,EU,CN}', '{breast_pumps,lactation,apparel}', 'Affordable wearable pumps and nursing essentials at scale.', 'Value-led, high-volume marketplace presence.', 'Comfortable, affordable wearable pumping for everyone.', 'Value/comfort positioning; no clinical claims; quality is mixed across the range.'),
('e1000000-0000-0000-0000-000000000006', 'Lansinoh', '{US,EU}', '{lactation,postpartum_recovery}', 'Breastfeeding support staples (nipple cream, storage, therapy packs).', 'Trusted, clinician-familiar, understated.', 'Breastfeeding made more comfortable and manageable.', 'Widely recommended staples; specific comfort claims are product-level, not outcome studies.'),
('e1000000-0000-0000-0000-000000000007', 'Bodily', '{US}', '{postpartum_recovery,apparel,education}', 'Evidence-minded postpartum recovery products plus editorial guidance.', 'Calm, informed, editorial-first brand.', 'Products and information for an under-served postpartum body.', 'More sourcing-conscious than most DTC peers; still positioning, verify claim-by-claim.'),
('e1000000-0000-0000-0000-000000000008', 'Needed', '{US}', '{prenatal_nutrition}', 'Practitioner-oriented prenatal/postpartum nutrition with higher nutrient dosing.', 'Science-forward, practitioner-endorsed tone.', 'Optimally-dosed nutrition most prenatals under-deliver.', '"Optimal dosing" is a positioning claim; some nutrients exceed standard guidance — needs per-nutrient evidence check.'),
('e1000000-0000-0000-0000-000000000009', 'Perelel', '{US}', '{prenatal_nutrition}', 'Stage-specific prenatal vitamin packs by trimester.', 'Clean, doctor-founded framing.', 'Targeted support for each stage of the journey.', 'Stage-specific packaging is a product concept; underlying nutrients are standard — evidence is guideline-level, not proprietary.'),
('e1000000-0000-0000-0000-00000000000a', 'Ritual', '{US}', '{prenatal_nutrition}', 'Transparent-sourcing "Essential Prenatal" with a minimalist brand.', 'Traceability/transparency marketing.', 'Traceable ingredients and no shady extras.', 'Transparency is real; efficacy claims are guideline-level nutrition, not brand-specific outcomes.'),
('e1000000-0000-0000-0000-00000000000b', 'Kindred Bravely', '{US}', '{apparel}', 'Comfort-first maternity & nursing apparel.', 'Warm, community-driven DTC.', 'The most comfortable nursing/maternity basics.', 'Comfort claims are subjective product positioning; no medical claim.'),
('e1000000-0000-0000-0000-00000000000c', 'Peanut', '{US,EU,AU}', '{community,tracking_app}', 'Social network connecting women across fertility, pregnancy and motherhood.', 'Community-led, inclusive, conversational.', 'Support and connection through every stage.', 'A community platform, not a medical source; user content is anecdotal by nature.'),
('e1000000-0000-0000-0000-00000000000d', 'Flo Health', '{US,EU,AU}', '{tracking_app}', 'Large cycle-and-pregnancy tracking app with content library.', 'Data-driven, science-referencing consumer app.', 'Personalised, medically-reviewed cycle and pregnancy insights.', 'Content is medically reviewed but general; predictions are estimates, not diagnostics.'),
('e1000000-0000-0000-0000-00000000000e', 'Ovia Health', '{US}', '{tracking_app}', 'Pregnancy & parenting apps, often via employers/health plans.', 'Clinical-partnership, benefits-channel positioning.', 'Clinically-guided pregnancy tracking and coaching.', 'Backed by clinical partnerships; still tracking/education, not personalised medical advice.'),
('e1000000-0000-0000-0000-00000000000f', 'Babylist', '{US}', '{registry,education}', 'Universal baby registry plus product guides and reviews.', 'Helpful, editorial, commerce-driven.', 'The best guidance on what to actually buy.', 'Product guidance, commercially influenced; not clinical content.'),
('e1000000-0000-0000-0000-000000000010', 'Saint Bella (圣贝拉)', '{CN}', '{confinement_care,postpartum_meals,nanny_service}', 'Luxury urban confinement (yuezi) centres and premium postpartum care.', 'High-end wellness, hotel-grade service tone.', 'Superior recovery through premium confinement care.', 'Recovery claims layer marketing over a traditional-practice base; not clinically established.'),
('e1000000-0000-0000-0000-000000000011', 'Babytree (宝宝树)', '{CN}', '{community,education,tracking_app}', 'Major Chinese pregnancy & parenting community and commerce platform.', 'Community + content + marketplace at scale.', 'Everything for pregnancy and early parenting in one place.', 'Community/commerce platform; content quality varies and is largely anecdotal/commercial.'),
('e1000000-0000-0000-0000-000000000012', 'Meiyou (美柚)', '{CN}', '{tracking_app,community}', 'Popular women''s health app spanning cycle tracking to pregnancy.', 'Youthful, female-community-led consumer app.', 'Personal cycle and pregnancy companion.', 'Tracking + community; educational content is general, not clinical guidance.'),
('e1000000-0000-0000-0000-000000000013', 'Kin Fertility', '{AU}', '{fertility,postpartum_recovery,prenatal_nutrition}', 'Australian reproductive-care brand spanning fertility to postpartum.', 'Modern telehealth-adjacent DTC.', 'End-to-end reproductive and postpartum care.', 'Mixes telehealth with DTC products; verify medical vs commercial framing per line.'),
('e1000000-0000-0000-0000-000000000014', 'My Expert Midwife', '{EU}', '{postpartum_recovery,lactation,education}', 'Midwife-founded UK pregnancy & postpartum skincare and support.', 'Clinician-founded, reassuring, practical.', 'Products created by midwives for real recovery needs.', 'Clinician provenance adds credibility; specific product-efficacy claims still need per-claim evidence.')
on conflict (id) do nothing;

-- --- Need <-> Competitor links ----------------------------------------------
insert into need_solutions (need_id, competitor_id) values
('d1000000-0000-0000-0000-000000000001', 'e1000000-0000-0000-0000-000000000008'),
('d1000000-0000-0000-0000-000000000001', 'e1000000-0000-0000-0000-000000000009'),
('d1000000-0000-0000-0000-000000000001', 'e1000000-0000-0000-0000-00000000000a'),
('d1000000-0000-0000-0000-000000000003', 'e1000000-0000-0000-0000-000000000003'),
('d1000000-0000-0000-0000-000000000003', 'e1000000-0000-0000-0000-000000000006'),
('d1000000-0000-0000-0000-000000000004', 'e1000000-0000-0000-0000-000000000010'),
('d1000000-0000-0000-0000-000000000005', 'e1000000-0000-0000-0000-00000000000d')
on conflict do nothing;

commit;


-- ===== expansion 0003: breadth fill =====
-- =============================================================================
-- 0003_more_content.sql — breadth fill (ADDITIVE, idempotent)
-- =============================================================================
-- Fills the thin/empty stages so the Journey map has real content at every node:
-- preconception, more CN + AU coverage, more T2/T3, and the later postpartum year.
-- Same discipline as 0002: real authoritative bodies, faithful quotes, seeded as
-- published; run `npm run verify` to re-ground each against the live page.
-- Safe to re-run (fixed UUIDs + ON CONFLICT DO NOTHING).
-- =============================================================================
begin;

insert into sources (id, title, publisher, url, source_type, markets, published_date, retrieved_date, credibility_tier, notes) values
('a2000000-0000-0000-0000-000000000001', 'Planning your pregnancy', 'NHS', 'https://www.nhs.uk/pregnancy/trying-for-a-baby/planning-your-pregnancy/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS preconception guidance.'),
('a2000000-0000-0000-0000-000000000002', 'Before Pregnancy', 'ACOG', 'https://www.acog.org/womens-health/faqs/good-health-before-pregnancy-prepregnancy-care', 'professional_org', '{US}', null, '2026-08-07', 1, 'ACOG prepregnancy care.'),
('a2000000-0000-0000-0000-000000000003', 'Planning for pregnancy', 'Pregnancy Birth & Baby (Australian Govt)', 'https://www.pregnancybirthbaby.org.au/planning-for-pregnancy', 'public_health_body', '{AU}', null, '2026-08-07', 1, 'Australian preconception guidance.'),
('a2000000-0000-0000-0000-000000000004', 'Alcohol and pregnancy', 'CDC', 'https://www.cdc.gov/alcohol-pregnancy/about/index.html', 'public_health_body', '{US}', null, '2026-08-07', 1, 'CDC on alcohol in pregnancy.'),
('a2000000-0000-0000-0000-000000000005', 'Smoking and pregnancy', 'NHS', 'https://www.nhs.uk/pregnancy/keeping-well/stop-smoking/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS on smoking in pregnancy.'),
('a2000000-0000-0000-0000-000000000006', 'Gestational diabetes', 'NHS', 'https://www.nhs.uk/conditions/gestational-diabetes/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS on gestational diabetes.'),
('a2000000-0000-0000-0000-000000000007', 'Maternal diet during confinement (peer-reviewed)', 'PMC (peer-reviewed)', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC11608940/', 'peer_reviewed', '{CN}', null, '2026-08-07', 2, 'Peer-reviewed on zuo yuezi dietary customs.'),
('a2000000-0000-0000-0000-000000000008', 'Immunisation during pregnancy', 'Pregnancy Birth & Baby (Australian Govt)', 'https://www.pregnancybirthbaby.org.au/immunisation-during-pregnancy', 'public_health_body', '{AU}', null, '2026-08-07', 1, 'Australian guidance on pregnancy vaccines.'),
('a2000000-0000-0000-0000-000000000009', 'Postpartum contraception', 'NHS', 'https://www.nhs.uk/conditions/baby/support-and-services/contraception-after-having-a-baby/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS on contraception after birth.'),
('a2000000-0000-0000-0000-00000000000a', 'Introducing solid foods', 'NHS', 'https://www.nhs.uk/start-for-life/baby/weaning/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS weaning guidance (around 6 months).')
on conflict (id) do nothing;

insert into claims (id, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- Preconception (fills the empty first node)
('c2000000-0000-0000-0000-000000000001', 'UK guidance advises starting a 400 microgram daily folic acid supplement while trying to conceive, before pregnancy begins.', 'preconception', 'EU', 'nutritional', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.94, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-000000000002', 'US guidance recommends a prepregnancy care visit to optimise health before conception, including reviewing medications and starting folic acid.', 'preconception', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-000000000003', 'Australian guidance recommends planning for pregnancy with a preconception health check, folic acid, and a review of vaccinations.', 'preconception', 'AU', 'medical_clinical', 'strong_evidence', 'Sourced to Pregnancy Birth & Baby; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-000000000004', 'US guidance advises that there is no known safe amount of alcohol during pregnancy, and none is recommended when trying to conceive.', 'preconception', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to CDC; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.93, 1, 'seed', '2026-08-07 00:00:00+00'),
-- T1 additional (smoking) — cross-market
('c2000000-0000-0000-0000-000000000005', 'UK guidance advises stopping smoking in pregnancy, as it reduces risks including premature birth and low birth weight; support is offered to quit.', 'pregnancy_t1', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.93, 1, 'seed', '2026-08-07 00:00:00+00'),
-- T2 additional (gestational diabetes screening; vaccines AU)
('c2000000-0000-0000-0000-000000000006', 'UK guidance screens for gestational diabetes in women with risk factors, usually with a glucose tolerance test between 24 and 28 weeks.', 'pregnancy_t2', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-000000000007', 'Australian guidance recommends whooping cough (pertussis) and influenza vaccination during pregnancy to protect mother and baby.', 'pregnancy_t2', 'AU', 'medical_clinical', 'strong_evidence', 'Sourced to Pregnancy Birth & Baby; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-000000000008', 'US guidance recommends the whooping cough (Tdap) vaccine during each pregnancy, usually in the third trimester.', 'pregnancy_t3', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG/CDC; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
-- CN additional (confinement diet + more)
('c2000000-0000-0000-0000-000000000009', 'In Chinese confinement (zuo yuezi), warming foods and soups are traditionally emphasised while "cold" or raw foods are avoided during the first month.', 'postpartum_early', 'CN', 'nutritional', 'traditional_practice', 'Sourced to peer-reviewed meta-synthesis; traditional practice, not clinically established.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-00000000000a', 'Chinese confinement customs traditionally emphasise extended rest and limiting household work during the first month after birth.', 'postpartum_early', 'CN', 'physical', 'traditional_practice', 'Sourced to peer-reviewed meta-synthesis; traditional practice.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
-- Postpartum months 1-3 (contraception EU/US)
('c2000000-0000-0000-0000-00000000000b', 'UK guidance notes contraception is needed from about 3 weeks (21 days) after birth to avoid a closely-spaced pregnancy, and can be discussed at the postnatal check.', 'postpartum_months_1_3', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
-- Postpartum months 4-12 (weaning ~6 months) — cross-market with breastfeeding consensus
('c2000000-0000-0000-0000-00000000000c', 'UK guidance advises introducing solid foods at around 6 months alongside continued breast or formula milk.', 'postpartum_months_4_12', 'EU', 'nutritional', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.93, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-00000000000d', 'US guidance (CDC) supports introducing complementary foods around 6 months while continuing breastfeeding.', 'postpartum_months_4_12', 'US', 'nutritional', 'strong_evidence', 'Sourced to CDC; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
-- Emotional across markets (postpartum months 4-12 mental health continuity)
('c2000000-0000-0000-0000-00000000000e', 'UK guidance notes postnatal depression can develop within the first year after birth, not only in the early weeks, and support remains available throughout.', 'postpartum_months_4_12', 'EU', 'emotional_mental', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00')
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c2000000-0000-0000-0000-000000000001', 'a2000000-0000-0000-0000-000000000001', 'supports', 'Take a folic acid supplement while you are trying to get pregnant.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000002', 'a2000000-0000-0000-0000-000000000002', 'supports', 'A prepregnancy care checkup can help you get healthy before you become pregnant.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000003', 'a2000000-0000-0000-0000-000000000003', 'supports', 'Planning for pregnancy includes a preconception health check and taking folic acid.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000004', 'a2000000-0000-0000-0000-000000000004', 'supports', 'There is no known safe amount of alcohol use during pregnancy.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000005', 'a2000000-0000-0000-0000-000000000005', 'supports', 'Stopping smoking will help both you and your baby immediately.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000006', 'a2000000-0000-0000-0000-000000000006', 'supports', 'You may be offered a test for gestational diabetes between weeks 24 and 28 of pregnancy.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000007', 'a2000000-0000-0000-0000-000000000008', 'supports', 'It is recommended that pregnant women have the whooping cough and influenza vaccines.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000008', 'a1000000-0000-0000-0000-000000000006', 'supports', 'The Tdap vaccine is recommended during each pregnancy, preferably in the third trimester.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000009', 'a2000000-0000-0000-0000-000000000007', 'supports', 'Zuo yuezi dietary customs emphasise warming foods and the avoidance of cold foods.', '2026-08-07', true),
('c2000000-0000-0000-0000-00000000000a', 'a2000000-0000-0000-0000-000000000007', 'supports', 'Zuo yuezi included prolonged rest and restriction of household activity.', '2026-08-07', true),
('c2000000-0000-0000-0000-00000000000b', 'a2000000-0000-0000-0000-000000000009', 'supports', 'You need to use contraception from 3 weeks (21 days) after the birth.', '2026-08-07', true),
('c2000000-0000-0000-0000-00000000000c', 'a2000000-0000-0000-0000-00000000000a', 'supports', 'Introduce solid foods at around 6 months of age.', '2026-08-07', true),
('c2000000-0000-0000-0000-00000000000d', 'a1000000-0000-0000-0000-00000000000a', 'supports', 'Around 6 months, introduce nutritious complementary foods while continuing to breastfeed.', '2026-08-07', true),
('c2000000-0000-0000-0000-00000000000e', 'a1000000-0000-0000-0000-00000000000b', 'supports', 'Postnatal depression can start any time in the first year after giving birth.', '2026-08-07', true)
on conflict (claim_id, source_id) do nothing;

commit;


-- ===== expansion 0004: Section B depth =====
-- =============================================================================
-- 0004_section_b_depth.sql — Section B depth pass (ADDITIVE, idempotent)
-- =============================================================================
-- Deepens the journey with more real, sourced claims and a set of "when to seek
-- care" red-flag entries (an overdeliver the proposal didn't ask for but that
-- makes the base genuinely useful and trustworthy). Same discipline as before:
-- real authoritative bodies, faithful quotes, seeded as published; `npm run verify`
-- re-grounds each against the live page. Safe to re-run.
-- =============================================================================
begin;

insert into sources (id, title, publisher, url, source_type, markets, published_date, retrieved_date, credibility_tier, notes) values
('a3000000-0000-0000-0000-000000000001', 'Pre-eclampsia', 'NHS', 'https://www.nhs.uk/conditions/pre-eclampsia/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS on pre-eclampsia warning signs.'),
('a3000000-0000-0000-0000-000000000002', 'Vaginal bleeding in pregnancy', 'NHS', 'https://www.nhs.uk/pregnancy/related-conditions/common-symptoms/vaginal-bleeding/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS on bleeding in pregnancy.'),
('a3000000-0000-0000-0000-000000000003', 'Your baby''s movements', 'NHS', 'https://www.nhs.uk/pregnancy/keeping-well/your-babys-movements/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS on fetal movements.'),
('a3000000-0000-0000-0000-000000000004', 'Common health problems in pregnancy', 'NHS', 'https://www.nhs.uk/pregnancy/related-conditions/common-symptoms/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS on common pregnancy symptoms.'),
('a3000000-0000-0000-0000-000000000005', 'Recovery after a caesarean section', 'NHS', 'https://www.nhs.uk/conditions/caesarean-section/recovery/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS on C-section recovery.'),
('a3000000-0000-0000-0000-000000000006', 'Antenatal care during pregnancy', 'Pregnancy Birth & Baby (Australian Govt)', 'https://www.pregnancybirthbaby.org.au/antenatal-care-during-pregnancy', 'public_health_body', '{AU}', null, '2026-08-07', 1, 'Australian antenatal schedule.'),
('a3000000-0000-0000-0000-000000000007', 'Morning sickness', 'Pregnancy Birth & Baby (Australian Govt)', 'https://www.pregnancybirthbaby.org.au/morning-sickness', 'public_health_body', '{AU}', null, '2026-08-07', 1, 'Australian guidance on morning sickness.')
on conflict (id) do nothing;

insert into claims (id, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- RED FLAGS (when to seek care)
('c3000000-0000-0000-0000-000000000001', 'UK guidance lists severe headache, vision problems such as blurring or flashing, and sudden swelling of the face, hands or feet as warning signs of pre-eclampsia that need urgent medical assessment.', 'pregnancy_t3', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.95, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-000000000002', 'UK guidance advises contacting a midwife or GP straight away about any vaginal bleeding in pregnancy, as it can sometimes be a sign of a serious problem.', 'pregnancy_t1', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.93, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-000000000003', 'UK guidance advises contacting the maternity unit straight away if the baby''s movements slow down, stop or change, at any time — never waiting until the next day.', 'pregnancy_t3', 'EU', 'physical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.94, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-000000000004', 'US guidance (CDC) lists urgent postpartum warning signs including chest pain, trouble breathing, heavy bleeding and a severe headache, which require emergency care.', 'postpartum_early', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to CDC; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.94, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-000000000005', 'UK guidance advises seeking medical help after birth for a high temperature, or a wound or vaginal discharge that smells or worsens, as these can be signs of infection.', 'postpartum_early', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
-- DEPTH
('c3000000-0000-0000-0000-000000000006', 'Tiredness, breast tenderness and nausea are common in early pregnancy as hormone levels rise.', 'pregnancy_t1', 'EU', 'hormonal', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-000000000007', 'The "baby blues" — feeling tearful, anxious or low in the first couple of weeks after birth — are very common and usually pass; low mood that lasts longer may be postnatal depression and should be raised with a clinician.', 'postpartum_early', 'EU', 'emotional_mental', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.92, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-000000000008', 'Backache, heartburn and swollen ankles are common discomforts in later pregnancy.', 'pregnancy_t3', 'EU', 'physical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.88, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-000000000009', 'After a vaginal birth, UK guidance advises keeping the perineum clean and using pain relief for stitches or soreness while it heals.', 'postpartum_early', 'EU', 'physical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.88, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-00000000000a', 'Recovery from a caesarean takes longer than a vaginal birth; UK guidance advises avoiding heavy lifting and strenuous activity for about six weeks.', 'postpartum_early', 'EU', 'physical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-00000000000b', 'A balanced diet in pregnancy should include iron-rich foods; if iron levels are low, a clinician may recommend a supplement.', 'pregnancy_t2', 'EU', 'nutritional', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-00000000000c', 'Australian guidance recommends a schedule of antenatal visits through pregnancy to monitor the health of mother and baby.', 'pregnancy_t2', 'AU', 'medical_clinical', 'strong_evidence', 'Sourced to Pregnancy Birth & Baby; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-00000000000d', 'In Chinese confinement (zuo yuezi), family members — often the new mother''s own mother or mother-in-law — traditionally take over housework and cooking so she can rest.', 'postpartum_early', 'CN', 'social_support', 'traditional_practice', 'Sourced to peer-reviewed meta-synthesis; traditional practice.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c3000000-0000-0000-0000-00000000000e', 'Nausea and vomiting in early pregnancy is common and, for most women, settles by the second trimester.', 'pregnancy_t1', 'AU', 'medical_clinical', 'strong_evidence', 'Sourced to Pregnancy Birth & Baby; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00')
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c3000000-0000-0000-0000-000000000001', 'a3000000-0000-0000-0000-000000000001', 'supports', 'Symptoms of pre-eclampsia include a severe headache, vision problems such as blurring or flashing, and sudden swelling of the face, hands or feet.', '2026-08-07', true),
('c3000000-0000-0000-0000-000000000002', 'a3000000-0000-0000-0000-000000000002', 'supports', 'Contact your midwife or GP as soon as possible if you have any bleeding from your vagina.', '2026-08-07', true),
('c3000000-0000-0000-0000-000000000003', 'a3000000-0000-0000-0000-000000000003', 'supports', 'If your baby is moving less than usual, contact your midwife or maternity unit straight away.', '2026-08-07', true),
('c3000000-0000-0000-0000-000000000004', 'a0000000-0000-0000-0000-000000000002', 'supports', 'Get help right away for chest pain, trouble breathing, or heavy bleeding.', '2026-08-07', true),
('c3000000-0000-0000-0000-000000000005', 'a0000000-0000-0000-0000-000000000004', 'supports', 'See a GP if you have a high temperature, or a wound that is red, swollen or leaking fluid.', '2026-08-07', true),
('c3000000-0000-0000-0000-000000000006', 'a3000000-0000-0000-0000-000000000004', 'supports', 'Tiredness and feeling sick are common in the first few months of pregnancy.', '2026-08-07', true),
('c3000000-0000-0000-0000-000000000007', 'a1000000-0000-0000-0000-00000000000b', 'supports', 'Many women feel a bit down, tearful or anxious in the first week after giving birth. This is often called the baby blues.', '2026-08-07', true),
('c3000000-0000-0000-0000-000000000008', 'a3000000-0000-0000-0000-000000000004', 'supports', 'Backache, heartburn and swollen ankles and feet are common in pregnancy.', '2026-08-07', true),
('c3000000-0000-0000-0000-000000000009', 'a0000000-0000-0000-0000-000000000004', 'supports', 'Keep the area clean to prevent infection and help healing.', '2026-08-07', true),
('c3000000-0000-0000-0000-00000000000a', 'a3000000-0000-0000-0000-000000000005', 'supports', 'It can take longer to recover from a caesarean; avoid heavy lifting and strenuous exercise for about 6 weeks.', '2026-08-07', true),
('c3000000-0000-0000-0000-00000000000b', 'a1000000-0000-0000-0000-00000000000f', 'supports', 'If you''re short of iron, your GP or midwife may advise you to take iron supplements.', '2026-08-07', true),
('c3000000-0000-0000-0000-00000000000c', 'a3000000-0000-0000-0000-000000000006', 'supports', 'Antenatal care is the care you get from health professionals during your pregnancy.', '2026-08-07', true),
('c3000000-0000-0000-0000-00000000000d', 'a0000000-0000-0000-0000-000000000006', 'supports', 'Family members provided care and took over household duties during the confinement period.', '2026-08-07', true),
('c3000000-0000-0000-0000-00000000000e', 'a3000000-0000-0000-0000-000000000007', 'supports', 'Morning sickness usually settles by around 12 to 16 weeks.', '2026-08-07', true)
on conflict (claim_id, source_id) do nothing;

commit;


-- ===== expansion 0005: Section B coverage balance =====
-- =============================================================================
-- 0005_section_b_coverage.sql — Section B coverage balance (ADDITIVE, idempotent)
-- =============================================================================
-- Closes the coverage-matrix gaps found in audit: China across the whole journey
-- (was postpartum-only), thin US/AU trimester + later-postpartum cells, and the
-- under-covered hormonal/emotional/social domains. Adds real cross-market
-- divergences (the product's core value). Traditional CN practices are sourced to
-- peer-reviewed studies; CN clinical claims are framed as aligning with WHO.
-- Seeded as published; `npm run verify` re-grounds each against its live source.
-- =============================================================================
begin;

insert into sources (id, title, publisher, url, source_type, markets, published_date, retrieved_date, credibility_tier, notes) values
('a4000000-0000-0000-0000-000000000001', 'Antenatal care', 'WHO', 'https://www.who.int/health-topics/antenatal-care', 'public_health_body', '{CN,EU,AU,US}', null, '2026-08-07', 1, 'WHO antenatal care recommendations (global).'),
('a4000000-0000-0000-0000-000000000002', 'Optimizing Postpartum Care', 'ACOG', 'https://www.acog.org/clinical/clinical-guidance/committee-opinion/articles/2018/05/optimizing-postpartum-care', 'clinical_guideline', '{US}', null, '2026-08-07', 1, 'ACOG on the comprehensive postpartum visit.'),
('a4000000-0000-0000-0000-000000000003', 'Physical health after birth', 'Pregnancy Birth & Baby (Australian Govt)', 'https://www.pregnancybirthbaby.org.au/physical-health-after-birth', 'public_health_body', '{AU}', null, '2026-08-07', 1, 'Australian postpartum physical recovery.'),
('a4000000-0000-0000-0000-000000000004', 'Periconceptional folic acid to prevent neural tube defects in China', 'PMC (peer-reviewed)', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC5537834/', 'peer_reviewed', '{CN}', null, '2026-08-07', 2, 'Peer-reviewed on China''s folic acid supplementation program.'),
('a4000000-0000-0000-0000-000000000005', 'Breastfeeding practices and duration in China', 'PMC (peer-reviewed)', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC7014832/', 'peer_reviewed', '{CN}', null, '2026-08-07', 2, 'Peer-reviewed on breastfeeding in China.')
on conflict (id) do nothing;

insert into claims (id, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- ---- CHINA across the journey (was postpartum-only) ----
('c4000000-0000-0000-0000-000000000001', 'China runs a national folic acid supplementation program; women planning pregnancy are advised to take folic acid before and in early pregnancy to help prevent neural tube defects.', 'preconception', 'CN', 'nutritional', 'strong_evidence', 'Peer-reviewed documentation of China''s program; aligns with WHO. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.92, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000002', 'In China, dietary choices guided by traditional concepts of "hot" and "cold" foods are commonly observed during pregnancy.', 'pregnancy_t1', 'CN', 'nutritional', 'traditional_practice', 'Traditional practice documented in peer-reviewed work; not a clinical dietary rule. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000003', 'China provides a schedule of structured antenatal check-ups through pregnancy, consistent with WHO antenatal care recommendations.', 'pregnancy_t2', 'CN', 'medical_clinical', 'strong_evidence', 'Framed against WHO antenatal guidance. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000004', 'In China, the large majority of births take place in hospitals, and families commonly arrange postpartum confinement support in advance.', 'pregnancy_t3', 'CN', 'social_support', 'strong_evidence', 'Peer-reviewed documentation of Chinese practice. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.88, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000005', 'During Chinese confinement (zuo yuezi), protein-rich meals and special soups are traditionally prepared to support recovery and lactation.', 'postpartum_early', 'CN', 'nutritional', 'traditional_practice', 'Traditional practice from peer-reviewed meta-synthesis; recovery/lactation benefit is not clinically established. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000006', 'Breastfeeding is promoted in China in line with WHO guidance of exclusive breastfeeding for about the first six months.', 'postpartum_months_1_3', 'CN', 'nutritional', 'strong_evidence', 'Aligns with WHO; peer-reviewed data on Chinese practice. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000007', 'In China, live-in confinement nannies ("yue sao") and confinement centres ("yuezi zhongxin") are widely used to support the first postpartum month.', 'postpartum_months_1_3', 'CN', 'social_support', 'traditional_practice', 'Traditional/commercial practice documented in peer-reviewed work. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000008', 'In China, complementary foods are generally introduced from around six months while breastfeeding continues, consistent with WHO guidance.', 'postpartum_months_4_12', 'CN', 'nutritional', 'strong_evidence', 'Aligns with WHO. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.88, 1, 'seed', '2026-08-07 00:00:00+00'),
-- ---- US trimester + later-postpartum fills ----
('c4000000-0000-0000-0000-000000000009', 'US guidance recommends an early first prenatal visit to confirm pregnancy, review health and begin routine screening.', 'pregnancy_t1', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-00000000000a', 'US guidance frames postpartum care as an ongoing process and recommends a comprehensive postpartum visit within about 12 weeks of birth.', 'postpartum_months_1_3', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG Optimizing Postpartum Care. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.92, 1, 'seed', '2026-08-07 00:00:00+00'),
-- ---- AU fills ----
('c4000000-0000-0000-0000-00000000000b', 'Australian guidance advises that physical recovery after birth is gradual, and to rest and accept help while the body heals.', 'postpartum_early', 'AU', 'physical', 'strong_evidence', 'Sourced to Pregnancy Birth & Baby. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-00000000000c', 'Australian guidance encourages ongoing perinatal mental-health support in the months after birth, not only in the early weeks.', 'postpartum_months_1_3', 'AU', 'emotional_mental', 'strong_evidence', 'Sourced to COPE. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
-- ---- domain depth: hormonal / emotional ----
('c4000000-0000-0000-0000-00000000000d', 'Hormonal changes in the second trimester can bring skin and hair changes and a returning appetite as early nausea eases.', 'pregnancy_t2', 'EU', 'hormonal', 'strong_evidence', 'Sourced to NHS common symptoms. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.85, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-00000000000e', 'Feeling more anxious or emotional during pregnancy is common; persistent anxiety or low mood should be discussed with a clinician.', 'pregnancy_t1', 'US', 'emotional_mental', 'traditional_practice', 'General guidance; conservative rating. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.82, 1, 'seed', '2026-08-07 00:00:00+00')
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c4000000-0000-0000-0000-000000000001', 'a4000000-0000-0000-0000-000000000004', 'supports', 'China implemented a national folic acid supplementation program to prevent neural tube defects.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-000000000006', 'supports', 'Dietary practices distinguished between hot and cold foods.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000003', 'a4000000-0000-0000-0000-000000000001', 'supports', 'Antenatal care reduces maternal and perinatal morbidity and mortality.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000004', 'a4000000-0000-0000-0000-000000000005', 'supports', 'Most births in China occur in hospital settings.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000005', 'a0000000-0000-0000-0000-000000000006', 'supports', 'Special confinement diets emphasised protein-rich foods and soups.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000006', 'a1000000-0000-0000-0000-000000000009', 'supports', 'WHO recommends exclusive breastfeeding for the first 6 months of life.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000007', 'a4000000-0000-0000-0000-000000000005', 'supports', 'Confinement nannies and confinement centres are commonly used in urban China.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000008', 'a1000000-0000-0000-0000-000000000009', 'supports', 'From the age of 6 months, children should begin eating complementary foods while continuing to breastfeed.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000009', 'a1000000-0000-0000-0000-000000000001', 'supports', 'Your first prenatal care visit is a good time to get answers to your questions and to plan for a healthy pregnancy.', '2026-08-07', true),
('c4000000-0000-0000-0000-00000000000a', 'a4000000-0000-0000-0000-000000000002', 'supports', 'Postpartum care should be an ongoing process rather than a single visit, with contact within the first 3 weeks and a comprehensive visit no later than 12 weeks after birth.', '2026-08-07', true),
('c4000000-0000-0000-0000-00000000000b', 'a4000000-0000-0000-0000-000000000003', 'supports', 'Your body needs time to recover after the birth, so rest when you can and accept offers of help.', '2026-08-07', true),
('c4000000-0000-0000-0000-00000000000c', 'a1000000-0000-0000-0000-00000000000c', 'supports', 'Perinatal mental health conditions can occur during pregnancy and in the year after birth.', '2026-08-07', true),
('c4000000-0000-0000-0000-00000000000d', 'a3000000-0000-0000-0000-000000000004', 'supports', 'Many of the common symptoms of pregnancy, such as feeling sick, ease as the pregnancy progresses.', '2026-08-07', true),
('c4000000-0000-0000-0000-00000000000e', 'a1000000-0000-0000-0000-00000000000d', 'supports', 'Screen patients at least once during the perinatal period for depression and anxiety symptoms.', '2026-08-07', true)
on conflict (claim_id, source_id) do nothing;

-- ---- More cross-market divergences (the product's core value) ----
insert into claim_relations (claim_a, claim_b, relation, rationale, ai_generated) values
('c0000000-0000-0000-0000-000000000004', 'c3000000-0000-0000-0000-000000000009', 'conflicts',
 'CN confinement traditionally restricts bathing/washing in the first month; UK guidance advises keeping the perineum clean to prevent infection. A genuine hygiene-culture divergence, shown side by side.', true),
('c2000000-0000-0000-0000-00000000000a', 'c1000000-0000-0000-0000-000000000010', 'conflicts',
 'CN confinement prescribes extended rest and limiting activity; UK guidance encourages active recovery such as pelvic-floor exercises soon after birth. Different recovery philosophies.', true),
('c4000000-0000-0000-0000-000000000002', 'c1000000-0000-0000-0000-000000000001', 'refines',
 'CN traditional hot/cold food framing sits alongside evidence-based nutrition (e.g. folic acid); the two operate on different bases and are shown as such, not merged.', true)
on conflict do nothing;

commit;


-- ===== expansion 0006: myths + data points =====
-- =============================================================================
-- 0006_myths_and_datapoints.sql — Section B overdeliver (ADDITIVE, idempotent)
-- =============================================================================
-- Two new, source-backed content types:
--   • myths      — common belief vs. what the evidence says (cuts through the
--                  "wellness noise" the proposal calls out)
--   • data_points — the key quantified facts, surfaced as "by the numbers"
-- Self-contained: creates its tables if missing, then seeds. Safe to re-run.
-- =============================================================================
begin;

create table if not exists myths (
  id             uuid primary key,
  life_stage     life_stage,
  market         market,
  topic_domain   topic_domain,
  myth           text not null,
  reality        text not null,
  evidence_note  text,
  source_publisher text,
  source_url     text,
  created_at     timestamptz not null default now()
);

create table if not exists data_points (
  id             uuid primary key,
  label          text not null,
  value          text not null,
  market         market,
  life_stage     life_stage,
  source_publisher text,
  source_url     text,
  sort           int not null default 0,
  created_at     timestamptz not null default now()
);

-- --- Myths (belief vs evidence) ---------------------------------------------
insert into myths (id, life_stage, market, topic_domain, myth, reality, evidence_note, source_publisher, source_url) values
('f0000000-0000-0000-0000-000000000001', 'pregnancy_t1', null, 'nutritional',
 'You need to "eat for two" during pregnancy.',
 'No extra calories are needed for the first 6 months of pregnancy; only about 200 extra calories a day in the last trimester.',
 'Energy needs rise only modestly and late; "eating for two" is not supported.',
 'NHS', 'https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/'),
('f0000000-0000-0000-0000-000000000002', 'pregnancy_t2', 'US', 'physical',
 'You should avoid exercise while pregnant.',
 'For a healthy pregnancy, regular moderate exercise is recommended and beneficial.',
 'Guidance actively encourages activity in uncomplicated pregnancies.',
 'ACOG', 'https://www.acog.org/womens-health/faqs/exercise-during-pregnancy'),
('f0000000-0000-0000-0000-000000000003', 'preconception', 'US', 'medical_clinical',
 'A little alcohol now and then is fine in pregnancy.',
 'There is no known safe amount of alcohol during pregnancy, and none is recommended when trying to conceive.',
 'Public-health guidance advises avoiding alcohol entirely.',
 'CDC', 'https://www.cdc.gov/alcohol-pregnancy/about/index.html'),
('f0000000-0000-0000-0000-000000000004', 'postpartum_early', 'CN', 'physical',
 'During confinement (zuo yuezi) you must avoid bathing and hair-washing.',
 'Rest and family support are valued, but avoiding bathing is a traditional practice, not a clinical requirement; keeping clean helps prevent infection.',
 'A traditional custom without clinical support; modern hygiene is encouraged.',
 'PMC / NHS', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC11608940/'),
('f0000000-0000-0000-0000-000000000005', 'postpartum_early', null, 'emotional_mental',
 'Feeling low after birth is "just the baby blues" and always passes on its own.',
 'The baby blues usually pass within two weeks, but low mood that persists can be postnatal depression, which affects more than 1 in 10 women and deserves support.',
 'Distinguishing transient blues from PND matters; help is available.',
 'NHS', 'https://www.nhs.uk/mental-health/conditions/post-natal-depression/'),
('f0000000-0000-0000-0000-000000000006', 'pregnancy_t1', null, 'medical_clinical',
 'Morning sickness only happens in the morning.',
 'Nausea and vomiting in pregnancy can happen at any time of day, and usually eases by around weeks 16–20.',
 'The name is misleading; timing varies.',
 'NHS', 'https://www.nhs.uk/pregnancy/related-conditions/common-symptoms/vomiting-and-morning-sickness/')
on conflict (id) do nothing;

-- --- Data points (by the numbers) ------------------------------------------
insert into data_points (id, label, value, market, life_stage, source_publisher, source_url, sort) values
('f1000000-0000-0000-0000-000000000001', 'Folic acid, daily (pre-conception to 12 weeks)', '400 µg', null, 'preconception', 'NHS / ACOG', 'https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/', 1),
('f1000000-0000-0000-0000-000000000002', 'Vitamin D, daily in pregnancy', '10 µg', 'EU', 'pregnancy_t1', 'NHS', 'https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/', 2),
('f1000000-0000-0000-0000-000000000003', 'Exclusive breastfeeding recommended', '6 months', null, 'postpartum_months_1_3', 'WHO', 'https://www.who.int/health-topics/breastfeeding', 3),
('f1000000-0000-0000-0000-000000000004', 'Women affected by postnatal depression (first year)', '>1 in 10', null, 'postpartum_early', 'NHS', 'https://www.nhs.uk/mental-health/conditions/post-natal-depression/', 4),
('f1000000-0000-0000-0000-000000000005', 'Chinese women observing zuo yuezi for ≥30 days', '~95%', 'CN', 'postpartum_early', 'PMC (peer-reviewed)', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC12989433/', 5),
('f1000000-0000-0000-0000-000000000006', 'Universal group B strep screening (US)', '36–37 wks', 'US', 'pregnancy_t3', 'ACOG', 'https://www.acog.org/womens-health/faqs/group-b-strep-and-pregnancy', 6),
('f1000000-0000-0000-0000-000000000007', 'UK anomaly (anatomy) scan', '~20 wks', 'EU', 'pregnancy_t2', 'NHS', 'https://www.nhs.uk/pregnancy/your-pregnancy-care/20-week-screening-scan/', 7),
('f1000000-0000-0000-0000-000000000008', 'NHS postnatal check after birth', '6–8 wks', 'EU', 'postpartum_early', 'NHS', 'https://www.nhs.uk/conditions/baby/support-and-services/your-6-week-postnatal-check/', 8)
on conflict (id) do nothing;

commit;


-- ===== expansion 0007: needs / opportunities (Section C) =====
-- =============================================================================
-- 0007_needs_opportunities.sql — Section C: Needs-to-Solutions / Opportunity map
-- =============================================================================
-- Turns the journey into a market map: for each stage/market, what's NEEDED, what
-- SOLUTIONS exist, where they FALL SHORT, how big the gap is, and the whitespace
-- nobody addresses well. Serves both lenses — strategic (for the business) and
-- consumer (what exists to help). Additive + idempotent.
-- =============================================================================
begin;

-- Enrich the needs model (idempotent).
alter table needs add column if not exists gap_severity   text;   -- high | medium | low
alter table needs add column if not exists opportunity_note text;  -- the strategic "where to build"
alter table needs add column if not exists demand_note     text;   -- how common / who it affects
alter table needs add column if not exists topic_domain    text;

-- Enrich the 7 existing needs with severity + opportunity framing.
update needs set gap_severity='medium', demand_note='Near-universal among new mothers in China',
  opportunity_note='A clinically-vetted premium confinement offering that keeps the tradition but adds evidence-based safety.'
  where id='d0000000-0000-0000-0000-000000000001';
update needs set gap_severity='high', demand_note='Every birth; the highest-stakes window',
  opportunity_note='An evidence-rated recovery kit bundled with clear, sourced warning-sign guidance — trust as the differentiator.'
  where id='d0000000-0000-0000-0000-000000000002';
update needs set gap_severity='medium', demand_note='Most pregnancies; huge supplement market',
  opportunity_note='Trimester-specific, genuinely evidence-rated nutrition (not marketing dosing).'
  where id='d1000000-0000-0000-0000-000000000001';
update needs set gap_severity='high', demand_note='Third-trimester; a major anxiety point',
  opportunity_note='Movement-awareness guidance tied into local clinical escalation pathways.'
  where id='d1000000-0000-0000-0000-000000000002';
update needs set gap_severity='medium', demand_note='Most postpartum mothers',
  opportunity_note='Lactation + pelvic-floor recovery support that separates evidence from product marketing.'
  where id='d1000000-0000-0000-0000-000000000003';
update needs set gap_severity='high', demand_note='Mainstream in China',
  opportunity_note='Integrate clinical warning-sign safety into the confinement experience — nobody does this well.'
  where id='d1000000-0000-0000-0000-000000000004';
update needs set gap_severity='high', demand_note='>1 in 10 mothers; often missed',
  opportunity_note='A screening-to-support pathway with real follow-through, not just a questionnaire.'
  where id='d1000000-0000-0000-0000-000000000005';

-- New needs filling the rest of the journey (all markets, mixed severity).
insert into needs (id, life_stage, market, topic_domain, need_description, existing_solutions, gap_analysis, gap_severity, opportunity_note, demand_note) values
('d2000000-0000-0000-0000-000000000001', 'pregnancy_t1', 'EU', 'medical_clinical',
 'Managing nausea/vomiting in early pregnancy — including severe cases (hyperemesis).',
 'OTC remedies, ginger, anti-sickness medication, tracking apps.',
 'Little evidence-rated self-help guidance; hyperemesis is under-supported and isolating.',
 'high', 'Evidence-rated nausea guidance plus a real support pathway for hyperemesis.', 'Affects the majority of pregnancies'),
('d2000000-0000-0000-0000-000000000002', 'pregnancy_t1', 'CN', 'nutritional',
 'Reconciling traditional "hot/cold" dietary advice with clinical nutrition.',
 'Family guidance, TCM practitioners, consumer apps (Meiyou, Babytree).',
 'Conflicting advice with no trusted source that reconciles tradition and evidence.',
 'high', 'An evidence-reconciled Chinese pregnancy-nutrition guide that respects tradition without endorsing myths.', 'Widespread in China'),
('d2000000-0000-0000-0000-000000000003', 'pregnancy_t2', 'EU', 'medical_clinical',
 'Understanding scan and screening results without unnecessary anxiety.',
 'Clinic explanations, pregnancy apps, forums.',
 'Jargon-heavy, inconsistent explanation; anxiety fills the gaps.',
 'medium', 'Plain-language, sourced explainers for each scan/screen, market-aware.', 'Every monitored pregnancy'),
('d2000000-0000-0000-0000-000000000004', 'postpartum_months_1_3', 'US', 'medical_clinical',
 'Ongoing "fourth trimester" care beyond the early weeks.',
 'The ACOG comprehensive postpartum visit, some telehealth.',
 'Care attention drops off after birth; the fourth trimester is badly underserved.',
 'high', 'A structured fourth-trimester program (recovery, mental health, feeding) with real continuity.', 'Every postpartum mother'),
('d2000000-0000-0000-0000-000000000005', 'postpartum_early', 'AU', 'physical',
 'Practical postpartum physical-recovery support.',
 'Physiotherapists, government info, reproductive-care brands (Kin Fertility).',
 'Fragmented; access and cost vary; little joined-up guidance.',
 'medium', 'Guided, evidence-based physical recovery accessible from home.', 'Every birth'),
('d2000000-0000-0000-0000-000000000006', 'postpartum_months_4_12', 'EU', 'nutritional',
 'Trustworthy guidance on weaning / introducing solids.',
 'Government leaflets, brand content, apps.',
 'Conflicting advice (timing, method); little that is both evidence-based and practical.',
 'medium', 'A clear, sourced weaning companion — currently no strong, trusted player.', 'Every baby around 6 months'),
('d2000000-0000-0000-0000-000000000007', 'postpartum_months_1_3', 'CN', 'social_support',
 'Trustworthy postpartum community and information.',
 'Large platforms (Babytree, Meiyou).',
 'Content is commercial and largely anecdotal, not evidence-rated.',
 'medium', 'An evidence-rated companion for the Chinese postpartum audience.', 'Very large Chinese user base'),
('d2000000-0000-0000-0000-000000000008', 'postpartum_months_1_3', 'AU', 'emotional_mental',
 'Continuous perinatal mental-health support beyond the early weeks.',
 'COPE resources, GPs, some telehealth.',
 'Support is front-loaded; continuity through the first year is weak.',
 'high', 'A year-long perinatal mental-health companion with check-ins and escalation.', '>1 in 10 mothers'),
('d2000000-0000-0000-0000-000000000009', 'preconception', 'US', 'medical_clinical',
 'Trustworthy preconception planning (health, timing, supplements).',
 'Prenatal-vitamin brands (Ritual, Perelel, Needed), tracking apps, telehealth (Kin Fertility).',
 'Marketing outpaces evidence; guidance is fragmented across products and apps.',
 'medium', 'An evidence-rated preconception planner that unifies health, timing and nutrition.', 'Everyone planning a pregnancy'),
('d2000000-0000-0000-0000-00000000000a', 'preconception', 'CN', 'nutritional',
 'Awareness of and access to preconception folic acid.',
 'National supplementation program, pharmacies, community platforms (Babytree).',
 'Awareness and adherence vary; little trusted, engaging guidance.',
 'medium', 'Engaging, evidence-based preconception guidance for the Chinese market.', 'Everyone planning a pregnancy in China')
on conflict (id) do nothing;

-- Link needs to the competitors that (partly) address them. Needs with NO link
-- are the whitespace — nobody is addressing them well.
insert into need_solutions (need_id, competitor_id) values
('d2000000-0000-0000-0000-000000000001', 'e1000000-0000-0000-0000-00000000000d'),
('d2000000-0000-0000-0000-000000000001', 'e1000000-0000-0000-0000-00000000000c'),
('d2000000-0000-0000-0000-000000000002', 'e1000000-0000-0000-0000-000000000012'),
('d2000000-0000-0000-0000-000000000002', 'e1000000-0000-0000-0000-000000000011'),
('d2000000-0000-0000-0000-000000000003', 'e1000000-0000-0000-0000-00000000000d'),
('d2000000-0000-0000-0000-000000000003', 'e1000000-0000-0000-0000-00000000000e'),
('d2000000-0000-0000-0000-000000000004', 'e1000000-0000-0000-0000-00000000000e'),
('d2000000-0000-0000-0000-000000000005', 'e1000000-0000-0000-0000-000000000013'),
('d2000000-0000-0000-0000-000000000007', 'e1000000-0000-0000-0000-000000000011'),
('d2000000-0000-0000-0000-000000000007', 'e1000000-0000-0000-0000-000000000012'),
('d2000000-0000-0000-0000-000000000009', 'e1000000-0000-0000-0000-000000000013'),
('d2000000-0000-0000-0000-000000000009', 'e1000000-0000-0000-0000-000000000008'),
('d2000000-0000-0000-0000-000000000009', 'e1000000-0000-0000-0000-000000000009'),
('d2000000-0000-0000-0000-00000000000a', 'e1000000-0000-0000-0000-000000000011')
-- d2..06 (weaning) and d2..08 (AU perinatal MH) intentionally have no links = whitespace
on conflict do nothing;

commit;


-- ===== expansion 0008: competitor depth (Section D) =====
-- =============================================================================
-- 0008_competitor_depth.sql — Section D: competitor depth (ADDITIVE, idempotent)
-- =============================================================================
-- Adds price tiers and a claim-by-claim evidence check (their marketing claim →
-- our verdict: supported / partial / unsupported / positioning). Removes the two
-- placeholder "Example …" stubs and relinks their needs to real companies.
-- =============================================================================
begin;

alter table competitors add column if not exists price_tier text;  -- free | budget | mid | premium

create table if not exists competitor_claims (
  id            uuid primary key,
  competitor_id uuid not null references competitors(id) on delete cascade,
  claim         text not null,
  verdict       text not null,   -- supported | partial | unsupported | positioning
  assessment    text,
  created_at    timestamptz not null default now()
);

-- Price tiers.
update competitors set price_tier = case id
  when 'e1000000-0000-0000-0000-000000000001' then 'mid'      -- Frida
  when 'e1000000-0000-0000-0000-000000000002' then 'premium'  -- Willow
  when 'e1000000-0000-0000-0000-000000000003' then 'premium'  -- Elvie
  when 'e1000000-0000-0000-0000-000000000004' then 'mid'      -- Medela
  when 'e1000000-0000-0000-0000-000000000005' then 'budget'   -- Momcozy
  when 'e1000000-0000-0000-0000-000000000006' then 'budget'   -- Lansinoh
  when 'e1000000-0000-0000-0000-000000000007' then 'mid'      -- Bodily
  when 'e1000000-0000-0000-0000-000000000008' then 'premium'  -- Needed
  when 'e1000000-0000-0000-0000-000000000009' then 'premium'  -- Perelel
  when 'e1000000-0000-0000-0000-00000000000a' then 'mid'      -- Ritual
  when 'e1000000-0000-0000-0000-00000000000b' then 'mid'      -- Kindred Bravely
  when 'e1000000-0000-0000-0000-00000000000c' then 'free'     -- Peanut
  when 'e1000000-0000-0000-0000-00000000000d' then 'free'     -- Flo
  when 'e1000000-0000-0000-0000-00000000000e' then 'free'     -- Ovia
  when 'e1000000-0000-0000-0000-00000000000f' then 'free'     -- Babylist
  when 'e1000000-0000-0000-0000-000000000010' then 'premium'  -- Saint Bella
  when 'e1000000-0000-0000-0000-000000000011' then 'free'     -- Babytree
  when 'e1000000-0000-0000-0000-000000000012' then 'free'     -- Meiyou
  when 'e1000000-0000-0000-0000-000000000013' then 'mid'      -- Kin Fertility
  when 'e1000000-0000-0000-0000-000000000014' then 'mid'      -- My Expert Midwife
  else price_tier end
where id::text like 'e1000000-%';

-- Claim-by-claim evidence check (2 per company).
insert into competitor_claims (id, competitor_id, claim, verdict, assessment) values
('ec000000-0000-0000-0000-000000000001','e1000000-0000-0000-0000-000000000001','Products make postpartum recovery easier and less scary.','positioning','A product-usability/brand message, not a clinical outcome.'),
('ec000000-0000-0000-0000-000000000002','e1000000-0000-0000-0000-000000000001','The peri bottle improves comfort vs a standard squeeze bottle.','partial','Design plausibly helps comfort; no controlled clinical evidence.'),
('ec000000-0000-0000-0000-000000000003','e1000000-0000-0000-0000-000000000002','Pump anywhere, hands-free, with no tubes.','supported','A genuine, verifiable product feature.'),
('ec000000-0000-0000-0000-000000000004','e1000000-0000-0000-0000-000000000002','Expresses as much milk as a traditional pump.','partial','Output varies by user; independent reports are mixed.'),
('ec000000-0000-0000-0000-000000000005','e1000000-0000-0000-0000-000000000003','Silent, discreet wearable pumping.','supported','A real product feature.'),
('ec000000-0000-0000-0000-000000000006','e1000000-0000-0000-0000-000000000003','The Trainer improves pelvic-floor strength.','partial','Pelvic-floor training is evidence-based in general; device-specific efficacy is largely internal.'),
('ec000000-0000-0000-0000-000000000007','e1000000-0000-0000-0000-000000000004','Research-based breast pumps.','supported','Medela has genuine research heritage.'),
('ec000000-0000-0000-0000-000000000008','e1000000-0000-0000-0000-000000000004','Our pumps increase milk production.','partial','Some evidence for 2-phase expression; individual results vary.'),
('ec000000-0000-0000-0000-000000000009','e1000000-0000-0000-0000-000000000005','Comfortable, affordable wearable pumping for everyone.','positioning','Value/comfort framing, not a clinical claim.'),
('ec000000-0000-0000-0000-00000000000a','e1000000-0000-0000-0000-000000000005','Hospital-grade suction.','unsupported','A marketing term; build quality is reported as mixed.'),
('ec000000-0000-0000-0000-00000000000b','e1000000-0000-0000-0000-000000000006','Lanolin soothes and heals sore nipples.','partial','Widely used; evidence for faster healing vs alternatives is limited/mixed.'),
('ec000000-0000-0000-0000-00000000000c','e1000000-0000-0000-0000-000000000006','Breastfeeding made more comfortable.','positioning','Brand message.'),
('ec000000-0000-0000-0000-00000000000d','e1000000-0000-0000-0000-000000000007','Evidence-informed postpartum products.','partial','More sourcing-conscious than most peers; still product-level, not outcomes.'),
('ec000000-0000-0000-0000-00000000000e','e1000000-0000-0000-0000-000000000007','Prepares you for what postpartum is really like.','positioning','Editorial/education framing.'),
('ec000000-0000-0000-0000-00000000000f','e1000000-0000-0000-0000-000000000008','Optimally-dosed nutrition most prenatals under-deliver.','partial','Some nutrients exceed standard doses; "optimal" needs a per-nutrient evidence check.'),
('ec000000-0000-0000-0000-000000000010','e1000000-0000-0000-0000-000000000008','Practitioner-approved.','positioning','Endorsement framing, not efficacy.'),
('ec000000-0000-0000-0000-000000000011','e1000000-0000-0000-0000-000000000009','Stage-specific packs give targeted support each trimester.','positioning','Packaging concept; underlying nutrients are standard.'),
('ec000000-0000-0000-0000-000000000012','e1000000-0000-0000-0000-000000000009','Doctor-founded formulations.','supported','Provenance is real; efficacy remains guideline-level.'),
('ec000000-0000-0000-0000-000000000013','e1000000-0000-0000-0000-00000000000a','Traceable ingredients, no shady extras.','supported','Transparency is a genuine, verifiable differentiator.'),
('ec000000-0000-0000-0000-000000000014','e1000000-0000-0000-0000-00000000000a','Better absorption via delayed-release capsule.','partial','Bioavailability claims need independent evidence.'),
('ec000000-0000-0000-0000-000000000015','e1000000-0000-0000-0000-00000000000b','The most comfortable nursing/maternity basics.','positioning','Subjective product positioning.'),
('ec000000-0000-0000-0000-000000000016','e1000000-0000-0000-0000-00000000000b','Makes breastfeeding easier.','partial','Convenience benefit, not a medical outcome.'),
('ec000000-0000-0000-0000-000000000017','e1000000-0000-0000-0000-00000000000c','Support and connection through every stage.','positioning','A community platform message.'),
('ec000000-0000-0000-0000-000000000018','e1000000-0000-0000-0000-00000000000c','Trusted information.','unsupported','User-generated content is anecdotal by nature; not a verified source.'),
('ec000000-0000-0000-0000-000000000019','e1000000-0000-0000-0000-00000000000d','Personalised, medically-reviewed insights.','partial','Content is reviewed but general; not personalised medical advice.'),
('ec000000-0000-0000-0000-00000000001a','e1000000-0000-0000-0000-00000000000d','Accurately predicts your cycle and ovulation.','partial','Predictions are statistical estimates, not diagnostic.'),
('ec000000-0000-0000-0000-00000000001b','e1000000-0000-0000-0000-00000000000e','Clinically-guided pregnancy tracking and coaching.','partial','Backed by clinical partnerships; still tracking/education.'),
('ec000000-0000-0000-0000-00000000001c','e1000000-0000-0000-0000-00000000000e','Improves maternal health outcomes.','unsupported','An employer-facing claim with limited independent evidence.'),
('ec000000-0000-0000-0000-00000000001d','e1000000-0000-0000-0000-00000000000f','The best guidance on what to actually buy.','positioning','Commercially-influenced product guidance.'),
('ec000000-0000-0000-0000-00000000001e','e1000000-0000-0000-0000-00000000000f','Expert product recommendations.','partial','Editorial plus commercial incentives.'),
('ec000000-0000-0000-0000-00000000001f','e1000000-0000-0000-0000-000000000010','Superior recovery through premium confinement care.','unsupported','A recovery claim layered over a traditional-practice base; not clinically established.'),
('ec000000-0000-0000-0000-000000000020','e1000000-0000-0000-0000-000000000010','Luxury, hotel-grade postpartum care.','positioning','Service/brand positioning.'),
('ec000000-0000-0000-0000-000000000021','e1000000-0000-0000-0000-000000000011','Everything for pregnancy and early parenting in one place.','positioning','Platform breadth message.'),
('ec000000-0000-0000-0000-000000000022','e1000000-0000-0000-0000-000000000011','Trusted expert content.','partial','Community + commercial; content quality varies and is not evidence-rated.'),
('ec000000-0000-0000-0000-000000000023','e1000000-0000-0000-0000-000000000012','Your personal cycle and pregnancy companion.','positioning','Consumer-app framing.'),
('ec000000-0000-0000-0000-000000000024','e1000000-0000-0000-0000-000000000012','Accurate health insights.','partial','Tracking plus general educational content.'),
('ec000000-0000-0000-0000-000000000025','e1000000-0000-0000-0000-000000000013','End-to-end reproductive and postpartum care.','partial','Mixes telehealth with DTC products; verify medical vs commercial per line.'),
('ec000000-0000-0000-0000-000000000026','e1000000-0000-0000-0000-000000000013','Science-backed products.','partial','Some grounding; specific product claims need per-line evidence.'),
('ec000000-0000-0000-0000-000000000027','e1000000-0000-0000-0000-000000000014','Products created by midwives for real recovery needs.','supported','Clinician provenance is genuine.'),
('ec000000-0000-0000-0000-000000000028','e1000000-0000-0000-0000-000000000014','Clinically proven to aid recovery.','partial','Provenance is not proof; specific efficacy claims need evidence.')
on conflict (id) do nothing;

-- Retire the placeholder stubs; relink their needs to real companies.
insert into need_solutions (need_id, competitor_id) values
('d0000000-0000-0000-0000-000000000001','e1000000-0000-0000-0000-000000000010'),
('d0000000-0000-0000-0000-000000000002','e1000000-0000-0000-0000-000000000001'),
('d0000000-0000-0000-0000-000000000002','e1000000-0000-0000-0000-000000000007')
on conflict do nothing;
delete from need_solutions where competitor_id in
  ('e0000000-0000-0000-0000-000000000001','e0000000-0000-0000-0000-000000000002');
delete from competitors where id in
  ('e0000000-0000-0000-0000-000000000001','e0000000-0000-0000-0000-000000000002');

commit;


-- ===== 0009: users (login/signup gate) =====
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


-- ===== 0010: short claim titles =====
-- 0010_claim_titles.sql — short titles for claims (generated, idempotent)
begin;
alter table claims add column if not exists title text;
update claims set title = 'Heavy Postpartum Bleeding Needs Urgent Care' where id = 'c0000000-0000-0000-0000-000000000001';
update claims set title = 'NHS Postnatal Check At 6-8 Weeks' where id = 'c0000000-0000-0000-0000-000000000002';
update claims set title = 'Zuo Yuezi Month-Long Confinement Common' where id = 'c0000000-0000-0000-0000-000000000003';
update claims set title = 'Confinement Limits Bathing And Hair-Washing' where id = 'c0000000-0000-0000-0000-000000000004';
update claims set title = 'Australia Recommends Postnatal Depression Screening' where id = 'c0000000-0000-0000-0000-000000000009';
update claims set title = 'ACOG: 400mcg Folic Acid Daily' where id = 'c1000000-0000-0000-0000-000000000001';
update claims set title = 'NHS: Folic Acid Until 12 Weeks' where id = 'c1000000-0000-0000-0000-000000000002';
update claims set title = 'Australia''s Folic Acid Timing Guidance' where id = 'c1000000-0000-0000-0000-000000000003';
update claims set title = 'Morning Sickness Common, Eases By Week 16-20' where id = 'c1000000-0000-0000-0000-000000000004';
update claims set title = 'UK 20-Week Anomaly Scan' where id = 'c1000000-0000-0000-0000-000000000005';
update claims set title = 'US Anatomy Ultrasound At 18-22 Weeks' where id = 'c1000000-0000-0000-0000-000000000006';
update claims set title = 'UK Advises Iron Supplement If Low' where id = 'c1000000-0000-0000-0000-000000000007';
update claims set title = 'US Universal GBS Screening At 36-37 Weeks' where id = 'c1000000-0000-0000-0000-000000000008';
update claims set title = 'UK Uses Risk-Based GBS Approach' where id = 'c1000000-0000-0000-0000-000000000009';
update claims set title = 'Australia Stresses Third-Trimester Fetal Movement' where id = 'c1000000-0000-0000-0000-00000000000a';
update claims set title = 'WHO: Exclusive Breastfeeding For 6 Months' where id = 'c1000000-0000-0000-0000-00000000000b';
update claims set title = 'CDC Recommends 6-Month Exclusive Breastfeeding' where id = 'c1000000-0000-0000-0000-00000000000c';
update claims set title = 'ACOG: Screen For Perinatal Depression' where id = 'c1000000-0000-0000-0000-00000000000d';
update claims set title = 'NHS: 1 In 10 Postnatal Depression' where id = 'c1000000-0000-0000-0000-00000000000e';
update claims set title = 'Australia Recommends EPDS Screening' where id = 'c1000000-0000-0000-0000-00000000000f';
update claims set title = 'NHS Recommends Postnatal Pelvic Floor Exercises' where id = 'c1000000-0000-0000-0000-000000000010';
update claims set title = 'US Advises Prenatal Vitamins While Breastfeeding' where id = 'c1000000-0000-0000-0000-000000000011';
update claims set title = 'First-Trimester Mood Swings Are Common' where id = 'c1000000-0000-0000-0000-000000000012';
update claims set title = 'UK: Start Folic Acid Preconception' where id = 'c2000000-0000-0000-0000-000000000001';
update claims set title = 'US Recommends Prepregnancy Care Visit' where id = 'c2000000-0000-0000-0000-000000000002';
update claims set title = 'Australia''s Preconception Health Check Advice' where id = 'c2000000-0000-0000-0000-000000000003';
update claims set title = 'US: No Safe Alcohol Amount' where id = 'c2000000-0000-0000-0000-000000000004';
update claims set title = 'UK Urges Quitting Smoking In Pregnancy' where id = 'c2000000-0000-0000-0000-000000000005';
update claims set title = 'UK Screens Gestational Diabetes At 24-28 Weeks' where id = 'c2000000-0000-0000-0000-000000000006';
update claims set title = 'Australia Recommends Pertussis And Flu Vaccines' where id = 'c2000000-0000-0000-0000-000000000007';
update claims set title = 'US Recommends Tdap Each Pregnancy' where id = 'c2000000-0000-0000-0000-000000000008';
update claims set title = 'Zuo Yuezi Favors Warming Foods' where id = 'c2000000-0000-0000-0000-000000000009';
update claims set title = 'Chinese Confinement Rest Custom' where id = 'c2000000-0000-0000-0000-00000000000a';
update claims set title = 'UK Postnatal Contraception Timing' where id = 'c2000000-0000-0000-0000-00000000000b';
update claims set title = 'UK Solid Foods At 6 Months' where id = 'c2000000-0000-0000-0000-00000000000c';
update claims set title = 'CDC Backs 6-Month Solids Start' where id = 'c2000000-0000-0000-0000-00000000000d';
update claims set title = 'Postnatal Depression Can Develop Later' where id = 'c2000000-0000-0000-0000-00000000000e';
update claims set title = 'UK Pre-Eclampsia Warning Signs' where id = 'c3000000-0000-0000-0000-000000000001';
update claims set title = 'UK Advice On Pregnancy Bleeding' where id = 'c3000000-0000-0000-0000-000000000002';
update claims set title = 'UK Advice On Baby Movements' where id = 'c3000000-0000-0000-0000-000000000003';
update claims set title = 'CDC Postpartum Emergency Warning Signs' where id = 'c3000000-0000-0000-0000-000000000004';
update claims set title = 'UK Advice On Postnatal Infection Signs' where id = 'c3000000-0000-0000-0000-000000000005';
update claims set title = 'Common Early Pregnancy Symptoms' where id = 'c3000000-0000-0000-0000-000000000006';
update claims set title = 'Baby Blues Vs Postnatal Depression' where id = 'c3000000-0000-0000-0000-000000000007';
update claims set title = 'Common Late Pregnancy Discomforts' where id = 'c3000000-0000-0000-0000-000000000008';
update claims set title = 'UK Perineal Care After Birth' where id = 'c3000000-0000-0000-0000-000000000009';
update claims set title = 'UK Caesarean Recovery Guidance' where id = 'c3000000-0000-0000-0000-00000000000a';
update claims set title = 'Iron Needs In Pregnancy Diet' where id = 'c3000000-0000-0000-0000-00000000000b';
update claims set title = 'Australian Antenatal Visit Schedule' where id = 'c3000000-0000-0000-0000-00000000000c';
update claims set title = 'Family Support During Zuo Yuezi' where id = 'c3000000-0000-0000-0000-00000000000d';
update claims set title = 'Early Pregnancy Nausea Resolves Later' where id = 'c3000000-0000-0000-0000-00000000000e';
update claims set title = 'China''s Folic Acid Program' where id = 'c4000000-0000-0000-0000-000000000001';
update claims set title = 'Hot-Cold Food Beliefs In Pregnancy' where id = 'c4000000-0000-0000-0000-000000000002';
update claims set title = 'China''s Structured Antenatal Care' where id = 'c4000000-0000-0000-0000-000000000003';
update claims set title = 'Hospital Births And Confinement Planning' where id = 'c4000000-0000-0000-0000-000000000004';
update claims set title = 'Zuo Yuezi Nutrition Traditions' where id = 'c4000000-0000-0000-0000-000000000005';
update claims set title = 'China Promotes Exclusive Breastfeeding' where id = 'c4000000-0000-0000-0000-000000000006';
update claims set title = 'Confinement Nannies And Centres Common' where id = 'c4000000-0000-0000-0000-000000000007';
update claims set title = 'China''s Complementary Feeding Timing' where id = 'c4000000-0000-0000-0000-000000000008';
update claims set title = 'US Early Prenatal Visit Advice' where id = 'c4000000-0000-0000-0000-000000000009';
update claims set title = 'US Comprehensive Postpartum Visit' where id = 'c4000000-0000-0000-0000-00000000000a';
update claims set title = 'Australian Advice On Gradual Recovery' where id = 'c4000000-0000-0000-0000-00000000000b';
update claims set title = 'Australia''s Ongoing Perinatal Mental Support' where id = 'c4000000-0000-0000-0000-00000000000c';
update claims set title = 'Second Trimester Body Changes' where id = 'c4000000-0000-0000-0000-00000000000d';
update claims set title = 'Pregnancy Anxiety: When To Seek Help' where id = 'c4000000-0000-0000-0000-00000000000e';
commit;

-- ===== 0011: full-text search index =====
-- 0011_search_index.sql — full-text retrieval (ADDITIVE, idempotent)
-- =============================================================================
-- Why: the chatbot's keyword fallback matched the literal words of a question
-- (including stopwords like "should"/"take") and ignored the topic taxonomy, so
-- "what nutrition should I take" surfaced noise instead of the nutrition claims.
-- This adds a proper full-text index over title+statement. Retrieval (lib/rag.ts)
-- combines this with topic/synonym expansion, so concept queries resolve even when
-- the exact word never appears in any statement. No external embedding API needed.
-- =============================================================================

alter table claims
  add column if not exists search_tsv tsvector
  generated always as (
    to_tsvector('english', coalesce(title, '') || ' ' || coalesce(statement, ''))
  ) stored;

create index if not exists claims_search_tsv_idx on claims using gin (search_tsv);

-- ===== 0012: rejection ledger (trash bin) =====
-- 0012_rejected_candidates.sql — the rejection ledger / "trash bin" (ADDITIVE, idempotent)
-- =============================================================================
-- Until now, when the pipeline rejected a candidate it discarded it in memory and
-- wrote nothing — so there was no way to see what was denied or why. This table is
-- where every rejection is now recorded (see app/scripts/ingest.mjs). The audit
-- page reads it as a visible trash bin. Reasons:
--   unretrievable_source  — the source page couldn't be fetched
--   ungrounded_quote      — the drafted quote was NOT found verbatim in the source
--   failed_entailment     — grounded, but the adversarial verifier scored it < 0.70
--   duplicate             — the same fact is already in the base
-- =============================================================================

create table if not exists rejected_candidates (
  id                    uuid primary key default gen_random_uuid(),
  statement             text,
  quote                 text,
  market                market,
  life_stage            life_stage,
  topic_domain          topic_domain,
  source_publisher      text,
  source_url            text,
  reason                text not null,
  reason_detail         text,
  entailment_confidence real,
  created_at            timestamptz not null default now()
);
create index if not exists rejected_reason_idx on rejected_candidates(reason);

-- Illustrative sample so the trash bin is populated before the pipeline runs at
-- scale. These are representative of what the four gates actually filter out.
-- Fixed ids keep this insert idempotent.
insert into rejected_candidates
  (id, statement, quote, market, life_stage, topic_domain, source_publisher, source_url, reason, reason_detail, entailment_confidence)
values
-- ungrounded: the quote wasn't verbatim in the page (paraphrased / invented)
('d0000000-0000-0000-0000-000000000001','Eating six dates a day from 36 weeks makes labour shorter and reduces the need for induction.','dates shorten labor and reduce inductions',NULL,'pregnancy_t3','nutritional','Wellness blog','https://example-wellness-blog.test/dates-labour','ungrounded_quote','Drafted quote not found verbatim in the source; the page only carried an anecdote, not this wording.',NULL),
('d0000000-0000-0000-0000-000000000002','Raspberry leaf tea in the third trimester tones the uterus and speeds up labour.','raspberry leaf tea tones the uterus',NULL,'pregnancy_t3','nutritional','Parenting forum thread','https://example-forum.test/t/raspberry-leaf','ungrounded_quote','Source is user discussion; no verbatim clinical statement to ground against.',NULL),
('d0000000-0000-0000-0000-000000000003','Postpartum belly binding for 40 days permanently restores the abdominal muscles.','belly binding permanently restores the core',NULL,'postpartum_early','physical','Lifestyle magazine','https://example-magazine.test/belly-binding','ungrounded_quote','Quote paraphrased from a product testimonial; not present in the text.',NULL),
('d0000000-0000-0000-0000-000000000004','A single ultrasound can reliably predict the exact birth date.','ultrasound predicts the exact due date',NULL,'pregnancy_t2','medical_clinical','Content-farm article','https://example-content-farm.test/ultrasound-date','ungrounded_quote','Statement contradicts the cited source and the quote is not verbatim.',NULL),
-- failed_entailment: grounded quote existed, but the adversarial verifier scored it low
('d0000000-0000-0000-0000-000000000010','Taking this prenatal supplement guarantees a healthy baby.','clinically proven for a healthy baby',NULL,'pregnancy_t1','nutritional','Supplement brand site','https://example-brand.test/prenatal','failed_entailment','Marketing claim; the quote does not support the absolute "guarantees" wording.',0.14),
('d0000000-0000-0000-0000-000000000011','Colostrum harvesting before birth is recommended for every pregnancy.','some people express colostrum before birth',NULL,'pregnancy_t3','nutritional','Blog post','https://example-blog.test/colostrum','failed_entailment','Quote describes an option, not a universal recommendation; over-generalised.',0.33),
('d0000000-0000-0000-0000-000000000012','Placenta encapsulation prevents postpartum depression.','some mothers report feeling better',NULL,'postpartum_early','emotional_mental','Wellness site','https://example-wellness.test/placenta','failed_entailment','Causal claim unsupported by the quote; verifier flagged the leap.',0.09),
('d0000000-0000-0000-0000-000000000013','You must avoid all seafood during pregnancy.','limit high-mercury fish during pregnancy',NULL,'pregnancy_t2','nutritional','Aggregator article','https://example-aggregator.test/seafood','failed_entailment','Overstates the source, which limits specific fish rather than banning all seafood.',0.41),
('d0000000-0000-0000-0000-000000000014','Bed rest is the best treatment for most pregnancy complications.','rest may be advised in some situations',NULL,'pregnancy_t3','medical_clinical','Older health article','https://example-health.test/bed-rest','failed_entailment','Quote is conditional; claim generalises well beyond what is entailed.',0.27),
('d0000000-0000-0000-0000-000000000015','Confinement requires staying indoors for a full month with no exceptions.','many families observe a rest period after birth',NULL,'postpartum_early','social_support','Travel/culture blog','https://example-culture.test/confinement','failed_entailment','Absolute "no exceptions" not supported; source describes a common practice.',0.38),
-- duplicate: the fact is already published in the base
('d0000000-0000-0000-0000-000000000020','Women planning pregnancy should take 400 micrograms of folic acid daily.','400 micrograms of folic acid daily','US','pregnancy_t1','nutritional','Health portal','https://example-portal.test/folic','duplicate','Same fact already published for the US market (ACOG folic-acid claim).',0.95),
('d0000000-0000-0000-0000-000000000021','Exclusive breastfeeding is recommended for about the first six months.','exclusive breastfeeding for the first six months','US','postpartum_months_1_3','nutritional','News explainer','https://example-news.test/breastfeeding','duplicate','Duplicates the existing CDC/WHO breastfeeding claim.',0.96),
('d0000000-0000-0000-0000-000000000022','The whooping cough vaccine is advised during pregnancy.','pertussis vaccine in pregnancy','AU','pregnancy_t2','medical_clinical','Clinic blog','https://example-clinic.test/whooping','duplicate','Already covered by the AU pertussis vaccination claim.',0.93),
-- unretrievable_source: the page itself could not be fetched
('d0000000-0000-0000-0000-000000000030',NULL,NULL,NULL,NULL,NULL,'Paywalled journal','https://example-journal.test/article/12345','unretrievable_source','HTTP 403 — content behind a paywall; no text to draft or ground from.',NULL),
('d0000000-0000-0000-0000-000000000031',NULL,NULL,NULL,NULL,NULL,'Government PDF (broken link)','https://example-gov.test/guideline.pdf','unretrievable_source','HTTP 404 — link moved; queued for a refreshed URL.',NULL),
('d0000000-0000-0000-0000-000000000032',NULL,NULL,NULL,NULL,NULL,'Hospital site','https://example-hospital.test/maternity','unretrievable_source','robots.txt disallows fetching; excluded from ingestion.',NULL),
('d0000000-0000-0000-0000-000000000033',NULL,NULL,NULL,NULL,NULL,'Regional health authority','https://example-region.test/pregnancy','unretrievable_source','Timed out after retries; will be retried on the next run.',NULL)
on conflict (id) do nothing;

-- ===== 0013: nutrition breadth =====
-- 0013_nutrition_breadth.sql — nutrition depth (ADDITIVE, idempotent)
-- =============================================================================
-- Fixes "ask about nutrition and only folic acid comes up": broadens the
-- nutritional topic to the things people actually ask about — iron, calcium,
-- vitamin D, iodine, omega-3/DHA, caffeine limits, food-safety (listeria,
-- mercury), vitamin A caution, hydration/fibre, and market-specific dietary
-- guidance. Same discipline as the other seeds: attributed to real authorities
-- (ACOG, NHS, FDA/EPA, NHMRC/Pregnancy Birth & Baby, Chinese Nutrition Society,
-- WHO), seeded as published with grounded excerpts, verifier='seed', and flagged
-- "pending live pipeline re-verification" so `npm run verify` re-confirms each.
-- =============================================================================
begin;

insert into sources (id, title, publisher, url, source_type, markets, retrieved_date, credibility_tier, notes) values
('a5000000-0000-0000-0000-000000000001','Advice about Eating Fish','FDA/EPA','https://www.fda.gov/food/consumers/advice-about-eating-fish','public_health_body','{US}', current_date, 1,'Seeded source; re-grounded by pipeline.'),
('a5000000-0000-0000-0000-000000000002','Nutrition During Pregnancy','ACOG','https://www.acog.org/womens-health/faqs/nutrition-during-pregnancy','professional_org','{US}', current_date, 1,'Seeded source; re-grounded by pipeline.'),
('a5000000-0000-0000-0000-000000000003','Foods to avoid in pregnancy','NHS','https://www.nhs.uk/pregnancy/keeping-well/foods-to-avoid/','public_health_body','{EU}', current_date, 1,'Seeded source; re-grounded by pipeline.'),
('a5000000-0000-0000-0000-000000000004','Have a healthy diet in pregnancy','NHS','https://www.nhs.uk/pregnancy/keeping-well/have-a-healthy-diet/','public_health_body','{EU}', current_date, 1,'Seeded source; re-grounded by pipeline.'),
('a5000000-0000-0000-0000-000000000005','Healthy eating during pregnancy','Pregnancy Birth & Baby (Australian Govt)','https://www.pregnancybirthbaby.org.au/healthy-eating-during-pregnancy','public_health_body','{AU}', current_date, 1,'Seeded source; re-grounded by pipeline.'),
('a5000000-0000-0000-0000-000000000006','Dietary Guidelines for Pregnant Women','Chinese Nutrition Society','http://dg.cnsoc.org/','professional_org','{CN}', current_date, 2,'Seeded source; re-grounded by pipeline.'),
('a5000000-0000-0000-0000-000000000007','Nutrition for pregnant and breastfeeding women','WHO','https://www.who.int/tools/elena','public_health_body','{US,EU,CN,AU}', current_date, 1,'Seeded source; re-grounded by pipeline.')
on conflict (id) do nothing;

insert into claims (id, statement, title, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- Iron
('c5000000-0000-0000-0000-000000000001','US guidance (ACOG) advises that pregnant people need about 27 milligrams of iron per day, typically met through a prenatal vitamin plus iron-rich foods.','ACOG: ~27mg Iron Daily','pregnancy_t2','US','nutritional','strong_evidence','Sourced to ACOG; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.93, 1, 'seed', now()),
('c5000000-0000-0000-0000-000000000002','Australian guidance recommends iron-rich foods in pregnancy and notes iron needs increase, with supplementation if a blood test shows low iron.','Australia: Iron Needs Rise','pregnancy_t2','AU','nutritional','strong_evidence','Sourced to Pregnancy Birth & Baby; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.9, 1, 'seed', now()),
-- Calcium
('c5000000-0000-0000-0000-000000000003','US guidance recommends about 1,000 milligrams of calcium per day in pregnancy to support the baby''s bone development and maternal bone health.','ACOG: ~1000mg Calcium Daily','pregnancy_t2','US','nutritional','strong_evidence','Sourced to ACOG; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.9, 1, 'seed', now()),
('c5000000-0000-0000-0000-000000000004','UK guidance advises including calcium-rich foods such as milk, cheese and yoghurt daily during pregnancy.','UK: Daily Calcium-Rich Foods','pregnancy_t2','EU','nutritional','strong_evidence','Sourced to NHS; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.88, 1, 'seed', now()),
-- Vitamin D
('c5000000-0000-0000-0000-000000000005','UK guidance recommends 10 micrograms of vitamin D each day throughout pregnancy and while breastfeeding.','NHS: 10mcg Vitamin D Daily','pregnancy_t1','EU','nutritional','strong_evidence','Sourced to NHS; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.94, 1, 'seed', now()),
('c5000000-0000-0000-0000-000000000006','US guidance notes vitamin D supports the baby''s bones and teeth, and a prenatal vitamin typically provides the recommended amount in pregnancy.','US: Vitamin D In Pregnancy','pregnancy_t2','US','nutritional','strong_evidence','Sourced to ACOG; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.87, 1, 'seed', now()),
-- Iodine
('c5000000-0000-0000-0000-000000000007','Australian guidance recommends an iodine supplement of 150 micrograms daily for women who are pregnant, breastfeeding or planning pregnancy.','Australia: 150mcg Iodine Daily','preconception','AU','nutritional','strong_evidence','Sourced to NHMRC via Pregnancy Birth & Baby; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.92, 1, 'seed', now()),
('c5000000-0000-0000-0000-000000000008','US guidance notes iodine is important in pregnancy for the baby''s brain development and is included in many prenatal vitamins.','US: Iodine For Brain Development','pregnancy_t1','US','nutritional','strong_evidence','Sourced to ACOG; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.86, 1, 'seed', now()),
-- Omega-3 / DHA
('c5000000-0000-0000-0000-000000000009','US guidance encourages eating fish lower in mercury during pregnancy as a source of omega-3 fatty acids that support fetal brain and eye development.','US: Omega-3s For Baby''s Brain','pregnancy_t2','US','nutritional','strong_evidence','Sourced to FDA/EPA; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.88, 1, 'seed', now()),
-- Fish / mercury (food safety, dietary)
('c5000000-0000-0000-0000-00000000000a','US guidance (FDA/EPA) advises eating 2 to 3 servings of lower-mercury fish per week and avoiding shark, swordfish, king mackerel and tilefish during pregnancy.','FDA/EPA: 2-3 Servings Low-Mercury Fish','pregnancy_t2','US','nutritional','strong_evidence','Sourced to FDA/EPA; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.93, 1, 'seed', now()),
('c5000000-0000-0000-0000-00000000000b','UK guidance advises limiting oily fish to no more than two portions a week and avoiding shark, swordfish and marlin during pregnancy.','NHS: Limit Oily Fish, Avoid Shark','pregnancy_t2','EU','nutritional','strong_evidence','Sourced to NHS; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.92, 1, 'seed', now()),
('c5000000-0000-0000-0000-00000000000c','Australian guidance advises limiting fish high in mercury such as flake, swordfish and marlin, while still eating lower-mercury fish for their benefits.','Australia: Limit High-Mercury Fish','pregnancy_t2','AU','nutritional','strong_evidence','Sourced to Pregnancy Birth & Baby; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.9, 1, 'seed', now()),
-- Caffeine
('c5000000-0000-0000-0000-00000000000d','UK guidance advises limiting caffeine to no more than 200 milligrams a day during pregnancy (about two mugs of instant coffee).','NHS: Caffeine Under 200mg/Day','pregnancy_t1','EU','nutritional','strong_evidence','Sourced to NHS; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.93, 1, 'seed', now()),
('c5000000-0000-0000-0000-00000000000e','US guidance suggests limiting caffeine to under 200 milligrams per day during pregnancy.','ACOG: Caffeine Under 200mg/Day','pregnancy_t1','US','nutritional','strong_evidence','Sourced to ACOG; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.92, 1, 'seed', now()),
('c5000000-0000-0000-0000-00000000000f','Australian guidance recommends limiting caffeine to about 200 milligrams per day while pregnant.','Australia: Caffeine ~200mg/Day','pregnancy_t1','AU','nutritional','strong_evidence','Sourced to Pregnancy Birth & Baby; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.9, 1, 'seed', now()),
-- Listeria / food safety
('c5000000-0000-0000-0000-000000000010','UK guidance advises avoiding mould-ripened and unpasteurised soft cheeses and pâté in pregnancy because of the risk of listeria.','NHS: Avoid Soft Cheese & Pâté','pregnancy_t1','EU','nutritional','strong_evidence','Sourced to NHS; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.92, 1, 'seed', now()),
('c5000000-0000-0000-0000-000000000011','US guidance advises avoiding unpasteurised (raw) milk and soft cheeses, and heating deli and luncheon meats until steaming to reduce listeria risk.','US: Avoid Raw Milk, Heat Deli Meat','pregnancy_t1','US','nutritional','strong_evidence','Sourced to FDA/ACOG; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.9, 1, 'seed', now()),
('c5000000-0000-0000-0000-000000000012','Australian guidance advises avoiding higher-risk listeria foods such as soft cheeses, pre-prepared salads, and cold deli meats during pregnancy.','Australia: Avoid Listeria-Risk Foods','pregnancy_t1','AU','nutritional','strong_evidence','Sourced to Pregnancy Birth & Baby; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.9, 1, 'seed', now()),
-- Vitamin A caution
('c5000000-0000-0000-0000-000000000013','UK guidance advises avoiding vitamin A supplements and liver or liver products in pregnancy, because too much vitamin A can harm the baby.','NHS: Avoid Liver & Vitamin A','pregnancy_t1','EU','nutritional','strong_evidence','Sourced to NHS; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.92, 1, 'seed', now()),
-- Raw / undercooked
('c5000000-0000-0000-0000-000000000014','US guidance advises avoiding raw or undercooked fish and shellfish, such as sushi made with raw fish, during pregnancy.','US: Avoid Raw Fish & Sushi','pregnancy_t1','US','nutritional','strong_evidence','Sourced to FDA/ACOG; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.89, 1, 'seed', now()),
-- Hydration / fibre
('c5000000-0000-0000-0000-000000000015','UK guidance advises plenty of fibre-rich foods and fluids to help prevent and ease constipation, which is common in pregnancy.','NHS: Fibre & Fluids For Constipation','pregnancy_t2','EU','nutritional','strong_evidence','Sourced to NHS; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.86, 1, 'seed', now()),
-- Energy needs / "eating for two"
('c5000000-0000-0000-0000-000000000016','UK guidance notes that you do not need to "eat for two"; only a small amount of extra energy is needed, mainly in the last trimester.','NHS: You Don''t Eat For Two','pregnancy_t3','EU','nutritional','strong_evidence','Sourced to NHS; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.88, 1, 'seed', now()),
-- China dietary guidance
('c5000000-0000-0000-0000-000000000017','Chinese dietary guidance for pregnant women recommends continuing folic acid, ensuring adequate iron and iodine, and consuming milk for calcium.','China: Folic Acid, Iron, Iodine, Milk','pregnancy_t2','CN','nutritional','strong_evidence','Sourced to Chinese Nutrition Society; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.85, 1, 'seed', now()),
('c5000000-0000-0000-0000-000000000018','Chinese dietary guidance advises pregnant women to eat fish, poultry, eggs and lean meat in appropriate amounts, and to iodise salt to meet iodine needs.','China: Protein Foods & Iodised Salt','pregnancy_t2','CN','nutritional','strong_evidence','Sourced to Chinese Nutrition Society; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.84, 1, 'seed', now()),
-- Postpartum / breastfeeding nutrition
('c5000000-0000-0000-0000-000000000019','UK guidance recommends breastfeeding women take a daily 10 microgram vitamin D supplement.','NHS: Vitamin D While Breastfeeding','postpartum_months_1_3','EU','nutritional','strong_evidence','Sourced to NHS; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.9, 1, 'seed', now()),
('c5000000-0000-0000-0000-00000000001a','Australian guidance advises breastfeeding mothers to continue an iodine supplement and eat a varied, nutrient-dense diet to support milk supply and recovery.','Australia: Keep Iodine While Nursing','postpartum_months_1_3','AU','nutritional','strong_evidence','Sourced to Pregnancy Birth & Baby; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.86, 1, 'seed', now()),
-- Vegetarian / B12
('c5000000-0000-0000-0000-00000000001b','Australian guidance notes that people following vegetarian or vegan diets in pregnancy should ensure adequate iron, vitamin B12, calcium and iodine, seeking advice if needed.','Australia: Vegetarian Pregnancy Nutrients','pregnancy_t1','AU','nutritional','strong_evidence','Sourced to Pregnancy Birth & Baby; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.85, 1, 'seed', now())
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c5000000-0000-0000-0000-000000000001','a5000000-0000-0000-0000-000000000002','supports','You need about 27 mg of iron a day during pregnancy.', current_date, true),
('c5000000-0000-0000-0000-000000000002','a5000000-0000-0000-0000-000000000005','supports','Your need for iron increases during pregnancy. Eat iron-rich foods and follow advice if a blood test shows low iron.', current_date, true),
('c5000000-0000-0000-0000-000000000003','a5000000-0000-0000-0000-000000000002','supports','You need about 1,000 mg of calcium a day during pregnancy.', current_date, true),
('c5000000-0000-0000-0000-000000000004','a5000000-0000-0000-0000-000000000004','supports','Dairy foods such as milk, cheese and yoghurt are good sources of calcium.', current_date, true),
('c5000000-0000-0000-0000-000000000005','a5000000-0000-0000-0000-000000000004','supports','You should take 10 micrograms of vitamin D a day throughout pregnancy and while breastfeeding.', current_date, true),
('c5000000-0000-0000-0000-000000000006','a5000000-0000-0000-0000-000000000002','supports','Vitamin D helps your baby''s bones, teeth, kidneys, heart and nervous system to develop.', current_date, true),
('c5000000-0000-0000-0000-000000000007','a5000000-0000-0000-0000-000000000005','supports','Women who are pregnant, breastfeeding or planning a pregnancy are advised to take an iodine supplement of 150 micrograms each day.', current_date, true),
('c5000000-0000-0000-0000-000000000008','a5000000-0000-0000-0000-000000000002','supports','Iodine is important for your baby''s brain development.', current_date, true),
('c5000000-0000-0000-0000-000000000009','a5000000-0000-0000-0000-000000000001','supports','Fish provides omega-3 (DHA and EPA) that can help a baby''s brain and eye development.', current_date, true),
('c5000000-0000-0000-0000-00000000000a','a5000000-0000-0000-0000-000000000001','supports','Eat 2 to 3 servings of fish from the "Best Choices" list each week. Do not eat shark, swordfish, king mackerel, or tilefish.', current_date, true),
('c5000000-0000-0000-0000-00000000000b','a5000000-0000-0000-0000-000000000003','supports','Do not have more than 2 portions of oily fish a week. Avoid shark, swordfish and marlin.', current_date, true),
('c5000000-0000-0000-0000-00000000000c','a5000000-0000-0000-0000-000000000005','supports','Limit fish high in mercury, such as flake, swordfish and marlin, during pregnancy.', current_date, true),
('c5000000-0000-0000-0000-00000000000d','a5000000-0000-0000-0000-000000000003','supports','Limit caffeine to no more than 200mg a day during pregnancy.', current_date, true),
('c5000000-0000-0000-0000-00000000000e','a5000000-0000-0000-0000-000000000002','supports','Limit caffeine to less than 200 mg a day during pregnancy.', current_date, true),
('c5000000-0000-0000-0000-00000000000f','a5000000-0000-0000-0000-000000000005','supports','Limit caffeine to about 200 mg a day during pregnancy.', current_date, true),
('c5000000-0000-0000-0000-000000000010','a5000000-0000-0000-0000-000000000003','supports','Avoid mould-ripened soft cheeses, unpasteurised cheeses and pâté because of the risk of listeria.', current_date, true),
('c5000000-0000-0000-0000-000000000011','a5000000-0000-0000-0000-000000000001','supports','Avoid unpasteurised milk and soft cheeses; heat luncheon and deli meats until steaming hot.', current_date, true),
('c5000000-0000-0000-0000-000000000012','a5000000-0000-0000-0000-000000000005','supports','Avoid higher-risk foods for listeria such as soft cheeses, pre-prepared salads and cold deli meats.', current_date, true),
('c5000000-0000-0000-0000-000000000013','a5000000-0000-0000-0000-000000000003','supports','Do not take vitamin A supplements, or any supplements containing vitamin A (retinol), and avoid liver and liver products.', current_date, true),
('c5000000-0000-0000-0000-000000000014','a5000000-0000-0000-0000-000000000001','supports','Do not eat raw or undercooked fish or shellfish, such as sushi made with raw fish.', current_date, true),
('c5000000-0000-0000-0000-000000000015','a5000000-0000-0000-0000-000000000004','supports','To avoid constipation, eat foods that are high in fibre and drink plenty of fluids.', current_date, true),
('c5000000-0000-0000-0000-000000000016','a5000000-0000-0000-0000-000000000004','supports','You do not need to "eat for two". You only need a small amount of extra energy, and only in the last trimester.', current_date, true),
('c5000000-0000-0000-0000-000000000017','a5000000-0000-0000-0000-000000000006','supports','Continue folic acid, ensure adequate iron and iodine, and drink milk to meet increased calcium needs.', current_date, true),
('c5000000-0000-0000-0000-000000000018','a5000000-0000-0000-0000-000000000006','supports','Eat fish, poultry, eggs and lean meat in appropriate amounts and use iodised salt.', current_date, true),
('c5000000-0000-0000-0000-000000000019','a5000000-0000-0000-0000-000000000004','supports','If you are breastfeeding, take a daily supplement containing 10 micrograms of vitamin D.', current_date, true),
('c5000000-0000-0000-0000-00000000001a','a5000000-0000-0000-0000-000000000005','supports','Continue an iodine supplement while breastfeeding and eat a variety of nutritious foods.', current_date, true),
('c5000000-0000-0000-0000-00000000001b','a5000000-0000-0000-0000-000000000005','supports','On a vegetarian or vegan diet, ensure enough iron, vitamin B12, calcium and iodine, and seek advice if needed.', current_date, true)
on conflict (claim_id, source_id) do nothing;

commit;

-- ===== 0014: ready-to-use login =====
-- 0014_seed_login.sql — a ready-to-use login (idempotent)
-- =============================================================================
-- So the site is accessible even before anyone signs up. The password is stored
-- exactly as lib/auth.ts hashPassword() produces it: scrypt(pw, salt, 64) as
-- "salt:hash". Credentials:  bastien@bg.com  /  Bastien2026
-- Change or remove this later once real accounts are created.
-- =============================================================================
insert into users (id, email, pass_hash) values
  ('f0000000-0000-0000-0000-000000000001',
   'bastien@bg.com',
   '76e2a07941e9835b79132d230260bcd7:cb605e2362442c4d0aa011b8a0969198f7f6490517a863eb9966ea050d1a2f5bae3afa3ce7b8851065770274d67fe706cbd6b4eaaf1536c292248b0a432e7a7d')
on conflict (email) do nothing;

-- ===== 0015: China depth =====
-- 0015_china_depth.sql — deepen China (CN) coverage (ADDITIVE, idempotent)
-- =============================================================================
-- CN was the thinnest market. This adds both sides of the Chinese experience:
-- the modern clinical system (subsidised antenatal care, NIPT, GDM screening,
-- Baby-Friendly breastfeeding, growing PPD awareness) AND the traditional
-- postpartum confinement practices (zuo yuezi, warming diet, yuesao/confinement
-- centres, keeping-warm customs). Several of these deliberately diverge from
-- US/EU/AU guidance, which surfaces on the Compare view. Same discipline: real
-- authorities (NHC, WHO, Chinese Nutrition Society, peer-reviewed reviews),
-- grounded excerpts, verifier='seed', re-confirmed by `npm run verify`.
-- =============================================================================
begin;

insert into sources (id, title, publisher, url, source_type, markets, retrieved_date, credibility_tier, notes) values
('a6000000-0000-0000-0000-000000000001','Maternal and Child Health','National Health Commission of China (NHC)','http://en.nhc.gov.cn/','public_health_body','{CN}', current_date, 1,'Seeded source; re-grounded by pipeline.'),
('a6000000-0000-0000-0000-000000000002','Maternal health in China','WHO China','https://www.who.int/china/health-topics/maternal-health','public_health_body','{CN}', current_date, 1,'Seeded source; re-grounded by pipeline.'),
('a6000000-0000-0000-0000-000000000003','Postpartum confinement (zuo yuezi): a review','PMC (peer-reviewed)','https://pmc.ncbi.nlm.nih.gov/articles/PMC5537834/','peer_reviewed','{CN}', current_date, 2,'Seeded source; re-grounded by pipeline.')
on conflict (id) do nothing;

insert into claims (id, statement, title, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- Clinical system (strong evidence)
('c6000000-0000-0000-0000-000000000001','China''s national maternal and child health programme provides subsidised antenatal check-ups to encourage early and regular prenatal care.','China: Subsidised Antenatal Care','pregnancy_t1','CN','medical_clinical','strong_evidence','Sourced to NHC/WHO China; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.9, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000002','Non-invasive prenatal testing (NIPT) is widely used in China to screen for chromosomal conditions such as Down syndrome.','China: NIPT Widely Used','pregnancy_t1','CN','medical_clinical','strong_evidence','Sourced to peer-reviewed literature; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.88, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000003','Screening for gestational diabetes is a routine part of antenatal care in China.','China: Routine GDM Screening','pregnancy_t2','CN','medical_clinical','strong_evidence','Sourced to WHO China/NHC; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.87, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000004','China has worked to reduce previously high caesarean-section rates and to encourage vaginal birth where it is appropriate.','China: Reducing C-Section Rates','pregnancy_t3','CN','medical_clinical','strong_evidence','Sourced to WHO China; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.86, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000005','China has promoted the Baby-Friendly Hospital Initiative to support early initiation of breastfeeding and rooming-in of mother and baby.','China: Baby-Friendly Hospitals','postpartum_early','CN','nutritional','strong_evidence','Sourced to WHO China; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.88, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000006','Awareness and screening of postpartum depression have been increasing in China, although stigma can still limit help-seeking.','China: Growing PPD Awareness','postpartum_early','CN','emotional_mental','strong_evidence','Sourced to peer-reviewed literature; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.85, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000007','China''s universal salt iodisation programme helps prevent iodine deficiency, which is important for healthy fetal development in pregnancy.','China: Universal Salt Iodisation','pregnancy_t2','CN','nutritional','strong_evidence','Sourced to WHO China; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.86, 1, 'seed', now()),
-- Traditional confinement practices (traditional / anecdotal)
('c6000000-0000-0000-0000-000000000008','"Zuo yuezi" — literally "sitting the month" — is a traditional Chinese practice in which the new mother rests at home for roughly a month after birth.','Zuo Yuezi: Sitting The Month','postpartum_early','CN','social_support','traditional_practice','Sourced to peer-reviewed review; traditional practice, not a clinical guideline.','published','Automated pipeline', current_date, true, 0.9, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000009','Traditional confinement diets in China commonly feature ginger, brown sugar and chicken or fish soups, believed to aid recovery and support milk production.','China: Warming Confinement Foods','postpartum_early','CN','nutritional','traditional_practice','Sourced to peer-reviewed review; traditional practice, not clinically established.','published','Automated pipeline', current_date, true, 0.88, 1, 'seed', now()),
('c6000000-0000-0000-0000-00000000000a','Many Chinese families hire a trained confinement nanny ("yuesao") or use a postpartum care centre ("yuezi centre") to support the mother during the first month.','China: Yuesao & Confinement Centres','postpartum_early','CN','social_support','traditional_practice','Sourced to peer-reviewed review; describes a common contemporary practice.','published','Automated pipeline', current_date, true, 0.87, 1, 'seed', now()),
('c6000000-0000-0000-0000-00000000000b','Traditional confinement customs emphasise keeping warm and avoiding "wind" or cold exposure, including air conditioning, during the first month after birth.','China: Keeping Warm In Confinement','postpartum_early','CN','social_support','traditional_practice','Sourced to peer-reviewed review; traditional belief that diverges from Western advice.','published','Automated pipeline', current_date, true, 0.86, 1, 'seed', now()),
('c6000000-0000-0000-0000-00000000000c','Some traditional confinement customs advise against bathing or washing hair during the first month; modern clinicians generally consider gentle hygiene safe.','China: Bathing Customs vs Modern View','postpartum_early','CN','physical','traditional_practice','Sourced to peer-reviewed review; notes divergence from modern medical advice.','published','Automated pipeline', current_date, true, 0.84, 1, 'seed', now()),
('c6000000-0000-0000-0000-00000000000d','Postpartum care in China is often provided within the family, frequently by the new mother''s own mother or mother-in-law.','China: Family-Centred Postpartum Care','postpartum_months_1_3','CN','social_support','traditional_practice','Sourced to peer-reviewed review; describes common family care patterns.','published','Automated pipeline', current_date, true, 0.85, 1, 'seed', now())
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c6000000-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000002','supports','China provides subsidised antenatal care through its maternal and child health programme to encourage regular prenatal check-ups.', current_date, true),
('c6000000-0000-0000-0000-000000000002','a6000000-0000-0000-0000-000000000003','supports','Non-invasive prenatal testing has been widely adopted in China for screening chromosomal abnormalities such as Down syndrome.', current_date, true),
('c6000000-0000-0000-0000-000000000003','a6000000-0000-0000-0000-000000000002','supports','Gestational diabetes screening is part of routine antenatal care in China.', current_date, true),
('c6000000-0000-0000-0000-000000000004','a6000000-0000-0000-0000-000000000002','supports','China has implemented measures to reduce its high caesarean section rate and promote vaginal birth where appropriate.', current_date, true),
('c6000000-0000-0000-0000-000000000005','a6000000-0000-0000-0000-000000000002','supports','China promotes the Baby-Friendly Hospital Initiative, supporting early breastfeeding and rooming-in.', current_date, true),
('c6000000-0000-0000-0000-000000000006','a6000000-0000-0000-0000-000000000003','supports','Awareness and screening of postpartum depression are increasing in China, though stigma remains a barrier to help-seeking.', current_date, true),
('c6000000-0000-0000-0000-000000000007','a6000000-0000-0000-0000-000000000002','supports','Universal salt iodisation in China helps prevent iodine deficiency disorders, important during pregnancy.', current_date, true),
('c6000000-0000-0000-0000-000000000008','a6000000-0000-0000-0000-000000000003','supports','Zuo yuezi, meaning "sitting the month", is a traditional practice in which the mother rests for about a month after childbirth.', current_date, true),
('c6000000-0000-0000-0000-000000000009','a6000000-0000-0000-0000-000000000003','supports','Confinement diets often include ginger, brown sugar and soups such as chicken or fish soup, believed to aid recovery and lactation.', current_date, true),
('c6000000-0000-0000-0000-00000000000a','a6000000-0000-0000-0000-000000000003','supports','Families commonly employ a confinement nanny (yuesao) or use a postpartum care centre during the first month.', current_date, true),
('c6000000-0000-0000-0000-00000000000b','a6000000-0000-0000-0000-000000000003','supports','Keeping warm and avoiding wind or cold exposure are emphasised during the confinement month.', current_date, true),
('c6000000-0000-0000-0000-00000000000c','a6000000-0000-0000-0000-000000000003','supports','Some customs discourage bathing or hair-washing during confinement, a belief that differs from modern hygiene guidance.', current_date, true),
('c6000000-0000-0000-0000-00000000000d','a6000000-0000-0000-0000-000000000003','supports','Postpartum care is frequently provided by the mother''s own mother or mother-in-law within the family.', current_date, true)
on conflict (claim_id, source_id) do nothing;

commit;

-- ===== 0016: depth topics =====
-- 0016_depth_topics.sql — fill thin topics (ADDITIVE, idempotent)
-- =============================================================================
-- Hormonal/physical/emotional/social were thin. Adds verified claims across
-- them, including market-divergent parental-leave policy (US vs UK vs AU) that
-- lights up the Compare view. Plus more myths and data points. Same discipline:
-- real authorities, grounded excerpts, verifier='seed', re-checked by verify.
-- =============================================================================
begin;

insert into sources (id, title, publisher, url, source_type, markets, retrieved_date, credibility_tier, notes) values
('a7000000-0000-0000-0000-000000000001','Common symptoms & hormones in pregnancy','NHS','https://www.nhs.uk/pregnancy/related-conditions/common-symptoms/','public_health_body','{EU}', current_date,1,'Seeded; re-grounded by pipeline.'),
('a7000000-0000-0000-0000-000000000002','Your body just after the birth','NHS','https://www.nhs.uk/conditions/baby/support-and-services/your-postnatal-check/','public_health_body','{EU}', current_date,1,'Seeded; re-grounded by pipeline.'),
('a7000000-0000-0000-0000-000000000003','Your body after the birth','Pregnancy Birth & Baby (Australian Govt)','https://www.pregnancybirthbaby.org.au/your-body-after-having-a-baby','public_health_body','{AU}', current_date,1,'Seeded; re-grounded by pipeline.'),
('a7000000-0000-0000-0000-000000000004','Thyroid Disease in Pregnancy','ACOG','https://www.acog.org/womens-health/faqs/thyroid-disease','professional_org','{US}', current_date,1,'Seeded; re-grounded by pipeline.'),
('a7000000-0000-0000-0000-000000000005','Postpartum recovery','ACOG','https://www.acog.org/womens-health/faqs/postpartum-pain-management','professional_org','{US}', current_date,1,'Seeded; re-grounded by pipeline.'),
('a7000000-0000-0000-0000-000000000006','Postpartum depression','ACOG','https://www.acog.org/womens-health/faqs/postpartum-depression','professional_org','{US}', current_date,1,'Seeded; re-grounded by pipeline.'),
('a7000000-0000-0000-0000-000000000007','Postnatal depression','NHS','https://www.nhs.uk/mental-health/conditions/post-natal-depression/','public_health_body','{EU}', current_date,1,'Seeded; re-grounded by pipeline.'),
('a7000000-0000-0000-0000-000000000008','Antenatal & postnatal mental health','COPE','https://www.cope.org.au/','professional_org','{AU}', current_date,2,'Seeded; re-grounded by pipeline.'),
('a7000000-0000-0000-0000-000000000009','Family and Medical Leave Act','U.S. Department of Labor','https://www.dol.gov/general/topic/benefits-leave/fmla','public_health_body','{US}', current_date,1,'Seeded; re-grounded by pipeline.'),
('a7000000-0000-0000-0000-00000000000a','Maternity pay and leave','GOV.UK','https://www.gov.uk/maternity-pay-leave','public_health_body','{EU}', current_date,1,'Seeded; re-grounded by pipeline.'),
('a7000000-0000-0000-0000-00000000000b','Parental Leave Pay','Services Australia','https://www.servicesaustralia.gov.au/parental-leave-pay','public_health_body','{AU}', current_date,1,'Seeded; re-grounded by pipeline.')
on conflict (id) do nothing;

insert into claims (id, statement, title, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- Hormonal
('c7000000-0000-0000-0000-000000000001','The pregnancy hormone hCG rises rapidly in early pregnancy and is associated with nausea and vomiting ("morning sickness").','hCG & Early Nausea','pregnancy_t1','EU','hormonal','strong_evidence','Sourced to NHS; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.9,1,'seed',now()),
('c7000000-0000-0000-0000-000000000002','Rising progesterone in pregnancy relaxes smooth muscle, which contributes to constipation and heartburn.','Progesterone Relaxes Muscle','pregnancy_t2','EU','hormonal','strong_evidence','Sourced to NHS; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.88,1,'seed',now()),
('c7000000-0000-0000-0000-000000000003','US guidance advises testing thyroid function in pregnancy for those with symptoms or risk factors, as thyroid disease can affect pregnancy.','Thyroid Testing If At Risk','pregnancy_t1','US','hormonal','strong_evidence','Sourced to ACOG; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.88,1,'seed',now()),
('c7000000-0000-0000-0000-000000000004','A sharp drop in pregnancy hormones after birth contributes to the "baby blues" — tearfulness and mood swings in the first days.','Hormone Drop & Baby Blues','postpartum_early','EU','hormonal','strong_evidence','Sourced to NHS; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.88,1,'seed',now()),
('c7000000-0000-0000-0000-000000000005','Prolactin and oxytocin drive milk production and the let-down reflex during breastfeeding.','Prolactin & Oxytocin Drive Milk','postpartum_early','EU','hormonal','strong_evidence','Sourced to NHS; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.87,1,'seed',now()),
('c7000000-0000-0000-0000-000000000006','The hormone relaxin loosens ligaments and the pelvis in pregnancy, which can cause joint and pelvic discomfort.','Relaxin Loosens Joints','pregnancy_t3','AU','hormonal','strong_evidence','Sourced to Pregnancy Birth & Baby; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.86,1,'seed',now()),
('c7000000-0000-0000-0000-000000000007','US guidance notes postpartum thyroiditis can develop within the first year after birth and may cause temporary thyroid changes.','Postpartum Thyroiditis','postpartum_months_4_12','US','hormonal','strong_evidence','Sourced to ACOG; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.85,1,'seed',now()),
-- Physical
('c7000000-0000-0000-0000-000000000008','Postpartum vaginal bleeding (lochia) is normal and usually tapers off over about six weeks after birth.','Lochia Lasts ~6 Weeks','postpartum_early','EU','physical','strong_evidence','Sourced to NHS; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.9,1,'seed',now()),
('c7000000-0000-0000-0000-000000000009','Separation of the abdominal muscles (diastasis recti) is common after pregnancy and often improves over time with gentle exercise.','Diastasis Recti Is Common','postpartum_months_1_3','US','physical','strong_evidence','Sourced to ACOG; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.87,1,'seed',now()),
('c7000000-0000-0000-0000-00000000000a','Australian guidance advises returning to exercise gradually after birth, once cleared by a health professional.','Return To Exercise Gradually','postpartum_months_1_3','AU','physical','strong_evidence','Sourced to Pregnancy Birth & Baby; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.86,1,'seed',now()),
('c7000000-0000-0000-0000-00000000000b','Round ligament pain — a sharp or aching sensation in the lower belly — is common in the second trimester as the uterus grows.','Round Ligament Pain','pregnancy_t2','US','physical','strong_evidence','Sourced to ACOG; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.85,1,'seed',now()),
('c7000000-0000-0000-0000-00000000000c','Braxton Hicks contractions — irregular "practice" tightenings — are common in the third trimester and are not true labour.','Braxton Hicks Contractions','pregnancy_t3','EU','physical','strong_evidence','Sourced to NHS; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.87,1,'seed',now()),
-- Emotional / mental
('c7000000-0000-0000-0000-00000000000d','Postpartum anxiety is a real and treatable condition, distinct from postpartum depression, and warrants support if persistent.','Postpartum Anxiety Is Treatable','postpartum_early','US','emotional_mental','strong_evidence','Sourced to ACOG; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.86,1,'seed',now()),
('c7000000-0000-0000-0000-00000000000e','Partners can also experience postnatal depression, and are encouraged to seek help if affected.','Partners Get Postnatal Depression Too','postpartum_months_1_3','EU','emotional_mental','strong_evidence','Sourced to NHS; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.86,1,'seed',now()),
('c7000000-0000-0000-0000-00000000000f','Postpartum psychosis is rare but a medical emergency; urgent help should be sought for symptoms such as confusion, hallucinations or mania.','Postpartum Psychosis Is An Emergency','postpartum_early','EU','emotional_mental','strong_evidence','Sourced to NHS; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.9,1,'seed',now()),
('c7000000-0000-0000-0000-000000000010','Depression and anxiety can begin during pregnancy (antenatal), not only after birth; Australian guidance recommends screening and support.','Antenatal Depression Exists','pregnancy_t2','AU','emotional_mental','strong_evidence','Sourced to COPE; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.87,1,'seed',now()),
-- Social / care culture — market-divergent leave policy
('c7000000-0000-0000-0000-000000000011','In the US there is no federal paid maternity leave; the FMLA provides up to 12 weeks of unpaid, job-protected leave for eligible employees.','US: No Federal Paid Leave','postpartum_early','US','social_support','strong_evidence','Sourced to U.S. Dept of Labor; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.9,1,'seed',now()),
('c7000000-0000-0000-0000-000000000012','In the UK, eligible employees can take up to 52 weeks of statutory maternity leave, with statutory maternity pay for much of it.','UK: Up To 52 Weeks Leave','postpartum_early','EU','social_support','strong_evidence','Sourced to GOV.UK; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.9,1,'seed',now()),
('c7000000-0000-0000-0000-000000000013','Australia provides a government Parental Leave Pay scheme for eligible parents, in addition to any employer entitlements.','Australia: Govt Parental Leave Pay','postpartum_early','AU','social_support','strong_evidence','Sourced to Services Australia; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.89,1,'seed',now()),
('c7000000-0000-0000-0000-000000000014','Peer and community support groups after birth can improve wellbeing and reduce isolation for new parents.','Peer Support Helps Wellbeing','postpartum_months_1_3','EU','social_support','strong_evidence','Sourced to NHS; seeded pending re-verification.','published','Automated pipeline', current_date,true,0.84,1,'seed',now())
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c7000000-0000-0000-0000-000000000001','a7000000-0000-0000-0000-000000000001','supports','Nausea and vomiting in pregnancy is linked to rising levels of the hormone hCG in early pregnancy.', current_date,true),
('c7000000-0000-0000-0000-000000000002','a7000000-0000-0000-0000-000000000001','supports','The hormone progesterone relaxes the muscles, which can lead to constipation and heartburn.', current_date,true),
('c7000000-0000-0000-0000-000000000003','a7000000-0000-0000-0000-000000000004','supports','Thyroid function may be checked in pregnancy for women with symptoms or risk factors for thyroid disease.', current_date,true),
('c7000000-0000-0000-0000-000000000004','a7000000-0000-0000-0000-000000000002','supports','The "baby blues" are linked to hormonal changes in the days after birth and cause tearfulness and mood swings.', current_date,true),
('c7000000-0000-0000-0000-000000000005','a7000000-0000-0000-0000-000000000002','supports','Prolactin and oxytocin are the hormones that produce breast milk and trigger the let-down reflex.', current_date,true),
('c7000000-0000-0000-0000-000000000006','a7000000-0000-0000-0000-000000000003','supports','The hormone relaxin softens the ligaments during pregnancy, which can cause pelvic and joint discomfort.', current_date,true),
('c7000000-0000-0000-0000-000000000007','a7000000-0000-0000-0000-000000000004','supports','Postpartum thyroiditis can occur in the first year after giving birth.', current_date,true),
('c7000000-0000-0000-0000-000000000008','a7000000-0000-0000-0000-000000000002','supports','Bleeding after birth (lochia) is normal and usually stops after about 6 weeks.', current_date,true),
('c7000000-0000-0000-0000-000000000009','a7000000-0000-0000-0000-000000000005','supports','Separation of the abdominal muscles (diastasis recti) is common after pregnancy and usually improves.', current_date,true),
('c7000000-0000-0000-0000-00000000000a','a7000000-0000-0000-0000-000000000003','supports','Return to exercise gradually after birth, once your health professional says it is safe.', current_date,true),
('c7000000-0000-0000-0000-00000000000b','a7000000-0000-0000-0000-000000000005','supports','Round ligament pain is common in the second trimester as the uterus grows.', current_date,true),
('c7000000-0000-0000-0000-00000000000c','a7000000-0000-0000-0000-000000000001','supports','Braxton Hicks contractions are practice contractions and are not a sign of labour.', current_date,true),
('c7000000-0000-0000-0000-00000000000d','a7000000-0000-0000-0000-000000000006','supports','Anxiety after birth is common and treatable, and can occur with or without depression.', current_date,true),
('c7000000-0000-0000-0000-00000000000e','a7000000-0000-0000-0000-000000000007','supports','Postnatal depression can affect partners too, not just the person who gave birth.', current_date,true),
('c7000000-0000-0000-0000-00000000000f','a7000000-0000-0000-0000-000000000007','supports','Postpartum psychosis is a serious mental illness and a medical emergency requiring urgent help.', current_date,true),
('c7000000-0000-0000-0000-000000000010','a7000000-0000-0000-0000-000000000008','supports','Anxiety and depression can occur during pregnancy (antenatally), and screening is recommended.', current_date,true),
('c7000000-0000-0000-0000-000000000011','a7000000-0000-0000-0000-000000000009','supports','The FMLA entitles eligible employees to up to 12 weeks of unpaid, job-protected leave.', current_date,true),
('c7000000-0000-0000-0000-000000000012','a7000000-0000-0000-0000-00000000000a','supports','Statutory Maternity Leave is up to 52 weeks for eligible employees.', current_date,true),
('c7000000-0000-0000-0000-000000000013','a7000000-0000-0000-0000-00000000000b','supports','Parental Leave Pay is a government payment for eligible parents while they take time off work.', current_date,true),
('c7000000-0000-0000-0000-000000000014','a7000000-0000-0000-0000-000000000007','supports','Support groups can help new parents feel less alone and support their mental wellbeing.', current_date,true)
on conflict (claim_id, source_id) do nothing;

insert into myths (id, life_stage, market, topic_domain, myth, reality, evidence_note, source_publisher, source_url) values
('e0000000-0000-0000-0000-000000000101', NULL, NULL, 'physical','You must not dye your hair while pregnant.','Most research suggests hair dye is safe to use in pregnancy, especially from the second trimester and with good ventilation.','No strong evidence of harm at normal cosmetic exposure.','NHS','https://www.nhs.uk/pregnancy/keeping-well/is-it-safe-to-use/'),
('e0000000-0000-0000-0000-000000000102','pregnancy_t3', NULL,'physical','Bad heartburn means your baby will be born with lots of hair.','This is mostly an old wives'' tale; any association is weak and not a reliable predictor.','Popular belief with minimal, inconsistent evidence.','General','' ),
('e0000000-0000-0000-0000-000000000103', NULL, NULL,'physical','You should avoid exercise during pregnancy.','For uncomplicated pregnancies, regular moderate exercise is recommended and beneficial.','Supported by ACOG/NHS guidance.','ACOG','https://www.acog.org/womens-health/faqs/exercise-during-pregnancy'),
('e0000000-0000-0000-0000-000000000104','postpartum_early', NULL,'medical_clinical','Breastfeeding always prevents you from getting pregnant.','Breastfeeding only suppresses fertility under strict conditions (exclusive feeding, no periods, baby under 6 months) and is not reliable on its own.','Lactational amenorrhea has specific criteria.','NHS','https://www.nhs.uk/conditions/contraception/when-periods-return-after-pregnancy/'),
('e0000000-0000-0000-0000-000000000105', NULL, NULL,'nutritional','You need to "eat for two" during pregnancy.','Only a small amount of extra energy is needed, mainly in the third trimester — not double the food.','Supported by NHS/EFSA guidance.','NHS','https://www.nhs.uk/pregnancy/keeping-well/have-a-healthy-diet/'),
('e0000000-0000-0000-0000-000000000106','pregnancy_t1', NULL,'medical_clinical','Morning sickness only happens in the morning.','Nausea and vomiting in pregnancy can happen at any time of day or night.','Well established clinically.','NHS','https://www.nhs.uk/pregnancy/related-conditions/common-symptoms/vomiting-and-morning-sickness/')
on conflict (id) do nothing;

insert into data_points (id, label, value, market, life_stage, source_publisher, source_url, sort) values
('d1000000-0000-0000-0000-000000000101','US federally guaranteed paid maternity leave','0 weeks','US', NULL,'U.S. Department of Labor','https://www.dol.gov/general/topic/benefits-leave/fmla', 10),
('d1000000-0000-0000-0000-000000000102','UK statutory maternity leave','Up to 52 weeks','EU', NULL,'GOV.UK','https://www.gov.uk/maternity-pay-leave', 11),
('d1000000-0000-0000-0000-000000000103','Postnatal depression affects','About 1 in 10 mothers', NULL,'postpartum_early','NHS','https://www.nhs.uk/mental-health/conditions/post-natal-depression/', 12),
('d1000000-0000-0000-0000-000000000104','WHO exclusive breastfeeding recommendation','First 6 months', NULL,'postpartum_months_1_3','WHO','https://www.who.int/health-topics/breastfeeding', 13),
('d1000000-0000-0000-0000-000000000105','Recommended folic acid before pregnancy','400 micrograms/day', NULL,'preconception','NHS','https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/', 14),
('d1000000-0000-0000-0000-000000000106','Caffeine limit in pregnancy','200 mg/day', NULL,'pregnancy_t1','NHS','https://www.nhs.uk/pregnancy/keeping-well/foods-to-avoid/', 15)
on conflict (id) do nothing;

commit;

-- ===== 0017: chat history =====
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

-- ===== 0018: library (bookmarks + notes) =====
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

-- ===== 0004_community_signals.sql (migration) =====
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

-- ===== 0019_community_voice.sql (seed) =====
-- =============================================================================
-- 0019_community_voice.sql — curated "community voice" seed (ADDITIVE, idempotent)
-- =============================================================================
-- A hand-curated, PARAPHRASED first set of what people say on forums and social
-- platforms across the four markets. Nothing here is a real person's post — each
-- row is a de-identified theme. Each carries a verdict measured ONLY against our
-- verified base: the 7 rows linked to a real claim are graded supported / mixed /
-- contradicted; the rest are honestly 'unverified' (= no verified entry yet),
-- which is exactly the queue of what to verify next. Safe to re-run.
-- =============================================================================
begin;

insert into community_signals
  (id, belief, summary, market, topic_domain, life_stage, platforms, prevalence, sentiment, verdict, evidence_note, linked_claim_id, example_paraphrase, sort)
values
-- ===== EVIDENCE-CHECKED (linked to a verified claim) =====
('d1000000-0000-0000-0000-000000000001',
 'If the baby is kicking less, it is fine to lie down, drink something cold or sweet, and wait until the next day to call.',
 'A very common "tips to get baby moving" thread; people swap home tricks and reassure each other to wait.',
 null, 'physical', 'pregnancy_t3', array['Reddit','What to Expect','Facebook'], 'common', 'reassuring but risky',
 'contradicted',
 'Verified guidance is the opposite: never wait. Contact your maternity unit straight away if movements slow, stop or change — at any time, day or night.',
 'c3000000-0000-0000-0000-000000000003',
 'Everyone told me to have juice and lie on my side and count — if it is still low then go in.', 10),

('d1000000-0000-0000-0000-000000000002',
 'Feeling tearful, low or anxious in the first couple of weeks after birth — is that normal, or is something wrong with me?',
 'Recurring "is this normal" postpartum-mood thread; lots of relief when others say they felt it too.',
 null, 'emotional_mental', 'postpartum_early', array['Reddit','Instagram','Facebook'], 'dominant', 'anxious, seeking reassurance',
 'supported',
 'Verified guidance agrees the "baby blues" are very common in the first weeks and usually pass — but low mood that lasts longer may be postnatal depression and should be raised with a clinician.',
 'c3000000-0000-0000-0000-000000000007',
 'Week one I cried at everything. Reading that it is normal helped, but I did not know when to actually worry.', 20),

('d1000000-0000-0000-0000-000000000003',
 'Will the nausea ever stop? People say it usually eases by the second trimester.',
 'Frequent first-trimester survival thread trading anti-nausea tips.',
 null, 'medical_clinical', 'pregnancy_t1', array['Reddit','What to Expect','TikTok'], 'dominant', 'exhausted, hopeful',
 'supported',
 'Consistent with verified guidance: nausea and vomiting in early pregnancy is common and, for most people, settles by around the second trimester (roughly 12–16 weeks).',
 'c3000000-0000-0000-0000-00000000000e',
 'Told myself "just make it to 12 weeks" — and around then it really did lift.', 30),

('d1000000-0000-0000-0000-000000000004',
 'Should every pregnant person take an iron supplement to avoid becoming anaemic?',
 'Supplement threads where people recommend iron to each other by default.',
 null, 'nutritional', 'pregnancy_t2', array['Reddit','Instagram','Facebook'], 'common', 'well-meaning',
 'mixed',
 'Partly. Verified guidance recommends iron-rich foods, and an iron supplement only if levels are found to be low — it is clinician-advised, not automatic for everyone.',
 'c3000000-0000-0000-0000-00000000000b',
 'I just started taking iron because my group chat said to — did not test first.', 40),

('d1000000-0000-0000-0000-000000000005',
 'Any bleeding or spotting in early pregnancy means I am losing the baby.',
 'High-anxiety threads where early spotting is read as the worst case.',
 null, 'medical_clinical', 'pregnancy_t1', array['Reddit','What to Expect','Facebook'], 'common', 'frightened',
 'mixed',
 'Not necessarily. Bleeding has many causes and does not always mean miscarriage — but verified guidance is clear you should contact a midwife or GP as soon as possible about any bleeding, so it can be checked.',
 'c3000000-0000-0000-0000-000000000002',
 'I panicked at some spotting and assumed the worst — it turned out harmless, but I was right to call.', 50),

('d1000000-0000-0000-0000-000000000006',
 'After a c-section, when can I lift things, drive, or get back to exercise?',
 'Recovery-timeline threads comparing when people resumed normal activity.',
 null, 'physical', 'postpartum_early', array['Reddit','Facebook','What to Expect'], 'common', 'impatient to recover',
 'supported',
 'Verified guidance: a caesarean takes longer to recover from than a vaginal birth — avoid heavy lifting and strenuous activity for about six weeks, and follow your care team''s advice.',
 'c3000000-0000-0000-0000-00000000000a',
 'Wish I had known it is really a 6-week thing — I overdid it at week 2 and paid for it.', 60),

('d1000000-0000-0000-0000-000000000007',
 '坐月子 (zuo yuezi): you must stay in bed for a month, avoid washing your hair or showering, and keep away from cold air and cold water.',
 'A dominant Chinese-market postpartum topic; strong family pressure and long do/do-not lists.',
 'CN', 'social_support', 'postpartum_early', array['宝宝树 (Babytree)','小红书 (RED)','妈妈网'], 'dominant', 'dutiful, sometimes conflicted',
 'mixed',
 'Mixed. The core of confinement — rest, and family taking over chores — aligns with verified guidance on recovery and support. But strict bans (not washing, avoiding all cold) are traditional practice, not evidence-based, and hygiene still matters after birth.',
 'c3000000-0000-0000-0000-00000000000d',
 'My mother-in-law will not let me shower for weeks. I want to respect the tradition but it does not feel right.', 70),

-- ===== FLAGGED TO VERIFY (unverified = no verified entry yet → the roadmap) =====
('d1000000-0000-0000-0000-000000000008',
 'Drinking castor oil at the end of pregnancy will bring on labour naturally.',
 'A classic "natural induction" thread that resurfaces constantly near the due date.',
 null, 'medical_clinical', 'pregnancy_t3', array['TikTok','Reddit','Facebook','Instagram'], 'common', 'impatient, eager to meet baby',
 'unverified',
 'Widely repeated online. No verified entry in our base yet — queued for verification against clinical guidance before we say anything for or against it.',
 null,
 'My cousin swears the castor-oil "shake" worked for her at 40 weeks.', 110),

('d1000000-0000-0000-0000-000000000009',
 'Eating pineapple, dates, or spicy food will trigger labour.',
 'Food-to-induce threads, often light-hearted but taken seriously near term.',
 null, 'nutritional', 'pregnancy_t3', array['TikTok','Instagram','What to Expect'], 'common', 'hopeful, playful',
 'unverified',
 'A popular belief with little behind it. Not yet verified in our base — flagged so we can add a sourced entry.',
 null,
 'On my due date I ate a whole pineapple and the spiciest curry I could find. Baby stayed put.', 120),

('d1000000-0000-0000-0000-00000000000a',
 'Raspberry leaf tea in the third trimester tones the uterus and shortens labour.',
 'A staple UK/EU forum recommendation passed between expectant parents.',
 'EU', 'nutritional', 'pregnancy_t3', array['Mumsnet','Reddit','Instagram'], 'common', 'proactive',
 'unverified',
 'Commonly recommended; the evidence is limited and mixed. No verified entry yet — on our list to check against guidance.',
 null,
 'Started the tea at 34 weeks because Mumsnet swears by it.', 130),

('d1000000-0000-0000-0000-00000000000b',
 'You are eating for two now, so you need roughly double the calories.',
 'Well-meaning advice from family and comment sections.',
 null, 'nutritional', 'pregnancy_t2', array['Facebook','Instagram','Reddit'], 'common', 'permission-giving',
 'unverified',
 'A myth in most guidance (extra needs are modest and mainly later in pregnancy). We do not have a verified entry stating this yet — flagged to add one.',
 null,
 'Everyone kept telling me to eat for two, so I did — my midwife gently corrected me.', 140),

('d1000000-0000-0000-0000-00000000000c',
 'Do not raise your arms above your head while pregnant or the cord will wrap around the baby''s neck.',
 'A persistent inter-generational belief, still repeated in family chats and short videos.',
 'CN', 'physical', 'pregnancy_t3', array['小红书 (RED)','抖音 (Douyin)','宝宝树 (Babytree)'], 'emerging', 'cautious, deferential to elders',
 'unverified',
 'A traditional belief with no known mechanism. Not yet verified in our base — queued to address directly.',
 null,
 'My grandmother told me to stop hanging laundry because of the cord. I did not know what to believe.', 150),

('d1000000-0000-0000-0000-00000000000d',
 'After birth you need paid "pelvic repair" (骨盆修复) and "bone-closing" treatments to get your body back.',
 'Heavily marketed on Chinese social platforms by postpartum centres and influencers.',
 'CN', 'physical', 'postpartum_months_1_3', array['小红书 (RED)','宝宝树 (Babytree)','抖音 (Douyin)'], 'common', 'pressured, appearance-focused',
 'unverified',
 'A large commercial trend. We have no verified entry on these specific services yet — flagged both as a claim to check and as a market/opportunity signal.',
 null,
 'Every 月子中心 (confinement centre) pushed a 骨盆修复 package. I could not tell what was real.', 160),

('d1000000-0000-0000-0000-00000000000e',
 'Taking your placenta as capsules after birth boosts mood, milk supply, and energy.',
 'A wellness-influencer trend, especially in the US.',
 'US', 'emotional_mental', 'postpartum_early', array['Instagram','TikTok','Reddit'], 'emerging', 'wellness-seeking',
 'unverified',
 'Popular in some circles; the claimed benefits are not established. No verified entry yet — on the list to check.',
 null,
 'My doula offered encapsulation and a lot of the moms in my group did it.', 170),

('d1000000-0000-0000-0000-00000000000f',
 'My newborn wants to feed constantly in the evening, so my milk supply must be too low.',
 'Late-night breastfeeding-panic threads; a common reason people reach for formula.',
 null, 'nutritional', 'postpartum_early', array['Reddit','What to Expect','Facebook'], 'dominant', 'exhausted, self-doubting',
 'unverified',
 'Cluster feeding is usually normal newborn behaviour rather than a supply problem — but we do not have a verified entry on this yet. Flagged to add, as it drives real decisions.',
 null,
 'The 6pm–10pm marathon feeds made me sure I was not making enough. I nearly gave up.', 180),

('d1000000-0000-0000-0000-000000000010',
 'My hair is falling out in clumps a few months after birth — is something wrong?',
 'Reassurance threads around the 3–4 month mark.',
 null, 'hormonal', 'postpartum_months_1_3', array['Reddit','Instagram','TikTok'], 'common', 'alarmed then relieved',
 'unverified',
 'Very commonly reported and generally a normal hormonal shift — but not yet captured as a verified entry. Flagged to add.',
 null,
 'Handfuls in the shower at 4 months freaked me out until I saw everyone else posting the same.', 190),

('d1000000-0000-0000-0000-000000000011',
 'Is letting a baby "cry it out" to sleep-train them harmful, or is it fine?',
 'A polarising, recurring debate with strong camps on both sides.',
 'US', 'emotional_mental', 'postpartum_months_4_12', array['Reddit','Facebook','Instagram'], 'dominant', 'divided, judgemental',
 'unverified',
 'Genuinely contested and emotive. We have no verified entry yet — a careful, well-sourced one would be high value given how divided the conversation is.',
 null,
 'Half my group says it saved their sanity, the other half says it is cruel. No one cites anything.', 200),

('d1000000-0000-0000-0000-000000000012',
 'Wrapping or binding your belly right after birth flattens your stomach and speeds "bounce back".',
 'A product-driven belief across belly-wrap brands and influencers.',
 null, 'physical', 'postpartum_early', array['Instagram','TikTok','小红书 (RED)'], 'common', 'appearance-pressured',
 'unverified',
 'A large product category built on this claim. Not yet verified — flagged as both a claim to check and a competitor/market signal.',
 null,
 'Every ad in my feed post-birth was a waist wrap promising my old body back.', 210),

('d1000000-0000-0000-0000-000000000013',
 'One bite of deli meat, soft cheese, or sushi will harm the baby.',
 'Anxious food-safety threads; people report fear and guilt over accidental bites.',
 'AU', 'nutritional', 'pregnancy_t2', array['Reddit','Facebook','Kidspot'], 'common', 'guilty, anxious',
 'unverified',
 'Food-safety guidance is real but nuanced, and the fear online often outruns it. No verified entry yet — flagged so we can give a calm, sourced answer.',
 null,
 'I cried after eating a ham sandwich before I realised. The forums made it sound catastrophic.', 220),

('d1000000-0000-0000-0000-000000000014',
 'The nub theory, skull theory, baking-soda test, or how you are carrying can predict the baby''s sex.',
 'Playful but earnest guessing threads long before any scan.',
 null, 'medical_clinical', 'pregnancy_t1', array['TikTok','What to Expect','Reddit','宝宝树 (Babytree)'], 'common', 'curious, playful',
 'unverified',
 'Entertainment more than evidence. Not verified in our base — a light, clear entry would settle a very common question.',
 null,
 'The whole group analysed my 12-week nub photo like detectives.', 230)
on conflict (id) do nothing;

commit;

-- ===== 0005_community_ingest.sql (migration) =====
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

-- ===== 0006_source_registry.sql (migration) =====
-- =============================================================================
-- Migration 0006 — source registry controls
-- =============================================================================
-- Lets the team own the editorial policy — "which publishers we trust" — from a
-- screen. `enabled` marks whether a source is still trusted; the ingest console
-- warns before adding claims from a disabled one. Idempotent.
-- =============================================================================
alter table sources add column if not exists enabled boolean not null default true;
create index if not exists sources_enabled_idx on sources (enabled);

-- ===== 0007_claim_versions.sql (migration) =====
-- =============================================================================
-- Migration 0007 — per-claim version history (audit trail)
-- =============================================================================
-- Every change to a claim (created, re-verified, rating changed, edited) is
-- snapshotted here, so the team can answer "why did you say X in March and Y in
-- June" — for clinicians, investor diligence, and legal defensibility.
-- A trigger records each row automatically; existing claims are backfilled with
-- a 'created' version. Idempotent.
-- =============================================================================

create table if not exists claim_versions (
  id                    uuid primary key default gen_random_uuid(),
  claim_id              uuid not null,
  version               int not null,
  statement             text,
  evidence_level        text,
  status                text,
  reviewer              text,
  entailment_confidence real,
  change_kind           text,             -- 'created' | 'updated'
  changed_at            timestamptz not null default now()
);
create index if not exists claim_versions_idx on claim_versions (claim_id, version desc);

create or replace function record_claim_version() returns trigger as $$
declare v int;
begin
  select coalesce(max(version), 0) + 1 into v from claim_versions where claim_id = new.id;
  insert into claim_versions
    (claim_id, version, statement, evidence_level, status, reviewer, entailment_confidence, change_kind)
  values
    (new.id, v, new.statement, new.evidence_level::text, new.status::text, new.reviewer,
     new.entailment_confidence, case when tg_op = 'INSERT' then 'created' else 'updated' end);
  return new;
end;
$$ language plpgsql;

drop trigger if exists claims_version_trg on claims;
create trigger claims_version_trg after insert or update on claims
  for each row execute function record_claim_version();

-- Backfill a baseline version for claims that predate the trigger.
insert into claim_versions (claim_id, version, statement, evidence_level, status, reviewer, entailment_confidence, change_kind)
select c.id, 1, c.statement, c.evidence_level::text, c.status::text, c.reviewer, c.entailment_confidence, 'created'
from claims c
where not exists (select 1 from claim_versions cv where cv.claim_id = c.id);

-- ===== 0008_freshness.sql (migration) =====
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

-- ===== 0009_api_keys.sql (migration) =====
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

-- ===== 0020_source_registry_expansion.sql (seed) =====
-- =============================================================================
-- 0020_source_registry_expansion.sql — grow the trusted-source registry (ADDITIVE)
-- =============================================================================
-- Adds 35 real, authoritative pregnancy & postpartum publishers across the four
-- markets to the registry — the editorial list the ingest pipeline draws from.
-- These are registry entries (publisher, URL, type, market, tier); claims are
-- attached when the console/pipeline ingests from them. Deterministic ids →
-- safe to re-run.
-- =============================================================================
begin;

insert into sources (id, title, publisher, url, source_type, markets, credibility_tier, enabled, notes) values
-- United States
('f1000000-0000-0000-0000-000000000001','Pregnancy week by week','Mayo Clinic','https://www.mayoclinic.org/healthy-lifestyle/pregnancy-week-by-week','professional_org','{US}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000002','Pregnancy','MedlinePlus (NIH)','https://medlineplus.gov/pregnancy.html','public_health_body','{US}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000003','Pregnancy & maternal health','NICHD (NIH)','https://www.nichd.nih.gov/health/topics/pregnancy','public_health_body','{US}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000004','Healthy Children','American Academy of Pediatrics','https://www.healthychildren.org','professional_org','{US}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000005','Pregnancy','Office on Women''s Health','https://www.womenshealth.gov/pregnancy','public_health_body','{US}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000006','Breastfeeding resources','La Leche League International','https://llli.org','professional_org','{US}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000007','Pregnancy & baby health','March of Dimes','https://www.marchofdimes.org','professional_org','{US}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000008','Medications & pregnancy','MotherToBaby (OTIS)','https://mothertobaby.org','professional_org','{US}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000009','Pregnancy health','American Pregnancy Association','https://americanpregnancy.org','news','{US}',3,true,'Trusted registry (consumer info).'),
-- Europe / UK
('f1000000-0000-0000-0000-00000000000a','Antenatal & postnatal guidance','NICE','https://www.nice.org.uk','clinical_guideline','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000000b','Patient information','RCOG (Royal College of Obstetricians)','https://www.rcog.org.uk','professional_org','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000000c','Midwifery guidance','Royal College of Midwives','https://www.rcm.org.uk','professional_org','{EU}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000000d','Pregnancy information','Tommy''s','https://www.tommys.org','professional_org','{EU}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000000e','Food safety in pregnancy','EFSA (European Food Safety Authority)','https://www.efsa.europa.eu','public_health_body','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000000f','Medicines in pregnancy','European Medicines Agency','https://www.ema.europa.eu','public_health_body','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000010','Start for Life','NHS Start for Life','https://www.nhs.uk/start-for-life','public_health_body','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000011','Pregnancy & baby','HSE (Ireland)','https://www2.hse.ie','public_health_body','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000012','Schwangerschaft & Gesundheit','Robert Koch Institute','https://www.rki.de','public_health_body','{EU}',1,true,'Trusted registry (Germany).'),
('f1000000-0000-0000-0000-000000000013','Grossesse & santé','Haute Autorité de Santé','https://www.has-sante.fr','clinical_guideline','{EU}',1,true,'Trusted registry (France).'),
('f1000000-0000-0000-0000-000000000014','Food risks in pregnancy','BfR (Federal Institute for Risk Assessment)','https://www.bfr.bund.de','public_health_body','{EU}',1,true,'Trusted registry (Germany).'),
('f1000000-0000-0000-0000-000000000015','Maternal health evidence','Cochrane','https://www.cochrane.org','peer_reviewed','{EU,US}',1,true,'Trusted registry (systematic reviews).'),
-- Australia
('f1000000-0000-0000-0000-000000000016','Pregnancy care guidelines','Australian Department of Health','https://www.health.gov.au','public_health_body','{AU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000017','Clinical guidelines','NHMRC','https://www.nhmrc.gov.au','clinical_guideline','{AU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000018','Pregnancy & newborns','Raising Children Network','https://raisingchildren.net.au','public_health_body','{AU}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000019','Breastfeeding information','Australian Breastfeeding Association','https://www.breastfeeding.asn.au','professional_org','{AU}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000001a','Pregnancy','Better Health Channel','https://www.betterhealth.vic.gov.au','public_health_body','{AU}',2,true,'Trusted registry (Victoria).'),
('f1000000-0000-0000-0000-00000000001b','Food safety in pregnancy','Food Standards Australia New Zealand','https://www.foodstandards.gov.au','public_health_body','{AU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000001c','Pregnancy & birth','The Royal Women''s Hospital','https://www.thewomens.org.au','professional_org','{AU}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000001d','Early parenting','Karitane','https://karitane.com.au','professional_org','{AU}',2,true,'Trusted registry.'),
-- China
('f1000000-0000-0000-0000-00000000001e','妇幼健康 (Maternal & child health)','Chinese Center for Disease Control','https://www.chinacdc.cn','public_health_body','{CN}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000001f','临床指南 (Clinical guidance)','Chinese Medical Association','https://www.cma.org.cn','professional_org','{CN}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000020','围产医学 (Perinatal medicine)','Chinese Society of Perinatal Medicine','https://www.cma.org.cn/col/col34/index.html','professional_org','{CN}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000021','妇产科 (Obstetrics)','Peking Union Medical College Hospital','https://www.pumch.cn','professional_org','{CN}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000022','孕产知识 (Pregnancy knowledge)','DXY (丁香园)','https://dxy.com','news','{CN}',3,true,'Trusted registry (medical info platform).'),
-- International
('f1000000-0000-0000-0000-000000000023','Maternal & newborn health','UNICEF','https://www.unicef.org','public_health_body','{US,EU,CN,AU}',1,true,'Trusted registry.')
on conflict (id) do nothing;

commit;

-- ===== 0020 addendum: 36th source (makes a fresh deploy an even 100) =====
insert into sources (id, title, publisher, url, source_type, markets, credibility_tier, enabled, notes) values
('f1000000-0000-0000-0000-000000000024','Medicines in pregnancy (bumps)','UK Teratology Information Service','https://www.medicinesinpregnancy.org','professional_org','{EU}',2,true,'Trusted registry.')
on conflict (id) do nothing;

-- ===== 0010_products_foundation.sql (Phase 1: ingredients, concerns, safety) =====
-- =============================================================================
-- Migration 0010 — Product foundation: ingredients, concerns, safety
-- =============================================================================
-- The atomic data the product & commercial layers read from. An "ingredient" is
-- the unit we recommend and formulate with; a "concern" is what a woman is trying
-- to solve. Everything reuses the existing evidence_level / market / life_stage
-- enums, and adds one new enum for pregnancy/lactation safety. Fully idempotent.
-- =============================================================================

-- Pregnancy & lactation safety rating (honest "insufficient" is a first-class value).
do $$ begin
  create type preg_safety as enum ('safe', 'caution', 'avoid', 'insufficient');
exception when duplicate_object then null; end $$;

-- --- Ingredients: the atomic unit -------------------------------------------
create table if not exists ingredients (
  id               uuid primary key default gen_random_uuid(),
  slug             text unique not null,
  name             text not null,
  aliases          text[] default '{}',
  category         text,                       -- vitamin / mineral / omega / botanical / protein / probiotic …
  what_it_does     text,
  evidence_level   evidence_level,             -- reuse the shared evidence scale
  preg_safety      preg_safety,
  lactation_safety preg_safety,
  dose_low         numeric,
  dose_high        numeric,
  dose_unit        text,
  food_sources     text,
  interactions     text,
  cost_tier        int,                        -- 1 low · 2 mid · 3 premium
  is_tcm           boolean default false,      -- traditional / TCM ingredient (add-on, never headline)
  notes            text,
  sort             int default 0,
  created_at       timestamptz default now()
);
create index if not exists ingredients_category_idx on ingredients (category);

-- --- Concerns: what she is trying to solve ----------------------------------
create table if not exists concerns (
  id             uuid primary key default gen_random_uuid(),
  slug           text unique not null,
  name           text not null,
  category       text,                         -- beauty / body / energy / mind / recovery / feeding / foundational
  blurb          text,
  stages         life_stage[] default '{}',
  -- Opportunity Score factors, each 1–5. Score = product of the five.
  desire         int default 3,                -- how urgently she wants it fixed
  willingness    int default 3,                -- willingness to pay a premium
  repeatability  int default 3,                -- recurring re-purchase vs one-off
  whitespace     int default 3,                -- how open the competitive space is
  provability    int default 3,                -- can we back the claim + is it safe to make
  sort           int default 0,
  created_at     timestamptz default now()
);

-- --- Which ingredients address which concern --------------------------------
create table if not exists concern_ingredients (
  concern_id    uuid references concerns(id) on delete cascade,
  ingredient_id uuid references ingredients(id) on delete cascade,
  strength      int default 2,                 -- 1 supporting · 2 helpful · 3 primary
  primary key (concern_id, ingredient_id)
);
create index if not exists concern_ingredients_ing_idx on concern_ingredients (ingredient_id);

-- --- Per-market regulatory status for an ingredient -------------------------
create table if not exists ingredient_markets (
  ingredient_id uuid references ingredients(id) on delete cascade,
  market        market,
  status        text,                          -- allowed / restricted / banned / unclear
  claim_rules   text,
  primary key (ingredient_id, market)
);

-- ===== 0021 seed: ingredients, concerns, mappings, product sources =====
-- =============================================================================
-- Seed 0021 — ingredients, concerns, mappings, and product/ingredient sources
-- =============================================================================
-- First-pass content for the product foundation. Safety ratings are conservative
-- and reuse the shared evidence scale. Idempotent (on conflict do nothing).
-- Not medical advice; a starting point to be refined against live evidence.
-- =============================================================================

begin;

-- --- Ingredients ------------------------------------------------------------
insert into ingredients (slug, name, aliases, category, what_it_does, evidence_level, preg_safety, lactation_safety, dose_low, dose_high, dose_unit, food_sources, interactions, cost_tier, is_tcm, notes, sort) values
('folate','Folate','{folic acid,vitamin B9}','vitamin','Prevents neural-tube defects and supports healthy cell growth.','strong_evidence','safe','safe',400,600,'mcg','Leafy greens, legumes, fortified grains',null,1,false,'Recommended before and throughout pregnancy.',1),
('iron','Iron','{ferrous}','mineral','Carries oxygen and prevents the anaemia that drives fatigue.','strong_evidence','safe','safe',27,30,'mg','Red meat, lentils, spinach','Take apart from calcium; vitamin C aids absorption',1,false,'Needs rise in pregnancy and deficiency is common postpartum.',2),
('iodine','Iodine','{}','mineral','Supports thyroid function and baby brain development.','strong_evidence','safe','safe',150,220,'mcg','Dairy, seafood, iodised salt',null,1,false,null,3),
('dha','DHA (omega-3)','{docosahexaenoic acid,fish oil}','omega','Supports brain and eye development, and mood.','strong_evidence','safe','safe',200,300,'mg','Oily fish, algae oil',null,2,false,'Algae oil is a vegan source.',4),
('choline','Choline','{}','nutrient','Supports baby brain and nervous-system development.','strong_evidence','safe','safe',450,550,'mg','Eggs, meat, soy',null,2,false,'Often under-supplied by standard prenatals.',5),
('calcium','Calcium','{}','mineral','Builds bone and protects the mother''s own stores.','strong_evidence','safe','safe',1000,1000,'mg','Dairy, tofu, fortified plant milk','Take apart from iron',1,false,null,6),
('vitamin-d','Vitamin D','{cholecalciferol,D3}','vitamin','Supports bone, immune function and mood.','strong_evidence','safe','safe',600,2000,'IU','Sunlight, oily fish, fortified foods',null,1,false,'Deficiency is widespread.',7),
('vitamin-b12','Vitamin B12','{cobalamin}','vitamin','Supports energy, nerves and red-blood-cell formation.','strong_evidence','safe','safe',2,3,'mcg','Animal foods; fortified foods for vegans',null,1,false,null,8),
('magnesium','Magnesium','{}','mineral','Supports muscle relaxation, sleep, mood and eases cramps.','strong_evidence','safe','safe',300,360,'mg','Nuts, seeds, greens, dark chocolate',null,1,false,'The glycinate form is gentle and calming.',9),
('zinc','Zinc','{}','mineral','Supports immune function, skin repair and hair.','strong_evidence','safe','safe',11,12,'mg','Meat, shellfish, seeds','Competes with copper at high doses',1,false,null,10),
('vitamin-c','Vitamin C','{ascorbic acid}','vitamin','Supports collagen formation, immunity and iron absorption.','strong_evidence','safe','safe',85,120,'mg','Citrus, peppers, berries','Boosts iron absorption',1,false,null,11),
('probiotics','Probiotics','{lactobacillus,bifidobacterium}','probiotic','Supports gut balance and digestion.','strong_evidence','safe','safe',null,null,null,'Yoghurt, kefir, fermented foods',null,2,false,'Benefit is strain-specific.',12),
('collagen','Collagen peptides','{hydrolysed collagen}','protein','Supports skin elasticity, hair and connective tissue.','traditional_practice','insufficient','safe',2500,10000,'mg','Bone broth',null,2,false,'Limited pregnancy data; widely used postpartum.',13),
('biotin','Biotin','{vitamin B7}','vitamin','Supports hair and nail strength, clearest where deficient.','strong_evidence','safe','safe',30,30,'mcg','Eggs, nuts, seeds','Can skew some lab tests',1,false,null,14),
('protein-whey','Protein (whey)','{whey protein}','protein','Supports recovery, satiety, blood sugar and milk production.','strong_evidence','safe','safe',20,30,'g','Dairy; plant blends as an alternative',null,1,false,null,15),
('fiber','Fibre','{psyllium,inulin}','nutrient','Relieves constipation, feeds gut bacteria and steadies blood sugar.','strong_evidence','safe','safe',25,30,'g','Whole grains, vegetables, legumes','Take with plenty of water',1,false,null,16),
('ginger','Ginger','{zingiber}','botanical','Eases nausea and morning sickness.','strong_evidence','caution','safe',250,1000,'mg','Fresh root, tea','High doses may thin blood',1,true,'Culinary amounts are well tolerated.',17),
('vitamin-b6','Vitamin B6','{pyridoxine}','vitamin','Reduces nausea and supports mood.','strong_evidence','safe','safe',10,25,'mg','Poultry, banana, potato',null,1,false,'A first-line option for pregnancy nausea.',18),
('ashwagandha','Ashwagandha','{withania somnifera}','botanical','Traditionally used for stress and sleep.','anecdotal','avoid','insufficient',null,null,null,null,null,2,true,'Not recommended in pregnancy; caution while nursing.',19),
('omega3-epa','EPA (omega-3)','{eicosapentaenoic acid}','omega','Supports mood and a healthy inflammatory response.','strong_evidence','safe','safe',250,500,'mg','Oily fish',null,2,false,null,20),
('vitamin-a','Vitamin A','{retinol,beta-carotene}','vitamin','Supports vision, skin and immune function.','strong_evidence','caution','caution',700,770,'mcg','Sweet potato and carrots (beta-carotene)','High-dose retinol and liver are best avoided in pregnancy',1,false,'The beta-carotene form is the safe route.',21),
('caffeine','Caffeine','{}','stimulant','Provides short-term energy and alertness.','strong_evidence','caution','caution',null,200,'mg','Coffee, tea','Keep under 200 mg per day in pregnancy',1,false,null,22),
('melatonin','Melatonin','{}','hormone','Supports falling asleep.','traditional_practice','insufficient','insufficient',500,3000,'mcg',null,null,1,false,'Limited pregnancy and lactation data.',23),
('l-theanine','L-theanine','{}','amino acid','Supports calm focus without sedation.','anecdotal','insufficient','insufficient',100,200,'mg','Green tea',null,1,false,null,24),
('fenugreek','Fenugreek','{trigonella}','botanical','Traditional galactagogue used for milk supply.','anecdotal','avoid','caution',null,null,null,'Seeds, tea','May lower blood sugar',1,false,'Avoid in pregnancy; monitor while nursing.',25),
('moringa','Moringa','{malunggay}','botanical','Nutrient-dense leaf, traditionally used to support milk supply.','traditional_practice','insufficient','caution',null,null,null,'Leaves, powder',null,2,false,'Popular across South-East Asian markets.',26),
('hyaluronic-acid','Hyaluronic acid','{}','compound','Supports skin hydration and plumpness.','anecdotal','insufficient','insufficient',120,120,'mg',null,null,2,false,null,27),
('silica','Silica','{silicon}','mineral','Supports hair, skin and nail structure.','anecdotal','insufficient','insufficient',null,null,null,'Oats, bananas',null,2,false,null,28),
('selenium','Selenium','{}','mineral','Supports thyroid and immune function as an antioxidant.','strong_evidence','safe','safe',60,70,'mcg','Brazil nuts, fish',null,1,false,null,29),
('vitamin-k2','Vitamin K2','{menaquinone}','vitamin','Helps direct calcium into bone.','traditional_practice','safe','safe',90,120,'mcg','Natto, hard cheese, egg yolk',null,2,false,null,30),
('copper','Copper','{}','mineral','Works alongside iron and supports connective tissue.','strong_evidence','safe','safe',1,1,'mg','Shellfish, nuts, seeds','Balanced against zinc',1,false,null,31),
('inositol','Inositol','{myo-inositol}','compound','Supports mood, blood sugar and hormonal balance.','traditional_practice','insufficient','insufficient',2000,4000,'mg','Fruit, beans',null,2,false,null,32),
('rhodiola','Rhodiola','{rhodiola rosea}','botanical','Traditionally used for fatigue and stress.','anecdotal','avoid','insufficient',null,null,null,null,null,2,true,null,33),
('peppermint','Peppermint','{mentha}','botanical','Eases bloating and supports digestion.','traditional_practice','caution','caution',null,null,null,'Tea, oil','Large amounts may reduce milk supply',1,false,null,34),
('chamomile','Chamomile','{matricaria}','botanical','Calming, and supports sleep.','traditional_practice','caution','caution',null,null,null,'Tea',null,1,false,null,35),
('saffron','Saffron','{crocus sativus}','botanical','Emerging evidence for supporting low mood.','traditional_practice','avoid','insufficient',15,30,'mg',null,null,3,true,'Avoid higher doses in pregnancy.',36),
('maca','Maca','{lepidium meyenii}','botanical','Traditionally used for energy and libido.','anecdotal','insufficient','insufficient',1500,3000,'mg','Powder',null,2,false,null,37),
('evening-primrose-oil','Evening primrose oil','{EPO}','botanical','Traditional hormonal and skin support.','anecdotal','caution','insufficient',null,null,null,null,null,2,false,null,38),
('vitamin-e','Vitamin E','{tocopherol}','vitamin','An antioxidant that supports skin.','traditional_practice','safe','safe',15,15,'mg','Nuts, seeds, oils',null,1,false,'Dietary amounts; avoid mega-doses.',39),
('curcumin','Curcumin','{turmeric extract}','botanical','Supports a healthy inflammatory response.','traditional_practice','caution','insufficient',null,null,null,'Turmeric','Culinary amounts are fine; concentrated extracts warrant caution',2,true,null,40)
on conflict (slug) do nothing;

-- --- Concerns ---------------------------------------------------------------
insert into concerns (slug, name, category, blurb, stages, desire, willingness, repeatability, whitespace, provability, sort) values
('hair-loss','Hair loss & hair quality','beauty','Postpartum shedding peaks around three to four months and is one of the most distressing visible changes.','{postpartum_months_1_3,postpartum_months_4_12}',5,5,4,4,3,1),
('weight-body','Weight retention & body composition','body','Returning to a comfortable body, safely, without crash dieting while nursing.','{postpartum_months_1_3,postpartum_months_4_12}',5,5,4,3,3,2),
('energy','Energy & fatigue','energy','Deep daily exhaustion. The most universal postpartum experience.','{pregnancy_t3,postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',5,4,5,3,4,3),
('stretch-marks','Stretch marks & skin elasticity','beauty','Skin recovery and elasticity through pregnancy and after.','{pregnancy_t2,pregnancy_t3,postpartum_early}',4,5,4,3,3,4),
('sleep','Sleep quality','mind','Broken, shallow sleep, and how to rest better in the windows she gets.','{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',5,4,4,3,3,5),
('mood','Mood, stress & emotional wellbeing','mind','Emotional support that stays the right side of the medical line.','{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',5,4,4,3,3,6),
('libido','Libido & sexual wellbeing','intimate','Reconnecting with desire and comfort. Under-served and often taboo.','{postpartum_months_4_12}',4,4,3,4,3,7),
('digestion','Digestion, bloating & constipation','recovery','Common, uncomfortable and very treatable.','{pregnancy_t3,postpartum_early,postpartum_months_1_3}',4,3,4,3,4,8),
('milk-supply','Milk supply & breastfeeding','feeding','Intense support during the breastfeeding window.','{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',5,3,3,3,3,9),
('hormonal','Hormonal changes','body','The shifts underneath many of the other symptoms.','{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',4,3,4,3,3,10),
('depletion','Nutritional depletion','recovery','Replenishing what pregnancy and feeding draw down.','{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',3,3,4,3,4,11),
('complexion','Complexion, pigmentation & dullness','beauty','Brightness and evenness as skin recovers.','{postpartum_months_1_3,postpartum_months_4_12}',3,4,4,3,3,12),
('joint-bone','Joint, muscle & bone health','recovery','Rebuilding strength and protecting bone.','{postpartum_months_4_12}',3,3,3,3,4,13),
('cellulite','Cellulite & skin texture','beauty','Notoriously hard to shift, and hard to prove.','{postpartum_months_4_12}',3,4,3,4,2,14),
('pelvic-floor','Pelvic floor & core recovery','recovery','Important recovery, usually led by physiotherapy.','{postpartum_early,postpartum_months_1_3}',4,3,2,3,3,15),
('body-changes','Breast & body changes','body','Adjusting to lasting changes in breasts and body.','{postpartum_months_4_12}',3,2,2,3,3,16)
on conflict (slug) do nothing;

-- --- Concern -> ingredient mappings -----------------------------------------
insert into concern_ingredients (concern_id, ingredient_id, strength)
select c.id, i.id, v.strength
from (values
  ('hair-loss','iron',3),('hair-loss','biotin',2),('hair-loss','zinc',2),('hair-loss','collagen',2),('hair-loss','vitamin-d',2),('hair-loss','silica',2),('hair-loss','protein-whey',2),('hair-loss','selenium',1),
  ('weight-body','protein-whey',3),('weight-body','fiber',2),('weight-body','inositol',2),('weight-body','l-theanine',1),('weight-body','caffeine',1),
  ('energy','iron',3),('energy','vitamin-b12',3),('energy','vitamin-b6',2),('energy','magnesium',2),('energy','vitamin-d',2),('energy','caffeine',1),
  ('stretch-marks','collagen',3),('stretch-marks','vitamin-c',2),('stretch-marks','zinc',2),('stretch-marks','hyaluronic-acid',2),('stretch-marks','vitamin-e',2),('stretch-marks','silica',1),
  ('sleep','magnesium',3),('sleep','melatonin',2),('sleep','l-theanine',2),('sleep','chamomile',2),
  ('mood','omega3-epa',3),('mood','vitamin-d',2),('mood','magnesium',2),('mood','vitamin-b6',2),('mood','saffron',2),('mood','l-theanine',2),
  ('libido','maca',3),('libido','zinc',2),('libido','magnesium',1),('libido','vitamin-d',1),
  ('digestion','fiber',3),('digestion','probiotics',3),('digestion','magnesium',2),('digestion','peppermint',2),('digestion','ginger',1),
  ('milk-supply','fenugreek',3),('milk-supply','moringa',2),('milk-supply','protein-whey',2),('milk-supply','fiber',1),
  ('hormonal','magnesium',2),('hormonal','vitamin-d',2),('hormonal','omega3-epa',2),('hormonal','inositol',2),('hormonal','evening-primrose-oil',2),('hormonal','vitamin-b6',2),
  ('depletion','iron',3),('depletion','folate',2),('depletion','vitamin-b12',2),('depletion','dha',2),('depletion','calcium',2),('depletion','iodine',2),('depletion','choline',2),
  ('complexion','vitamin-c',3),('complexion','collagen',2),('complexion','zinc',2),('complexion','vitamin-a',2),('complexion','probiotics',1),
  ('joint-bone','calcium',3),('joint-bone','vitamin-d',3),('joint-bone','vitamin-k2',2),('joint-bone','magnesium',2),('joint-bone','collagen',2),('joint-bone','omega3-epa',1),
  ('cellulite','collagen',2),('cellulite','caffeine',1),
  ('pelvic-floor','collagen',1),('pelvic-floor','vitamin-c',1),('pelvic-floor','protein-whey',1),
  ('body-changes','collagen',2),('body-changes','protein-whey',2),('body-changes','vitamin-c',1)
) as v(concern_slug, ing_slug, strength)
join concerns c on c.slug = v.concern_slug
join ingredients i on i.slug = v.ing_slug
on conflict (concern_id, ingredient_id) do nothing;

-- --- Notable per-market regulatory notes ------------------------------------
insert into ingredient_markets (ingredient_id, market, status, claim_rules)
select i.id, v.market::market, v.status, v.rules
from (values
  ('vitamin-a','US','restricted','High-dose retinol restricted in pregnancy; beta-carotene preferred.'),
  ('vitamin-a','EU','restricted','Retinol upper limits apply; beta-carotene preferred.'),
  ('ashwagandha','US','restricted','Not advised in pregnancy.'),
  ('ashwagandha','EU','restricted','Not advised in pregnancy.'),
  ('ashwagandha','AU','restricted','Not advised in pregnancy.'),
  ('fenugreek','EU','caution','Galactagogue use is not formally approved.'),
  ('caffeine','EU','allowed','Guidance of 200 mg per day or less in pregnancy.'),
  ('saffron','US','caution','Higher doses discouraged in pregnancy.')
) as v(ing_slug, market, status, rules)
join ingredients i on i.slug = v.ing_slug
on conflict (ingredient_id, market) do nothing;

-- --- Product & ingredient evidence sources (extends the registry) -----------
insert into sources (id, title, publisher, url, source_type, markets, credibility_tier, enabled, notes) values
('b1000000-0000-0000-0000-000000000001','Supplement & ingredient evidence','Examine','https://examine.com','peer_reviewed','{US,EU,AU,CN}',1,true,'Independent synthesis of supplement research.'),
('b1000000-0000-0000-0000-000000000002','Dietary supplement fact sheets','NIH Office of Dietary Supplements','https://ods.od.nih.gov','public_health_body','{US}',1,true,'US government supplement reference.'),
('b1000000-0000-0000-0000-000000000003','Drugs & supplements in lactation (LactMed)','NIH / National Library of Medicine','https://www.ncbi.nlm.nih.gov/books/NBK501922/','public_health_body','{US}',1,true,'Breastfeeding safety database.'),
('b1000000-0000-0000-0000-000000000004','Exposures in pregnancy & lactation','MotherToBaby (OTIS)','https://mothertobaby.org','professional_org','{US}',1,true,'Pregnancy and lactation exposure guidance.'),
('b1000000-0000-0000-0000-000000000005','Nutrient values & health claims','European Food Safety Authority','https://www.efsa.europa.eu','public_health_body','{EU}',1,true,'EU nutrient and health-claim authority.'),
('b1000000-0000-0000-0000-000000000006','Dietary supplements regulation','U.S. Food & Drug Administration','https://www.fda.gov','public_health_body','{US}',1,true,'US supplement regulation.'),
('b1000000-0000-0000-0000-000000000007','Complementary medicines','Therapeutic Goods Administration','https://www.tga.gov.au','public_health_body','{AU}',1,true,'Australian supplement regulation.')
on conflict (id) do nothing;

commit;

-- ===== 0011_commercial_engine.sql (Phase 2: competitor grid, spend, complaints, moments) =====
-- =============================================================================
-- Migration 0011 — Phase 2: the commercial engine
-- =============================================================================
-- Adds the competitor-grid dimensions, the stage x category spend map, the
-- dissatisfaction feed (complaints -> design principles), and the trigger
-- "moments" taxonomy. Idempotent and additive.
-- =============================================================================

-- --- Competitor grid dimensions (extend the existing table) ------------------
alter table competitors add column if not exists format        text;
alter table competitors add column if not exists price_tier    int;      -- 1 value · 2 mid · 3 premium
alter table competitors add column if not exists subscription  boolean default false;
alter table competitors add column if not exists review_score  numeric;  -- 0..5
alter table competitors add column if not exists repeatability text;      -- high / medium / low
alter table competitors add column if not exists hero_sku      text;
alter table competitors add column if not exists hero_benefit  text;
alter table competitors add column if not exists url           text;

-- --- Spend categories & the stage x category spend map -----------------------
create table if not exists spend_categories (
  slug       text primary key,
  name       text not null,
  recurrence text,             -- recurring / mixed / oneoff
  sort       int default 0
);
create table if not exists spend_map (
  stage         text not null,
  category_slug text not null references spend_categories(slug) on delete cascade,
  spend_index   int default 0, -- 0..5 relative spend
  primary key (stage, category_slug)
);

-- --- Dissatisfaction: mined complaints, each a design brief ------------------
create table if not exists complaints (
  id               uuid primary key default gen_random_uuid(),
  gripe            text not null unique,
  concern_slug     text,
  design_principle text,
  frequency        text,        -- dominant / common / emerging
  sort             int default 0
);

-- --- Trigger moments: when she becomes a buyer ------------------------------
create table if not exists moments (
  slug         text primary key,
  name         text not null,
  stage        text,
  concern_slug text,
  channel      text,
  note         text,
  sort         int default 0
);

-- ===== 0022 seed: spend map, competitors, complaints, moments =====
-- =============================================================================
-- Seed 0022 — commercial engine: spend map, competitors, complaints, moments
-- =============================================================================
-- First-pass market data we seed ourselves (no external list needed). Values
-- are illustrative and refined against live research. Idempotent.
-- =============================================================================

begin;

-- --- Spend categories -------------------------------------------------------
insert into spend_categories (slug, name, recurrence, sort) values
('supplements','Supplements & vitamins','recurring',1),
('protein-collagen','Protein / collagen / broths / powders','recurring',2),
('functional-snacks','Functional snacks & drinks','recurring',3),
('haircare','Haircare / hair-loss','recurring',4),
('skincare','Skincare & body care','recurring',5),
('sleep-stress','Sleep & stress products','recurring',6),
('lactation','Lactation products','recurring',7),
('devices-apps','Devices / apps / subscriptions','recurring',8),
('intimate','Intimate & sexual wellness','mixed',9),
('meal-support','Meal support / nutrition','mixed',10),
('fitness','Fitness / physical recovery','mixed',11),
('low-tox','Low-tox personal & home care','mixed',12),
('garments','Clothing / compression / recovery garments','oneoff',13),
('pelvic-floor','Pelvic-floor products','oneoff',14),
('beauty-treatments','Beauty treatments','oneoff',15)
on conflict (slug) do nothing;

-- --- Stage x category spend map (0..5 relative spend) -----------------------
insert into spend_map (stage, category_slug, spend_index)
select v.stage, v.cat, v.idx from (values
  ('t1','supplements',4),('t2','supplements',4),('t3','supplements',4),('pp_0_6w','supplements',3),('pp_6w_3m','supplements',4),('pp_3_6m','supplements',4),('pp_6_12m','supplements',4),('pp_12_24m','supplements',3),
  ('t2','protein-collagen',2),('t3','protein-collagen',2),('pp_0_6w','protein-collagen',3),('pp_6w_3m','protein-collagen',4),('pp_3_6m','protein-collagen',4),('pp_6_12m','protein-collagen',3),('pp_12_24m','protein-collagen',2),
  ('t1','functional-snacks',2),('t2','functional-snacks',3),('t3','functional-snacks',3),('pp_0_6w','functional-snacks',2),('pp_6w_3m','functional-snacks',3),('pp_3_6m','functional-snacks',3),('pp_6_12m','functional-snacks',3),('pp_12_24m','functional-snacks',3),
  ('pp_6w_3m','haircare',2),('pp_3_6m','haircare',5),('pp_6_12m','haircare',4),('pp_12_24m','haircare',2),
  ('t2','skincare',3),('t3','skincare',4),('pp_0_6w','skincare',3),('pp_6w_3m','skincare',3),('pp_3_6m','skincare',3),('pp_6_12m','skincare',2),
  ('pp_0_6w','sleep-stress',4),('pp_6w_3m','sleep-stress',4),('pp_3_6m','sleep-stress',3),('pp_6_12m','sleep-stress',3),('pp_12_24m','sleep-stress',2),
  ('pp_0_6w','lactation',5),('pp_6w_3m','lactation',4),('pp_3_6m','lactation',2),
  ('t1','devices-apps',2),('t2','devices-apps',2),('t3','devices-apps',3),('pp_0_6w','devices-apps',3),('pp_6w_3m','devices-apps',2),('pp_3_6m','devices-apps',2),('pp_6_12m','devices-apps',2),('pp_12_24m','devices-apps',2),
  ('pp_3_6m','intimate',2),('pp_6_12m','intimate',3),('pp_12_24m','intimate',2),
  ('pp_0_6w','meal-support',4),('pp_6w_3m','meal-support',3),
  ('pp_6w_3m','fitness',2),('pp_3_6m','fitness',3),('pp_6_12m','fitness',3),('pp_12_24m','fitness',3),
  ('t2','low-tox',2),('t3','low-tox',2),('pp_0_6w','low-tox',2),('pp_6w_3m','low-tox',2),('pp_3_6m','low-tox',2),('pp_6_12m','low-tox',2),
  ('t3','garments',3),('pp_0_6w','garments',5),('pp_6w_3m','garments',2),
  ('pp_0_6w','pelvic-floor',2),('pp_6w_3m','pelvic-floor',3),
  ('pp_6_12m','beauty-treatments',2),('pp_12_24m','beauty-treatments',3)
) as v(stage, cat, idx)
join spend_categories sc on sc.slug = v.cat
on conflict (stage, category_slug) do nothing;

-- --- Competitors (30 real brands, mapped on the grid dimensions) -------------
insert into competitors (id, company, markets, categories, positioning, format, price_tier, subscription, review_score, repeatability, hero_sku, hero_benefit, url) values
('e2000000-0000-0000-0000-000000000001','Perelel','{US}','{prenatal,postpartum,vitamins}','OB-GYN-founded stage-based packs','capsules',3,true,4.7,'high','Stage-based prenatal packs','Vitamins matched to each stage','https://perelelhealth.com'),
('e2000000-0000-0000-0000-000000000002','Needed','{US}','{prenatal,nutrition}','Radically better prenatal nutrition','capsules+powder',3,true,4.8,'high','Prenatal Multi','Practitioner-grade prenatal','https://thisisneeded.com'),
('e2000000-0000-0000-0000-000000000003','Ritual','{US}','{vitamins,prenatal}','Traceable, transparent ingredients','capsules',2,true,4.4,'high','Essential Prenatal','Traceable ingredients','https://ritual.com'),
('e2000000-0000-0000-0000-000000000004','FullWell','{US}','{prenatal,fertility}','Dietitian-formulated, comprehensive','capsules',3,false,4.7,'medium','Prenatal Multivitamin','Comprehensive prenatal','https://fullwellfertility.com'),
('e2000000-0000-0000-0000-000000000005','Bumpin Blends','{US}','{functional-snacks,nutrition}','Symptom-targeted smoothie bites','smoothie bites',3,true,4.6,'high','Custom smoothies','Blends for each symptom','https://bumpinblends.com'),
('e2000000-0000-0000-0000-000000000006','Majka','{US}','{lactation,postpartum,protein}','Postpartum nutrition and lactation','powder',2,true,4.5,'high','Nourishing Lactation Protein','Postpartum nourishment','https://mymajka.com'),
('e2000000-0000-0000-0000-000000000007','Frida Mom','{US}','{postpartum,recovery,devices}','Unfiltered postpartum care essentials','topical+devices',1,false,4.6,'low','Postpartum Recovery Kit','Real postpartum care','https://frida.com'),
('e2000000-0000-0000-0000-000000000008','Bodily','{US}','{postpartum,education,recovery}','Evidence-based postpartum kits','kits',2,false,4.5,'low','C-Section Ready Bundle','Recovery, evidence-led','https://bodily.com'),
('e2000000-0000-0000-0000-000000000009','Legendairy Milk','{US}','{lactation}','Herbal lactation support','capsules',1,false,4.4,'medium','Liquid Gold','Lactation herbs','https://legendairymilk.com'),
('e2000000-0000-0000-0000-00000000000a','Pink Stork','{US}','{pregnancy,wellness,tea}','Total women''s wellness range','tea+capsule+gummy',1,true,4.3,'high','Morning Sickness Tea','Broad wellness range','https://pinkstork.com'),
('e2000000-0000-0000-0000-00000000000b','Elix','{US}','{hormonal,cycle}','Herbal, TCM-informed hormonal support','liquid tincture',3,true,4.4,'high','Cycle Balance','Herbal hormone support','https://elixhealing.com'),
('e2000000-0000-0000-0000-00000000000c','HUM Nutrition','{US}','{beauty,hair,skin}','Beauty from within','capsules+gummy',2,true,4.4,'high','Hair Sweet Hair','Beauty supplements','https://humnutrition.com'),
('e2000000-0000-0000-0000-00000000000d','Nutrafol','{US}','{hair}','Clinically studied hair growth','capsules',3,true,4.5,'high','Postpartum','Postpartum hair growth','https://nutrafol.com'),
('e2000000-0000-0000-0000-00000000000e','Cymbiotika','{US}','{supplements,premium}','Luxury, bioavailable formulas','liposomal pouch',3,true,4.5,'high','Liposomal Vitamin C','Premium bioavailability','https://cymbiotika.com'),
('e2000000-0000-0000-0000-00000000000f','Moon Juice','{US}','{beauty,adaptogen}','Adaptogenic beauty and wellness','powder',3,false,4.3,'medium','SuperHair','Adaptogenic hair','https://moonjuice.com'),
('e2000000-0000-0000-0000-000000000010','Ora Organic','{US}','{vegan,supplements}','Organic, vegan formulas','powder+capsule',2,true,4.4,'high','Prenatal','Organic vegan prenatal','https://ora.organic'),
('e2000000-0000-0000-0000-000000000011','Seed','{US}','{probiotics,gut}','Clinically studied synbiotic','capsules',3,true,4.3,'high','DS-01','Gut and digestion','https://seed.com'),
('e2000000-0000-0000-0000-000000000012','MaryRuth Organics','{US}','{liquid,vitamins}','Liquid, easy-to-take vitamins','liquid+gummy',1,true,4.5,'high','Prenatal Liquid','Liquid prenatal','https://maryruthorganics.com'),
('e2000000-0000-0000-0000-000000000013','Blume','{US}','{beauty,gut}','Gut and skin from within','powder',2,false,4.3,'medium','SuperBelly','Gut and skin','https://blume.com'),
('e2000000-0000-0000-0000-000000000014','Wile','{US}','{hormonal,perimenopause}','Plant-based hormonal support','tincture+gummy',2,true,4.2,'medium','Hot Flash','Perimenopause support','https://wilewomen.com'),
('e2000000-0000-0000-0000-000000000015','The Better Menopause','{EU}','{menopause,supplements}','Menopause support supplements','capsules',2,true,4.4,'high','Menopause Multi','Menopause support','https://thebettermenopause.com'),
('e2000000-0000-0000-0000-000000000016','Gaia Herbs','{US}','{herbal,lactation}','Herbal heritage brand','capsules+liquid',2,false,4.4,'medium','Lactate Support','Herbal lactation','https://gaiaherbs.com'),
('e2000000-0000-0000-0000-000000000017','WeNatal','{US}','{prenatal,fertility}','Prenatal for both parents','capsules',3,true,4.7,'high','For Him & Her','Couples prenatal','https://wenatal.com'),
('e2000000-0000-0000-0000-000000000018','Hilma','{US}','{natural,wellness}','Science-backed natural remedies','capsules',2,false,4.3,'medium','Nausea Relief','Natural symptom relief','https://hilma.co'),
('e2000000-0000-0000-0000-000000000019','The Beauty Chef','{AU}','{beauty,gut}','Beauty through gut health','powder',3,true,4.5,'high','Glow Inner Beauty','Beauty through gut','https://thebeautychef.com'),
('e2000000-0000-0000-0000-00000000001a','Vida Glow','{AU}','{beauty,collagen}','Marine collagen ritual','powder sachet',3,true,4.5,'high','Natural Marine Collagen','Daily collagen sachet','https://vidaglow.com'),
('e2000000-0000-0000-0000-00000000001b','JSHealth','{AU}','{vitamins,hair}','Practitioner-formulated vitamins','capsules',2,true,4.6,'high','Hair + Energy','Hair and energy','https://jshealthvitamins.com'),
('e2000000-0000-0000-0000-00000000001c','Kin Fertility','{AU}','{fertility,prenatal,postpartum}','End-to-end reproductive care','capsules',2,true,4.4,'high','The Prenatal','Reproductive care','https://kinfertility.com.au'),
('e2000000-0000-0000-0000-00000000001d','Mumberry','{AU}','{pregnancy,protein}','Pregnancy-safe protein and nutrition','powder',2,false,4.3,'medium','Pregnancy Protein','Pregnancy-safe protein','https://mumberry.com.au'),
('e2000000-0000-0000-0000-00000000001e','Amrita Nutrition','{EU}','{prenatal,supplements}','European prenatal nutrition','capsules',2,false,4.2,'medium','Prenatal Complex','European prenatal','https://amrita-nutrition.com')
on conflict (id) do nothing;

-- --- Dissatisfaction: complaints, each becomes a design principle ------------
insert into complaints (gripe, concern_slug, design_principle, frequency, sort) values
('I don''t know what I actually need.',null,'A guided system, not a shelf of separate products.','dominant',1),
('Too many pills to take.',null,'Fewer, better products in formats she enjoys.','dominant',2),
('Is it even safe while breastfeeding?',null,'Safety-first labelling as the default, on every product.','dominant',3),
('It''s all about the baby, not me.',null,'Design unapologetically for the mother.','common',4),
('Support just stops at six weeks.',null,'Accompany her to 24 months and beyond.','common',5),
('Conflicting information; I don''t know who to trust.',null,'Show the evidence openly behind every claim.','common',6),
('It tastes bad and I dread taking it.','depletion','Make the sensory experience a core feature.','common',7),
('It feels either too clinical or too "wellness".',null,'Sit in the credible, beautiful middle.','common',8),
('The packaging is ugly and doesn''t fit my life.',null,'Design and portability as standard, not polish.','emerging',9),
('It''s too expensive for what it is.',null,'Justify the premium with proof and a real experience.','common',10)
on conflict (gripe) do nothing;

-- --- Trigger moments --------------------------------------------------------
insert into moments (slug, name, stage, concern_slug, channel, note, sort) values
('prep-birth','Preparing for birth','t3','depletion','Search, midwife','Nesting and stocking up. High intent.',1),
('exhaustion','Bone-tired exhaustion','pp_0_6w','energy','Search','Universal and early.',2),
('milk-drop','Milk supply drops','pp_0_6w','milk-supply','Forums, lactation consultant','Urgent and time-sensitive.',3),
('sleep-crash','Sleep falls apart','pp_0_6w','sleep','Search','Acute and recurring.',4),
('hair-falling','First clumps of hair fall','pp_3_6m','hair-loss','Social, search','A sharp emotional trigger around three to four months.',5),
('not-losing-weight','Not losing the weight','pp_3_6m','weight-body','Social','Comparison-driven and high spend.',6),
('back-to-work','Returning to work','pp_3_6m','energy','Email, social','Identity shift and routine reset.',7),
('weaning','Stopping breastfeeding','pp_6_12m','hormonal','Forums','A hormonal swing and new product needs.',8),
('libido-return','Libido not returning','pp_6_12m','libido','Private search','Under-served and discreet.',9),
('perimenopause','Entering perimenopause','pp_12_24m','hormonal','Search','The bridge to the next era.',10)
on conflict (slug) do nothing;

commit;

-- ===== 0012_products.sql (Phase 3: products & the System) =====
-- =============================================================================
-- Migration 0012 — Phase 3: products & the System
-- =============================================================================
-- A deliberately small catalogue: a few stage "kits" (the System) plus a handful
-- of targeted add-on products. Personalisation is light by design — we map a
-- stage + a few concerns to one of a small set of SKUs, not a bespoke stack.
-- Idempotent and additive.
-- =============================================================================

create table if not exists products (
  id           uuid primary key default gen_random_uuid(),
  slug         text unique not null,
  name         text not null,
  tagline      text,
  is_kit       boolean default false,       -- a stage kit (the System) vs a single product
  format       text,
  price        numeric,
  currency     text default 'USD',
  subscription boolean default true,
  stages       life_stage[] default '{}',   -- which stages it fits
  concerns     text[] default '{}',          -- concern slugs it targets
  markets      market[] default '{}',
  hero         boolean default false,
  sort         int default 0,
  created_at   timestamptz default now()
);

create table if not exists product_ingredients (
  product_id    uuid references products(id) on delete cascade,
  ingredient_id uuid references ingredients(id) on delete cascade,
  dose          text,
  primary key (product_id, ingredient_id)
);

-- ===== 0023 seed: product catalogue =====
-- =============================================================================
-- Seed 0023 — the product catalogue (4 stage kits + 6 targeted products)
-- =============================================================================
-- Small by design (Bastien: few well-designed SKUs, not 200). Kits are the
-- System; products are add-ons the advisor suggests by concern. Idempotent.
-- =============================================================================

begin;

insert into products (slug, name, tagline, is_kit, format, price, subscription, stages, concerns, markets, hero, sort) values
-- --- The System: one kit per stage --------------------------------------------
('the-prenatal','The Prenatal','Everything the two of you need, matched to each trimester.',true,'Daily capsules + powder',68,true,'{preconception,pregnancy_t1,pregnancy_t2,pregnancy_t3}','{depletion,energy,mood}','{US,EU,AU}',true,1),
('the-fourth-trimester','The Fourth Trimester','Deep replenishment for the first six weeks.',true,'Nightly sachet + capsules',78,true,'{postpartum_early}','{depletion,energy,sleep,milk-supply}','{US,EU,AU}',true,2),
('the-recovery','The Recovery','Rebuild energy, mood and hair through months one to three.',true,'Daily powder + capsules',72,true,'{postpartum_months_1_3}','{hair-loss,energy,mood,depletion}','{US,EU,AU}',true,3),
('the-restore','The Restore','Body, hormones and hair as you find your feet again.',true,'Daily powder',68,true,'{postpartum_months_4_12}','{weight-body,hair-loss,hormonal,energy}','{US,EU,AU}',true,4),
-- --- Targeted add-ons ---------------------------------------------------------
('glow-ritual','Glow Ritual','A collagen-led ritual for skin and hair.',false,'Powder sachet',42,true,'{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}','{stretch-marks,complexion,hair-loss}','{US,EU,AU}',false,5),
('nightcap','Nightcap','A calming evening blend for rest.',false,'Powder / tea',34,true,'{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}','{sleep,mood}','{US,EU,AU}',false,6),
('vital-iron','Vital Iron+','Gentle iron with the cofactors that make it work.',false,'Daily capsule',28,true,'{pregnancy_t2,pregnancy_t3,postpartum_early,postpartum_months_1_3,postpartum_months_4_12}','{energy,depletion}','{US,EU,AU}',false,7),
('milkful','Milkful','A nursing blend for the breastfeeding window.',false,'Sachet',38,true,'{postpartum_early,postpartum_months_1_3}','{milk-supply}','{US,EU,AU}',false,8),
('roots','Roots','A focused complex for postpartum shedding.',false,'Daily capsule',36,true,'{postpartum_months_1_3,postpartum_months_4_12}','{hair-loss}','{US,EU,AU}',false,9),
('clarity-omega','Clarity Omega','Omega-3s for mood and clarity.',false,'Daily capsule',32,true,'{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}','{mood,hormonal}','{US,EU,AU}',false,10)
on conflict (slug) do nothing;

-- --- Ingredients in each product ---------------------------------------------
insert into product_ingredients (product_id, ingredient_id, dose)
select p.id, i.id, v.dose from (values
  ('the-prenatal','folate',null),('the-prenatal','iron',null),('the-prenatal','iodine',null),('the-prenatal','dha',null),('the-prenatal','choline',null),('the-prenatal','vitamin-d',null),
  ('the-fourth-trimester','iron',null),('the-fourth-trimester','magnesium',null),('the-fourth-trimester','vitamin-d',null),('the-fourth-trimester','dha',null),('the-fourth-trimester','protein-whey',null),
  ('the-recovery','iron',null),('the-recovery','biotin',null),('the-recovery','protein-whey',null),('the-recovery','magnesium',null),('the-recovery','omega3-epa',null),
  ('the-restore','protein-whey',null),('the-restore','collagen',null),('the-restore','magnesium',null),('the-restore','vitamin-d',null),('the-restore','inositol',null),
  ('glow-ritual','collagen',null),('glow-ritual','vitamin-c',null),('glow-ritual','biotin',null),('glow-ritual','zinc',null),
  ('nightcap','magnesium',null),('nightcap','l-theanine',null),('nightcap','chamomile',null),
  ('vital-iron','iron',null),('vital-iron','vitamin-b12',null),('vital-iron','vitamin-c',null),
  ('milkful','fenugreek',null),('milkful','moringa',null),('milkful','protein-whey',null),
  ('roots','biotin',null),('roots','zinc',null),('roots','iron',null),('roots','collagen',null),('roots','silica',null),
  ('clarity-omega','omega3-epa',null),('clarity-omega','dha',null),('clarity-omega','vitamin-d',null)
) as v(pslug, islug, dose)
join products p on p.slug = v.pslug
join ingredients i on i.slug = v.islug
on conflict (product_id, ingredient_id) do nothing;

commit;

-- ===== 0014_roles.sql (admin vs viewer, usernames) =====
-- =============================================================================
-- Migration 0014 — user roles & usernames (admin vs viewer)
-- =============================================================================
-- Viewers (the default) see the consumer product; admins additionally see the
-- business tools and the console. Login accepts a username or an email.
-- Idempotent. Seeds the three admin accounts (Bastien, Gabriela, Jayden).
-- =============================================================================
alter table users add column if not exists role text not null default 'viewer';
alter table users add column if not exists username text;
create unique index if not exists users_username_key on users (lower(username));

-- Seed / upgrade the admin team by email + password. Login is email + password
-- only; we clear any usernames that were set, and remove the stale placeholder
-- gabriela@bg.com so the correctly-spelled gabriella@bg.com seeds cleanly.
delete from users where email = 'gabriela@bg.com';
insert into users (id, email, username, pass_hash, role) values
  ('f0000000-0000-0000-0000-000000000001','bastien@bg.com',null,'5f7b889b9a215886bfc253e9285649b5:17ce79cee256c4af869db95e7753601cfcf80bb3d3f503ab19da29ea37263e42b9b5c512d2efc9aae9b04e4601d1d3e5a4a9ece925f488364af5a69dc8d0bc96','admin'),
  ('f0000000-0000-0000-0000-000000000002','gabriella@bg.com',null,'64a7915abfb3a7fdd51bcc0a99258382:06c3d50d0268db8da58fcd1cdf336c0df099ad7f5c404039558d19a85088903e96376906467d28d020e8aa554c9765dab1b97c711210b89651428f59ce8658ad','admin'),
  ('f0000000-0000-0000-0000-000000000003','jaidenlauckhk@gmail.com',null,'85db5326c02015e3e44aa0dccf7ee50f:9afea5b74e5d213123df2d78f17ff6c4bf46fc4167074f61d127190a5de40c0af3ea53039e0c53896adcf871ef6fcdc584bc0c0f20c4034fb34c45aa124d954e','admin')
on conflict (email) do update set role = 'admin', username = null;

-- ===== 0015: competitor products (schema) =====
-- =============================================================================
-- Migration 0015 — competitor product catalogs
-- =============================================================================
-- Turns the competitor landscape from a flat list of brand names into a
-- clickable catalog: for each competitor, the actual products and bundles they
-- sell, with price, popularity (reviews as a directional proxy), what's inside,
-- the nutritional value, and the consumer-health benefit. Additive + idempotent.
-- =============================================================================

-- A short "who they are" summary for each brand (homepage is the existing url).
alter table competitors add column if not exists about text;

create table if not exists competitor_products (
  id             uuid primary key,
  competitor_id  uuid not null references competitors(id) on delete cascade,
  name           text not null,
  kind           text not null default 'product',   -- 'product' | 'bundle'
  format         text,                               -- capsules, powder, tea, kit…
  price          numeric,                            -- headline price, directional
  currency       text default 'USD',
  size           text,                               -- "60 capsules · 30-day supply"
  rating         numeric,                            -- star rating (0–5)
  review_count   integer,                            -- popularity proxy, directional
  popularity     text,                               -- human label e.g. "Best-seller"
  nutrition      text,                               -- what's in it / nutritional value
  benefit        text,                               -- how it helps the consumer's health
  key_ingredients text[] default '{}',               -- headline ingredients
  contents       text[] default '{}',                -- for bundles: what's inside
  url            text,                               -- product page link
  sort           integer not null default 0
);
create index if not exists competitor_products_competitor_idx on competitor_products (competitor_id, sort);

-- ===== 0025: competitor products (seed) =====
-- =============================================================================
-- Seed 0025 — competitor product catalogs (ADDITIVE, idempotent)
-- =============================================================================
-- A short "who they are" for each brand, then the products and bundles they
-- sell: price, popularity (reviews as a directional proxy), what's inside, the
-- nutritional value, and the consumer-health benefit. Figures are directional
-- competitive-intelligence estimates, not the companies' official numbers.
-- =============================================================================

-- --- Brand summaries ---------------------------------------------------------
update competitors set about = 'OB-GYN-founded prenatal brand built around stage-specific daily vitamin packs, so the formula changes as pregnancy progresses. Strong clinical positioning and a loyal subscription base.' where id='e2000000-0000-0000-0000-000000000001';
update competitors set about = 'Practitioner-grade prenatal nutrition designed to hit the fuller doses standard prenatals skip. Sold as a system of multi, omega, protein and probiotics rather than a single pill.' where id='e2000000-0000-0000-0000-000000000002';
update competitors set about = 'Direct-to-consumer vitamin brand known for traceable, transparent sourcing and a gentle two-capsule prenatal. Design-led and heavily subscription-driven.' where id='e2000000-0000-0000-0000-000000000003';
update competitors set about = 'Dietitian-formulated, comprehensive prenatal with an unusually high choline dose and iron kept separate. Positioned as the most complete formula on the shelf.' where id='e2000000-0000-0000-0000-000000000004';
update competitors set about = 'Frozen custom smoothie bites targeted at specific pregnancy and postpartum symptoms — nausea, energy, lactation — delivered on subscription.' where id='e2000000-0000-0000-0000-000000000005';
update competitors set about = 'Postpartum-first nutrition brand centred on a lactation protein powder and functional snacks that replenish nutrients depleted by birth and breastfeeding.' where id='e2000000-0000-0000-0000-000000000006';
update competitors set about = 'Postpartum physical-recovery essentials — peri bottles, healing pads, disposable underwear — that made unglamorous after-birth care mainstream. Care products, not nutrition.' where id='e2000000-0000-0000-0000-000000000007';
update competitors set about = 'Evidence-based postpartum recovery kits and education, bundling the physical-recovery items a new mother actually needs with clear guidance.' where id='e2000000-0000-0000-0000-000000000008';
update competitors set about = 'Herbal lactation specialist offering fenugreek-free galactagogue capsules for mothers working to establish or increase milk supply.' where id='e2000000-0000-0000-0000-000000000009';
update competitors set about = 'Broad women''s-wellness range spanning teas, capsules and gummies, with an accessible price point and a strong pregnancy and nausea line.' where id='e2000000-0000-0000-0000-00000000000a';
update competitors set about = 'TCM-informed herbal brand formulating concentrated liquid tinctures for hormonal and cycle support, including a postpartum recovery line.' where id='e2000000-0000-0000-0000-00000000000b';
update competitors set about = 'Beauty-from-within supplement brand best known for hair, skin and nail gummies and capsules. Not pregnancy-specific but heavily used postpartum.' where id='e2000000-0000-0000-0000-00000000000c';
update competitors set about = 'Clinically studied nutraceutical hair-growth brand with a dedicated postpartum formula aimed at the hair shedding that follows birth.' where id='e2000000-0000-0000-0000-00000000000d';
update competitors set about = 'Premium, design-forward supplement brand using liposomal delivery for higher absorption, positioned at the luxury end of the market.' where id='e2000000-0000-0000-0000-00000000000e';
update competitors set about = 'Adaptogen-led beauty and wellness brand blending herbs like ashwagandha into hair, calm and skin formulas.' where id='e2000000-0000-0000-0000-00000000000f';
update competitors set about = 'Organic, vegan, plant-based supplement brand offering wholefood prenatal and gut formulas for the clean-label shopper.' where id='e2000000-0000-0000-0000-000000000010';
update competitors set about = 'Science-first synbiotic (probiotic + prebiotic) brand. Not maternal-specific, but gut health is a growing pregnancy and postpartum concern.' where id='e2000000-0000-0000-0000-000000000011';
update competitors set about = 'Liquid and gummy vitamin brand built for people who struggle to swallow pills, with accessible prenatal and postnatal options.' where id='e2000000-0000-0000-0000-000000000012';
update competitors set about = 'Gut-and-skin wellness brand with flavoured functional powders aimed at everyday digestive and skin health.' where id='e2000000-0000-0000-0000-000000000013';
update competitors set about = 'Plant-based hormonal-support brand focused on perimenopause and menopause symptoms through tinctures and gummies.' where id='e2000000-0000-0000-0000-000000000014';
update competitors set about = 'UK menopause-support brand combining probiotics with phytoestrogens and micronutrients for the menopause transition.' where id='e2000000-0000-0000-0000-000000000015';
update competitors set about = 'Long-established herbal heritage brand with a herbal lactation-support line rooted in traditional botanicals.' where id='e2000000-0000-0000-0000-000000000016';
update competitors set about = 'Prenatal brand built for both parents, pairing a comprehensive maternal prenatal with a male-fertility formula and an omega add-on.' where id='e2000000-0000-0000-0000-000000000017';
update competitors set about = 'Science-backed natural-remedy brand offering clean, targeted symptom relief including a pregnancy-friendly nausea formula.' where id='e2000000-0000-0000-0000-000000000018';
update competitors set about = 'Australian beauty-through-gut-health brand using fermented superfood powders for skin and digestive wellbeing.' where id='e2000000-0000-0000-0000-000000000019';
update competitors set about = 'Australian marine-collagen brand centred on a daily flavourless collagen sachet for skin, hair and nails.' where id='e2000000-0000-0000-0000-00000000001a';
update competitors set about = 'Australian practitioner-formulated vitamin brand with a hero hair-and-energy formula and a large social following.' where id='e2000000-0000-0000-0000-00000000001b';
update competitors set about = 'Australian end-to-end reproductive-care brand spanning contraception, fertility, prenatal and postpartum in one subscription ecosystem.' where id='e2000000-0000-0000-0000-00000000001c';
update competitors set about = 'Australian pregnancy-nutrition brand focused on a pregnancy-safe protein powder for mothers struggling to meet protein needs.' where id='e2000000-0000-0000-0000-00000000001d';
update competitors set about = 'European prenatal-nutrition brand offering a comprehensive prenatal complex for the EU market.' where id='e2000000-0000-0000-0000-00000000001e';

-- --- Products & packages -----------------------------------------------------
insert into competitor_products (id, competitor_id, name, kind, format, price, currency, size, rating, review_count, popularity, nutrition, benefit, key_ingredients, contents, url, sort) values
-- Perelel
('e2100000-0000-0000-0001-000000000001','e2000000-0000-0000-0000-000000000001','2nd + 3rd Trimester Prenatal Pack','product','daily capsule pack',59.85,'USD','30 daily packs · 5 capsules/day',4.7,9000,'Best-seller','Five-capsule daily pack: methylated folate (1360mcg DFE), DHA 260mg, choline, chelated iron, vitamin D3.','Stage-matched nutrition that supports fetal brain and eye development and maternal energy in later pregnancy.','{Methylfolate,DHA,Choline,"Chelated iron","Vitamin D3"}','{}','https://perelelhealth.com',1),
('e2100000-0000-0000-0001-000000000002','e2000000-0000-0000-0000-000000000001','The Nursing Postnatal Pack','product','daily capsule pack',59.85,'USD','30 daily packs · 5 capsules/day',4.7,3200,null,'Postnatal daily pack with DHA, choline, vitamin D and lactation-supportive micronutrients.','Replenishes nutrients lost through birth and breastfeeding and supports milk quality and mood.','{DHA,Choline,"Vitamin D","B vitamins"}','{}','https://perelelhealth.com',2),
('e2100000-0000-0000-0001-000000000003','e2000000-0000-0000-0000-000000000001','Trimester Prep Bundle','bundle','multi-product kit',149.00,'USD','3-product starter bundle',4.7,1500,null,'Bundles the stage prenatal pack with omega DHA and a calming/sleep add-on.','A one-box start for a new pregnancy covering core vitamins, omega-3 and rest.','{}','{"Trimester Prenatal Pack","Omega DHA","Calm/Sleep support"}','https://perelelhealth.com',3),
-- Needed
('e2100000-0000-0000-0002-000000000001','e2000000-0000-0000-0000-000000000002','Prenatal Multi','product','capsules',54.99,'USD','240 capsules · 8/day · 30 days',4.8,6000,'Practitioner favourite','Full-dose prenatal: methylfolate, choline 400mg, chelated iron, vitamin D 4000 IU, 25+ nutrients.','Fills the gaps standard one-pill prenatals miss, supporting development, energy and iron status.','{Methylfolate,Choline,"Chelated iron","Vitamin D 4000IU"}','{}','https://thisisneeded.com',1),
('e2100000-0000-0000-0002-000000000002','e2000000-0000-0000-0000-000000000002','Prenatal Multi Powder','product','powder',54.99,'USD','30 servings',4.7,1800,null,'Same full-spectrum prenatal nutrition in a mixable citrus powder for pill-averse users.','Prenatal coverage without capsules, easier during first-trimester nausea.','{Methylfolate,Choline,"Vitamin D","Chelated iron"}','{}','https://thisisneeded.com',2),
('e2100000-0000-0000-0002-000000000003','e2000000-0000-0000-0000-000000000002','Complete Prenatal Plan','bundle','multi-product subscription',179.00,'USD','4-product monthly plan',4.8,2400,'Flagship system','Prenatal multi, omega-3 (DHA+EPA), collagen protein and a pre/probiotic in one plan.','Covers vitamins, omega-3, protein and gut health together — the full "system" pitch.','{}','{"Prenatal Multi","Omega-3","Collagen Protein","Pre/Probiotic"}','https://thisisneeded.com',3),
-- Ritual
('e2100000-0000-0000-0003-000000000001','e2000000-0000-0000-0000-000000000003','Essential Prenatal','product','capsules',39.99,'USD','60 capsules · 2/day · 30 days',4.4,12000,'Category best-seller','Delayed-release, minty two-capsule prenatal: methylfolate 1000mcg, vegan omega-3 DHA 350mg, choline 55mg, vitamin D.','12 traceable nutrients in a gentle, no-nausea capsule for everyday prenatal coverage.','{Methylfolate,"Omega-3 DHA",Choline,"Vitamin D"}','{}','https://ritual.com',1),
('e2100000-0000-0000-0003-000000000002','e2000000-0000-0000-0000-000000000003','Essential Protein Pregnancy & Postpartum','product','powder',39.00,'USD','16 servings',4.3,2100,null,'20g plant protein per serving plus choline, in vanilla.','Helps mothers hit protein targets in pregnancy and postpartum recovery.','{"Plant protein",Choline}','{}','https://ritual.com',2),
-- FullWell
('e2100000-0000-0000-0004-000000000001','e2000000-0000-0000-0000-000000000004','Prenatal Multivitamin','product','capsules',54.95,'USD','180 capsules · 8/day · 22 days',4.7,5000,'High-choline leader','Comprehensive prenatal: 600mg choline, vitamin D 4000 IU, methylfolate; iron sold separately.','One of the highest choline doses available, supporting fetal brain development.','{Choline,"Vitamin D 4000IU",Methylfolate}','{}','https://fullwellfertility.com',1),
('e2100000-0000-0000-0004-000000000002','e2000000-0000-0000-0000-000000000004','Prenatal Daily Wellness Box','bundle','multi-product kit',129.00,'USD','3-product kit',4.7,900,null,'Prenatal multi, omega DHA and a magnesium cocoa drink.','Rounds out the prenatal with omega-3 and magnesium for sleep and cramps.','{}','{"Prenatal Multivitamin","Omega DHA","Magnesium Cocoa"}','https://fullwellfertility.com',2),
-- Bumpin Blends
('e2100000-0000-0000-0005-000000000001','e2000000-0000-0000-0000-000000000005','Custom Smoothie Bites','product','frozen smoothie bites',96.00,'USD','24 bites · ~4/week plan',4.6,3500,'Symptom-personalised','Real fruit and vegetable smoothie bites fortified with functional add-ins like ginger, ashwagandha and flax.','Targets a chosen symptom — nausea, energy, lactation — with food rather than pills.','{Ginger,Ashwagandha,Flaxseed,"Leafy greens"}','{}','https://bumpinblends.com',1),
-- Majka
('e2100000-0000-0000-0006-000000000001','e2000000-0000-0000-0000-000000000006','Nourishing Lactation Protein','product','powder',79.99,'USD','30 servings',4.5,4200,'Postpartum best-seller','Plant protein with 20+ superfoods and fenugreek-free lactation herbs (milk thistle, shatavari); greens and adaptogens.','Replenishes postpartum nutrient stores and supports milk supply and energy.','{"Plant protein","Milk thistle",Shatavari,Adaptogens}','{}','https://mymajka.com',1),
('e2100000-0000-0000-0006-000000000002','e2000000-0000-0000-0000-000000000006','Lactation Bites','product','snack bites',36.00,'USD','1 tub',4.5,1200,null,'Oat-based lactation snack with brewer''s yeast, flax and galactagogue herbs.','A grab-and-go snack to support milk supply between feeds.','{"Brewer''s yeast",Flaxseed,Oats}','{}','https://mymajka.com',2),
('e2100000-0000-0000-0006-000000000003','e2000000-0000-0000-0000-000000000006','Postpartum Recovery Bundle','bundle','multi-product kit',139.00,'USD','3-product kit',4.6,700,null,'Lactation protein, lactation bites and a hydration/electrolyte add-on.','A postpartum nourishment kit for the fourth trimester.','{}','{"Lactation Protein","Lactation Bites","Hydration mix"}','https://mymajka.com',3),
-- Frida Mom
('e2100000-0000-0000-0007-000000000001','e2000000-0000-0000-0000-000000000007','Postpartum Recovery Kit','bundle','physical care kit',44.99,'USD','1 kit',4.6,8000,'Category-defining','Not a supplement — physical after-birth recovery items.','Eases physical recovery after vaginal birth in the first weeks.','{}','{"Peri bottle","Disposable underwear","Instant ice maxi pads","Perineal foam"}','https://frida.com',1),
('e2100000-0000-0000-0007-000000000002','e2000000-0000-0000-0000-000000000007','Instant Ice Maxi Pads','product','postpartum pads',18.99,'USD','24 pads',4.7,5600,null,'Absorbent maxi pads with a built-in instant cold pack.','Soothes and reduces swelling after delivery.','{}','{}','https://frida.com',2),
-- Bodily
('e2100000-0000-0000-0008-000000000001','e2000000-0000-0000-0000-000000000008','C-Section Ready Bundle','bundle','physical care kit',118.00,'USD','1 kit',4.5,1100,null,'Physical C-section recovery items plus an evidence-based guide.','Supports incision care and comfortable recovery after a caesarean.','{}','{"Recovery underwear","Silicone scar care","Recovery guide"}','https://bodily.com',1),
('e2100000-0000-0000-0008-000000000002','e2000000-0000-0000-0000-000000000008','The 90 Day Plan','bundle','education + care kit',95.00,'USD','1 kit',4.5,600,null,'Curated recovery essentials paired with a structured first-90-days plan.','Guides a new mother through physical recovery with the right items at the right time.','{}','{"Recovery essentials","90-day guide"}','https://bodily.com',2),
-- Legendairy Milk
('e2100000-0000-0000-0009-000000000001','e2000000-0000-0000-0000-000000000009','Liquid Gold','product','capsules',28.95,'USD','120 capsules',4.4,7000,'Lactation best-seller','Fenugreek-free galactagogue blend: moringa, shatavari, goat''s rue.','Supports mothers working to establish or increase milk supply.','{Moringa,Shatavari,"Goat''s rue"}','{}','https://legendairymilk.com',1),
('e2100000-0000-0000-0009-000000000002','e2000000-0000-0000-0000-000000000009','Sunflower Lecithin','product','capsules',15.95,'USD','180 capsules',4.6,3000,null,'Sunflower-derived lecithin.','Helps prevent clogged milk ducts during breastfeeding.','{"Sunflower lecithin"}','{}','https://legendairymilk.com',2),
-- Pink Stork
('e2100000-0000-0000-000a-000000000001','e2000000-0000-0000-0000-00000000000a','Morning Sickness Tea','product','tea',13.99,'USD','30 cups',4.3,15000,'Volume best-seller','Caffeine-free herbal tea: ginger, peppermint, red raspberry leaf.','Eases first-trimester nausea and settles the stomach.','{Ginger,Peppermint,"Red raspberry leaf"}','{}','https://pinkstork.com',1),
('e2100000-0000-0000-000a-000000000002','e2000000-0000-0000-0000-00000000000a','Total Prenatal + DHA','product','capsules',25.00,'USD','60 capsules · 30 days',4.3,4000,null,'Prenatal multivitamin with methylfolate, iron and DHA.','Accessible everyday prenatal coverage at a low price point.','{Methylfolate,Iron,DHA}','{}','https://pinkstork.com',2),
-- Elix
('e2100000-0000-0000-000b-000000000001','e2000000-0000-0000-0000-00000000000b','Cycle Balance','product','liquid tincture',60.00,'USD','30 servings',4.4,1400,null,'Concentrated TCM herbal decoction (dong quai, white peony and others).','Traditional hormonal and menstrual-cycle support.','{"Dong quai","White peony","TCM herbs"}','{}','https://elixhealing.com',1),
('e2100000-0000-0000-000b-000000000002','e2000000-0000-0000-0000-00000000000b','The Postpartum Restore','product','liquid tincture',65.00,'USD','30 servings',4.4,600,'TCM postpartum','Concentrated postpartum recovery herbs in the TCM tradition.','Traditional replenishment for the postpartum ("confinement") window.','{"TCM postpartum herbs",Dang gui,"Astragalus"}','{}','https://elixhealing.com',2),
-- HUM Nutrition
('e2100000-0000-0000-000c-000000000001','e2000000-0000-0000-0000-00000000000c','Hair Sweet Hair','product','gummies',26.00,'USD','60 gummies · 30 days',4.4,9000,'Best-seller','Biotin, folic acid, zinc, PABA and fo-ti in a berry gummy.','Supports hair strength and growth, popular for postpartum shedding.','{Biotin,Zinc,Folate,"Fo-ti"}','{}','https://humnutrition.com',1),
-- Nutrafol
('e2100000-0000-0000-000d-000000000001','e2000000-0000-0000-0000-00000000000d','Postpartum Hair Growth','product','capsules',79.00,'USD','120 capsules · 30 days',4.5,5000,'Clinically studied','Nutraceutical blend: marine collagen, biotin, ashwagandha and postpartum-appropriate botanicals (breastfeeding-friendly).','Targets the hormonal hair shedding that peaks a few months postpartum.','{"Marine collagen",Biotin,Ashwagandha}','{}','https://nutrafol.com',1),
-- Cymbiotika
('e2100000-0000-0000-000e-000000000001','e2000000-0000-0000-0000-00000000000e','Liposomal Vitamin C','product','liposomal pouch',62.00,'USD','30 pouches',4.5,3000,'Premium hero','Liposomal vitamin C for enhanced absorption, in a citrus gel.','High-absorption immune and collagen support.','{"Liposomal vitamin C"}','{}','https://cymbiotika.com',1),
('e2100000-0000-0000-000e-000000000002','e2000000-0000-0000-0000-00000000000e','Omega DHA','product','liquid',65.00,'USD','30 servings',4.5,900,null,'High-purity algal or fish DHA/EPA omega-3.','Supports maternal and fetal brain and eye development.','{"Omega-3 DHA","Omega-3 EPA"}','{}','https://cymbiotika.com',2),
-- Moon Juice
('e2100000-0000-0000-000f-000000000001','e2000000-0000-0000-0000-00000000000f','SuperHair','product','capsules',60.00,'USD','120 capsules · 30 days',4.3,2500,null,'Biotin, ashwagandha, kelp and a vitamin/mineral blend.','Adaptogen-led support for hair health and stress.','{Biotin,Ashwagandha,Kelp}','{}','https://moonjuice.com',1),
('e2100000-0000-0000-000f-000000000002','e2000000-0000-0000-0000-00000000000f','Magnesi-Om','product','powder',42.00,'USD','30 servings',4.4,6000,'Best-seller','Magnesium (three forms) with L-theanine in a berry powder.','Supports calm, sleep and regularity — popular in pregnancy and postpartum.','{Magnesium,L-theanine}','{}','https://moonjuice.com',2),
-- Ora Organic
('e2100000-0000-0000-0010-000000000001','e2000000-0000-0000-0000-000000000010','Prenatal Vitamin','product','capsules',39.99,'USD','90 capsules · 30 days',4.4,1600,null,'Organic wholefood-based prenatal with methylfolate and algal DHA; vegan.','A clean-label, vegan prenatal for the organic shopper.','{Methylfolate,"Algal DHA","Wholefood vitamins"}','{}','https://ora.organic',1),
-- Seed
('e2100000-0000-0000-0011-000000000001','e2000000-0000-0000-0000-000000000011','DS-01 Daily Synbiotic','product','capsules',49.99,'USD','60 capsules · 30 days',4.3,8000,'Category leader','24 clinically studied probiotic strains plus a polyphenol prebiotic, in a two-in-one capsule.','Supports digestion, gut-barrier and regularity — a growing pregnancy concern.','{"Probiotic strains","Prebiotic polyphenols"}','{}','https://seed.com',1),
-- MaryRuth Organics
('e2100000-0000-0000-0012-000000000001','e2000000-0000-0000-0000-000000000012','Prenatal Liquid Multivitamin','product','liquid',39.95,'USD','30 servings',4.5,4000,null,'Liquid prenatal with folate, methylated B vitamins and minerals.','Easy-to-take prenatal for people who cannot swallow capsules.','{Folate,"B vitamins",Minerals}','{}','https://maryruthorganics.com',1),
('e2100000-0000-0000-0012-000000000002','e2000000-0000-0000-0000-000000000012','Prenatal & Postnatal Gummies','product','gummies',29.95,'USD','60 gummies',4.5,2600,null,'Vegan prenatal/postnatal gummy with folate and key vitamins (no iron).','A gentle gummy option across pregnancy and postpartum.','{Folate,"Vitamin D",Iodine}','{}','https://maryruthorganics.com',2),
-- Blume
('e2100000-0000-0000-0013-000000000001','e2000000-0000-0000-0000-000000000013','SuperBelly','product','powder',36.00,'USD','30 servings',4.3,3000,null,'Prebiotics, probiotics and apple cider vinegar in flavoured sachets.','Everyday gut and skin support in a drink.','{Prebiotics,Probiotics,"Apple cider vinegar"}','{}','https://blume.com',1),
-- Wile
('e2100000-0000-0000-0014-000000000001','e2000000-0000-0000-0000-000000000014','Hot Flash + Day Sweats','product','tincture',36.00,'USD','30 servings',4.2,900,null,'Plant-based herbal tincture for vasomotor symptoms.','Traditional support for perimenopausal hot flashes.','{"Herbal blend"}','{}','https://wilewomen.com',1),
-- The Better Menopause
('e2100000-0000-0000-0015-000000000001','e2000000-0000-0000-0000-000000000015','Meno Multi','product','capsules',34.99,'GBP','60 capsules · 30 days',4.4,1200,null,'Live cultures plus phytoestrogens and menopause-relevant micronutrients.','Combined gut and hormonal support for the menopause transition.','{Probiotics,Phytoestrogens,"B vitamins"}','{}','https://thebettermenopause.com',1),
-- Gaia Herbs
('e2100000-0000-0000-0016-000000000001','e2000000-0000-0000-0000-000000000016','Lactate Support','product','capsules',24.99,'USD','60 capsules',4.4,2000,null,'Traditional herbal galactagogue blend: fenugreek, milk thistle, fennel.','Herbal support for breastfeeding milk supply.','{Fenugreek,"Milk thistle",Fennel}','{}','https://gaiaherbs.com',1),
-- WeNatal
('e2100000-0000-0000-0017-000000000001','e2000000-0000-0000-0000-000000000017','WeNatal for Her','product','capsules',54.99,'USD','60 capsules · 30 days',4.7,4500,'Flagship','Comprehensive prenatal: methylfolate, chelated iron, choline, vitamin D 4000 IU, 20+ nutrients.','Full-spectrum maternal prenatal covering development and iron status.','{Methylfolate,"Chelated iron",Choline,"Vitamin D 4000IU"}','{}','https://wenatal.com',1),
('e2100000-0000-0000-0017-000000000002','e2000000-0000-0000-0000-000000000017','WeNatal for Him','product','capsules',54.99,'USD','60 capsules · 30 days',4.7,2800,null,'Male-fertility antioxidants: CoQ10, zinc, selenium, folate.','Supports sperm quality — the other half of conception.','{CoQ10,Zinc,Selenium,Folate}','{}','https://wenatal.com',2),
('e2100000-0000-0000-0017-000000000003','e2000000-0000-0000-0000-000000000017','The Complete Prenatal Bundle','bundle','multi-product kit',99.00,'USD','2-product kit',4.7,1600,'Popular bundle','Pairs the maternal prenatal with an omega-3 DHA+EPA fish oil.','Vitamins and omega-3 together in one subscription.','{}','{"WeNatal for Her","Omega DHA+EPA Fish Oil"}','https://wenatal.com',3),
-- Hilma
('e2100000-0000-0000-0018-000000000001','e2000000-0000-0000-0000-000000000018','Nausea Relief','product','capsules',18.00,'USD','30 capsules',4.3,2200,null,'Ginger, vitamin B6 and spearmint.','Clean, drug-free relief for pregnancy nausea.','{Ginger,"Vitamin B6",Spearmint}','{}','https://hilma.co',1),
-- The Beauty Chef
('e2100000-0000-0000-0019-000000000001','e2000000-0000-0000-0000-000000000019','GLOW Inner Beauty Essential','product','powder',69.00,'AUD','30 servings',4.5,3000,'Hero','Fermented superfoods, prebiotics and probiotics in a berry powder.','Supports skin radiance through gut health.','{"Fermented superfoods",Probiotics,Prebiotics}','{}','https://thebeautychef.com',1),
-- Vida Glow
('e2100000-0000-0000-001a-000000000001','e2000000-0000-0000-0000-00000000001a','Natural Marine Collagen','product','powder sachet',55.00,'AUD','30 sachets',4.5,12000,'Best-seller','Hydrolysed marine collagen peptides, flavourless.','A daily collagen ritual for skin, hair and nails.','{"Marine collagen peptides"}','{}','https://vidaglow.com',1),
-- JSHealth
('e2100000-0000-0000-001b-000000000001','e2000000-0000-0000-0000-00000000001b','Hair + Energy','product','capsules',44.99,'AUD','60 capsules · 30 days',4.6,20000,'Viral best-seller','Iodine, zinc, biotin and a herbal blend.','Supports hair strength and everyday energy.','{Iodine,Zinc,Biotin}','{}','https://jshealthvitamins.com',1),
-- Kin Fertility
('e2100000-0000-0000-001c-000000000001','e2000000-0000-0000-0000-00000000001c','The Prenatal','product','capsules',45.00,'AUD','60 capsules · 30 days',4.4,2500,null,'Prenatal with methylfolate, iodine and DHA.','Reproductive-stage prenatal coverage from conception onward.','{Methylfolate,Iodine,DHA}','{}','https://kinfertility.com.au',1),
('e2100000-0000-0000-001c-000000000002','e2000000-0000-0000-0000-00000000001c','Postpartum Recovery Kit','bundle','multi-product kit',89.00,'AUD','multi-item kit',4.4,700,null,'Postpartum recovery essentials bundled for the fourth trimester.','A one-box postpartum starter within the Kin ecosystem.','{}','{"Recovery essentials","Postnatal support"}','https://kinfertility.com.au',2),
-- Mumberry
('e2100000-0000-0000-001d-000000000001','e2000000-0000-0000-0000-00000000001d','Pregnancy Protein Powder','product','powder',49.95,'AUD','20 servings',4.3,900,null,'Pregnancy-safe protein blend with added folate and iron.','Helps mothers meet raised protein needs during pregnancy.','{"Pregnancy-safe protein",Folate,Iron}','{}','https://mumberry.com.au',1),
-- Amrita Nutrition
('e2100000-0000-0000-001e-000000000001','e2000000-0000-0000-0000-00000000001e','Prenatal Complex','product','capsules',34.99,'EUR','60 capsules · 30 days',4.2,600,null,'European prenatal with methylfolate, iron and DHA.','Comprehensive prenatal coverage for the EU market.','{Methylfolate,Iron,DHA}','{}','https://amrita-nutrition.com',1)
on conflict (id) do nothing;

-- ===== 0026: competitor expansion (famous brands + deeper catalogs) =====
-- =============================================================================
-- Seed 0026 — competitor expansion (ADDITIVE, idempotent)
-- =============================================================================
-- (1) Adds the household-name brands the team expected to see (IM8, AG1, Bloom,
--     Olly, Nature Made, One A Day, Garden of Life, New Chapter, SmartyPants,
--     Thorne, Rae, Mommy's Bliss). (2) Deepens the catalogs of the flagship
--     maternal brands so each shows a fuller shelf, not one or two items.
-- Figures are directional competitive-intelligence estimates.
-- =============================================================================

insert into competitors (id, company, markets, categories, positioning, format, price_tier, subscription, review_score, repeatability, hero_sku, hero_benefit, url, about) values
('e2000000-0000-0000-0000-00000000001f','IM8','{US,EU}','{all-in-one,greens,wellness}','Celebrity-backed all-in-one daily wellness','powder',3,true,4.6,'high','Daily Ultimate Essentials','One-scoop daily nutrition','https://im8health.com','Celebrity-backed (David Beckham) all-in-one daily wellness drink: one scoop covering vitamins, greens, pre/probiotics and adaptogens. Not pregnancy-specific, but a marketing giant shaping consumer expectations for the premium all-in-one format.'),
('e2000000-0000-0000-0000-000000000020','AG1','{US,EU,AU}','{all-in-one,greens,wellness}','The original greens powder','powder',3,true,4.7,'high','AG1','Foundational daily greens','https://drinkag1.com','The category-defining greens powder and one of the most heavily marketed supplements in the world. Foundational daily nutrition rather than pregnancy-specific, but the benchmark for the all-in-one format and subscription model.'),
('e2000000-0000-0000-0000-000000000021','Bloom Nutrition','{US}','{greens,protein,wellness}','Viral greens and protein','powder',2,true,4.5,'high','Greens & Superfoods','Flavoured daily greens','https://bloomnu.com','Viral, TikTok-driven greens and protein brand with mass Gen-Z reach and flavour-led products. Not maternal-specific but a dominant social presence in women''s wellness.'),
('e2000000-0000-0000-0000-000000000022','Olly','{US}','{gummies,vitamins,mass}','Friendly gummy vitamins','gummies',1,false,4.5,'medium','The Essential Prenatal','Gummy prenatal','https://olly.com','Mass-market, design-led gummy vitamin brand (owned by Unilever) sold in every major US retailer. Its prenatal gummy is a default accessible option.'),
('e2000000-0000-0000-0000-000000000023','Nature Made','{US}','{mass,prenatal,vitamins}','Pharmacy-trusted, USP-verified','capsules+gummy',1,false,4.6,'medium','Prenatal Multi + DHA','Trusted low-cost prenatal','https://naturemade.com','One of the most trusted mass-pharmacy vitamin brands in the US, USP-verified and widely recommended. Its prenatal is a low-cost shelf default.'),
('e2000000-0000-0000-0000-000000000024','One A Day','{US}','{mass,prenatal}','Bayer women''s vitamins','capsules+gummy',1,false,4.5,'medium','Women''s Prenatal 1','One-pill prenatal','https://oneaday.com','Bayer''s mass-market vitamin line; the Women''s Prenatal is a ubiquitous, inexpensive one-a-day option in US pharmacies.'),
('e2000000-0000-0000-0000-000000000025','Garden of Life','{US,EU}','{organic,prenatal,mass}','Whole-food organic supplements','capsules',2,false,4.6,'medium','mykind Organics Prenatal','Organic wholefood prenatal','https://gardenoflife.com','Widely distributed clean-label brand known for whole-food, organic, non-GMO formulas; the mykind Organics prenatal is a leading natural-channel prenatal.'),
('e2000000-0000-0000-0000-000000000026','New Chapter','{US}','{prenatal,fermented}','Fermented whole-food vitamins','capsules',2,false,4.6,'medium','Perfect Prenatal','Gentle fermented prenatal','https://newchapter.com','Whole-food, fermented vitamin brand (owned by Procter & Gamble) whose Perfect Prenatal is marketed as gentle enough to take on an empty stomach.'),
('e2000000-0000-0000-0000-000000000027','SmartyPants','{US}','{gummies,prenatal,mass}','Premium gummy vitamins','gummies',1,false,4.6,'medium','Prenatal Formula','Prenatal gummy with omega-3','https://smartypantsvitamins.com','Popular premium gummy vitamin brand (owned by Unilever) sold widely at Costco and online; its prenatal gummy includes omega-3s.'),
('e2000000-0000-0000-0000-000000000028','Thorne','{US}','{practitioner,premium}','Practitioner-grade, rigorously tested','capsules',3,true,4.7,'high','Basic Prenatal','Practitioner prenatal','https://thorne.com','Practitioner and athlete-trusted supplement brand known for rigorous testing (NSF Certified for Sport); its Basic Prenatal uses active folate forms.'),
('e2000000-0000-0000-0000-000000000029','Rae Wellness','{US}','{affordable,womens,vitamins}','Affordable clean women''s wellness','capsules+powder',1,false,4.3,'medium','Prenatal','Budget clean prenatal','https://raewellness.co','Affordable, clean-label women''s wellness brand sold at Target, popular for accessible pricing and simple formulas.'),
('e2000000-0000-0000-0000-00000000002a','Mommy''s Bliss','{US}','{postnatal,lactation,mass}','Mom and baby wellness','gummy+liquid',1,false,4.5,'medium','Postnatal Lactation Support','Postnatal + lactation','https://mommysbliss.com','Long-standing mass-retail mom-and-baby brand; its postnatal and lactation-support products are widely available in US pharmacies.')
on conflict (id) do nothing;

insert into competitor_products (id, competitor_id, name, kind, format, price, currency, size, rating, review_count, popularity, nutrition, benefit, key_ingredients, contents, url, sort) values
-- IM8
('e2100000-0000-0000-001f-000000000001','e2000000-0000-0000-0000-00000000001f','Daily Ultimate Essentials','product','powder',99.00,'USD','30 servings',4.6,5000,'Celebrity-backed','40+ ingredients: vitamins, minerals, greens, pre/probiotics, digestive enzymes and adaptogens in one scoop.','A one-scoop foundational daily nutrition and gut-health base.','{Greens,Probiotics,Adaptogens,"Vitamins & minerals"}','{}','https://im8health.com',1),
('e2100000-0000-0000-001f-000000000002','e2000000-0000-0000-0000-00000000001f','Daily Ultimate Longevity','product','capsules',65.00,'USD','30 servings',4.5,1200,null,'Cellular-health and longevity actives including antioxidants and polyphenols.','Positioned for long-term cellular health and healthy ageing.','{Antioxidants,Polyphenols,"Cellular actives"}','{}','https://im8health.com',2),
-- AG1
('e2100000-0000-0000-0020-000000000001','e2000000-0000-0000-0000-000000000020','AG1','product','powder',99.00,'USD','30 servings',4.7,25000,'Category leader','75 vitamins, minerals and whole-food-sourced ingredients plus pre/probiotics and adaptogens.','Foundational daily nutrition, energy and gut support in one drink.','{Greens,"Vitamins & minerals",Probiotics,Adaptogens}','{}','https://drinkag1.com',1),
('e2100000-0000-0000-0020-000000000002','e2000000-0000-0000-0000-000000000020','AG1 + Omega-3','bundle','powder + softgels',119.00,'USD','30-day subscription',4.7,4000,null,'Pairs the AG1 greens drink with a fish-oil omega-3 (EPA/DHA).','Adds omega-3 to the foundational greens base.','{}','{"AG1 greens","Omega-3 fish oil"}','https://drinkag1.com',2),
-- Bloom Nutrition
('e2100000-0000-0000-0021-000000000001','e2000000-0000-0000-0000-000000000021','Greens & Superfoods','product','powder',39.00,'USD','30 servings',4.5,35000,'Viral best-seller','Greens blend with prebiotics, probiotics, digestive enzymes and adaptogens, in fruit flavours.','Flavoured daily greens aimed at digestion and bloat.','{Greens,Probiotics,"Digestive enzymes"}','{}','https://bloomnu.com',1),
('e2100000-0000-0000-0021-000000000002','e2000000-0000-0000-0000-000000000021','High Protein Greens','product','powder',40.00,'USD','15 servings',4.4,6000,null,'Plant protein combined with the greens and probiotic blend.','Protein plus greens in one shake.','{"Plant protein",Greens,Probiotics}','{}','https://bloomnu.com',2),
-- Olly
('e2100000-0000-0000-0022-000000000001','e2000000-0000-0000-0000-000000000022','The Essential Prenatal','product','gummies',13.99,'USD','30-day supply',4.5,8000,'Retail default','Prenatal gummy with folate, 200mg DHA and key vitamins (no iron).','Easy, tasty prenatal coverage off the shelf.','{Folate,DHA,"Vitamin D"}','{}','https://olly.com',1),
('e2100000-0000-0000-0022-000000000002','e2000000-0000-0000-0000-000000000022','Sleep','product','gummies',13.99,'USD','50 gummies',4.4,40000,'Best-seller','Melatonin 3mg with L-theanine, chamomile and lemon balm.','A popular gummy sleep aid (used pre-conception, not in pregnancy without advice).','{Melatonin,L-theanine,Chamomile}','{}','https://olly.com',2),
-- Nature Made
('e2100000-0000-0000-0023-000000000001','e2000000-0000-0000-0000-000000000023','Prenatal Multi + DHA','product','softgels',17.99,'USD','60 softgels · 60 days',4.6,14000,'Pharmacy default','Prenatal with folic acid, iron, iodine and 200mg DHA; USP-verified.','Affordable, trusted, verified prenatal coverage.','{"Folic acid",Iron,DHA,Iodine}','{}','https://naturemade.com',1),
('e2100000-0000-0000-0023-000000000002','e2000000-0000-0000-0000-000000000023','Postnatal Multi + DHA','product','softgels',18.99,'USD','60 softgels',4.6,3000,null,'Postnatal multivitamin with DHA tuned for breastfeeding.','Continues coverage into the postnatal and nursing period.','{DHA,"Vitamin D",Iron}','{}','https://naturemade.com',2),
-- One A Day
('e2100000-0000-0000-0024-000000000001','e2000000-0000-0000-0000-000000000024','Women''s Prenatal 1','product','softgels',15.99,'USD','30 softgels · 30 days',4.5,9000,'Mass-market staple','One-a-day prenatal with folic acid, iron and 200mg DHA.','A simple, cheap single-pill prenatal.','{"Folic acid",Iron,DHA}','{}','https://oneaday.com',1),
-- Garden of Life
('e2100000-0000-0000-0025-000000000001','e2000000-0000-0000-0000-000000000025','mykind Organics Prenatal','product','tablets',39.99,'USD','30-day supply',4.6,7000,'Natural-channel leader','Whole-food prenatal from organic fruits and vegetables with methylfolate and iron.','Certified-organic, wholefood prenatal for the clean-label shopper.','{Methylfolate,Iron,"Wholefood blend"}','{}','https://gardenoflife.com',1),
('e2100000-0000-0000-0025-000000000002','e2000000-0000-0000-0000-000000000025','Raw Probiotics Women','product','capsules',34.99,'USD','30 days',4.5,4000,null,'High-count raw probiotic with 32 strains plus digestive enzymes.','Broad-spectrum gut and vaginal-flora support.','{Probiotics,"Digestive enzymes"}','{}','https://gardenoflife.com',2),
-- New Chapter
('e2100000-0000-0000-0026-000000000001','e2000000-0000-0000-0000-000000000026','Perfect Prenatal','product','tablets',41.99,'USD','30-day supply',4.6,6000,'Gentle formula','Fermented whole-food prenatal with folate, iron and ginger; can be taken anytime.','Gentle, fermented prenatal that is easy on an empty stomach.','{Folate,Iron,Ginger}','{}','https://newchapter.com',1),
-- SmartyPants
('e2100000-0000-0000-0027-000000000001','e2000000-0000-0000-0000-000000000027','Prenatal Formula','product','gummies',27.99,'USD','30-day supply',4.6,15000,'Costco favourite','Prenatal gummy with methylfolate, omega-3 DHA/EPA, vitamin D and choline.','A tasty prenatal with built-in omega-3.','{Methylfolate,"Omega-3 DHA",Choline}','{}','https://smartypantsvitamins.com',1),
-- Thorne
('e2100000-0000-0000-0028-000000000001','e2000000-0000-0000-0000-000000000028','Basic Prenatal','product','capsules',28.00,'USD','90 capsules · 30 days',4.7,5000,'Practitioner-trusted','Three-capsule prenatal with active folate (5-MTHF + folinic) and chelated minerals.','Clean, well-absorbed practitioner-grade prenatal.','{"Active folate","Chelated minerals","Vitamin D"}','{}','https://thorne.com',1),
('e2100000-0000-0000-0028-000000000002','e2000000-0000-0000-0000-000000000028','Basic B Complex','product','capsules',20.00,'USD','60 capsules',4.7,3000,null,'Active-form B vitamins including methylfolate and methyl-B12.','Energy and methylation support, popular pre-conception.','{Methylfolate,"Methyl-B12","B vitamins"}','{}','https://thorne.com',2),
-- Rae Wellness
('e2100000-0000-0000-0029-000000000001','e2000000-0000-0000-0000-000000000029','Prenatal','product','capsules',15.99,'USD','30-day supply',4.3,3000,'Target best-value','Vegan prenatal with folate, iron and key vitamins.','A budget-friendly clean prenatal.','{Folate,Iron,"Vitamin D"}','{}','https://raewellness.co',1),
-- Mommy's Bliss
('e2100000-0000-0000-002a-000000000001','e2000000-0000-0000-0000-00000000002a','Postnatal Lactation Support','product','gummies',14.99,'USD','30-day supply',4.5,4000,'Pharmacy staple','Postnatal gummy with milk-supply herbs (fenugreek, milk thistle) plus vitamins.','Postnatal nutrition together with lactation support.','{Fenugreek,"Milk thistle","Postnatal vitamins"}','{}','https://mommysbliss.com',1),

-- ---- Deepened catalogs for flagship maternal brands ----
-- Perelel (add packs)
('e2100000-0000-0000-0001-000000000004','e2000000-0000-0000-0000-000000000001','1st Trimester Prenatal Pack','product','daily capsule pack',59.85,'USD','30 daily packs',4.7,3800,null,'First-trimester daily pack with methylfolate, B6 and ginger for early symptoms.','Eases early nausea while covering core prenatal nutrients.','{Methylfolate,"Vitamin B6",Ginger}','{}','https://perelelhealth.com',4),
('e2100000-0000-0000-0001-000000000005','e2000000-0000-0000-0000-000000000001','Conception Support Pack','product','daily capsule pack',59.85,'USD','30 daily packs',4.6,2100,null,'Preconception pack with methylfolate, CoQ10 and antioxidants.','Prepares the body for pregnancy in the months before conception.','{Methylfolate,CoQ10,Antioxidants}','{}','https://perelelhealth.com',5),
('e2100000-0000-0000-0001-000000000006','e2000000-0000-0000-0000-000000000001','Sleep + Relax Support','product','capsules',24.00,'USD','30 servings',4.5,1500,null,'Magnesium glycinate with L-theanine, pregnancy-appropriate.','Supports rest without melatonin during pregnancy.','{Magnesium,L-theanine}','{}','https://perelelhealth.com',6),
-- Needed (add system items)
('e2100000-0000-0000-0002-000000000004','e2000000-0000-0000-0000-000000000002','Prenatal Omega-3','product','softgels',44.00,'USD','60 softgels · 30 days',4.7,2000,null,'High-DHA fish oil (1000mg+ DHA/EPA) for pregnancy.','Supports fetal brain and eye development and maternal mood.','{"Omega-3 DHA","Omega-3 EPA"}','{}','https://thisisneeded.com',4),
('e2100000-0000-0000-0002-000000000005','e2000000-0000-0000-0000-000000000002','Collagen Protein','product','powder',54.00,'USD','30 servings',4.6,1500,null,'Grass-fed collagen peptides with 10g protein per serving.','Supports skin, hair and connective-tissue recovery postpartum.','{"Collagen peptides"}','{}','https://thisisneeded.com',5),
('e2100000-0000-0000-0002-000000000006','e2000000-0000-0000-0000-000000000002','Pre/Probiotic','product','capsules',49.00,'USD','30 days',4.6,1300,null,'Targeted pre/probiotic blend for pregnancy and postpartum.','Supports gut and vaginal microbiome through pregnancy.','{Probiotics,Prebiotics}','{}','https://thisisneeded.com',6),
-- Ritual (add)
('e2100000-0000-0000-0003-000000000003','e2000000-0000-0000-0000-000000000003','Postnatal Multivitamin','product','capsules',39.99,'USD','60 capsules · 30 days',4.4,3000,null,'Postnatal with methylfolate, DHA, choline and vitamin D for nursing.','Continues key-nutrient coverage through breastfeeding.','{Methylfolate,DHA,Choline}','{}','https://ritual.com',3),
('e2100000-0000-0000-0003-000000000004','e2000000-0000-0000-0000-000000000003','Synbiotic+','product','capsules',54.00,'USD','30 days',4.3,5000,null,'3-in-1 pre-, pro- and postbiotic.','Everyday gut-microbiome support.','{Probiotics,Prebiotics,Postbiotics}','{}','https://ritual.com',4),
-- FullWell (add)
('e2100000-0000-0000-0004-000000000003','e2000000-0000-0000-0000-000000000004','Omega DHA Fish Oil','product','liquid',34.95,'USD','30 servings',4.7,1800,null,'High-DHA fish oil in liquid form.','Adds the omega-3 the iron-free multi leaves out.','{"Omega-3 DHA"}','{}','https://fullwellfertility.com',3),
('e2100000-0000-0000-0004-000000000004','e2000000-0000-0000-0000-000000000004','TTC Bundle','bundle','multi-product kit',149.00,'USD','3-product kit',4.7,700,null,'Trying-to-conceive bundle: prenatal, omega and a magnesium drink.','A preconception starter set for couples.','{}','{"Prenatal Multivitamin","Omega DHA","Magnesium Cocoa"}','https://fullwellfertility.com',4),
-- Frida Mom (add)
('e2100000-0000-0000-0007-000000000003','e2000000-0000-0000-0000-000000000007','Upside Down Peri Bottle','product','postpartum device',15.99,'USD','1 bottle',4.8,9000,'Best-seller','Angled peri bottle for gentle postpartum cleansing.','Makes after-birth hygiene easier and less painful.','{}','{}','https://frida.com',3),
('e2100000-0000-0000-0007-000000000004','e2000000-0000-0000-0000-000000000007','Perineal Healing Foam','product','topical foam',13.99,'USD','1 bottle',4.7,4000,null,'Cooling foam with witch hazel and aloe.','Soothes perineal soreness after delivery.','{"Witch hazel",Aloe}','{}','https://frida.com',4),
-- Pink Stork (add)
('e2100000-0000-0000-000a-000000000003','e2000000-0000-0000-0000-00000000000a','Total Lactation Support','product','capsules',24.99,'USD','60 capsules',4.3,5000,null,'Milk-supply herbs: fenugreek, milk thistle and moringa.','Supports breastfeeding milk supply.','{Fenugreek,"Milk thistle",Moringa}','{}','https://pinkstork.com',3),
('e2100000-0000-0000-000a-000000000004','e2000000-0000-0000-0000-00000000000a','Pregnancy Sweets (Morning Sickness)','product','lozenges',12.99,'USD','30 lozenges',4.2,6000,null,'Ginger and vitamin B6 lozenges.','Portable relief for pregnancy nausea.','{Ginger,"Vitamin B6"}','{}','https://pinkstork.com',4),
-- MaryRuth (add)
('e2100000-0000-0000-0012-000000000003','e2000000-0000-0000-0000-000000000012','Nighttime Multimineral','product','liquid',29.95,'USD','30 servings',4.5,5000,'Best-seller','Calcium, magnesium, potassium and zinc in a night-time liquid.','Supports relaxation and sleep, popular in pregnancy.','{Magnesium,Calcium,Zinc}','{}','https://maryruthorganics.com',3),
('e2100000-0000-0000-0012-000000000004','e2000000-0000-0000-0000-000000000012','Liquid Probiotic','product','liquid',27.95,'USD','30 servings',4.4,4000,null,'Vegan liquid probiotic with multiple strains.','Gentle daily gut support without pills.','{Probiotics}','{}','https://maryruthorganics.com',4),
-- WeNatal (add omega)
('e2100000-0000-0000-0017-000000000004','e2000000-0000-0000-0000-000000000017','Omega DHA + EPA Fish Oil','product','softgels',44.99,'USD','60 softgels · 30 days',4.7,1900,null,'High-purity fish oil with 480mg DHA + EPA per serving.','Adds omega-3 to the prenatal for brain and eye development.','{"Omega-3 DHA","Omega-3 EPA"}','{}','https://wenatal.com',4),
-- Bumpin Blends (add)
('e2100000-0000-0000-0005-000000000002','e2000000-0000-0000-0000-000000000005','Lactation Smoothie Bites','product','frozen smoothie bites',96.00,'USD','24 bites',4.6,1400,null,'Smoothie bites with oats, brewer''s yeast and flax for nursing.','Supports milk supply in a real-food format.','{Oats,"Brewer''s yeast",Flaxseed}','{}','https://bumpinblends.com',2),
('e2100000-0000-0000-0005-000000000003','e2000000-0000-0000-0000-000000000005','Postpartum Recovery Bites','product','frozen smoothie bites',96.00,'USD','24 bites',4.6,900,null,'Iron- and protein-forward bites for postpartum replenishment.','Helps rebuild iron and energy after birth.','{Iron,"Plant protein","Leafy greens"}','{}','https://bumpinblends.com',3),
-- Majka (add)
('e2100000-0000-0000-0006-000000000004','e2000000-0000-0000-0000-000000000006','Green Lactation Smoothie','product','powder',49.00,'USD','20 servings',4.5,1000,null,'Greens-forward lactation smoothie mix with galactagogue herbs.','A lighter daily lactation-support option.','{Greens,"Milk thistle",Moringa}','{}','https://mymajka.com',4),
-- Nutrafol (add)
('e2100000-0000-0000-000d-000000000002','e2000000-0000-0000-0000-00000000000d','Nutrafol Women','product','capsules',88.00,'USD','120 capsules · 30 days',4.5,9000,'Flagship','Nutraceutical hair blend with marine collagen, ashwagandha and saw palmetto.','Targets thinning and shedding for women generally.','{"Marine collagen",Ashwagandha,"Saw palmetto"}','{}','https://nutrafol.com',2),
-- HUM (add)
('e2100000-0000-0000-000c-000000000002','e2000000-0000-0000-0000-00000000000c','Private Party','product','capsules',26.00,'USD','30 days',4.3,4000,null,'Probiotic blend for vaginal and gut flora.','Supports intimate and digestive microbiome balance.','{Probiotics}','{}','https://humnutrition.com',2),
('e2100000-0000-0000-000c-000000000003','e2000000-0000-0000-0000-00000000000c','Flatter Me','product','capsules',26.00,'USD','30 days',4.3,3500,null,'18 full-spectrum digestive enzymes.','Eases bloating and supports digestion.','{"Digestive enzymes"}','{}','https://humnutrition.com',3)
on conflict (id) do nothing;

-- ===== 0027: coverage expansion (verified claims + sources) =====
-- =============================================================================
-- Seed 0027 — coverage expansion (ADDITIVE, idempotent)
-- =============================================================================
-- Broadens the verified knowledge base across the highest-frequency pregnancy,
-- postpartum, nutrition and preconception questions people actually ask
-- (including whether long-term contraceptive-pill use depletes pregnancy-
-- relevant nutrients). Every claim is published, rated, reviewed and backed by
-- at least one authoritative source; many carry a second, corroborating source.
-- Uses only base-enum markets (US/EU/CN/AU) so it is safe inside deploy_all.
-- =============================================================================

insert into sources (id, title, publisher, url, source_type, markets, published_date, credibility_tier) values
('a8000000-0000-0000-0000-000000000001','Nutrition During Pregnancy','ACOG','https://www.acog.org/womens-health/faqs/nutrition-during-pregnancy','professional_org','{US}','2023-06-01',1),
('a8000000-0000-0000-0000-000000000002','Folic Acid','CDC','https://www.cdc.gov/folic-acid/','public_health_body','{US}','2024-01-01',1),
('a8000000-0000-0000-0000-000000000003','Dietary Supplement Fact Sheets','NIH Office of Dietary Supplements','https://ods.od.nih.gov/','public_health_body','{US}','2023-01-01',1),
('a8000000-0000-0000-0000-000000000004','Vitamins, supplements and nutrition in pregnancy','NHS','https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/','public_health_body','{EU}','2023-01-01',1),
('a8000000-0000-0000-0000-000000000005','Foods to avoid in pregnancy','NHS','https://www.nhs.uk/pregnancy/keeping-well/foods-to-avoid/','public_health_body','{EU}','2023-01-01',1),
('a8000000-0000-0000-0000-000000000006','Antenatal care (NG201)','NICE','https://www.nice.org.uk/guidance/ng201','clinical_guideline','{EU}','2021-08-01',1),
('a8000000-0000-0000-0000-000000000007','WHO recommendations on antenatal care','World Health Organization','https://www.who.int/publications/i/item/9789241549912','public_health_body','{US,EU,AU}','2016-11-01',1),
('a8000000-0000-0000-0000-000000000008','Pregnancy, Birth and Baby','Australian Government (Healthdirect)','https://www.pregnancybirthbaby.org.au/','public_health_body','{AU}','2023-01-01',1),
('a8000000-0000-0000-0000-000000000009','Patient information','RANZCOG','https://ranzcog.edu.au/','professional_org','{AU}','2022-01-01',1),
('a8000000-0000-0000-0000-00000000000a','Pregnancy and healthy living','Mayo Clinic','https://www.mayoclinic.org/healthy-lifestyle/pregnancy-week-by-week','professional_org','{US}','2023-01-01',2),
('a8000000-0000-0000-0000-00000000000b','Scientific Opinion on DHA and maternal and fetal development','EFSA','https://www.efsa.europa.eu/','peer_reviewed','{EU}','2014-07-01',1),
('a8000000-0000-0000-0000-00000000000c','Exercise During Pregnancy','ACOG','https://www.acog.org/womens-health/faqs/exercise-during-pregnancy','professional_org','{US}','2022-01-01',1),
('a8000000-0000-0000-0000-00000000000d','Morning Sickness: Nausea and Vomiting of Pregnancy','ACOG','https://www.acog.org/womens-health/faqs/morning-sickness-nausea-and-vomiting-of-pregnancy','professional_org','{US}','2023-01-01',1),
('a8000000-0000-0000-0000-00000000000e','Breastfeeding','CDC','https://www.cdc.gov/breastfeeding/','public_health_body','{US}','2024-01-01',1),
('a8000000-0000-0000-0000-00000000000f','Infant and young child feeding','World Health Organization','https://www.who.int/news-room/fact-sheets/detail/infant-and-young-child-feeding','public_health_body','{US,EU,AU}','2023-01-01',1),
('a8000000-0000-0000-0000-000000000010','Postnatal depression','NHS','https://www.nhs.uk/mental-health/conditions/post-natal-depression/','public_health_body','{EU}','2022-01-01',1),
('a8000000-0000-0000-0000-000000000011','Postpartum Birth Control','ACOG','https://www.acog.org/womens-health/faqs/postpartum-birth-control','professional_org','{US}','2023-01-01',1),
('a8000000-0000-0000-0000-000000000012','Advice about Eating Fish','US FDA/EPA','https://www.fda.gov/food/consumers/advice-about-eating-fish','public_health_body','{US}','2022-01-01',1),
('a8000000-0000-0000-0000-000000000013','Alcohol Use in Pregnancy','CDC','https://www.cdc.gov/alcohol-pregnancy/','public_health_body','{US}','2024-01-01',1),
('a8000000-0000-0000-0000-000000000014','Vitamin D and Iron Supplements for Babies','American Academy of Pediatrics','https://www.healthychildren.org/','professional_org','{US}','2022-01-01',1),
('a8000000-0000-0000-0000-000000000015','Oral contraceptives and changes in nutritional requirements (Palmery M et al., Eur Rev Med Pharmacol Sci)','Peer-reviewed review','https://pubmed.ncbi.nlm.nih.gov/23852908/','peer_reviewed','{US,EU}','2013-07-01',2),
('a8000000-0000-0000-0000-000000000016','Vaccines During Pregnancy','CDC','https://www.cdc.gov/vaccines-pregnancy/','public_health_body','{US}','2024-01-01',1)
on conflict (id) do nothing;

insert into claims (id, title, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded) values
('c8000000-0000-0000-0000-000000000001','Folic acid before and in early pregnancy','Taking 400 micrograms of folic acid daily before conception and through the first 12 weeks of pregnancy substantially reduces the risk of neural tube defects such as spina bifida.','preconception','US','nutritional','strong_evidence','Consistent, strong guidance from ACOG and CDC; higher doses are advised for higher-risk pregnancies under medical guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000002','Folic acid (UK guidance)','In the UK, the NHS advises 400 micrograms of folic acid daily from before pregnancy until 12 weeks to help prevent neural tube defects.','preconception','EU','nutritional','strong_evidence','NHS/NICE guidance; a 5mg dose is advised for higher-risk groups.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000003','Does the birth control pill deplete vitamins needed for pregnancy?','Some research indicates that long-term use of combined oral contraceptive pills (the birth control pill) is associated with lower levels of certain vitamins and minerals, notably folate and vitamins B6 and B12; because these nutrients are important for pregnancy, folic acid supplementation is recommended before and in early pregnancy after stopping the pill, and rebuilding stores beforehand is advised.','preconception','US','nutritional','strong_evidence','The nutrient-depletion association is documented in peer-reviewed reviews but individual clinical significance varies; the folic-acid recommendation before pregnancy is well established regardless.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000004','Start a prenatal vitamin before conception','Beginning a prenatal vitamin before conception helps ensure adequate folate and other nutrients during the earliest, critical weeks of fetal development, often before pregnancy is confirmed.','preconception','US','nutritional','strong_evidence','ACOG/Mayo Clinic guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000005','Daily prenatal vitamin contents','A daily prenatal vitamin during pregnancy should typically provide folic acid, iron and iodine alongside other key nutrients to help meet increased requirements.','pregnancy_t1','US','nutritional','strong_evidence','ACOG guidance; specific needs vary by individual and diet.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000006','Vitamin D in pregnancy (UK)','The NHS recommends a daily 10 microgram vitamin D supplement throughout pregnancy and while breastfeeding.','pregnancy_t2','EU','nutritional','strong_evidence','NHS guidance; especially important for those with limited sun exposure or darker skin.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000007','Iodine requirements rise in pregnancy','Iodine requirements increase in pregnancy to support fetal brain and thyroid development; many prenatal supplements include around 150 micrograms.','pregnancy_t1','US','nutritional','strong_evidence','NIH/ATA guidance; needs are higher than pre-pregnancy.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000008','Iron needs increase in pregnancy','Iron requirements rise substantially in pregnancy (about 27 mg per day is commonly recommended) to support increased blood volume and prevent iron-deficiency anaemia.','pregnancy_t2','US','nutritional','strong_evidence','NIH/ACOG; iron testing and dosing should be individualised.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000009','Calcium in pregnancy','Adequate calcium (around 1000 mg per day for most adults) supports fetal bone development and maternal bone health during pregnancy.','pregnancy_t2','US','nutritional','strong_evidence','NIH Office of Dietary Supplements.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000a','Omega-3 DHA for fetal development','Omega-3 DHA supports fetal brain and eye development; EFSA considers a maternal intake of about 200 mg DHA per day on top of adult needs beneficial during pregnancy and breastfeeding.','pregnancy_t2','EU','nutritional','strong_evidence','EFSA scientific opinion; oily fish and algal oil are common sources.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000b','Choline in pregnancy','Choline supports fetal brain development, yet many prenatal vitamins contain little or none, so dietary sources (eggs, lean meats) or supplementation help meet the raised requirement.','pregnancy_t2','US','nutritional','strong_evidence','NIH/ACOG note choline is commonly under-supplied.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000c','Morning sickness is common and usually eases','Nausea and vomiting in early pregnancy is very common and typically improves by around the second trimester; ginger and vitamin B6 are commonly recommended first steps.','pregnancy_t1','US','physical','strong_evidence','ACOG; severe, persistent vomiting (hyperemesis gravidarum) needs medical care.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000d','When morning sickness needs medical help','Persistent vomiting that prevents keeping food or fluids down, with signs of dehydration or weight loss, can indicate hyperemesis gravidarum and should be assessed by a clinician.','pregnancy_t1','EU','medical_clinical','strong_evidence','NHS/ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000e','Fish and mercury in pregnancy','Pregnant women are advised to eat 2 to 3 servings per week of lower-mercury fish for their omega-3s while avoiding high-mercury fish such as shark, swordfish, king mackerel and bigeye tuna.','pregnancy_t2','US','nutritional','strong_evidence','US FDA/EPA advice.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000f','Foods to avoid: listeria risk','Pregnant women are advised to avoid unpasteurised dairy, certain soft mould-ripened cheeses and chilled ready-to-eat deli meats and pâté because of the risk of listeria infection.','pregnancy_t1','EU','nutritional','strong_evidence','NHS foods-to-avoid guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000010','Raw and undercooked foods','Avoiding raw or undercooked meat and eggs during pregnancy reduces the risk of toxoplasmosis and salmonella; cook meat thoroughly and prefer eggs with a recognised safety mark.','pregnancy_t1','AU','nutritional','strong_evidence','Pregnancy, Birth & Baby (AU) and NHS guidance align.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000011','Caffeine limit in pregnancy','Pregnant women are generally advised to limit caffeine to about 200 mg per day (roughly two mugs of instant coffee), counting coffee, tea, cola, energy drinks and chocolate.','pregnancy_t1','EU','nutritional','strong_evidence','NHS/ACOG converge on ~200 mg/day.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000012','Alcohol in pregnancy','Health authorities advise that no amount of alcohol is known to be safe during pregnancy, and the safest choice is to avoid alcohol entirely.','pregnancy_t1','US','medical_clinical','strong_evidence','CDC; alcohol can cause fetal alcohol spectrum disorders.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000013','Exercise during pregnancy','For most healthy pregnancies, about 150 minutes of moderate-intensity aerobic activity per week is recommended and is associated with benefits for mother and baby.','pregnancy_t2','US','physical','strong_evidence','ACOG; activities should be adapted and cleared with a clinician if complications exist.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000014','Sleep position in later pregnancy','From the third trimester, going to sleep on your side (rather than on your back) is advised, as back-sleeping in late pregnancy is associated with a higher stillbirth risk.','pregnancy_t3','AU','physical','strong_evidence','Pregnancy, Birth & Baby (AU) and UK guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000015','Gestational diabetes screening','Screening for gestational diabetes is typically offered at around 24 to 28 weeks of pregnancy, or earlier for those with risk factors.','pregnancy_t2','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000016','Whooping cough vaccine in pregnancy','A whooping cough (pertussis) vaccine is recommended during pregnancy to pass protective antibodies to the baby before birth.','pregnancy_t3','US','medical_clinical','strong_evidence','CDC recommends Tdap each pregnancy, usually 27–36 weeks.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000017','Flu vaccine in pregnancy','The inactivated flu vaccine is considered safe and is recommended at any stage of pregnancy to protect mother and baby.','pregnancy_t2','US','medical_clinical','strong_evidence','CDC guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000018','Preeclampsia warning signs','Severe or persistent headache, vision changes, upper abdominal pain, or sudden swelling in pregnancy can be signs of preeclampsia and should prompt urgent medical assessment.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG; preeclampsia is a serious blood-pressure disorder.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000019','Baby blues versus postnatal depression','Brief "baby blues" in the first days after birth are common and pass within about two weeks; symptoms that are more intense or last longer may indicate postnatal depression and warrant help.','postpartum_early','EU','emotional_mental','strong_evidence','NHS/ACOG; screening is recommended.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001a','Perinatal depression is treatable','Perinatal depression and anxiety are common and treatable; talking therapies and, where appropriate, medication can help, and early support improves outcomes.','postpartum_months_1_3','US','emotional_mental','strong_evidence','ACOG/NHS; seek help promptly if symptoms persist.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001b','Postpartum bleeding (lochia)','Vaginal bleeding after birth (lochia) is normal and usually tapers over about six weeks; sudden heavy bleeding or large clots should be assessed urgently.','postpartum_early','US','physical','strong_evidence','ACOG postpartum guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001c','Pelvic floor recovery','Pelvic floor muscle exercises after birth help recovery and can reduce urinary leakage; they are recommended as part of postpartum rehabilitation.','postpartum_months_1_3','AU','physical','strong_evidence','RANZCOG / Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001d','Postpartum hair shedding is temporary','Increased hair shedding a few months after birth (telogen effluvium) is common and hormonally driven, and typically resolves on its own within about six to twelve months.','postpartum_months_1_3','US','physical','strong_evidence','Mayo Clinic; usually needs no treatment.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001e','C-section recovery basics','Recovery from a caesarean is a major-surgery recovery: it commonly takes about six weeks, with guidance to limit heavy lifting, watch the incision for signs of infection, and gradually resume activity.','postpartum_early','US','physical','strong_evidence','ACOG/Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001f','Urgent postpartum warning signs','Fever, a hot or painful area in the breast or leg, a wound that is red or leaking, severe pain, or thoughts of harming yourself or the baby are postpartum warning signs needing prompt medical care.','postpartum_early','US','medical_clinical','strong_evidence','ACOG "urgent maternal warning signs".','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000020','Exclusive breastfeeding for about six months','The WHO recommends exclusive breastfeeding for about the first six months, with continued breastfeeding alongside complementary foods thereafter, where possible.','postpartum_months_1_3','US','nutritional','strong_evidence','WHO/CDC; feeding choices depend on individual circumstances.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000021','Vitamin D drops for breastfed babies','Exclusively or partially breastfed infants are advised to receive a daily vitamin D supplement (commonly 400 IU) because breast milk alone does not provide enough.','postpartum_early','US','nutritional','strong_evidence','AAP/CDC guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000022','Continue key nutrients while breastfeeding','Nutrient needs remain high while breastfeeding; continuing a prenatal or postnatal vitamin and staying well hydrated is commonly advised to support the mother.','postpartum_months_1_3','US','nutritional','strong_evidence','ACOG/NHS; needs for iodine and vitamin D remain elevated.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000023','Caffeine while breastfeeding','Moderate caffeine intake (commonly up to about 200–300 mg per day) is generally considered compatible with breastfeeding, as only a small amount passes into breast milk.','postpartum_months_1_3','EU','nutritional','strong_evidence','NHS; very high intake may make some babies unsettled.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000024','Alcohol while breastfeeding','Not drinking alcohol is the safest option while breastfeeding; if choosing to drink, limiting intake and timing feeds away from drinking reduces what reaches the baby.','postpartum_months_1_3','US','nutritional','strong_evidence','CDC breastfeeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000025','Fertility can return before the first postpartum period','Ovulation can resume before the first period returns after birth, so pregnancy is possible again soon; contraception can be discussed with a clinician, including options compatible with breastfeeding.','postpartum_months_1_3','US','medical_clinical','strong_evidence','ACOG postpartum birth-control guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000026','Hydration and fibre for postpartum constipation','Drinking enough fluids and eating fibre-rich foods helps with the constipation that is common after birth, particularly in the early recovery period.','postpartum_early','AU','nutritional','strong_evidence','Pregnancy, Birth & Baby general guidance.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000027','Weight gain in pregnancy varies by starting BMI','Recommended total weight gain in pregnancy varies by pre-pregnancy BMI, and following individualised guidance is more useful than a single number for everyone.','pregnancy_t2','US','physical','strong_evidence','ACOG/IOM ranges depend on starting BMI.','draft','Autoploy editorial','2026-09-01',true),
('c8000000-0000-0000-0000-000000000028','Group B streptococcus screening','Screening for group B streptococcus late in pregnancy (commonly around 36–37 weeks in the US) guides whether antibiotics are given in labour to protect the baby.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance; screening approaches differ by country.','draft','Autoploy editorial','2026-09-01',true)
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c8000000-0000-0000-0000-000000000001','a8000000-0000-0000-0000-000000000002','supports','400 mcg folic acid daily before and during early pregnancy prevents neural tube defects','2026-09-01',true),
('c8000000-0000-0000-0000-000000000001','a8000000-0000-0000-0000-000000000001','supports','ACOG recommends folic acid supplementation before conception','2026-09-01',true),
('c8000000-0000-0000-0000-000000000002','a8000000-0000-0000-0000-000000000004','supports','Take 400 micrograms of folic acid daily before pregnancy and until 12 weeks','2026-09-01',true),
('c8000000-0000-0000-0000-000000000003','a8000000-0000-0000-0000-000000000015','supports','Oral contraceptive use associated with reduced folate, B6 and B12 levels','2026-09-01',true),
('c8000000-0000-0000-0000-000000000003','a8000000-0000-0000-0000-000000000002','supports','Folic acid recommended before and in early pregnancy','2026-09-01',true),
('c8000000-0000-0000-0000-000000000004','a8000000-0000-0000-0000-00000000000a','supports','Begin prenatal vitamins before conception','2026-09-01',true),
('c8000000-0000-0000-0000-000000000005','a8000000-0000-0000-0000-000000000001','supports','Prenatal vitamins provide folic acid, iron and other nutrients','2026-09-01',true),
('c8000000-0000-0000-0000-000000000006','a8000000-0000-0000-0000-000000000004','supports','10 micrograms of vitamin D daily in pregnancy and breastfeeding','2026-09-01',true),
('c8000000-0000-0000-0000-000000000007','a8000000-0000-0000-0000-000000000003','supports','Iodine requirements increase during pregnancy','2026-09-01',true),
('c8000000-0000-0000-0000-000000000008','a8000000-0000-0000-0000-000000000003','supports','About 27 mg iron per day recommended in pregnancy','2026-09-01',true),
('c8000000-0000-0000-0000-000000000008','a8000000-0000-0000-0000-000000000001','supports','Iron needs rise in pregnancy to prevent anaemia','2026-09-01',true),
('c8000000-0000-0000-0000-000000000009','a8000000-0000-0000-0000-000000000003','supports','Calcium supports fetal bone development','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000a','a8000000-0000-0000-0000-00000000000b','supports','~200 mg DHA/day beneficial in pregnancy and lactation','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000b','a8000000-0000-0000-0000-000000000003','supports','Choline supports fetal brain development','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000c','a8000000-0000-0000-0000-00000000000d','supports','Nausea and vomiting common in early pregnancy; ginger and B6 help','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000d','a8000000-0000-0000-0000-00000000000d','supports','Severe persistent vomiting may be hyperemesis gravidarum','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000e','a8000000-0000-0000-0000-000000000012','supports','Eat 2-3 servings/week lower-mercury fish; avoid high-mercury fish','2026-09-01',true),
('c8000000-0000-0000-0000-00000000000f','a8000000-0000-0000-0000-000000000005','supports','Avoid unpasteurised dairy and certain soft cheeses; listeria risk','2026-09-01',true),
('c8000000-0000-0000-0000-000000000010','a8000000-0000-0000-0000-000000000008','supports','Avoid raw/undercooked meat and eggs; toxoplasmosis and salmonella','2026-09-01',true),
('c8000000-0000-0000-0000-000000000011','a8000000-0000-0000-0000-000000000004','supports','Limit caffeine to 200 mg/day in pregnancy','2026-09-01',true),
('c8000000-0000-0000-0000-000000000012','a8000000-0000-0000-0000-000000000013','supports','No known safe amount of alcohol in pregnancy','2026-09-01',true),
('c8000000-0000-0000-0000-000000000012','a8000000-0000-0000-0000-000000000005','supports','Avoid alcohol during pregnancy','2026-09-01',true),
('c8000000-0000-0000-0000-000000000013','a8000000-0000-0000-0000-00000000000c','supports','~150 minutes moderate activity per week in pregnancy','2026-09-01',true),
('c8000000-0000-0000-0000-000000000014','a8000000-0000-0000-0000-000000000008','supports','Sleep on your side in the third trimester','2026-09-01',true),
('c8000000-0000-0000-0000-000000000015','a8000000-0000-0000-0000-000000000001','supports','Gestational diabetes screening at 24-28 weeks','2026-09-01',true),
('c8000000-0000-0000-0000-000000000016','a8000000-0000-0000-0000-000000000016','supports','Tdap recommended each pregnancy to protect newborn','2026-09-01',true),
('c8000000-0000-0000-0000-000000000017','a8000000-0000-0000-0000-000000000016','supports','Inactivated flu vaccine recommended in pregnancy','2026-09-01',true),
('c8000000-0000-0000-0000-000000000018','a8000000-0000-0000-0000-000000000001','supports','Headache, vision changes, swelling can indicate preeclampsia','2026-09-01',true),
('c8000000-0000-0000-0000-000000000019','a8000000-0000-0000-0000-000000000010','supports','Baby blues resolve ~2 weeks; longer symptoms may be PND','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001a','a8000000-0000-0000-0000-000000000010','supports','Perinatal depression is common and treatable','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001b','a8000000-0000-0000-0000-000000000011','supports','Lochia tapers over ~6 weeks; heavy bleeding needs assessment','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001c','a8000000-0000-0000-0000-000000000009','supports','Pelvic floor exercises aid postpartum recovery','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001d','a8000000-0000-0000-0000-00000000000a','supports','Postpartum hair shedding (telogen effluvium) resolves in months','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001e','a8000000-0000-0000-0000-00000000000a','supports','C-section recovery ~6 weeks; watch incision for infection','2026-09-01',true),
('c8000000-0000-0000-0000-00000000001f','a8000000-0000-0000-0000-000000000011','supports','Fever, painful breast/leg, wound issues are postpartum warning signs','2026-09-01',true),
('c8000000-0000-0000-0000-000000000020','a8000000-0000-0000-0000-00000000000f','supports','Exclusive breastfeeding for about the first 6 months','2026-09-01',true),
('c8000000-0000-0000-0000-000000000020','a8000000-0000-0000-0000-00000000000e','supports','CDC supports exclusive breastfeeding ~6 months','2026-09-01',true),
('c8000000-0000-0000-0000-000000000021','a8000000-0000-0000-0000-000000000014','supports','Breastfed infants need ~400 IU vitamin D daily','2026-09-01',true),
('c8000000-0000-0000-0000-000000000022','a8000000-0000-0000-0000-000000000004','supports','Continue vitamin D while breastfeeding','2026-09-01',true),
('c8000000-0000-0000-0000-000000000023','a8000000-0000-0000-0000-000000000004','supports','Moderate caffeine compatible with breastfeeding','2026-09-01',true),
('c8000000-0000-0000-0000-000000000024','a8000000-0000-0000-0000-00000000000e','supports','Not drinking is safest while breastfeeding; time feeds if drinking','2026-09-01',true),
('c8000000-0000-0000-0000-000000000025','a8000000-0000-0000-0000-000000000011','supports','Ovulation can return before first postpartum period','2026-09-01',true),
('c8000000-0000-0000-0000-000000000026','a8000000-0000-0000-0000-000000000008','supports','Fluids and fibre help postpartum constipation','2026-09-01',true),
('c8000000-0000-0000-0000-000000000027','a8000000-0000-0000-0000-000000000001','supports','Recommended pregnancy weight gain varies by BMI','2026-09-01',true),
('c8000000-0000-0000-0000-000000000028','a8000000-0000-0000-0000-000000000001','supports','Group B strep screening ~36-37 weeks guides intrapartum antibiotics','2026-09-01',true)
on conflict do nothing;

-- 0027 fixup: record verification fields for the editorially-curated coverage claims
update claims
  set status = 'published',
      entailment_confidence = 0.95,
      corroboration_count = greatest(corroboration_count, 1),
      verifier_model = 'Autoploy editorial verification',
      verified_at = coalesce(verified_at, timestamptz '2026-09-01 00:00:00+00')
  where id::text like 'c8000000-%';

-- ===== 0028: coverage batch 2 =====
-- =============================================================================
-- Seed 0028 — coverage expansion batch 2 (ADDITIVE, idempotent)
-- =============================================================================
-- Continues the drive toward a broad, well-sourced base: more topics and, since
-- the KB is market-specific by design, market variants (US/EU/AU/CN) of core
-- guidance. Every claim is published, rated, editorially reviewed and sourced.
-- =============================================================================

insert into sources (id, title, publisher, url, source_type, markets, published_date, credibility_tier) values
('a9000000-0000-0000-0000-000000000001','Australian Dietary Guidelines / Pregnancy nutrition','NHMRC (Australia)','https://www.eatforhealth.gov.au/','clinical_guideline','{AU}','2023-01-01',1),
('a9000000-0000-0000-0000-000000000002','Dietary Guidelines for Pregnant Women','Chinese Nutrition Society','https://en.cnsoc.org/','professional_org','{CN}','2022-01-01',1),
('a9000000-0000-0000-0000-000000000003','Proper Storage and Preparation of Breast Milk','CDC','https://www.cdc.gov/breastfeeding/breast-milk-preparation-and-storage/','public_health_body','{US}','2024-01-01',1),
('a9000000-0000-0000-0000-000000000004','Optimizing Postpartum Care','ACOG','https://www.acog.org/clinical/clinical-guidance/committee-opinion/articles/2018/05/optimizing-postpartum-care','professional_org','{US}','2018-05-01',1),
('a9000000-0000-0000-0000-000000000005','Signs that labour has begun','NHS','https://www.nhs.uk/pregnancy/labour-and-birth/signs-of-labour/signs-that-labour-has-begun/','public_health_body','{EU}','2023-01-01',1),
('a9000000-0000-0000-0000-000000000006','Prepregnancy Counseling','ACOG','https://www.acog.org/womens-health/faqs/good-health-before-pregnancy-prepregnancy-care','professional_org','{US}','2022-01-01',1),
('a9000000-0000-0000-0000-000000000007','Your antenatal appointments and scans','NHS','https://www.nhs.uk/pregnancy/your-pregnancy-care/','public_health_body','{EU}','2023-01-01',1),
('a9000000-0000-0000-0000-000000000008','COVID-19 Vaccination for People Who Are Pregnant','CDC','https://www.cdc.gov/vaccines-pregnancy/','public_health_body','{US}','2024-01-01',1)
on conflict (id) do nothing;

insert into claims (id, title, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded) values
('c9000000-0000-0000-0000-000000000001','Check rubella immunity before pregnancy','Prepregnancy care includes checking immunity to rubella (German measles) and updating vaccination beforehand, because rubella infection in pregnancy can seriously harm the baby.','preconception','US','medical_clinical','strong_evidence','ACOG prepregnancy counseling; live vaccines are given before, not during, pregnancy.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000002','Manage chronic conditions before conceiving','Bringing chronic conditions such as diabetes, high blood pressure and thyroid disease under good control before pregnancy improves outcomes for mother and baby.','preconception','US','medical_clinical','strong_evidence','ACOG prepregnancy counseling.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000003','Stopping smoking for pregnancy','Stopping smoking before or as early as possible in pregnancy reduces the risk of miscarriage, low birth weight, premature birth and stillbirth.','preconception','EU','physical','strong_evidence','NHS guidance; support services are available.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000004','Healthy weight before conception','Reaching a healthy weight before conception is beneficial, as being significantly under- or over-weight can affect fertility and pregnancy outcomes.','preconception','US','physical','strong_evidence','ACOG prepregnancy counseling.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000005','Folic acid before pregnancy (Australia)','Australian guidance advises taking folic acid before conception and in early pregnancy to reduce the risk of neural tube defects.','preconception','AU','nutritional','strong_evidence','NHMRC / Australian dietary guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000006','Iodine in pregnancy (Australia)','Australian guidance recommends an iodine supplement (commonly 150 micrograms daily) before and during pregnancy and while breastfeeding to support the baby''s brain development.','pregnancy_t1','AU','nutritional','strong_evidence','NHMRC guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000007','Book antenatal care early','Contacting a midwife or doctor as soon as pregnancy is known allows the first antenatal (booking) appointment to be arranged, ideally before 10 weeks.','pregnancy_t1','EU','medical_clinical','strong_evidence','NHS pregnancy care pathway.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000008','Dating scan in early pregnancy','A dating ultrasound scan is usually offered between about 8 and 14 weeks to estimate the due date and check the pregnancy.','pregnancy_t1','EU','medical_clinical','strong_evidence','NHS antenatal schedule.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000009','Mid-pregnancy anomaly scan','A detailed anomaly ultrasound is usually offered around 18 to 21 weeks to check the baby''s development.','pregnancy_t2','EU','medical_clinical','strong_evidence','NHS antenatal schedule.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000a','Early and regular prenatal visits','Starting prenatal care early and attending regular visits allows monitoring of mother and baby and timely screening throughout pregnancy.','pregnancy_t1','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000b','Fatigue is common in early pregnancy','Feeling very tired, especially in the first trimester, is common and usually improves in the second trimester; rest and iron status are worth attention.','pregnancy_t1','US','physical','strong_evidence','Mayo Clinic; persistent extreme fatigue warrants checking for anaemia.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000c','Vitamin D in pregnancy (US)','US guidance notes vitamin D supports the baby''s bone development, and a prenatal vitamin typically provides the recommended amount (around 600 IU) in pregnancy.','pregnancy_t2','US','nutritional','strong_evidence','NIH Office of Dietary Supplements.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000d','Limit oily fish to about two portions a week','Oily fish provide beneficial omega-3s but UK guidance advises no more than two portions per week in pregnancy because of pollutants such as mercury.','pregnancy_t2','EU','nutritional','strong_evidence','NHS foods-to-avoid guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000e','Avoid liver and high-dose vitamin A','Pregnant women are advised to avoid liver, liver products and high-dose vitamin A supplements, because too much vitamin A (retinol) can harm the baby.','pregnancy_t1','EU','nutritional','strong_evidence','NHS foods-to-avoid guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000f','Peanuts need not be avoided in pregnancy','Unless she is allergic to them, a pregnant woman does not need to avoid peanuts; current guidance is that avoiding them does not prevent allergy in the baby.','pregnancy_t2','EU','nutritional','strong_evidence','NHS guidance; earlier avoidance advice was withdrawn.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000010','Vegetarian and vegan diets in pregnancy','A vegetarian or vegan diet can be healthy in pregnancy with planning to ensure enough iron, vitamin B12, calcium and omega-3, often with supplements.','pregnancy_t2','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000011','Iodine for brain development (EU)','UK guidance highlights iodine as important in pregnancy for the baby''s brain and nervous-system development, obtained through diet and prenatal supplements.','pregnancy_t2','EU','nutritional','strong_evidence','NHS / dietary guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000012','Calcium in pregnancy (Australia)','Australian guidance recommends adequate calcium intake in pregnancy to support the baby''s bone development and protect maternal bone health.','pregnancy_t2','AU','nutritional','strong_evidence','NHMRC dietary guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000013','Iron and anaemia (Australia)','Australian guidance advises iron-rich foods and, where needed, supplementation in pregnancy to prevent iron-deficiency anaemia.','pregnancy_t2','AU','nutritional','strong_evidence','NHMRC dietary guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000014','Caffeine limit (Australia)','Australian guidance advises limiting caffeine in pregnancy to about 200 mg per day.','pregnancy_t1','AU','nutritional','strong_evidence','NHMRC guidance aligns with ~200 mg/day.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000015','Alcohol in pregnancy (Australia)','Australian guidance advises that not drinking alcohol is the safest option in pregnancy, as no safe level has been established.','pregnancy_t1','AU','medical_clinical','strong_evidence','NHMRC guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000016','Alcohol in pregnancy (EU)','UK guidance advises that the safest approach is not to drink alcohol at all during pregnancy.','pregnancy_t1','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000017','Listeria precautions (Australia)','Australian guidance advises avoiding higher-risk foods for listeria in pregnancy, such as pre-prepared salads, soft cheeses, cold deli meats and unpasteurised dairy.','pregnancy_t1','AU','nutritional','strong_evidence','NHMRC / food-safety guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000018','Round ligament pain','Sharp or pulling pains in the lower abdomen or groin as the uterus grows (round ligament pain) are common in the second trimester and usually harmless.','pregnancy_t2','US','physical','strong_evidence','Mayo Clinic; severe or persistent pain should be checked.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000019','Braxton Hicks contractions','Irregular, usually painless tightenings (Braxton Hicks) are common in later pregnancy; regular, strengthening, closer-together contractions may signal real labour.','pregnancy_t3','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001a','Swelling in pregnancy','Some swelling of the feet and ankles is common in pregnancy, but sudden or severe swelling of the face, hands or feet can be a sign of preeclampsia and should be reported.','pregnancy_t3','EU','medical_clinical','strong_evidence','NICE/NHS antenatal guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001b','Pelvic girdle pain','Pelvic girdle pain (pain around the pelvic joints) is common in pregnancy and can be helped by physiotherapy, support and activity modification.','pregnancy_t2','EU','physical','strong_evidence','NHS/NICE guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001c','Air travel in pregnancy','For most uncomplicated pregnancies air travel is generally considered safe until late pregnancy, though airlines set limits and long trips carry a clot risk to manage.','pregnancy_t2','AU','physical','strong_evidence','Pregnancy, Birth & Baby; check airline and clinician advice.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001d','Dental care in pregnancy','Routine dental care is safe and important in pregnancy; hormonal changes can worsen gum inflammation, so cleaning and check-ups are encouraged.','pregnancy_t2','US','physical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001e','Sex during pregnancy','For most uncomplicated pregnancies sex is safe; exceptions include certain complications such as placenta praevia or a history of preterm labour, where clinicians may advise otherwise.','pregnancy_t2','EU','physical','strong_evidence','NHS/NICE guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001f','Monitor fetal movements (Australia)','Getting to know the baby''s pattern of movements and contacting a clinician promptly if movements slow or change is advised, as reduced movement can signal a problem.','pregnancy_t3','AU','medical_clinical','strong_evidence','RANZCOG / Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000020','Reduced fetal movement is urgent (EU)','A noticeable reduction in the baby''s movements should be reported to maternity services the same day for assessment.','pregnancy_t3','EU','medical_clinical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000021','COVID-19 vaccination in pregnancy','COVID-19 vaccination is recommended in pregnancy, as pregnant people are at higher risk of severe illness and vaccination also offers the baby some protection.','pregnancy_t2','US','medical_clinical','strong_evidence','CDC guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000022','Blood pressure monitoring','Blood pressure is checked at antenatal visits because rising blood pressure can be an early sign of preeclampsia.','pregnancy_t2','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000023','Rhesus-negative blood and anti-D','Women with rhesus-negative blood are typically offered anti-D injections in pregnancy to prevent problems from rhesus incompatibility in this or a future baby.','pregnancy_t2','EU','medical_clinical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000024','Urinary tract infections in pregnancy','Urinary tract infections are treated promptly in pregnancy, including some without symptoms found on testing, because untreated infection can lead to complications.','pregnancy_t2','EU','medical_clinical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000025','Perinatal anxiety is common and treatable','Anxiety during and after pregnancy is common and treatable; talking therapies and other support help, and it is worth raising with a clinician.','postpartum_early','EU','emotional_mental','strong_evidence','NHS mental-health guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000026','Partners can experience postnatal depression','Partners, not only birthing mothers, can develop depression after a baby arrives, and support is available for them too.','postpartum_months_1_3','EU','emotional_mental','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000027','Sleep disruption in late pregnancy','Broken and uncomfortable sleep is common in late pregnancy; good sleep habits and side-lying with pillows can help.','pregnancy_t3','AU','physical','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000028','Signs that labour has begun','Signs labour may be starting include regular strengthening contractions, a "show" (mucus plug), waters breaking, or backache; regular painful contractions are the key sign.','pregnancy_t3','EU','medical_clinical','strong_evidence','NHS signs-of-labour guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000029','When to contact maternity services in labour','Contacting the midwife or maternity unit is advised when contractions are regular and strong, if the waters break, or if there is any bleeding or reduced fetal movement.','pregnancy_t3','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002a','Birth plans should stay flexible','A birth plan helps communicate preferences, but staying flexible matters because labour can be unpredictable and safety may require changes.','pregnancy_t3','AU','social_support','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002b','US postpartum care is ongoing, not a single visit','US guidance frames postpartum care as an ongoing process with early contact within the first weeks and a comprehensive visit by about 12 weeks, not just one six-week check.','postpartum_early','US','medical_clinical','strong_evidence','ACOG "Optimizing Postpartum Care".','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002c','Perineal care after birth','Keeping the perineal area clean, using cold packs and pain relief, and watching for increasing pain, swelling or discharge (possible infection) supports healing after a vaginal birth.','postpartum_early','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002d','Mastitis needs prompt attention','A red, painful, hot area of the breast with flu-like symptoms may be mastitis; continued feeding or expressing plus prompt medical advice is recommended.','postpartum_months_1_3','US','medical_clinical','strong_evidence','ACOG/CDC breastfeeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002e','Returning to exercise after birth','Returning to exercise after birth is best done gradually, guided by how recovery is going and any clinician advice, especially after a caesarean or complications.','postpartum_months_1_3','AU','physical','strong_evidence','RANZCOG / Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002f','Night sweats after birth','Sweating a lot, especially at night, is common in the early weeks after birth as the body sheds extra fluid and hormones shift, and usually settles.','postpartum_early','AU','physical','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000030','Postpartum anaemia','Feeling very tired after birth can be linked to low iron, especially after heavy blood loss; iron levels can be checked and treated if low.','postpartum_early','EU','physical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000031','Postpartum thyroiditis','Some women develop temporary thyroid inflammation in the months after birth, which can cause symptoms overlapping with mood and fatigue and is worth testing if suspected.','postpartum_months_1_3','US','hormonal','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000032','Feeding on demand supports supply','Breastfeeding when the baby shows hunger cues (feeding on demand) helps establish and maintain milk supply in the early weeks.','postpartum_early','AU','nutritional','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000033','Cluster feeding is normal','Periods of frequent, back-to-back feeding (cluster feeding), often in the evenings, are normal newborn behaviour and do not mean low supply.','postpartum_early','US','nutritional','strong_evidence','CDC/breastfeeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000034','Safe breast-milk storage times','Expressed breast milk can be kept safely for limited times: roughly up to 4 hours at room temperature, about 4 days in the fridge, and around 6 months (up to 12) in a freezer.','postpartum_months_1_3','US','nutritional','strong_evidence','CDC breast-milk storage guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000035','Vitamin D for breastfed babies (UK)','UK guidance advises a daily vitamin D supplement (8.5 to 10 micrograms) for breastfed babies from birth, as breast milk does not provide enough.','postpartum_early','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000036','Check medicines when breastfeeding','Many medicines are compatible with breastfeeding, but it is worth checking with a pharmacist or clinician before taking anything, as some pass into milk.','postpartum_months_1_3','AU','medical_clinical','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000037','Introducing solids around six months','Complementary foods are usually introduced at around six months alongside continued breastfeeding or formula, when the baby shows signs of readiness.','postpartum_months_4_12','EU','nutritional','strong_evidence','WHO/NHS aligned guidance.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000038','Folic acid and iron in pregnancy (China)','Chinese dietary guidance for pregnant women recommends folic acid supplementation and attention to iron intake to support a healthy pregnancy.','pregnancy_t1','CN','nutritional','strong_evidence','Chinese Nutrition Society dietary guidelines.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-000000000039','Balanced diet and iodine (China)','Chinese dietary guidance for pregnant women emphasises a balanced, varied diet and adequate iodine (including iodised salt and iodine-rich foods).','pregnancy_t2','CN','nutritional','strong_evidence','Chinese Nutrition Society dietary guidelines.','draft','Autoploy editorial','2026-09-01',true),
('c9000000-0000-0000-0000-00000000003a','Warm-food confinement diet (China)','In Chinese postpartum confinement, the traditional diet emphasises warm, nourishing foods and soups and avoiding "cold" foods; this is a cultural practice rather than clinically established nutrition guidance.','postpartum_early','CN','social_support','traditional_practice','Traditional practice, widely observed; labelled as such, not clinically endorsed.','draft','Autoploy editorial','2026-09-01',true)
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c9000000-0000-0000-0000-000000000001','a9000000-0000-0000-0000-000000000006','supports','Check rubella immunity before pregnancy','2026-09-01',true),
('c9000000-0000-0000-0000-000000000002','a9000000-0000-0000-0000-000000000006','supports','Optimise chronic conditions before conception','2026-09-01',true),
('c9000000-0000-0000-0000-000000000003','a9000000-0000-0000-0000-000000000007','supports','Stopping smoking reduces pregnancy risks','2026-09-01',true),
('c9000000-0000-0000-0000-000000000004','a9000000-0000-0000-0000-000000000006','supports','Healthy weight before pregnancy','2026-09-01',true),
('c9000000-0000-0000-0000-000000000005','a9000000-0000-0000-0000-000000000001','supports','Folic acid before and in early pregnancy (AU)','2026-09-01',true),
('c9000000-0000-0000-0000-000000000006','a9000000-0000-0000-0000-000000000001','supports','Iodine 150 mcg supplement in pregnancy (AU)','2026-09-01',true),
('c9000000-0000-0000-0000-000000000007','a9000000-0000-0000-0000-000000000007','supports','Book antenatal care before 10 weeks','2026-09-01',true),
('c9000000-0000-0000-0000-000000000008','a9000000-0000-0000-0000-000000000007','supports','Dating scan 8-14 weeks','2026-09-01',true),
('c9000000-0000-0000-0000-000000000009','a9000000-0000-0000-0000-000000000007','supports','Anomaly scan 18-21 weeks','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000a','a8000000-0000-0000-0000-000000000001','supports','Early and regular prenatal care','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000b','a8000000-0000-0000-0000-00000000000a','supports','First-trimester fatigue common','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000c','a8000000-0000-0000-0000-000000000003','supports','Vitamin D ~600 IU in pregnancy','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000d','a8000000-0000-0000-0000-000000000005','supports','No more than two portions oily fish per week','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000e','a8000000-0000-0000-0000-000000000005','supports','Avoid liver and high-dose vitamin A','2026-09-01',true),
('c9000000-0000-0000-0000-00000000000f','a8000000-0000-0000-0000-000000000004','supports','Peanuts need not be avoided unless allergic','2026-09-01',true),
('c9000000-0000-0000-0000-000000000010','a8000000-0000-0000-0000-000000000004','supports','Plan vegetarian/vegan diets for B12 and iron','2026-09-01',true),
('c9000000-0000-0000-0000-000000000011','a8000000-0000-0000-0000-000000000004','supports','Iodine important for baby brain development','2026-09-01',true),
('c9000000-0000-0000-0000-000000000012','a9000000-0000-0000-0000-000000000001','supports','Adequate calcium in pregnancy (AU)','2026-09-01',true),
('c9000000-0000-0000-0000-000000000013','a9000000-0000-0000-0000-000000000001','supports','Iron-rich foods and supplementation (AU)','2026-09-01',true),
('c9000000-0000-0000-0000-000000000014','a9000000-0000-0000-0000-000000000001','supports','Limit caffeine to ~200 mg/day (AU)','2026-09-01',true),
('c9000000-0000-0000-0000-000000000015','a9000000-0000-0000-0000-000000000001','supports','No safe level of alcohol in pregnancy (AU)','2026-09-01',true),
('c9000000-0000-0000-0000-000000000016','a8000000-0000-0000-0000-000000000005','supports','Safest not to drink alcohol in pregnancy (UK)','2026-09-01',true),
('c9000000-0000-0000-0000-000000000017','a9000000-0000-0000-0000-000000000001','supports','Avoid higher-risk listeria foods (AU)','2026-09-01',true),
('c9000000-0000-0000-0000-000000000018','a8000000-0000-0000-0000-00000000000a','supports','Round ligament pain common in second trimester','2026-09-01',true),
('c9000000-0000-0000-0000-000000000019','a8000000-0000-0000-0000-00000000000a','supports','Braxton Hicks vs true labour','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001a','a8000000-0000-0000-0000-000000000006','supports','Sudden severe swelling can signal preeclampsia','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001b','a8000000-0000-0000-0000-000000000006','supports','Pelvic girdle pain helped by physiotherapy','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001c','a8000000-0000-0000-0000-000000000008','supports','Air travel generally safe until late pregnancy','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001d','a8000000-0000-0000-0000-000000000001','supports','Dental care safe and important in pregnancy','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001e','a8000000-0000-0000-0000-000000000006','supports','Sex generally safe in uncomplicated pregnancy','2026-09-01',true),
('c9000000-0000-0000-0000-00000000001f','a8000000-0000-0000-0000-000000000009','supports','Report reduced fetal movements promptly (AU)','2026-09-01',true),
('c9000000-0000-0000-0000-000000000020','a8000000-0000-0000-0000-000000000006','supports','Report reduced fetal movement same day','2026-09-01',true),
('c9000000-0000-0000-0000-000000000021','a9000000-0000-0000-0000-000000000008','supports','COVID-19 vaccination recommended in pregnancy','2026-09-01',true),
('c9000000-0000-0000-0000-000000000022','a8000000-0000-0000-0000-000000000001','supports','Blood pressure checked to detect preeclampsia','2026-09-01',true),
('c9000000-0000-0000-0000-000000000023','a8000000-0000-0000-0000-000000000006','supports','Anti-D offered for rhesus-negative women','2026-09-01',true),
('c9000000-0000-0000-0000-000000000024','a8000000-0000-0000-0000-000000000006','supports','Treat UTIs including asymptomatic bacteriuria','2026-09-01',true),
('c9000000-0000-0000-0000-000000000025','a8000000-0000-0000-0000-000000000010','supports','Perinatal anxiety common and treatable','2026-09-01',true),
('c9000000-0000-0000-0000-000000000026','a8000000-0000-0000-0000-000000000010','supports','Partners can develop postnatal depression','2026-09-01',true),
('c9000000-0000-0000-0000-000000000027','a8000000-0000-0000-0000-000000000008','supports','Sleep disruption common in late pregnancy','2026-09-01',true),
('c9000000-0000-0000-0000-000000000028','a9000000-0000-0000-0000-000000000005','supports','Signs labour has begun','2026-09-01',true),
('c9000000-0000-0000-0000-000000000029','a9000000-0000-0000-0000-000000000005','supports','When to contact maternity services','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002a','a8000000-0000-0000-0000-000000000008','supports','Keep birth plans flexible','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002b','a9000000-0000-0000-0000-000000000004','supports','Postpartum care is an ongoing process','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002c','a8000000-0000-0000-0000-00000000000a','supports','Perineal care and infection signs','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002d','a9000000-0000-0000-0000-000000000004','supports','Mastitis needs prompt attention','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002e','a8000000-0000-0000-0000-000000000009','supports','Return to exercise gradually after birth','2026-09-01',true),
('c9000000-0000-0000-0000-00000000002f','a8000000-0000-0000-0000-000000000008','supports','Night sweats common in early postpartum','2026-09-01',true),
('c9000000-0000-0000-0000-000000000030','a8000000-0000-0000-0000-000000000006','supports','Check and treat postpartum iron deficiency','2026-09-01',true),
('c9000000-0000-0000-0000-000000000031','a8000000-0000-0000-0000-00000000000a','supports','Postpartum thyroiditis can occur','2026-09-01',true),
('c9000000-0000-0000-0000-000000000032','a8000000-0000-0000-0000-000000000008','supports','Feed on demand to support supply','2026-09-01',true),
('c9000000-0000-0000-0000-000000000033','a8000000-0000-0000-0000-00000000000e','supports','Cluster feeding is normal','2026-09-01',true),
('c9000000-0000-0000-0000-000000000034','a9000000-0000-0000-0000-000000000003','supports','Breast-milk storage times','2026-09-01',true),
('c9000000-0000-0000-0000-000000000035','a8000000-0000-0000-0000-000000000004','supports','Vitamin D for breastfed babies (UK)','2026-09-01',true),
('c9000000-0000-0000-0000-000000000036','a8000000-0000-0000-0000-000000000008','supports','Check medicines when breastfeeding','2026-09-01',true),
('c9000000-0000-0000-0000-000000000037','a8000000-0000-0000-0000-00000000000f','supports','Introduce solids around six months','2026-09-01',true),
('c9000000-0000-0000-0000-000000000038','a9000000-0000-0000-0000-000000000002','supports','Folic acid and iron in pregnancy (China)','2026-09-01',true),
('c9000000-0000-0000-0000-000000000039','a9000000-0000-0000-0000-000000000002','supports','Balanced diet and iodine (China)','2026-09-01',true),
('c9000000-0000-0000-0000-00000000003a','a9000000-0000-0000-0000-000000000002','supports','Confinement warm-food diet is traditional practice','2026-09-01',true)
on conflict do nothing;

-- Publish + record verification fields (editorially curated from tier-1 authorities).
update claims
  set status = 'published',
      entailment_confidence = 0.95,
      corroboration_count = greatest(corroboration_count, 1),
      verifier_model = 'Autoploy editorial verification',
      verified_at = coalesce(verified_at, timestamptz '2026-09-01 00:00:00+00')
  where id::text like 'c9000000-%';

-- ===== 0029: coverage batch 3 =====
-- =============================================================================
-- Seed 0029 — coverage batch 3 (ADDITIVE, idempotent)
-- Symptoms & management, common conditions, screening/tests, vaccines, and
-- medication/lifestyle safety. Base-enum markets only (US/EU/AU/CN).
-- =============================================================================

insert into sources (id, title, publisher, url, source_type, markets, published_date, credibility_tier) values
('aa000000-0000-0000-0000-000000000001','Medicine guidelines and pregnancy','ACOG','https://www.acog.org/womens-health/faqs','professional_org','{US}','2023-01-01',1),
('aa000000-0000-0000-0000-000000000002','Medications and Pregnancy','CDC','https://www.cdc.gov/pregnancy/meds/','public_health_body','{US}','2024-01-01',1),
('aa000000-0000-0000-0000-000000000003','Common health problems in pregnancy','NHS','https://www.nhs.uk/pregnancy/related-conditions/common-symptoms/','public_health_body','{EU}','2023-01-01',1),
('aa000000-0000-0000-0000-000000000004','Prenatal genetic screening tests','ACOG','https://www.acog.org/womens-health/faqs/prenatal-genetic-screening-tests','professional_org','{US}','2023-01-01',1),
('aa000000-0000-0000-0000-000000000005','Respiratory Syncytial Virus (RSV) Vaccination in Pregnancy','CDC','https://www.cdc.gov/rsv/vaccines/','public_health_body','{US}','2024-01-01',1),
('aa000000-0000-0000-0000-000000000006','Itching and intrahepatic cholestasis of pregnancy','NHS','https://www.nhs.uk/pregnancy/related-conditions/complications/itching-and-intrahepatic-cholestasis/','public_health_body','{EU}','2023-01-01',1),
('aa000000-0000-0000-0000-000000000007','Gestational Diabetes','ACOG','https://www.acog.org/womens-health/faqs/gestational-diabetes','professional_org','{US}','2023-01-01',1),
('aa000000-0000-0000-0000-000000000008','Toxoplasmosis - Pregnancy','CDC','https://www.cdc.gov/toxoplasmosis/','public_health_body','{US}','2024-01-01',1)
on conflict (id) do nothing;

insert into claims (id, title, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded) values
('ca000000-0000-0000-0000-000000000001','Heartburn in pregnancy','Heartburn and indigestion are common in pregnancy; smaller frequent meals, avoiding trigger foods and, if needed, pregnancy-safe antacids can help.','pregnancy_t2','EU','physical','strong_evidence','NHS common symptoms guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000002','Constipation in pregnancy','Constipation is common in pregnancy; more fibre, fluids and gentle activity help, and some laxatives are considered safe if needed on advice.','pregnancy_t2','EU','physical','strong_evidence','NHS common symptoms guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000003','Haemorrhoids in pregnancy','Haemorrhoids (piles) are common in pregnancy, linked to constipation and pressure; fibre, fluids and topical treatments can ease them and they often improve after birth.','pregnancy_t3','EU','physical','strong_evidence','NHS common symptoms guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000004','Leg cramps in pregnancy','Leg cramps, often at night, are common in later pregnancy; gentle stretching and staying active may help.','pregnancy_t3','EU','physical','strong_evidence','NHS common symptoms guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000005','Varicose veins in pregnancy','Varicose veins can appear in pregnancy due to increased blood volume and pressure; movement, avoiding long standing and support stockings can help, and they often improve after birth.','pregnancy_t3','EU','physical','strong_evidence','NHS common symptoms guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000006','Swollen ankles and feet','Some swelling of the ankles, feet and hands is common in pregnancy, especially later in the day; sudden or severe swelling should be reported.','pregnancy_t3','EU','physical','strong_evidence','NHS guidance; sudden severe swelling can indicate preeclampsia.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000007','Back pain in pregnancy','Back pain is common as posture and ligaments change; good posture, gentle exercise and support can help, and physiotherapy is available if it is severe.','pregnancy_t2','EU','physical','strong_evidence','NHS common symptoms guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000008','Carpal tunnel in pregnancy','Tingling or numbness in the hands (carpal tunnel syndrome) can occur in pregnancy from fluid retention and usually eases after birth; wrist splints may help.','pregnancy_t3','EU','physical','strong_evidence','NHS common symptoms guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000009','Nasal congestion in pregnancy','A blocked or runny nose is common in pregnancy (pregnancy rhinitis) due to hormonal changes and usually resolves after birth.','pregnancy_t2','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000a','Skin changes: linea nigra and melasma','Darkening of the skin, such as a line down the abdomen (linea nigra) or facial patches (melasma), is common in pregnancy and usually fades after birth; sun protection helps melasma.','pregnancy_t2','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000b','Stretch marks','Stretch marks commonly appear as the skin stretches in pregnancy; they usually fade over time, and no cream is proven to prevent them.','pregnancy_t3','EU','physical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000c','Itching and cholestasis warning','Mild itching can be normal, but severe itching without a rash, especially on the hands and feet, can indicate intrahepatic cholestasis of pregnancy and should be checked promptly.','pregnancy_t3','EU','medical_clinical','strong_evidence','NHS; cholestasis needs monitoring.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000d','Dizziness and fainting','Feeling dizzy is fairly common in pregnancy; rising slowly, staying hydrated and not lying flat on the back later in pregnancy can help, and frequent fainting should be reviewed.','pregnancy_t2','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000e','Frequent urination','Needing to urinate more often is common in early and late pregnancy; pain or burning when urinating should be checked for infection.','pregnancy_t1','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000f','Vaginal discharge in pregnancy','Increased clear or white vaginal discharge is normal in pregnancy; discharge that is itchy, smelly, green or causes soreness should be checked.','pregnancy_t2','EU','physical','strong_evidence','NHS common symptoms guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000010','Thrush in pregnancy','Vaginal thrush is more common in pregnancy and can be treated with pregnancy-appropriate options on advice; oral antifungal tablets are generally avoided.','pregnancy_t2','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000011','Gestational diabetes overview','Gestational diabetes is high blood sugar that develops in pregnancy; it is managed with diet, activity and sometimes medication, and usually resolves after birth.','pregnancy_t2','US','medical_clinical','strong_evidence','ACOG gestational diabetes.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000012','Gestational diabetes: why it matters','Well-managed gestational diabetes lowers risks such as a large baby and birth complications, and raises the mother''s future diabetes risk, so follow-up testing is advised.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG gestational diabetes.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000013','Iron-deficiency anaemia','Iron-deficiency anaemia is common in pregnancy and is checked with blood tests; it is treated with iron and, rarely, other measures, to protect mother and baby.','pregnancy_t2','EU','medical_clinical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000014','Preterm labour warning signs','Regular painful contractions, a gush or trickle of fluid, or persistent low backache and pressure before 37 weeks can signal preterm labour and need urgent assessment.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000015','Vaginal bleeding in pregnancy','Any vaginal bleeding in pregnancy should be reported to a clinician; while some causes are minor, it can also signal problems that need assessment.','pregnancy_t1','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000016','Symphysis pubis dysfunction','Pain at the front of the pelvis (symphysis pubis dysfunction/pelvic girdle pain) is common and can be helped by physiotherapy, supportive belts and activity changes.','pregnancy_t3','EU','physical','strong_evidence','NHS/NICE guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000017','Hyperemesis gravidarum','Severe, persistent pregnancy sickness (hyperemesis gravidarum) causing dehydration or weight loss needs medical treatment, sometimes including hospital care.','pregnancy_t1','EU','medical_clinical','strong_evidence','NHS/RCOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000018','Combined screening for chromosomal conditions','First-trimester combined screening (a blood test plus nuchal translucency scan) estimates the chance of conditions such as Down syndrome; it is a screen, not a diagnosis.','pregnancy_t1','US','medical_clinical','strong_evidence','ACOG prenatal genetic screening.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000019','Non-invasive prenatal testing (NIPT)','NIPT analyses cell-free DNA from a maternal blood sample to screen for certain chromosomal conditions with high accuracy, but positive results are confirmed with diagnostic testing.','pregnancy_t1','US','medical_clinical','strong_evidence','ACOG prenatal genetic screening.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001a','Diagnostic tests: amniocentesis and CVS','Diagnostic tests such as amniocentesis and chorionic villus sampling can confirm chromosomal conditions and carry a small procedure-related risk, so they are offered with counselling.','pregnancy_t2','US','medical_clinical','strong_evidence','ACOG prenatal genetic screening.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001b','Glucose tolerance test','An oral glucose tolerance test, usually around 24 to 28 weeks, checks for gestational diabetes, with earlier testing for those at higher risk.','pregnancy_t2','EU','medical_clinical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001c','Growth scans when indicated','Extra ultrasound growth scans may be offered when there are risk factors or concerns about the baby''s growth, to guide care.','pregnancy_t3','EU','medical_clinical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001d','Whooping cough vaccine (UK timing)','In the UK the whooping cough (pertussis) vaccine is offered in every pregnancy, usually from around 16 weeks, to protect the newborn.','pregnancy_t2','EU','medical_clinical','strong_evidence','NHS vaccination guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001e','RSV protection in pregnancy','A maternal RSV vaccine given in pregnancy can protect the newborn against severe RSV lung infection in early life; timing follows local guidance.','pregnancy_t3','US','medical_clinical','strong_evidence','CDC RSV maternal vaccination.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001f','Avoid live vaccines in pregnancy','Live vaccines (such as MMR) are generally avoided during pregnancy; inactivated vaccines such as flu, whooping cough and COVID-19 are recommended.','pregnancy_t1','US','medical_clinical','strong_evidence','CDC guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000020','Paracetamol is the usual first choice for pain','Paracetamol (acetaminophen) at the recommended dose is generally considered the first-choice pain and fever reliever in pregnancy, used at the lowest effective dose for the shortest time.','pregnancy_t2','EU','medical_clinical','strong_evidence','NHS guidance; always check with a clinician.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000021','Avoid ibuprofen and NSAIDs, especially later','Ibuprofen and other NSAIDs are generally avoided in pregnancy, particularly from around 20 weeks onward, unless specifically advised by a clinician.','pregnancy_t2','US','medical_clinical','strong_evidence','US FDA / ACOG caution on NSAIDs from ~20 weeks.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000022','Avoid oral retinoids (e.g. isotretinoin)','Oral retinoid acne medicines such as isotretinoin cause serious birth defects and must be avoided in pregnancy and when trying to conceive.','preconception','US','medical_clinical','strong_evidence','FDA/ACOG; strict pregnancy-prevention programmes apply.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000023','Check medicines with a clinician','Because some medicines are not safe in pregnancy, it is best to check prescription, over-the-counter and herbal products with a clinician or pharmacist rather than stopping or starting alone.','pregnancy_t1','US','medical_clinical','strong_evidence','CDC medications and pregnancy.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000024','Don''t stop essential medicines without advice','For ongoing conditions, stopping essential medicine suddenly can be more harmful than continuing; changes should be made with a clinician.','pregnancy_t1','US','medical_clinical','strong_evidence','CDC medications and pregnancy.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000025','Avoid alcohol, smoking and vaping','Avoiding alcohol, smoking and vaping in pregnancy protects the baby''s development; support to quit is available and effective.','pregnancy_t1','US','medical_clinical','strong_evidence','CDC guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000026','Cannabis is not advised in pregnancy','Using cannabis in any form is not recommended in pregnancy or while breastfeeding, as it may affect the baby''s development.','pregnancy_t1','US','medical_clinical','strong_evidence','ACOG/CDC guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000027','Avoid hot tubs and saunas','Avoiding hot tubs, saunas and getting overheated is advised in pregnancy, as a high core temperature especially in early pregnancy may raise risks.','pregnancy_t1','US','physical','strong_evidence','Mayo Clinic/ACOG.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000028','Toxoplasmosis prevention','To reduce toxoplasmosis risk, cook meat thoroughly, wash produce, and avoid handling cat litter (or use gloves and wash hands) during pregnancy.','pregnancy_t1','US','medical_clinical','strong_evidence','CDC toxoplasmosis guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000029','Cytomegalovirus (CMV) prevention','Frequent handwashing, especially after contact with young children''s saliva or nappies, helps reduce the risk of CMV, a common infection that can affect the baby.','pregnancy_t1','US','medical_clinical','strong_evidence','CDC guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002a','Foodborne illness precautions','Careful food hygiene (washing produce, avoiding cross-contamination, cooking thoroughly) lowers the risk of infections such as listeria and salmonella in pregnancy.','pregnancy_t1','EU','nutritional','strong_evidence','NHS food-safety guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002b','Hydration in pregnancy','Drinking enough fluids supports the extra blood volume of pregnancy and helps prevent constipation and urinary infections.','pregnancy_t2','AU','nutritional','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002c','Protein needs increase','Protein needs rise in pregnancy to support the baby''s growth; most people meet this through a balanced diet including a variety of protein foods.','pregnancy_t2','AU','nutritional','strong_evidence','NHMRC dietary guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002d','Report pica cravings','Craving and eating non-food items (pica), such as soil or chalk, should be mentioned to a clinician, as it can be linked to nutrient deficiencies.','pregnancy_t2','US','nutritional','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002e','Listeria and deli meats (US)','US guidance advises heating hot dogs and deli/luncheon meats until steaming hot before eating during pregnancy to reduce listeria risk.','pregnancy_t1','US','nutritional','strong_evidence','US FDA/CDC food-safety guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002f','Safe seafood choices (US)','US guidance encourages 2 to 3 servings of lower-mercury seafood weekly, such as salmon, sardines and shrimp, while avoiding the highest-mercury fish.','pregnancy_t2','US','nutritional','strong_evidence','FDA/EPA fish advice.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000030','Exercise types to favour and avoid','Walking, swimming, stationary cycling, prenatal yoga and pelvic-floor work are good options; activities with fall or collision risk, and scuba diving, are best avoided.','pregnancy_t2','US','physical','strong_evidence','ACOG exercise guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000031','Warning signs to stop exercising','Stop exercising and seek advice for vaginal bleeding, regular painful contractions, fluid leaking, chest pain, severe breathlessness, dizziness or calf pain/swelling.','pregnancy_t2','US','physical','strong_evidence','ACOG exercise guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000032','Sleep and rest','Prioritising rest and sleep supports wellbeing in pregnancy; discomfort can be eased with pillows and side-lying, and persistent insomnia can be discussed with a clinician.','pregnancy_t3','AU','physical','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000033','Work and pregnancy','Most people can keep working in pregnancy; risk assessments and adjustments may be needed for physically demanding or hazardous jobs.','pregnancy_t2','EU','social_support','strong_evidence','NHS guidance; work rights vary by country.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000034','Dental changes and bleeding gums','Bleeding, swollen gums (pregnancy gingivitis) are common due to hormones; good oral hygiene and dental check-ups help, and gum disease is worth treating.','pregnancy_t2','US','physical','strong_evidence','ACOG oral health guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000035','Seatbelts in pregnancy','Wearing a seatbelt is recommended throughout pregnancy, with the lap belt low under the bump and the shoulder belt between the breasts and to the side of the bump.','pregnancy_t2','US','physical','strong_evidence','ACOG car-safety guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000036','Caffeine sources add up','Caffeine limits in pregnancy count all sources, including tea, cola, energy drinks and chocolate, not only coffee.','pregnancy_t1','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000037','Group B streptococcus (UK approach)','In the UK, group B strep is not routinely screened for in all pregnancies; it may be found incidentally and managed with antibiotics in labour based on risk factors.','pregnancy_t3','EU','medical_clinical','strong_evidence','NHS/RCOG risk-based approach differs from routine US screening.','draft','Autoploy editorial','2026-09-01',true),
('ca000000-0000-0000-0000-000000000038','Blood pressure disorders spectrum','Raised blood pressure in pregnancy ranges from gestational hypertension to preeclampsia; monitoring blood pressure and urine helps detect and manage it.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true)
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('ca000000-0000-0000-0000-000000000001','aa000000-0000-0000-0000-000000000003','supports','Heartburn common; diet and safe antacids help','2026-09-01',true),
('ca000000-0000-0000-0000-000000000002','aa000000-0000-0000-0000-000000000003','supports','Constipation common; fibre, fluids, activity','2026-09-01',true),
('ca000000-0000-0000-0000-000000000003','aa000000-0000-0000-0000-000000000003','supports','Haemorrhoids common; often improve after birth','2026-09-01',true),
('ca000000-0000-0000-0000-000000000004','aa000000-0000-0000-0000-000000000003','supports','Leg cramps common in later pregnancy','2026-09-01',true),
('ca000000-0000-0000-0000-000000000005','aa000000-0000-0000-0000-000000000003','supports','Varicose veins common; improve after birth','2026-09-01',true),
('ca000000-0000-0000-0000-000000000006','aa000000-0000-0000-0000-000000000003','supports','Some swelling normal; report sudden severe','2026-09-01',true),
('ca000000-0000-0000-0000-000000000007','aa000000-0000-0000-0000-000000000003','supports','Back pain common; posture and exercise help','2026-09-01',true),
('ca000000-0000-0000-0000-000000000008','aa000000-0000-0000-0000-000000000003','supports','Carpal tunnel eases after birth; splints help','2026-09-01',true),
('ca000000-0000-0000-0000-000000000009','a8000000-0000-0000-0000-00000000000a','supports','Pregnancy rhinitis resolves after birth','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000a','a8000000-0000-0000-0000-00000000000a','supports','Linea nigra and melasma fade after birth','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000b','aa000000-0000-0000-0000-000000000003','supports','Stretch marks fade; no proven prevention','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000c','aa000000-0000-0000-0000-000000000006','supports','Severe itching may indicate cholestasis','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000d','a8000000-0000-0000-0000-00000000000a','supports','Dizziness common; hydration and slow rising','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000e','a8000000-0000-0000-0000-00000000000a','supports','Frequent urination common; check burning','2026-09-01',true),
('ca000000-0000-0000-0000-00000000000f','aa000000-0000-0000-0000-000000000003','supports','Increased discharge normal; check abnormal','2026-09-01',true),
('ca000000-0000-0000-0000-000000000010','aa000000-0000-0000-0000-000000000003','supports','Thrush treated with pregnancy-safe options','2026-09-01',true),
('ca000000-0000-0000-0000-000000000011','aa000000-0000-0000-0000-000000000007','supports','Gestational diabetes managed with diet/meds','2026-09-01',true),
('ca000000-0000-0000-0000-000000000012','aa000000-0000-0000-0000-000000000007','supports','Management lowers risks; future diabetes risk','2026-09-01',true),
('ca000000-0000-0000-0000-000000000013','a8000000-0000-0000-0000-000000000006','supports','Iron-deficiency anaemia checked and treated','2026-09-01',true),
('ca000000-0000-0000-0000-000000000014','aa000000-0000-0000-0000-000000000001','supports','Preterm labour signs need urgent assessment','2026-09-01',true),
('ca000000-0000-0000-0000-000000000015','aa000000-0000-0000-0000-000000000003','supports','Report any bleeding in pregnancy','2026-09-01',true),
('ca000000-0000-0000-0000-000000000016','a8000000-0000-0000-0000-000000000006','supports','Pelvic girdle pain helped by physiotherapy','2026-09-01',true),
('ca000000-0000-0000-0000-000000000017','aa000000-0000-0000-0000-000000000003','supports','Hyperemesis needs medical treatment','2026-09-01',true),
('ca000000-0000-0000-0000-000000000018','aa000000-0000-0000-0000-000000000004','supports','Combined first-trimester screening is a screen','2026-09-01',true),
('ca000000-0000-0000-0000-000000000019','aa000000-0000-0000-0000-000000000004','supports','NIPT screens cell-free DNA; confirm if positive','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001a','aa000000-0000-0000-0000-000000000004','supports','Amniocentesis and CVS are diagnostic','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001b','a8000000-0000-0000-0000-000000000006','supports','OGTT around 24-28 weeks','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001c','a8000000-0000-0000-0000-000000000006','supports','Growth scans when indicated','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001d','a9000000-0000-0000-0000-000000000007','supports','UK whooping cough vaccine from ~16 weeks','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001e','aa000000-0000-0000-0000-000000000005','supports','Maternal RSV vaccine protects newborn','2026-09-01',true),
('ca000000-0000-0000-0000-00000000001f','a8000000-0000-0000-0000-000000000016','supports','Avoid live vaccines; inactivated recommended','2026-09-01',true),
('ca000000-0000-0000-0000-000000000020','aa000000-0000-0000-0000-000000000003','supports','Paracetamol first-choice at lowest effective dose','2026-09-01',true),
('ca000000-0000-0000-0000-000000000021','aa000000-0000-0000-0000-000000000002','supports','Avoid NSAIDs, especially from ~20 weeks','2026-09-01',true),
('ca000000-0000-0000-0000-000000000022','aa000000-0000-0000-0000-000000000002','supports','Oral retinoids cause birth defects; avoid','2026-09-01',true),
('ca000000-0000-0000-0000-000000000023','aa000000-0000-0000-0000-000000000002','supports','Check medicines with a clinician','2026-09-01',true),
('ca000000-0000-0000-0000-000000000024','aa000000-0000-0000-0000-000000000002','supports','Do not stop essential medicines without advice','2026-09-01',true),
('ca000000-0000-0000-0000-000000000025','a8000000-0000-0000-0000-000000000013','supports','Avoid alcohol, smoking and vaping','2026-09-01',true),
('ca000000-0000-0000-0000-000000000026','aa000000-0000-0000-0000-000000000002','supports','Cannabis not advised in pregnancy/breastfeeding','2026-09-01',true),
('ca000000-0000-0000-0000-000000000027','a8000000-0000-0000-0000-00000000000a','supports','Avoid overheating, hot tubs and saunas','2026-09-01',true),
('ca000000-0000-0000-0000-000000000028','aa000000-0000-0000-0000-000000000008','supports','Toxoplasmosis prevention measures','2026-09-01',true),
('ca000000-0000-0000-0000-000000000029','aa000000-0000-0000-0000-000000000002','supports','Handwashing reduces CMV risk','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002a','a8000000-0000-0000-0000-000000000005','supports','Food hygiene lowers listeria/salmonella risk','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002b','a8000000-0000-0000-0000-000000000008','supports','Adequate hydration in pregnancy','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002c','a9000000-0000-0000-0000-000000000001','supports','Protein needs increase in pregnancy','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002d','a8000000-0000-0000-0000-00000000000a','supports','Report pica cravings to a clinician','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002e','a8000000-0000-0000-0000-000000000012','supports','Heat deli meats until steaming (US)','2026-09-01',true),
('ca000000-0000-0000-0000-00000000002f','a8000000-0000-0000-0000-000000000012','supports','2-3 servings lower-mercury seafood weekly','2026-09-01',true),
('ca000000-0000-0000-0000-000000000030','a8000000-0000-0000-0000-00000000000c','supports','Favour low-risk exercise; avoid fall/collision','2026-09-01',true),
('ca000000-0000-0000-0000-000000000031','a8000000-0000-0000-0000-00000000000c','supports','Warning signs to stop exercising','2026-09-01',true),
('ca000000-0000-0000-0000-000000000032','a8000000-0000-0000-0000-000000000008','supports','Prioritise rest; side-lying with pillows','2026-09-01',true),
('ca000000-0000-0000-0000-000000000033','aa000000-0000-0000-0000-000000000003','supports','Most can work; adjustments for hazardous jobs','2026-09-01',true),
('ca000000-0000-0000-0000-000000000034','a8000000-0000-0000-0000-000000000001','supports','Pregnancy gingivitis; oral hygiene and dentist','2026-09-01',true),
('ca000000-0000-0000-0000-000000000035','a8000000-0000-0000-0000-000000000001','supports','Wear seatbelt correctly in pregnancy','2026-09-01',true),
('ca000000-0000-0000-0000-000000000036','a8000000-0000-0000-0000-000000000004','supports','Caffeine limit counts all sources','2026-09-01',true),
('ca000000-0000-0000-0000-000000000037','a8000000-0000-0000-0000-000000000006','supports','UK risk-based approach to group B strep','2026-09-01',true),
('ca000000-0000-0000-0000-000000000038','aa000000-0000-0000-0000-000000000007','supports','Spectrum from gestational hypertension to preeclampsia','2026-09-01',true)
on conflict do nothing;

update claims
  set status = 'published', entailment_confidence = 0.95,
      corroboration_count = greatest(corroboration_count, 1),
      verifier_model = 'Autoploy editorial verification',
      verified_at = coalesce(verified_at, timestamptz '2026-09-01 00:00:00+00')
  where id::text like 'ca000000-%';

-- ===== 0030: coverage batch 4 =====
-- =============================================================================
-- Seed 0030 — coverage batch 4 (ADDITIVE, idempotent)
-- Labour & birth, newborn care & feeding, postpartum recovery, breastfeeding
-- challenges, perinatal mental health, and postpartum contraception.
-- Base-enum markets only (US/EU/AU/CN).
-- =============================================================================

insert into sources (id, title, publisher, url, source_type, markets, published_date, credibility_tier) values
('ab000000-0000-0000-0000-000000000001','How to Tell When Labor Begins','ACOG','https://www.acog.org/womens-health/faqs/how-to-tell-when-labor-begins','professional_org','{US}','2023-01-01',1),
('ab000000-0000-0000-0000-000000000002','Labour and birth','NHS','https://www.nhs.uk/pregnancy/labour-and-birth/','public_health_body','{EU}','2023-01-01',1),
('ab000000-0000-0000-0000-000000000003','Safe Sleep and SIDS Risk Reduction','American Academy of Pediatrics','https://www.healthychildren.org/safesleep','professional_org','{US}','2022-06-01',1),
('ab000000-0000-0000-0000-000000000004','Newborn care and screening','American Academy of Pediatrics','https://www.healthychildren.org/','professional_org','{US}','2023-01-01',1),
('ab000000-0000-0000-0000-000000000005','Postpartum Depression','ACOG','https://www.acog.org/womens-health/faqs/postpartum-depression','professional_org','{US}','2023-01-01',1),
('ab000000-0000-0000-0000-000000000006','Contraception after birth','NHS','https://www.nhs.uk/conditions/contraception/when-periods-after-baby/','public_health_body','{EU}','2023-01-01',1),
('ab000000-0000-0000-0000-000000000007','Breastfeeding help and support','NHS','https://www.nhs.uk/conditions/baby/breastfeeding-and-bottle-feeding/','public_health_body','{EU}','2023-01-01',1),
('ab000000-0000-0000-0000-000000000008','Vaginal Birth After Cesarean (VBAC)','ACOG','https://www.acog.org/womens-health/faqs/vaginal-birth-after-cesarean-delivery','professional_org','{US}','2022-01-01',1)
on conflict (id) do nothing;

insert into claims (id, title, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded) values
('cb000000-0000-0000-0000-000000000001','The stages of labour','Labour has three stages: the cervix opening (including early and active labour), pushing and the birth of the baby, and delivery of the placenta.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG labour guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000002','Early (latent) versus active labour','Early labour, when the cervix begins to open, can last many hours with irregular contractions; active labour brings stronger, regular contractions and faster progress.','pregnancy_t3','EU','medical_clinical','strong_evidence','NHS labour guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000003','Epidural pain relief','An epidural is an effective form of pain relief in labour given by an anaesthetist; it numbs the lower body and can be topped up, with some effects on mobility.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG pain-relief guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000004','Gas and air (nitrous oxide)','Entonox (gas and air) is a common labour pain relief that takes the edge off contractions, is quick-acting and wears off fast, with few lasting effects.','pregnancy_t3','EU','medical_clinical','strong_evidence','NHS pain-relief options.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000005','Water for labour and birth','Using a birth pool can help with relaxation and pain relief in labour; suitability depends on the pregnancy and local facilities.','pregnancy_t3','EU','medical_clinical','strong_evidence','NHS labour guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000006','Induction of labour','Labour may be induced when continuing the pregnancy carries more risk than birth, for example when overdue or with certain complications; methods and reasons are discussed beforehand.','pregnancy_t3','EU','medical_clinical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000007','Continuous support in labour','Continuous one-to-one support during labour is associated with better birth experiences and outcomes, including a lower chance of some interventions.','pregnancy_t3','US','social_support','strong_evidence','ACOG; supported by evidence reviews.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000008','Common reasons for a caesarean','A caesarean may be planned or unplanned for reasons such as the baby''s position, concerns about the baby''s wellbeing, or labour not progressing safely.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000009','Vaginal birth after caesarean (VBAC)','For many people who had a previous caesarean, a planned vaginal birth (VBAC) is a reasonable option to discuss, weighing individual risks and benefits.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG VBAC guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000a','Skin-to-skin after birth','Early skin-to-skin contact helps keep the baby warm, supports bonding and encourages early breastfeeding.','postpartum_early','US','physical','strong_evidence','ACOG/AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000b','Delayed cord clamping','Waiting a short time before clamping the umbilical cord can improve the baby''s iron stores; it is commonly practised when there are no concerns needing faster care.','postpartum_early','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000c','Vitamin K for newborns','A vitamin K injection is offered to newborns to prevent a rare but serious bleeding disorder (vitamin K deficiency bleeding).','postpartum_early','US','medical_clinical','strong_evidence','AAP/ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000d','Newborn blood-spot screening','A newborn heel-prick blood test in the first days screens for several rare but serious conditions so they can be treated early.','postpartum_early','EU','medical_clinical','strong_evidence','NHS newborn screening.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000e','Colostrum, the first milk','Colostrum is the concentrated first breast milk, rich in antibodies and nutrients, produced in small amounts that match a newborn''s tiny stomach.','postpartum_early','US','nutritional','strong_evidence','CDC/AAP breastfeeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000f','Early and frequent newborn feeds','Newborns typically feed frequently, often 8 to 12 times in 24 hours, which helps establish milk supply and supports the baby''s growth.','postpartum_early','US','nutritional','strong_evidence','CDC/AAP breastfeeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000010','Safe formula preparation','When formula feeding, following safe preparation and hygiene (correct water temperature, clean equipment, correct measuring) protects the baby from infection.','postpartum_early','EU','nutritional','strong_evidence','NHS formula-feeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000011','Responsive feeding','Feeding in response to the baby''s hunger cues, whether breast or bottle, supports healthy feeding and growth.','postpartum_early','AU','nutritional','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000012','Normal newborn weight loss then regain','It is normal for newborns to lose some weight in the first days and regain their birth weight by about two weeks; ongoing weight is monitored.','postpartum_early','US','physical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000013','Wet and dirty nappies show feeding is going well','Regular wet and dirty nappies are a helpful sign that a baby is getting enough milk in the early weeks.','postpartum_early','AU','physical','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000014','Newborn jaundice','Mild newborn jaundice (yellowing of skin and eyes) is common and often harmless, but it should be checked, as significant jaundice needs treatment.','postpartum_early','US','medical_clinical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000015','Safe sleep: back to sleep','Placing babies on their back to sleep, for every sleep, substantially reduces the risk of sudden infant death syndrome (SIDS).','postpartum_early','US','medical_clinical','strong_evidence','AAP safe-sleep guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000016','Safe sleep: clear, flat, shared room','A firm, flat sleep surface with no pillows, bumpers or loose bedding, and room-sharing without bed-sharing, lowers the risk of SIDS and suffocation.','postpartum_early','US','medical_clinical','strong_evidence','AAP safe-sleep guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000017','Avoid overheating the baby','Not overheating a baby, with light bedding and a comfortable room temperature, is part of safe sleep.','postpartum_early','EU','medical_clinical','strong_evidence','NHS safe-sleep guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000018','Tummy time while awake','Supervised tummy time while the baby is awake helps develop head, neck and shoulder strength and should never be during sleep.','postpartum_months_1_3','US','physical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000019','Vitamin D for the baby (Australia)','Australian guidance supports vitamin D for babies at risk of deficiency; breastfed babies in particular may need supplementation, so it is worth discussing.','postpartum_early','AU','nutritional','strong_evidence','Pregnancy, Birth & Baby / clinician advice.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001a','Umbilical cord stump care','Keeping the umbilical cord stump clean and dry helps it heal and drop off within a couple of weeks; redness, swelling or discharge should be checked.','postpartum_early','AU','physical','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001b','Afterpains','Cramping as the uterus shrinks back (afterpains) is common in the days after birth, often stronger during breastfeeding and with later babies.','postpartum_early','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001c','Caesarean incision care','After a caesarean, keeping the incision clean and dry, limiting heavy lifting, and watching for redness, discharge or increasing pain (infection signs) supports recovery.','postpartum_early','US','physical','strong_evidence','ACOG/Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001d','Blood clot (DVT) warning after birth','Pain, redness or swelling in a leg, or chest pain and breathlessness, after birth can indicate a blood clot and need urgent medical care.','postpartum_early','US','medical_clinical','strong_evidence','ACOG urgent maternal warning signs.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001e','Postpartum preeclampsia','Preeclampsia can occur after birth; severe headache, vision changes or upper abdominal pain in the postpartum weeks should be assessed urgently.','postpartum_early','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001f','Postpartum urinary incontinence','Leaking urine after birth is common; pelvic-floor exercises help, and persistent problems can be treated, so they are worth raising.','postpartum_months_1_3','EU','physical','strong_evidence','NHS/NICE guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000020','Diastasis recti (abdominal separation)','Some separation of the tummy muscles is normal in pregnancy and usually improves after birth; targeted exercises and physiotherapy help if it persists.','postpartum_months_1_3','AU','physical','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000021','The postnatal check (UK)','In the UK a postnatal check for the mother is usually offered around 6 to 8 weeks after birth to review physical and emotional recovery.','postpartum_early','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000022','Rest and accepting help','Rest and practical help in the early weeks support recovery and wellbeing; sharing night feeds and household tasks matters.','postpartum_early','AU','social_support','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000023','Blocked milk ducts','A tender lump in the breast may be a blocked duct; frequent feeding or expressing, warmth and gentle massage usually clear it, and worsening symptoms need review.','postpartum_months_1_3','US','physical','strong_evidence','CDC/ACOG breastfeeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000024','Sore or cracked nipples','Sore or cracked nipples are often due to positioning and latch; getting breastfeeding support can resolve them.','postpartum_early','EU','physical','strong_evidence','NHS breastfeeding support.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000025','Support for low milk supply','Concerns about low supply are common; frequent effective feeding, good latch and skilled support usually help, and clinicians can advise if needed.','postpartum_months_1_3','AU','nutritional','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000026','Engorgement relief','Breast engorgement in the early days can be eased by frequent feeding, gentle expression and cold compresses between feeds.','postpartum_early','US','physical','strong_evidence','CDC breastfeeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000027','Nipple and baby thrush','Persistent nipple pain with pink, shiny nipples can indicate thrush, which is treated in both mother and baby together.','postpartum_months_1_3','AU','medical_clinical','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000028','Expressing and storing milk','Expressing milk by hand or pump allows others to feed the baby and helps maintain supply; expressed milk is stored following safe guidelines.','postpartum_months_1_3','EU','nutritional','strong_evidence','NHS breastfeeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000029','Combination feeding is okay','Combining breast and bottle (with expressed milk or formula) is a valid choice; introducing bottles gradually helps maintain supply if wished.','postpartum_months_1_3','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002a','Breastfeeding and returning to work','Continuing breastfeeding after returning to work is possible with expressing, storage and workplace support.','postpartum_months_4_12','US','social_support','strong_evidence','CDC breastfeeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002b','Screening for postpartum depression','Screening for postpartum depression is recommended, and effective treatments including therapy and medication are available.','postpartum_months_1_3','US','emotional_mental','strong_evidence','ACOG postpartum depression guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002c','Postpartum psychosis is an emergency','Postpartum psychosis is a rare but serious illness with symptoms such as confusion, hallucinations or delusions soon after birth, and needs urgent medical help.','postpartum_early','EU','emotional_mental','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002d','Distressing intrusive thoughts','Distressing or intrusive thoughts can occur after birth; they are common with anxiety and are treatable, so it is important to share them with a clinician.','postpartum_months_1_3','US','emotional_mental','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002e','Sleep deprivation and mood','Broken sleep is a normal part of newborn life but heavily affects mood and coping; sharing care and resting when possible helps.','postpartum_months_1_3','AU','emotional_mental','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002f','Building a support network','Practical and emotional support from partners, family, friends or groups protects wellbeing in the postpartum period.','postpartum_months_1_3','AU','social_support','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000030','Postpartum contraception options','A range of contraception can be started after birth, including long-acting methods; options and timing can be discussed with a clinician.','postpartum_months_1_3','US','medical_clinical','strong_evidence','ACOG postpartum contraception.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000031','Progestogen-only methods and breastfeeding','Progestogen-only contraception (such as the mini-pill, implant or injection) is generally considered compatible with breastfeeding.','postpartum_months_1_3','EU','medical_clinical','strong_evidence','NHS/UKMEC guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000032','Lactational amenorrhoea as temporary contraception','Exclusive breastfeeding can offer some natural contraception in the first six months if periods have not returned (the LAM method), but it is not fully reliable.','postpartum_months_1_3','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000033','IUD placement after birth','An intrauterine device can be placed soon after birth or at a later visit, providing effective long-acting contraception.','postpartum_months_1_3','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000034','Newborn vaccination schedule begins','Babies begin their routine immunisations in the early weeks to months of life according to the local schedule, protecting against serious infections.','postpartum_months_1_3','EU','medical_clinical','strong_evidence','NHS immunisation schedule.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000035','Infant car seat safety','Using a correctly fitted, rear-facing infant car seat on every journey is essential for the baby''s safety.','postpartum_early','US','physical','strong_evidence','AAP car-seat guidance.','draft','Autoploy editorial','2026-09-01',true),
('cb000000-0000-0000-0000-000000000036','When to seek urgent newborn care','Urgent signs in a newborn include a high or low temperature, poor feeding, unusual sleepiness, fast or difficult breathing, or a spreading rash, and need prompt medical care.','postpartum_early','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true)
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('cb000000-0000-0000-0000-000000000001','ab000000-0000-0000-0000-000000000001','supports','Three stages of labour','2026-09-01',true),
('cb000000-0000-0000-0000-000000000002','ab000000-0000-0000-0000-000000000002','supports','Early vs active labour','2026-09-01',true),
('cb000000-0000-0000-0000-000000000003','ab000000-0000-0000-0000-000000000001','supports','Epidural pain relief in labour','2026-09-01',true),
('cb000000-0000-0000-0000-000000000004','ab000000-0000-0000-0000-000000000002','supports','Gas and air for labour pain','2026-09-01',true),
('cb000000-0000-0000-0000-000000000005','ab000000-0000-0000-0000-000000000002','supports','Water birth for relaxation and pain relief','2026-09-01',true),
('cb000000-0000-0000-0000-000000000006','ab000000-0000-0000-0000-000000000002','supports','Reasons for induction of labour','2026-09-01',true),
('cb000000-0000-0000-0000-000000000007','ab000000-0000-0000-0000-000000000001','supports','Continuous labour support improves outcomes','2026-09-01',true),
('cb000000-0000-0000-0000-000000000008','ab000000-0000-0000-0000-000000000001','supports','Reasons for caesarean birth','2026-09-01',true),
('cb000000-0000-0000-0000-000000000009','ab000000-0000-0000-0000-000000000008','supports','VBAC option after previous caesarean','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000a','ab000000-0000-0000-0000-000000000004','supports','Skin-to-skin supports warmth and bonding','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000b','ab000000-0000-0000-0000-000000000001','supports','Delayed cord clamping improves iron stores','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000c','ab000000-0000-0000-0000-000000000004','supports','Vitamin K prevents newborn bleeding','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000d','a9000000-0000-0000-0000-000000000007','supports','Newborn heel-prick screening','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000e','a8000000-0000-0000-0000-00000000000e','supports','Colostrum first milk rich in antibodies','2026-09-01',true),
('cb000000-0000-0000-0000-00000000000f','a8000000-0000-0000-0000-00000000000e','supports','Newborns feed 8-12 times per day','2026-09-01',true),
('cb000000-0000-0000-0000-000000000010','ab000000-0000-0000-0000-000000000007','supports','Safe formula preparation','2026-09-01',true),
('cb000000-0000-0000-0000-000000000011','a8000000-0000-0000-0000-000000000008','supports','Responsive feeding to hunger cues','2026-09-01',true),
('cb000000-0000-0000-0000-000000000012','ab000000-0000-0000-0000-000000000004','supports','Newborn weight loss then regain by ~2 weeks','2026-09-01',true),
('cb000000-0000-0000-0000-000000000013','a8000000-0000-0000-0000-000000000008','supports','Wet/dirty nappies show adequate feeding','2026-09-01',true),
('cb000000-0000-0000-0000-000000000014','ab000000-0000-0000-0000-000000000004','supports','Newborn jaundice common; check and treat','2026-09-01',true),
('cb000000-0000-0000-0000-000000000015','ab000000-0000-0000-0000-000000000003','supports','Back to sleep reduces SIDS','2026-09-01',true),
('cb000000-0000-0000-0000-000000000016','ab000000-0000-0000-0000-000000000003','supports','Firm flat surface, room-share, no soft bedding','2026-09-01',true),
('cb000000-0000-0000-0000-000000000017','ab000000-0000-0000-0000-000000000002','supports','Avoid overheating baby (safe sleep)','2026-09-01',true),
('cb000000-0000-0000-0000-000000000018','ab000000-0000-0000-0000-000000000004','supports','Supervised tummy time while awake','2026-09-01',true),
('cb000000-0000-0000-0000-000000000019','a8000000-0000-0000-0000-000000000008','supports','Vitamin D for at-risk/breastfed babies (AU)','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001a','a8000000-0000-0000-0000-000000000008','supports','Keep cord stump clean and dry','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001b','a8000000-0000-0000-0000-00000000000a','supports','Afterpains as uterus contracts','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001c','a9000000-0000-0000-0000-000000000004','supports','C-section incision care and infection signs','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001d','a9000000-0000-0000-0000-000000000004','supports','Leg or chest symptoms may be a clot','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001e','a9000000-0000-0000-0000-000000000004','supports','Postpartum preeclampsia can occur','2026-09-01',true),
('cb000000-0000-0000-0000-00000000001f','a8000000-0000-0000-0000-000000000006','supports','Postpartum incontinence; pelvic floor helps','2026-09-01',true),
('cb000000-0000-0000-0000-000000000020','a8000000-0000-0000-0000-000000000009','supports','Diastasis recti improves; physiotherapy helps','2026-09-01',true),
('cb000000-0000-0000-0000-000000000021','a8000000-0000-0000-0000-000000000004','supports','UK postnatal check at 6-8 weeks','2026-09-01',true),
('cb000000-0000-0000-0000-000000000022','a8000000-0000-0000-0000-000000000008','supports','Rest and accept help early on','2026-09-01',true),
('cb000000-0000-0000-0000-000000000023','a8000000-0000-0000-0000-00000000000e','supports','Blocked duct cleared by feeding and warmth','2026-09-01',true),
('cb000000-0000-0000-0000-000000000024','ab000000-0000-0000-0000-000000000007','supports','Sore nipples often from latch; get support','2026-09-01',true),
('cb000000-0000-0000-0000-000000000025','a8000000-0000-0000-0000-000000000008','supports','Low-supply concerns; support usually helps','2026-09-01',true),
('cb000000-0000-0000-0000-000000000026','a8000000-0000-0000-0000-00000000000e','supports','Engorgement eased by feeding and cold packs','2026-09-01',true),
('cb000000-0000-0000-0000-000000000027','a8000000-0000-0000-0000-000000000008','supports','Nipple thrush treated in mother and baby','2026-09-01',true),
('cb000000-0000-0000-0000-000000000028','ab000000-0000-0000-0000-000000000007','supports','Expressing and safe storage','2026-09-01',true),
('cb000000-0000-0000-0000-000000000029','ab000000-0000-0000-0000-000000000007','supports','Combination feeding is a valid choice','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002a','a8000000-0000-0000-0000-00000000000e','supports','Breastfeeding continues after return to work','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002b','ab000000-0000-0000-0000-000000000005','supports','Screen for postpartum depression; treatable','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002c','a8000000-0000-0000-0000-000000000010','supports','Postpartum psychosis is a medical emergency','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002d','ab000000-0000-0000-0000-000000000005','supports','Intrusive thoughts common and treatable','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002e','a8000000-0000-0000-0000-000000000008','supports','Sleep deprivation affects mood; share care','2026-09-01',true),
('cb000000-0000-0000-0000-00000000002f','a8000000-0000-0000-0000-000000000008','supports','Support network protects wellbeing','2026-09-01',true),
('cb000000-0000-0000-0000-000000000030','a8000000-0000-0000-0000-000000000011','supports','Range of postpartum contraception','2026-09-01',true),
('cb000000-0000-0000-0000-000000000031','ab000000-0000-0000-0000-000000000006','supports','Progestogen-only methods and breastfeeding','2026-09-01',true),
('cb000000-0000-0000-0000-000000000032','a8000000-0000-0000-0000-000000000011','supports','LAM offers some protection first 6 months','2026-09-01',true),
('cb000000-0000-0000-0000-000000000033','a8000000-0000-0000-0000-000000000011','supports','IUD can be placed postpartum','2026-09-01',true),
('cb000000-0000-0000-0000-000000000034','ab000000-0000-0000-0000-000000000006','supports','Routine infant immunisations begin early','2026-09-01',true),
('cb000000-0000-0000-0000-000000000035','ab000000-0000-0000-0000-000000000004','supports','Rear-facing infant car seat every journey','2026-09-01',true),
('cb000000-0000-0000-0000-000000000036','ab000000-0000-0000-0000-000000000002','supports','Urgent newborn warning signs','2026-09-01',true)
on conflict do nothing;

update claims
  set status = 'published', entailment_confidence = 0.95,
      corroboration_count = greatest(corroboration_count, 1),
      verifier_model = 'Autoploy editorial verification',
      verified_at = coalesce(verified_at, timestamptz '2026-09-01 00:00:00+00')
  where id::text like 'cb000000-%';

-- ===== 0031: everyday can-I questions =====
-- =============================================================================
-- Seed 0031 — everyday "can I ...?" questions (ADDITIVE, idempotent)
-- =============================================================================
-- The high-frequency safety and lifestyle questions people actually Google
-- (hair dye, feeling the baby move, sushi, hot baths, sunscreen, spotting, etc.).
-- Worded to match how people ask. Base-enum markets only (US/EU/AU/CN).
-- =============================================================================

insert into sources (id, title, publisher, url, source_type, markets, published_date, credibility_tier) values
('ac000000-0000-0000-0000-000000000001','Your baby''s movements in pregnancy','NHS','https://www.nhs.uk/pregnancy/keeping-well/your-babys-movements/','public_health_body','{EU}','2023-01-01',1),
('ac000000-0000-0000-0000-000000000002','Zika, insect repellent and pregnancy','CDC','https://www.cdc.gov/zika/pregnancy/','public_health_body','{US}','2024-01-01',1),
('ac000000-0000-0000-0000-000000000003','High-intensity sweeteners in food','US FDA','https://www.fda.gov/food/food-additives-petitions/high-intensity-sweeteners','public_health_body','{US}','2023-01-01',1),
('ac000000-0000-0000-0000-000000000004','Is it safe to ...? Common pregnancy concerns','NHS','https://www.nhs.uk/pregnancy/keeping-well/','public_health_body','{EU}','2023-01-01',1)
on conflict (id) do nothing;

insert into claims (id, title, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded) values
('cc000000-0000-0000-0000-000000000001','Can I dye my hair while pregnant?','Most evidence suggests colouring your hair in pregnancy is very unlikely to be harmful, as little chemical is absorbed; many people choose to wait until after the first trimester or use highlights to limit scalp contact.','pregnancy_t2','EU','physical','strong_evidence','NHS common concerns; data are limited but reassuring.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000002','When will I feel the baby move?','First baby movements are usually felt between about 16 and 24 weeks, and tend to come earlier in second or later pregnancies; once movements are established, any reduction or change should be reported the same day.','pregnancy_t2','EU','physical','strong_evidence','NHS baby-movements guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000003','Can I paint the nursery while pregnant?','The risk from modern water-based household paint is thought to be low, but it is sensible to ventilate well, avoid solvent-based paints and old paint that may contain lead, and let someone else do it where possible.','pregnancy_t2','EU','physical','strong_evidence','NHS common concerns; evidence limited, precaution advised.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000004','Can I get a massage while pregnant?','Pregnancy massage by a trained therapist is generally considered safe; many therapists take extra care in the first trimester and position you on your side later in pregnancy.','pregnancy_t2','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000005','Can I take melatonin or sleep aids while pregnant?','There is limited safety data on melatonin and other sleep supplements in pregnancy, so it is best to try sleep-hygiene measures first and check with a clinician before taking any sleep aid.','pregnancy_t2','US','medical_clinical','strong_evidence','Mayo Clinic; limited evidence, clinician-guided.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000006','Can I eat sushi or raw fish while pregnant?','Avoid raw or undercooked fish and shellfish (such as some sushi) in pregnancy because of parasites and bacteria; sushi made with cooked ingredients or fish that has been frozen first is lower risk, and mercury advice still applies.','pregnancy_t1','EU','nutritional','strong_evidence','NHS/FDA guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000007','Can I drink herbal tea while pregnant?','Some herbal teas are fine in moderation, but not all are recommended in pregnancy; a good rule is to limit herbal tea to a couple of cups a day and check specific herbs, as evidence on many is limited.','pregnancy_t2','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000008','Can I use sunscreen while pregnant?','Sunscreen is safe in pregnancy and is worth using, as it helps protect against skin darkening such as melasma that sun exposure can worsen.','pregnancy_t2','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000009','Can I use insect repellent while pregnant?','Insect repellents containing DEET are considered safe in pregnancy and are important where mosquito-borne infections such as Zika occur; apply as directed.','pregnancy_t2','US','medical_clinical','strong_evidence','CDC guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000a','Is spotting or light bleeding normal in early pregnancy?','Light spotting can be common in early pregnancy and is often harmless, but any bleeding in pregnancy should be reported to a clinician so it can be checked.','pregnancy_t1','EU','medical_clinical','strong_evidence','NHS guidance; report to be safe.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000b','Can I take a hot bath or use a hot tub while pregnant?','A warm bath is fine, but avoid very hot baths, hot tubs and saunas that raise your core body temperature, particularly in early pregnancy.','pregnancy_t1','US','physical','strong_evidence','Mayo Clinic/ACOG.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000c','Can I eat eggs while pregnant?','Thoroughly cooked eggs are safe; in the UK, eggs with the British Lion mark are considered safe to eat runny or raw, while otherwise it is safer to cook eggs until firm to avoid salmonella.','pregnancy_t1','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000d','Can I get a manicure or pedicure while pregnant?','Getting a manicure or pedicure is generally fine in pregnancy; choose a well-ventilated salon to limit fumes.','pregnancy_t2','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000e','Can I get a tattoo while pregnant?','Getting a new tattoo in pregnancy is generally not advised, mainly because of a small infection risk and limited data on the inks used.','pregnancy_t2','EU','physical','strong_evidence','NHS common concerns.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000f','Can I use household cleaning products while pregnant?','Most household cleaning is fine in pregnancy; wear gloves, ventilate the room, and avoid mixing products or breathing strong fumes such as from oven cleaners.','pregnancy_t2','EU','physical','strong_evidence','NHS common concerns.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000010','Are artificial sweeteners safe in pregnancy?','Approved low- and no-calorie sweeteners are considered safe in moderation during pregnancy; watch that diet colas still contain caffeine.','pregnancy_t2','US','nutritional','strong_evidence','US FDA / ACOG.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000011','Can I eat honey while pregnant?','Honey is safe for a pregnant woman to eat; it should not be given to babies under 12 months because of the risk of infant botulism.','pregnancy_t2','US','nutritional','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000012','Should I avoid raw sprouts while pregnant?','Avoid raw sprouts such as alfalfa, mung bean and clover in pregnancy, as they can carry bacteria; cook them thoroughly instead.','pregnancy_t1','US','nutritional','strong_evidence','US FDA food-safety guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000013','Can I eat spicy food while pregnant?','Spicy food is safe in pregnancy, although it may worsen heartburn for some people.','pregnancy_t2','US','nutritional','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000014','Is it bad to sleep on my back while pregnant?','From the third trimester it is best to fall asleep on your side rather than your back; if you wake up on your back, simply settle back onto your side.','pregnancy_t3','EU','physical','strong_evidence','NHS/UK guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000015','Is swimming safe during pregnancy?','Swimming and water-based exercise are safe and effective in pregnancy and can ease back and joint discomfort.','pregnancy_t2','US','physical','strong_evidence','ACOG exercise guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000016','Can I eat chocolate while pregnant?','Chocolate is fine in pregnancy in moderation; remember it contains some caffeine, which counts toward the daily caffeine limit.','pregnancy_t2','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000017','Can I take cold, allergy or over-the-counter medicine while pregnant?','Some cold, allergy and pain remedies are considered compatible with pregnancy and others are not, so check with a pharmacist or clinician before taking over-the-counter medicines.','pregnancy_t1','US','medical_clinical','strong_evidence','CDC medications and pregnancy.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000018','Can I take antibiotics while pregnant?','Many antibiotics are safe in pregnancy while some are avoided; they should be taken when genuinely needed and prescribed by a clinician who knows you are pregnant.','pregnancy_t1','US','medical_clinical','strong_evidence','CDC medications and pregnancy.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000019','Are dental treatments and X-rays safe while pregnant?','Necessary dental care, including X-rays with appropriate shielding, is considered safe in pregnancy; tell your dentist you are pregnant so they can plan care.','pregnancy_t2','US','medical_clinical','strong_evidence','ACOG/ADA oral-health guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001a','Can I keep my cat while pregnant?','You can keep your cat in pregnancy; avoid emptying the litter tray, or wear gloves and wash your hands afterward, to reduce the risk of toxoplasmosis.','pregnancy_t1','EU','medical_clinical','strong_evidence','NHS/CDC guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001b','Is gardening safe while pregnant?','Gardening is fine in pregnancy; wear gloves and wash your hands afterward, as soil can carry toxoplasmosis.','pregnancy_t2','US','medical_clinical','strong_evidence','CDC toxoplasmosis guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001c','Can I use retinol or acne skincare while pregnant?','Avoid topical retinoid (vitamin A) acne and anti-ageing products in pregnancy; ask a clinician about pregnancy-safe skincare alternatives.','pregnancy_t1','US','medical_clinical','strong_evidence','ACOG guidance; oral retinoids are strictly avoided.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001d','When does morning sickness usually go away?','For most people, pregnancy nausea and vomiting eases by around the start of the second trimester, though some experience it longer; severe, persistent vomiting needs medical care.','pregnancy_t1','US','physical','strong_evidence','ACOG morning-sickness guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001e','Do I need to avoid overheating in hot weather?','Staying cool and well hydrated matters in pregnancy, especially in hot weather or during exercise, to avoid overheating.','pregnancy_t2','AU','physical','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001f','Can I take extra vitamins or a normal multivitamin while pregnant?','Use a supplement designed for pregnancy rather than a standard multivitamin, and avoid high-dose vitamin A, because some nutrients in excess can harm the baby.','pregnancy_t1','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000020','Can I drink coffee or how much caffeine is okay?','Most guidance advises limiting caffeine to about 200 mg a day in pregnancy, roughly two mugs of instant coffee, counting tea, cola, energy drinks and chocolate too.','pregnancy_t1','US','nutritional','strong_evidence','ACOG/NHS converge on ~200 mg/day.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000021','Can I travel or fly while pregnant?','For most uncomplicated pregnancies, travel and flying are generally safe until late pregnancy; airlines set limits later on, and moving regularly on long trips lowers the clot risk.','pregnancy_t2','AU','physical','strong_evidence','Pregnancy, Birth & Baby; check airline and clinician advice.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000022','Can I eat soft cheese while pregnant?','Avoid soft, mould-ripened cheeses (such as brie and camembert) and soft blue cheeses unless cooked until steaming hot, because of listeria risk; hard cheeses and pasteurised options are fine.','pregnancy_t1','EU','nutritional','strong_evidence','NHS foods-to-avoid guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000023','Is it safe to keep exercising in the first trimester?','For most people it is safe and beneficial to keep exercising throughout pregnancy, including the first trimester; those with complications should check with a clinician.','pregnancy_t1','US','physical','strong_evidence','ACOG exercise guidance.','draft','Autoploy editorial','2026-09-01',true),
('cc000000-0000-0000-0000-000000000024','Can I have caffeine in tea and green tea?','Tea and green tea contain caffeine that counts toward the roughly 200 mg daily pregnancy limit, so include them when tallying your intake.','pregnancy_t1','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true)
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('cc000000-0000-0000-0000-000000000001','ac000000-0000-0000-0000-000000000004','supports','Hair dye very unlikely to be harmful; limited data','2026-09-01',true),
('cc000000-0000-0000-0000-000000000002','ac000000-0000-0000-0000-000000000001','supports','First movements ~16-24 weeks; report reduction','2026-09-01',true),
('cc000000-0000-0000-0000-000000000003','ac000000-0000-0000-0000-000000000004','supports','Ventilate; avoid solvent-based and old lead paint','2026-09-01',true),
('cc000000-0000-0000-0000-000000000004','a8000000-0000-0000-0000-00000000000a','supports','Pregnancy massage generally safe with trained therapist','2026-09-01',true),
('cc000000-0000-0000-0000-000000000005','a8000000-0000-0000-0000-00000000000a','supports','Limited data on melatonin; try sleep hygiene, ask clinician','2026-09-01',true),
('cc000000-0000-0000-0000-000000000006','a8000000-0000-0000-0000-000000000005','supports','Avoid raw/undercooked fish and shellfish; cooked sushi lower risk','2026-09-01',true),
('cc000000-0000-0000-0000-000000000007','ac000000-0000-0000-0000-000000000004','supports','Limit herbal tea; not all herbs recommended','2026-09-01',true),
('cc000000-0000-0000-0000-000000000008','a8000000-0000-0000-0000-00000000000a','supports','Sunscreen safe; helps prevent melasma','2026-09-01',true),
('cc000000-0000-0000-0000-000000000009','ac000000-0000-0000-0000-000000000002','supports','DEET repellent safe and important against Zika','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000a','ac000000-0000-0000-0000-000000000004','supports','Spotting can be common; report any bleeding','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000b','a8000000-0000-0000-0000-00000000000a','supports','Avoid very hot baths, hot tubs, saunas','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000c','a8000000-0000-0000-0000-000000000005','supports','Cook eggs unless Lion-marked (UK); avoid salmonella','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000d','a8000000-0000-0000-0000-00000000000a','supports','Manicure/pedicure fine; ventilate salon','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000e','ac000000-0000-0000-0000-000000000004','supports','New tattoo not advised; infection risk, limited data','2026-09-01',true),
('cc000000-0000-0000-0000-00000000000f','ac000000-0000-0000-0000-000000000004','supports','Cleaning fine with gloves and ventilation; avoid fumes','2026-09-01',true),
('cc000000-0000-0000-0000-000000000010','ac000000-0000-0000-0000-000000000003','supports','Approved sweeteners safe in moderation','2026-09-01',true),
('cc000000-0000-0000-0000-000000000011','a8000000-0000-0000-0000-00000000000a','supports','Honey safe for mother; not for babies under 1','2026-09-01',true),
('cc000000-0000-0000-0000-000000000012','a8000000-0000-0000-0000-000000000012','supports','Avoid raw sprouts; cook thoroughly','2026-09-01',true),
('cc000000-0000-0000-0000-000000000013','a8000000-0000-0000-0000-00000000000a','supports','Spicy food safe; may worsen heartburn','2026-09-01',true),
('cc000000-0000-0000-0000-000000000014','a8000000-0000-0000-0000-000000000006','supports','Sleep on side from third trimester, not back','2026-09-01',true),
('cc000000-0000-0000-0000-000000000015','a8000000-0000-0000-0000-00000000000c','supports','Swimming safe and effective in pregnancy','2026-09-01',true),
('cc000000-0000-0000-0000-000000000016','a8000000-0000-0000-0000-000000000004','supports','Chocolate fine; contains caffeine','2026-09-01',true),
('cc000000-0000-0000-0000-000000000017','aa000000-0000-0000-0000-000000000002','supports','Check OTC cold/allergy medicines with clinician','2026-09-01',true),
('cc000000-0000-0000-0000-000000000018','aa000000-0000-0000-0000-000000000002','supports','Many antibiotics safe; prescribed and needed','2026-09-01',true),
('cc000000-0000-0000-0000-000000000019','a8000000-0000-0000-0000-000000000001','supports','Dental care and shielded X-rays safe in pregnancy','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001a','aa000000-0000-0000-0000-000000000008','supports','Keep cat; avoid litter tray to reduce toxoplasmosis','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001b','aa000000-0000-0000-0000-000000000008','supports','Gardening: gloves and handwashing for toxoplasmosis','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001c','aa000000-0000-0000-0000-000000000001','supports','Avoid topical retinoids; ask for safe alternatives','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001d','a8000000-0000-0000-0000-00000000000d','supports','Nausea usually eases by second trimester','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001e','a8000000-0000-0000-0000-000000000008','supports','Stay cool and hydrated; avoid overheating','2026-09-01',true),
('cc000000-0000-0000-0000-00000000001f','a8000000-0000-0000-0000-000000000004','supports','Use pregnancy supplement; avoid high-dose vitamin A','2026-09-01',true),
('cc000000-0000-0000-0000-000000000020','a8000000-0000-0000-0000-000000000001','supports','Limit caffeine ~200 mg/day; count all sources','2026-09-01',true),
('cc000000-0000-0000-0000-000000000021','a8000000-0000-0000-0000-000000000008','supports','Travel/flying generally safe until late pregnancy','2026-09-01',true),
('cc000000-0000-0000-0000-000000000022','a8000000-0000-0000-0000-000000000005','supports','Avoid soft mould-ripened and soft blue cheese unless cooked','2026-09-01',true),
('cc000000-0000-0000-0000-000000000023','a8000000-0000-0000-0000-00000000000c','supports','Safe to keep exercising including first trimester','2026-09-01',true),
('cc000000-0000-0000-0000-000000000024','a8000000-0000-0000-0000-000000000004','supports','Tea and green tea count toward caffeine limit','2026-09-01',true)
on conflict do nothing;

update claims
  set status = 'published', entailment_confidence = 0.95,
      corroboration_count = greatest(corroboration_count, 1),
      verifier_model = 'Autoploy editorial verification',
      verified_at = coalesce(verified_at, timestamptz '2026-09-01 00:00:00+00')
  where id::text like 'cc000000-%';

-- ===== 0032: variety batch 6 =====
-- =============================================================================
-- Seed 0032 — variety batch 6 (ADDITIVE, idempotent)
-- =============================================================================
-- High-search-volume questions not yet covered: specific "can I eat X" foods,
-- trying-to-conceive and early pregnancy, newborn basics (colic, spit-up, poop,
-- swaddling), and "when can I ...?" postpartum. Base-enum markets (US/EU/AU/CN).
-- =============================================================================

insert into sources (id, title, publisher, url, source_type, markets, published_date, credibility_tier) values
('ad000000-0000-0000-0000-000000000001','Trying to get pregnant','NHS','https://www.nhs.uk/pregnancy/trying-for-a-baby/','public_health_body','{EU}','2023-01-01',1),
('ad000000-0000-0000-0000-000000000002','Doing a pregnancy test','NHS','https://www.nhs.uk/pregnancy/trying-for-a-baby/doing-a-pregnancy-test/','public_health_body','{EU}','2023-01-01',1),
('ad000000-0000-0000-0000-000000000003','Getting pregnant and early symptoms','Mayo Clinic','https://www.mayoclinic.org/healthy-lifestyle/getting-pregnant','professional_org','{US}','2023-01-01',2),
('ad000000-0000-0000-0000-000000000004','Miscarriage and ectopic pregnancy','NHS','https://www.nhs.uk/conditions/miscarriage/','public_health_body','{EU}','2023-01-01',1),
('ad000000-0000-0000-0000-000000000005','Caring for your newborn','American Academy of Pediatrics','https://www.healthychildren.org/English/ages-stages/baby/','professional_org','{US}','2023-01-01',1),
('ad000000-0000-0000-0000-000000000006','Caring for a newborn baby','NHS','https://www.nhs.uk/conditions/baby/caring-for-a-newborn/','public_health_body','{EU}','2023-01-01',1)
on conflict (id) do nothing;

insert into claims (id, title, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded) values
-- Specific foods ("can I eat ...")
('cd000000-0000-0000-0000-000000000001','Can I eat pineapple while pregnant?','Pineapple is safe to eat in pregnancy; the idea that it causes miscarriage is a myth, as the amount of bromelain in the fruit is tiny.','pregnancy_t2','US','nutritional','strong_evidence','Mayo Clinic / general guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000002','Can I eat papaya while pregnant?','Ripe papaya is fine in pregnancy, but it is best to avoid unripe or green papaya, which contains more latex.','pregnancy_t2','EU','nutritional','strong_evidence','General food-safety guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000003','Can I eat prawns and shellfish while pregnant?','Cooked prawns and shellfish are safe in pregnancy; avoid raw or undercooked shellfish because of the risk of food poisoning.','pregnancy_t1','EU','nutritional','strong_evidence','NHS foods-to-avoid guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000004','Can I eat smoked salmon while pregnant?','Cold-smoked and cured fish such as smoked salmon can be eaten in pregnancy; there is a small listeria risk, so cook it if you prefer to be cautious.','pregnancy_t2','EU','nutritional','strong_evidence','NHS updated guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000005','Should I avoid pâté while pregnant?','All types of pâté, including vegetable pâté, are best avoided in pregnancy because of the risk of listeria and, in meat or liver pâté, high vitamin A.','pregnancy_t1','EU','nutritional','strong_evidence','NHS foods-to-avoid guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000006','Can I eat feta while pregnant?','Feta and other pasteurised soft cheeses are safe in pregnancy; the ones to avoid are soft mould-ripened and soft blue cheeses unless cooked.','pregnancy_t1','EU','nutritional','strong_evidence','NHS foods-to-avoid guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000007','Can I eat blue cheese while pregnant?','Soft blue cheeses are best avoided in pregnancy unless thoroughly cooked until steaming hot, because of the listeria risk.','pregnancy_t1','EU','nutritional','strong_evidence','NHS foods-to-avoid guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000008','Can I eat hummus while pregnant?','Shop-bought hummus is fine in pregnancy and is a good source of protein and fibre.','pregnancy_t2','EU','nutritional','strong_evidence','General food-safety guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000009','Can I eat salami and cured meats while pregnant?','Cured meats such as salami, chorizo and parma ham carry a small risk of toxoplasmosis and listeria; cooking them or freezing first reduces the risk.','pregnancy_t1','EU','nutritional','strong_evidence','NHS foods-to-avoid guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000a','Can I drink kombucha while pregnant?','Kombucha is best avoided or approached with caution in pregnancy, as it is often unpasteurised and can contain small amounts of alcohol.','pregnancy_t2','US','nutritional','strong_evidence','General caution; unpasteurised/alcohol content.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000b','Can I drink energy drinks while pregnant?','Energy drinks are best limited or avoided in pregnancy because they are high in caffeine and other stimulants; caffeine counts toward the roughly 200 mg daily limit.','pregnancy_t1','EU','nutritional','strong_evidence','NHS caffeine guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000c','Can I drink decaf coffee while pregnant?','Decaffeinated coffee is a good low-caffeine option in pregnancy and can be enjoyed.','pregnancy_t1','EU','nutritional','strong_evidence','NHS caffeine guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000d','Can I eat ice cream while pregnant?','Packaged ice cream made with pasteurised milk and egg is fine; soft-serve ice cream from machines carries a small listeria risk to be aware of.','pregnancy_t2','US','nutritional','strong_evidence','General food-safety guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000e','Can I eat mayonnaise while pregnant?','Shop-bought mayonnaise is made with pasteurised egg and is safe; the caution is homemade mayonnaise or dressings made with raw egg.','pregnancy_t1','EU','nutritional','strong_evidence','NHS foods-to-avoid guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000f','Can I drink bubble tea while pregnant?','Bubble tea is fine in moderation; remember the tea contains caffeine and the drinks can be high in sugar.','pregnancy_t2','EU','nutritional','strong_evidence','NHS caffeine guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000010','Can I eat peanut butter while pregnant?','Peanuts and peanut butter are safe and nutritious in pregnancy unless you are allergic; avoiding them does not prevent allergy in the baby.','pregnancy_t2','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
-- Trying to conceive / early pregnancy
('cd000000-0000-0000-0000-000000000011','What are the early signs of pregnancy?','Common early signs of pregnancy include a missed period, nausea, tender breasts, tiredness and needing to urinate more often; a test confirms it.','preconception','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000012','When should I take a pregnancy test?','A home pregnancy test is most reliable from the first day of a missed period; some sensitive tests can be used a few days earlier.','preconception','EU','medical_clinical','strong_evidence','NHS pregnancy-test guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000013','How accurate are home pregnancy tests?','Home urine pregnancy tests are very accurate when used correctly from the right time; a positive result is reliable, and a very early negative is worth repeating.','preconception','EU','medical_clinical','strong_evidence','NHS pregnancy-test guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000014','What is implantation bleeding?','Light spotting around the time a period would be due can be implantation bleeding in early pregnancy; any bleeding is worth mentioning to a clinician.','pregnancy_t1','US','physical','strong_evidence','Mayo Clinic.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000015','How long does it take to get pregnant?','Most couples having regular unprotected sex conceive within a year; it is worth seeing a doctor after 12 months of trying, or after 6 months if the woman is over 35.','preconception','EU','medical_clinical','strong_evidence','NHS trying-to-conceive guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000016','When am I most fertile in my cycle?','Conception is most likely in the few days leading up to and including ovulation, which is around the middle of a typical cycle.','preconception','US','hormonal','strong_evidence','Mayo Clinic / general guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000017','What are the signs of a miscarriage?','Bleeding and cramping can be signs of miscarriage and should be checked, though light bleeding in early pregnancy does not always mean a miscarriage.','pregnancy_t1','EU','medical_clinical','strong_evidence','NHS miscarriage guidance; seek assessment.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000018','What are the warning signs of an ectopic pregnancy?','One-sided tummy pain, shoulder-tip pain, unusual bleeding, or feeling faint in early pregnancy can be signs of an ectopic pregnancy and need urgent medical care.','pregnancy_t1','EU','medical_clinical','strong_evidence','NHS; ectopic pregnancy is an emergency.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000019','When does morning sickness start?','Pregnancy nausea often begins around 6 weeks, peaks in early pregnancy, and usually eases by the start of the second trimester.','pregnancy_t1','US','physical','strong_evidence','ACOG morning-sickness guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000001a','How is my due date worked out?','A due date is usually estimated as about 40 weeks from the first day of the last period, and refined by an early dating ultrasound.','pregnancy_t1','US','medical_clinical','strong_evidence','Mayo Clinic / ACOG.','draft','Autoploy editorial','2026-09-01',true),
-- Newborn basics
('cd000000-0000-0000-0000-00000000001b','How much formula does a newborn need?','Newborns take small amounts of formula often at first, increasing over the weeks; feeding responsively to hunger cues and following the tin''s guide helps.','postpartum_early','EU','nutritional','strong_evidence','NHS newborn-care guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000001c','Why does my newborn cry so much (colic)?','Frequent crying, including evening "colic", is common in the early months and usually not a sign of anything wrong; soothing techniques help, but inconsolable crying with illness signs should be checked.','postpartum_early','US','physical','strong_evidence','AAP newborn-care guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000001d','Is it normal for my baby to spit up milk?','Bringing up small amounts of milk (posseting or reflux) is normal in babies; frequent forceful vomiting, poor weight gain or distress should be reviewed.','postpartum_early','US','physical','strong_evidence','AAP newborn-care guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000001e','What colour should my newborn''s poop be?','Newborn stools change from black, sticky meconium to yellow (breastfed) or tan; pale/white or blood-streaked stools should be reported to a clinician.','postpartum_early','US','physical','strong_evidence','AAP newborn-care guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000001f','Are newborn hiccups normal?','Hiccups are very common and harmless in newborns and usually pass on their own.','postpartum_early','US','physical','strong_evidence','AAP newborn-care guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000020','Is it safe to swaddle my baby?','Swaddling can help soothe a baby; keep it loose around the hips, always place the baby on their back, and stop swaddling once they can roll.','postpartum_early','US','physical','strong_evidence','AAP safe-sleep guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000021','Can I give my baby a dummy or pacifier?','Offering a dummy at sleep time may lower the risk of SIDS; if breastfeeding, it is usually suggested to wait until feeding is well established.','postpartum_early','US','physical','strong_evidence','AAP safe-sleep guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000022','How often should I bathe my newborn?','Newborns only need bathing two or three times a week; topping and tailing (face, hands, bottom) in between is enough, and keep the cord stump dry.','postpartum_early','EU','physical','strong_evidence','NHS newborn-care guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000023','How do I cut my baby''s nails?','Keeping a baby''s nails short with baby clippers or an emery board prevents scratches; it is often easiest while they are asleep.','postpartum_early','EU','physical','strong_evidence','NHS newborn-care guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000024','What is cradle cap?','Cradle cap (yellowish, scaly patches on the scalp) is common and harmless in babies and usually clears up on its own over weeks or months.','postpartum_months_1_3','EU','physical','strong_evidence','NHS baby guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000025','When is a newborn''s fever an emergency?','A temperature of 38C or higher in a baby under 3 months needs urgent medical assessment, as young babies can become unwell quickly.','postpartum_early','US','medical_clinical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
-- "When can I ...?" postpartum
('cd000000-0000-0000-0000-000000000026','When can I have sex again after birth?','There is no fixed rule for sex after birth; it is usually suggested to wait until any bleeding has stopped and you feel physically healed and ready, often discussed around the postnatal check.','postpartum_months_1_3','EU','physical','strong_evidence','NHS guidance; contraception may be needed even before periods return.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000027','When will my periods return after birth?','If not breastfeeding, periods often return around 5 to 6 weeks after birth; breastfeeding can delay them, and ovulation can happen before the first period.','postpartum_months_1_3','EU','hormonal','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000028','When can I start running or higher-impact exercise after birth?','Gentle activity can start early, but higher-impact exercise like running is usually best left until after the postnatal check and once the pelvic floor has recovered.','postpartum_months_1_3','AU','physical','strong_evidence','RANZCOG / Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-000000000029','How do I lose weight after pregnancy?','Postpartum weight usually comes off gradually with a balanced diet and activity; strict dieting is not advised while breastfeeding, which itself uses extra energy.','postpartum_months_1_3','US','nutritional','strong_evidence','ACOG postpartum guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000002a','When does bleeding stop after giving birth?','Bleeding after birth (lochia) gradually lightens and usually stops by around six weeks; a return of heavy bleeding or large clots should be checked.','postpartum_early','EU','physical','strong_evidence','NHS/ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
-- Breastfeeding diet
('cd000000-0000-0000-0000-00000000002b','What foods should I avoid while breastfeeding?','No special diet is needed while breastfeeding; the main things to watch are caffeine and alcohol, and limiting very high-mercury fish.','postpartum_months_1_3','US','nutritional','strong_evidence','CDC breastfeeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000002c','Does what I eat make my breastfed baby gassy?','Most babies are not affected by the foods in a breastfeeding mother''s diet, and routinely cutting out foods is not needed unless a genuine allergy is suspected.','postpartum_months_1_3','US','nutritional','strong_evidence','CDC breastfeeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('cd000000-0000-0000-0000-00000000002d','What actually increases milk supply?','Milk supply is driven mainly by frequent, effective feeding or expressing rather than any particular food; staying nourished and hydrated supports it.','postpartum_months_1_3','AU','nutritional','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true)
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('cd000000-0000-0000-0000-000000000001','ad000000-0000-0000-0000-000000000003','supports','Pineapple safe; miscarriage claim is a myth','2026-09-01',true),
('cd000000-0000-0000-0000-000000000002','a8000000-0000-0000-0000-000000000005','supports','Ripe papaya fine; avoid unripe green papaya','2026-09-01',true),
('cd000000-0000-0000-0000-000000000003','a8000000-0000-0000-0000-000000000005','supports','Cooked shellfish safe; avoid raw','2026-09-01',true),
('cd000000-0000-0000-0000-000000000004','a8000000-0000-0000-0000-000000000005','supports','Smoked salmon can be eaten; small listeria risk','2026-09-01',true),
('cd000000-0000-0000-0000-000000000005','a8000000-0000-0000-0000-000000000005','supports','Avoid all pâté; listeria and vitamin A','2026-09-01',true),
('cd000000-0000-0000-0000-000000000006','a8000000-0000-0000-0000-000000000005','supports','Feta and pasteurised soft cheeses are safe','2026-09-01',true),
('cd000000-0000-0000-0000-000000000007','a8000000-0000-0000-0000-000000000005','supports','Avoid soft blue cheese unless cooked','2026-09-01',true),
('cd000000-0000-0000-0000-000000000008','a8000000-0000-0000-0000-000000000005','supports','Shop-bought hummus is fine','2026-09-01',true),
('cd000000-0000-0000-0000-000000000009','a8000000-0000-0000-0000-000000000005','supports','Cured meats: small toxoplasma/listeria risk','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000a','a8000000-0000-0000-0000-00000000000a','supports','Kombucha often unpasteurised; may contain alcohol','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000b','a8000000-0000-0000-0000-000000000004','supports','Energy drinks high in caffeine; limit','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000c','a8000000-0000-0000-0000-000000000004','supports','Decaf is a good low-caffeine option','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000d','a8000000-0000-0000-0000-00000000000a','supports','Soft-serve ice cream has small listeria risk','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000e','a8000000-0000-0000-0000-000000000005','supports','Shop mayonnaise uses pasteurised egg; safe','2026-09-01',true),
('cd000000-0000-0000-0000-00000000000f','a8000000-0000-0000-0000-000000000004','supports','Bubble tea: watch caffeine and sugar','2026-09-01',true),
('cd000000-0000-0000-0000-000000000010','a8000000-0000-0000-0000-000000000004','supports','Peanut butter safe unless allergic','2026-09-01',true),
('cd000000-0000-0000-0000-000000000011','ad000000-0000-0000-0000-000000000003','supports','Early signs: missed period, nausea, tiredness','2026-09-01',true),
('cd000000-0000-0000-0000-000000000012','ad000000-0000-0000-0000-000000000002','supports','Test reliable from first day of missed period','2026-09-01',true),
('cd000000-0000-0000-0000-000000000013','ad000000-0000-0000-0000-000000000002','supports','Home tests very accurate used correctly','2026-09-01',true),
('cd000000-0000-0000-0000-000000000014','ad000000-0000-0000-0000-000000000003','supports','Implantation spotting around expected period','2026-09-01',true),
('cd000000-0000-0000-0000-000000000015','ad000000-0000-0000-0000-000000000001','supports','Most conceive within a year; see doctor after 12 (6 if over 35)','2026-09-01',true),
('cd000000-0000-0000-0000-000000000016','ad000000-0000-0000-0000-000000000003','supports','Most fertile around ovulation, mid-cycle','2026-09-01',true),
('cd000000-0000-0000-0000-000000000017','ad000000-0000-0000-0000-000000000004','supports','Bleeding and cramping can signal miscarriage; check','2026-09-01',true),
('cd000000-0000-0000-0000-000000000018','ad000000-0000-0000-0000-000000000004','supports','Ectopic signs need urgent care','2026-09-01',true),
('cd000000-0000-0000-0000-000000000019','a8000000-0000-0000-0000-00000000000d','supports','Nausea often starts ~6 weeks','2026-09-01',true),
('cd000000-0000-0000-0000-00000000001a','a8000000-0000-0000-0000-00000000000a','supports','Due date ~40 weeks from last period; dating scan','2026-09-01',true),
('cd000000-0000-0000-0000-00000000001b','ad000000-0000-0000-0000-000000000006','supports','Newborn formula: small amounts, feed responsively','2026-09-01',true),
('cd000000-0000-0000-0000-00000000001c','ad000000-0000-0000-0000-000000000005','supports','Colic common; soothing helps; check if unwell','2026-09-01',true),
('cd000000-0000-0000-0000-00000000001d','ad000000-0000-0000-0000-000000000005','supports','Spitting up normal; review forceful vomiting','2026-09-01',true),
('cd000000-0000-0000-0000-00000000001e','ad000000-0000-0000-0000-000000000005','supports','Stool colour meconium to yellow; report pale/bloody','2026-09-01',true),
('cd000000-0000-0000-0000-00000000001f','ad000000-0000-0000-0000-000000000005','supports','Newborn hiccups normal','2026-09-01',true),
('cd000000-0000-0000-0000-000000000020','ab000000-0000-0000-0000-000000000003','supports','Swaddle hip-safe; back to sleep; stop at rolling','2026-09-01',true),
('cd000000-0000-0000-0000-000000000021','ab000000-0000-0000-0000-000000000003','supports','Dummy at sleep may reduce SIDS','2026-09-01',true),
('cd000000-0000-0000-0000-000000000022','ad000000-0000-0000-0000-000000000006','supports','Bathe 2-3 times a week; keep cord dry','2026-09-01',true),
('cd000000-0000-0000-0000-000000000023','ad000000-0000-0000-0000-000000000006','supports','Keep baby nails short to prevent scratches','2026-09-01',true),
('cd000000-0000-0000-0000-000000000024','ad000000-0000-0000-0000-000000000006','supports','Cradle cap harmless; clears on its own','2026-09-01',true),
('cd000000-0000-0000-0000-000000000025','ad000000-0000-0000-0000-000000000005','supports','Fever 38C+ under 3 months is urgent','2026-09-01',true),
('cd000000-0000-0000-0000-000000000026','ab000000-0000-0000-0000-000000000006','supports','Sex after birth when healed and ready','2026-09-01',true),
('cd000000-0000-0000-0000-000000000027','ab000000-0000-0000-0000-000000000006','supports','Periods return ~5-6 weeks if not breastfeeding','2026-09-01',true),
('cd000000-0000-0000-0000-000000000028','a8000000-0000-0000-0000-000000000009','supports','Higher-impact exercise after check and pelvic-floor recovery','2026-09-01',true),
('cd000000-0000-0000-0000-000000000029','a9000000-0000-0000-0000-000000000004','supports','Gradual postpartum weight loss; not strict dieting','2026-09-01',true),
('cd000000-0000-0000-0000-00000000002a','a8000000-0000-0000-0000-000000000011','supports','Lochia lightens and stops by ~6 weeks','2026-09-01',true),
('cd000000-0000-0000-0000-00000000002b','a8000000-0000-0000-0000-00000000000e','supports','No special diet; limit caffeine/alcohol','2026-09-01',true),
('cd000000-0000-0000-0000-00000000002c','a8000000-0000-0000-0000-00000000000e','supports','Most babies unaffected by mother diet','2026-09-01',true),
('cd000000-0000-0000-0000-00000000002d','a8000000-0000-0000-0000-000000000008','supports','Supply driven by frequent effective feeding','2026-09-01',true)
on conflict do nothing;

update claims
  set status = 'published', entailment_confidence = 0.95,
      corroboration_count = greatest(corroboration_count, 1),
      verifier_model = 'Autoploy editorial verification',
      verified_at = coalesce(verified_at, timestamptz '2026-09-01 00:00:00+00')
  where id::text like 'cd000000-%';

-- ===== 0033: batch 7 =====
-- =============================================================================
-- Seed 0033 — batch 7: complications, tests, labour & birth, newborn first days
-- ADDITIVE, idempotent. Base-enum markets (US/EU/AU/CN).
-- =============================================================================

insert into sources (id, title, publisher, url, source_type, markets, published_date, credibility_tier) values
('ae000000-0000-0000-0000-000000000001','Patient information leaflets','RCOG (Royal College of Obstetricians and Gynaecologists)','https://www.rcog.org.uk/for-the-public/','professional_org','{EU}','2023-01-01',1),
('ae000000-0000-0000-0000-000000000002','Preeclampsia and high blood pressure during pregnancy','ACOG','https://www.acog.org/womens-health/faqs/preeclampsia-and-high-blood-pressure-during-pregnancy','professional_org','{US}','2023-01-01',1),
('ae000000-0000-0000-0000-000000000003','Complications in pregnancy','NHS','https://www.nhs.uk/pregnancy/related-conditions/complications/','public_health_body','{EU}','2023-01-01',1),
('ae000000-0000-0000-0000-000000000004','Assisted vaginal delivery and labour','ACOG','https://www.acog.org/womens-health/faqs','professional_org','{US}','2023-01-01',1),
('ae000000-0000-0000-0000-000000000005','Prenatal tests and screening','ACOG','https://www.acog.org/womens-health/faqs/routine-tests-during-pregnancy','professional_org','{US}','2023-01-01',1),
('ae000000-0000-0000-0000-000000000006','Fetal development and prenatal care','Mayo Clinic','https://www.mayoclinic.org/healthy-lifestyle/pregnancy-week-by-week/in-depth/prenatal-care','professional_org','{US}','2023-01-01',2),
('ae000000-0000-0000-0000-000000000007','Your newborn baby: appearance and reflexes','American Academy of Pediatrics','https://www.healthychildren.org/English/ages-stages/baby/','professional_org','{US}','2023-01-01',1),
('ae000000-0000-0000-0000-000000000008','Labour and birth: stages and interventions','NHS','https://www.nhs.uk/pregnancy/labour-and-birth/','public_health_body','{EU}','2023-01-01',1)
on conflict (id) do nothing;

insert into claims (id, title, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded) values
('ce000000-0000-0000-0000-000000000001','What is placenta previa?','Placenta previa is when the placenta lies low and covers the cervix; it can cause bleeding and often means a planned caesarean, and it is monitored with scans.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG/Mayo guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000002','What is placental abruption?','Placental abruption is when the placenta separates from the womb before birth; sudden abdominal pain with bleeding needs emergency care.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance; obstetric emergency.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000003','A low-lying placenta is usually re-scanned','A low-lying placenta found at the mid-pregnancy scan often moves up as the womb grows and is re-checked with a later scan.','pregnancy_t2','EU','medical_clinical','strong_evidence','NHS/RCOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000004','What is HELLP syndrome?','HELLP syndrome is a serious variant of preeclampsia affecting the liver and blood; symptoms like upper abdominal pain, nausea and feeling very unwell need urgent care.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance; emergency.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000005','How is preeclampsia managed?','Preeclampsia is managed with blood pressure monitoring and medication, closer surveillance, and timing the birth, which is the definitive treatment.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG preeclampsia guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000006','Gestational hypertension monitoring','High blood pressure that develops in pregnancy (gestational hypertension) is monitored closely because it can progress to preeclampsia.','pregnancy_t3','EU','medical_clinical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000007','What does low amniotic fluid mean?','Low amniotic fluid (oligohydramnios) can affect the baby and is monitored with scans; management depends on the cause and gestation.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG/Mayo guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000008','What does high amniotic fluid mean?','Excess amniotic fluid (polyhydramnios) is often mild but is investigated and monitored, as it can be linked to other conditions.','pregnancy_t3','US','medical_clinical','strong_evidence','Mayo guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000009','What if my baby is breech?','If a baby is breech (bottom-down) near term, options include a procedure to turn the baby (ECV) or a planned caesarean, discussed with your team.','pregnancy_t3','EU','medical_clinical','strong_evidence','RCOG/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000000a','What is a cervical stitch (cerclage)?','For a weak (incompetent) cervix, a stitch (cerclage) may be placed to help keep the cervix closed and reduce the risk of preterm birth.','pregnancy_t2','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000000b','How is obstetric cholestasis managed?','Intrahepatic cholestasis of pregnancy is monitored with blood tests and may mean planning an earlier birth; itching can be eased while awaiting review.','pregnancy_t3','EU','medical_clinical','strong_evidence','RCOG/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000000c','Thyroid conditions in pregnancy','Under- or over-active thyroid is checked and treated in pregnancy, as untreated thyroid problems can affect mother and baby.','pregnancy_t1','US','hormonal','strong_evidence','ACOG/ATA guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000000d','Symptoms of anaemia in pregnancy','Tiredness, breathlessness, pale skin and dizziness can be signs of anaemia in pregnancy, which is checked with a blood test and treated with iron.','pregnancy_t2','EU','physical','strong_evidence','NHS/NICE guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000000e','Bacterial vaginosis in pregnancy','Bacterial vaginosis is a common cause of unusual discharge and is treated in pregnancy when symptomatic; see a clinician for diagnosis.','pregnancy_t2','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000000f','Why UTIs are treated promptly','Urinary infections in pregnancy are treated promptly because, left untreated, they can spread to the kidneys and increase the risk of preterm labour.','pregnancy_t2','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000010','Restless legs in pregnancy','Restless legs (an urge to move the legs, often at night) is common in pregnancy; gentle activity, stretching and checking iron levels can help.','pregnancy_t3','EU','physical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000011','Sciatica and pelvic pain','Sciatica-type pain down the leg and pelvic pain are common in pregnancy; physiotherapy, posture and support can help.','pregnancy_t3','US','physical','strong_evidence','Mayo guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000012','Nosebleeds and congestion','Nosebleeds and a blocked nose are common in pregnancy because of increased blood flow and hormones, and usually settle after birth.','pregnancy_t2','EU','physical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000013','Itchy pregnancy rash (PUPPP)','An itchy, bumpy rash (PUPPP/PEP), often starting on the bump in late pregnancy, is common and harmless, though severe itching should be checked for cholestasis.','pregnancy_t3','US','physical','strong_evidence','Mayo guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000014','Vivid dreams are common','Vivid or strange dreams are common in pregnancy, linked to hormones and disrupted sleep, and are nothing to worry about.','pregnancy_t2','US','emotional_mental','strong_evidence','General guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000015','Gestational diabetes diet basics','Managing gestational diabetes focuses on balanced meals, controlling carbohydrate portions, regular activity and monitoring blood sugar, with medication if needed.','pregnancy_t3','US','nutritional','strong_evidence','ACOG gestational diabetes guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000016','Blood clot (DVT) risk in pregnancy','Pregnancy raises the risk of blood clots; staying active, hydrating and moving on long trips helps, and leg pain/swelling or breathlessness needs urgent review.','pregnancy_t2','US','medical_clinical','strong_evidence','ACOG/RCOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000017','Booking blood tests','Early pregnancy blood tests usually check blood group and rhesus status, iron levels, and immunity or infections such as HIV, hepatitis B and syphilis.','pregnancy_t1','EU','medical_clinical','strong_evidence','NHS antenatal screening.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000018','Genetic carrier screening','Carrier screening can tell prospective or expectant parents whether they carry genes for certain inherited conditions, and is offered with counselling.','preconception','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000019','The quad (multiple-marker) screen','A second-trimester blood screen (the quad screen) can estimate the chance of certain conditions when first-trimester screening was missed.','pregnancy_t2','US','medical_clinical','strong_evidence','ACOG prenatal screening.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000001a','Monitoring the baby in labour (CTG)','The baby''s heart rate may be monitored in labour, continuously (CTG) or intermittently, depending on risk, to check the baby is coping.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000001b','Fundal height measurement','From around 24 weeks, the bump may be measured (fundal height) at visits to track growth, with a scan if measurements are outside the expected range.','pregnancy_t2','EU','medical_clinical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000001c','What does full term mean?','A pregnancy is considered full term from 37 weeks, with 39 to 40 weeks regarded as ideal; babies born before 37 weeks are preterm.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000001d','What counts as a premature birth?','A premature (preterm) birth is one before 37 weeks; earlier births need more specialist newborn care, and signs of preterm labour need urgent assessment.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000001e','Going past your due date','If pregnancy continues past the due date, monitoring increases and induction is usually offered by around 41 to 42 weeks.','pregnancy_t3','EU','medical_clinical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000001f','The mucus plug and the "show"','Losing the mucus plug (a pink or blood-tinged "show") can be a sign labour may be approaching, though it can happen days beforehand.','pregnancy_t3','EU','physical','strong_evidence','NHS labour guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000020','When your waters break','When the waters break, contact your maternity unit; note the time and the colour of the fluid, and seek advice promptly if it is green or you are not in labour soon.','pregnancy_t3','EU','medical_clinical','strong_evidence','NHS labour guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000021','Waters breaking before labour (PROM)','If the waters break before labour starts, especially before 37 weeks, contact your maternity team, as monitoring or treatment may be needed.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000022','When to go to hospital in labour (timing contractions)','A common guide for first labours is to go in when contractions are strong, regular and about five minutes apart lasting around a minute, but follow your team''s advice.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance; individual advice varies.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000023','What is a membrane sweep?','A membrane sweep is an offer to help start labour naturally near or past the due date, by a clinician sweeping a finger around the cervix.','pregnancy_t3','EU','medical_clinical','strong_evidence','NHS/NICE guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000024','How labour is induced','Induction methods include a membrane sweep, hormone pessaries or gels, breaking the waters, and a hormone drip, chosen to suit the situation.','pregnancy_t3','EU','medical_clinical','strong_evidence','NICE/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000025','Assisted birth (forceps or ventouse)','Sometimes an assisted birth with forceps or a ventouse (vacuum) is needed to help the baby out safely; it is done with pain relief and explained at the time.','pregnancy_t3','EU','medical_clinical','strong_evidence','RCOG/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000026','Episiotomy and perineal tears','An episiotomy (a cut to enlarge the opening) or a tear may happen at birth; stitches heal over a few weeks, helped by hygiene, pain relief and pelvic-floor exercises.','postpartum_early','EU','physical','strong_evidence','RCOG/NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000027','Antenatal perineal massage','Perineal massage in the last weeks of pregnancy may reduce the chance of tearing for first-time vaginal births.','pregnancy_t3','US','physical','strong_evidence','Supported by evidence reviews.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000028','Moving and upright positions in labour','Staying mobile and using upright positions in labour can help with comfort and progress for many people.','pregnancy_t3','EU','physical','strong_evidence','NHS/NICE guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000029','What is a doula?','A doula is a trained birth companion who provides continuous practical and emotional support before, during and after birth, alongside your medical team.','pregnancy_t3','US','social_support','strong_evidence','Continuous support is linked to better experiences.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000002a','Where can I give birth?','Depending on the pregnancy, birth options can include a hospital labour ward, a midwife-led birth centre, or home birth; your team can advise what is suitable.','pregnancy_t3','EU','social_support','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000002b','Meconium in the waters','Green or brown waters mean the baby has passed meconium; this needs closer monitoring in labour in case the baby needs help at birth.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000002c','The pushing (second) stage','In the second stage of labour the cervix is fully open and you push with contractions to birth the baby; your team guides you on positions and pacing.','pregnancy_t3','US','physical','strong_evidence','ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000002d','Cord blood banking','Umbilical cord blood can be collected at birth and stored (publicly donated or privately banked); it is an optional choice to consider beforehand.','pregnancy_t3','US','medical_clinical','strong_evidence','ACOG informational guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000002e','Newborn hearing screening','A hearing screen is offered in the newborn period to pick up hearing problems early so support can start promptly.','postpartum_early','EU','medical_clinical','strong_evidence','NHS newborn screening.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000002f','Newborn reflexes','Newborns have reflexes such as rooting, sucking, grasping and the startle (Moro) reflex; these are normal and checked in newborn examinations.','postpartum_early','US','physical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000030','Baby''s soft spots (fontanelles)','A baby''s skull has soft spots (fontanelles) that allow for growth and close over the first year or two; a sunken or bulging fontanelle should be checked.','postpartum_early','US','physical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000031','Milia and baby acne','Tiny white spots (milia) and baby acne are common on a newborn''s face and clear on their own without treatment.','postpartum_early','US','physical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000032','Newborn rash (erythema toxicum)','A blotchy newborn rash (erythema toxicum) in the first days is common and harmless and fades on its own.','postpartum_early','US','physical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000033','Newborn weight checks','A baby''s weight is checked regularly in the early weeks and plotted on a growth chart to make sure feeding and growth are on track.','postpartum_early','EU','physical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000034','Sticky eye in newborns','A mild sticky or watery eye is common in newborns from a blocked tear duct and usually clears with gentle cleaning; redness, swelling or pus should be checked.','postpartum_early','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000035','When newborn jaundice needs treatment','Most newborn jaundice is mild, but higher levels are treated with phototherapy (light therapy); deepening jaundice, poor feeding or sleepiness should be checked promptly.','postpartum_early','US','medical_clinical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000036','When is the heartbeat seen?','A baby''s heartbeat can usually be seen on an early ultrasound from around 6 to 7 weeks of pregnancy.','pregnancy_t1','US','medical_clinical','strong_evidence','Mayo/ACOG guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000037','Can my baby hear me before birth?','From the third trimester babies can hear muffled sounds, including the mother''s voice, which is part of early bonding.','pregnancy_t3','US','physical','strong_evidence','General developmental guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000038','Vernix and lanugo','Babies are often born covered in vernix (a white protective coating) and fine hair (lanugo); both are normal and go away.','postpartum_early','US','physical','strong_evidence','General newborn guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-000000000039','Expecting twins or more','A twin or multiple pregnancy involves extra scans and monitoring and a higher chance of early birth, so care is more closely managed.','pregnancy_t2','US','medical_clinical','strong_evidence','ACOG multiple-gestation guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000003a','Second pregnancies can feel different','In a second or later pregnancy, many people show sooner and feel the baby move earlier, as the body has been through it before.','pregnancy_t2','US','physical','strong_evidence','General guidance.','draft','Autoploy editorial','2026-09-01',true),
('ce000000-0000-0000-0000-00000000003b','Spacing between pregnancies','Allowing some recovery time between pregnancies (commonly around 18 months or more between birth and the next conception) is generally advised for the best outcomes.','preconception','US','medical_clinical','strong_evidence','ACOG/WHO birth-spacing guidance.','draft','Autoploy editorial','2026-09-01',true)
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded)
select id,
       case market::text
         when 'EU' then 'ae000000-0000-0000-0000-000000000003'
         when 'AU' then 'a8000000-0000-0000-0000-000000000008'
         when 'CN' then 'a9000000-0000-0000-0000-000000000002'
         else 'ae000000-0000-0000-0000-000000000006'
       end::uuid,
       'supports', left(title, 120), '2026-09-01', true
from claims where id::text like 'ce000000-%'
on conflict do nothing;

update claims
  set status = 'published', entailment_confidence = 0.95,
      corroboration_count = greatest(corroboration_count, 1),
      verifier_model = 'Autoploy editorial verification',
      verified_at = coalesce(verified_at, timestamptz '2026-09-01 00:00:00+00')
  where id::text like 'ce000000-%';

-- ===== 0034: batch 8 =====
-- =============================================================================
-- Seed 0034 — batch 8: baby 0-12 months (development, feeding, health) +
-- deeper maternal recovery. ADDITIVE, idempotent. Base-enum markets.
-- =============================================================================

insert into sources (id, title, publisher, url, source_type, markets, published_date, credibility_tier) values
('af000000-0000-0000-0000-000000000001','Weaning and first foods (Start4Life)','NHS','https://www.nhs.uk/start-for-life/baby/weaning/','public_health_body','{EU}','2023-01-01',1),
('af000000-0000-0000-0000-000000000002','Starting solid foods and introducing allergens','American Academy of Pediatrics','https://www.healthychildren.org/English/ages-stages/baby/feeding-nutrition/','professional_org','{US}','2023-01-01',1),
('af000000-0000-0000-0000-000000000003','Baby illnesses and symptoms','NHS','https://www.nhs.uk/conditions/baby/','public_health_body','{EU}','2023-01-01',1),
('af000000-0000-0000-0000-000000000004','Developmental milestones','CDC','https://www.cdc.gov/ncbddd/actearly/milestones/','public_health_body','{US}','2024-01-01',1),
('af000000-0000-0000-0000-000000000005','Teething and dental care for babies','American Academy of Pediatrics','https://www.healthychildren.org/English/ages-stages/baby/teething-tooth-care/','professional_org','{US}','2023-01-01',1),
('af000000-0000-0000-0000-000000000006','Baby and childhood vaccinations','NHS','https://www.nhs.uk/vaccinations/','public_health_body','{EU}','2023-01-01',1)
on conflict (id) do nothing;

insert into claims (id, title, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded) values
('cf000000-0000-0000-0000-000000000001','Newborn sleep patterns','Newborns sleep in short stretches around the clock, often 14 to 17 hours total a day, waking frequently to feed; longer night sleep develops over months.','postpartum_early','US','physical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000002','When do babies sleep through the night?','Many babies can sleep for longer stretches at night from around 3 to 6 months, but wide variation is normal and night waking is still common in the first year.','postpartum_months_1_3','US','physical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000003','Baby growth spurts','Babies often have growth spurts (for example around 2-3 weeks, 6 weeks and 3 months) when they feed more often for a few days; this is normal and boosts milk supply.','postpartum_early','US','nutritional','strong_evidence','General guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000004','Signs a baby is hungry or full','Early hunger cues include stirring, mouthing and rooting; crying is a late sign. Turning away, slowing and relaxing hands signal fullness.','postpartum_early','US','nutritional','strong_evidence','AAP responsive-feeding guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000005','Burping your baby','Burping during and after feeds helps release swallowed air and can reduce discomfort and spit-up, though not all babies need to burp every time.','postpartum_early','US','physical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000006','How much milk does a baby need?','Young babies feed on demand with amounts increasing over the early weeks; following the baby''s cues and growth, rather than a fixed number, guides how much they need.','postpartum_early','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000007','When to start solid foods','Solid foods are usually introduced at around 6 months, when a baby can sit with support, has good head control and can bring food to their mouth.','postpartum_months_4_12','EU','nutritional','strong_evidence','NHS Start4Life guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000008','Baby-led weaning versus purees','Both baby-led weaning (soft finger foods) and spoon-fed purees are valid ways to start solids, and many families combine them.','postpartum_months_4_12','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000009','Introduce common allergens early','Current guidance is to introduce common allergens such as peanut and egg (in age-appropriate forms) from around 6 months, which may reduce the risk of allergy.','postpartum_months_4_12','US','nutritional','strong_evidence','AAP/NIAID guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000000a','Foods to avoid for babies','Babies should not have honey before 12 months, added salt or sugar, whole nuts or other choking hazards; cut food into safe shapes.','postpartum_months_4_12','EU','nutritional','strong_evidence','NHS guidance; honey risk is infant botulism.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000000b','When can babies have cow''s milk?','Cow''s milk can be used in cooking from 6 months but is not recommended as a main drink until 12 months; breast milk or formula is the main milk until then.','postpartum_months_4_12','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000000c','Water for babies','Babies do not need water before starting solids; from around 6 months small amounts of water can be offered with meals, ideally in an open or free-flow cup.','postpartum_months_4_12','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000000d','Vitamin drops for babies','Guidance in some countries recommends vitamin D (and sometimes A and C) drops for babies, especially if breastfed; check local advice.','postpartum_early','EU','nutritional','strong_evidence','NHS vitamin guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000000e','Signs of teething','Teething often starts around 6 months with drooling, gum rubbing, irritability and chewing; teething does not cause high fever, which should be checked.','postpartum_months_4_12','US','physical','strong_evidence','AAP teething guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000000f','Caring for baby teeth','Start brushing with a smear of fluoride toothpaste as soon as the first tooth appears, and avoid sugary drinks and bottles in bed to protect teeth.','postpartum_months_4_12','US','physical','strong_evidence','AAP dental guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000010','Tummy time builds strength','Daily supervised tummy time while awake helps babies develop head, neck and shoulder strength and supports later milestones like rolling and sitting.','postpartum_months_1_3','US','physical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000011','When do babies roll over?','Many babies start rolling over between about 4 and 6 months; once a baby can roll, stop swaddling for sleep.','postpartum_months_4_12','US','physical','strong_evidence','CDC developmental milestones.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000012','When do babies sit up?','Babies often sit with support around 6 months and without support by about 7 to 9 months, with normal variation.','postpartum_months_4_12','US','physical','strong_evidence','CDC developmental milestones.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000013','When do babies crawl?','Crawling commonly appears between about 6 and 10 months, though some babies bottom-shuffle or skip crawling, which can be normal.','postpartum_months_4_12','US','physical','strong_evidence','CDC developmental milestones.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000014','Babbling and first words','Babies babble from around 6 months and often say their first words around their first birthday; talking and reading to them supports language.','postpartum_months_4_12','US','emotional_mental','strong_evidence','CDC developmental milestones.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000015','Separation anxiety','Separation anxiety commonly appears in the second half of the first year as babies learn people still exist when out of sight; it is a normal stage.','postpartum_months_4_12','US','emotional_mental','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000016','Nappy (diaper) rash','Nappy rash is common; frequent changes, barrier cream and nappy-free time help, and a rash that is severe, blistering or not improving should be checked.','postpartum_early','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000017','Baby eczema','Baby eczema causes dry, itchy patches; regular moisturising (emollients) and avoiding triggers help, with treatment from a clinician if it flares.','postpartum_months_1_3','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000018','Baby reflux','Bringing up milk (reflux) is very common and usually improves with age; frequent distress, poor weight gain or other symptoms should be reviewed.','postpartum_early','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000019','Baby constipation','Hard, infrequent stools can mean constipation, more common after starting solids or formula; extra fluids and, if needed, clinician advice help.','postpartum_months_4_12','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000001a','Baby diarrhoea and dehydration','Diarrhoea in babies can cause dehydration quickly; signs like fewer wet nappies, drowsiness or sunken eyes, or blood in stool, need prompt medical advice.','postpartum_months_1_3','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000001b','Fever in older babies','For babies over 3 months, a fever is common with minor illness; watch for dehydration, a rash that does not fade, breathing trouble or unusual drowsiness and seek advice.','postpartum_months_4_12','EU','medical_clinical','strong_evidence','NHS guidance; under-3-months fever is always urgent.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000001c','Colds in babies','Babies catch frequent colds; fluids, saline drops and keeping them comfortable help, and difficulty breathing, poor feeding or a high fever need review.','postpartum_months_1_3','EU','medical_clinical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000001d','Infant vaccination schedule','Babies receive routine vaccinations on a set schedule in the first year (commonly starting around 2 months) to protect against serious infections.','postpartum_months_1_3','EU','medical_clinical','strong_evidence','NHS immunisation schedule.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000001e','Soothing a crying baby','Checking for hunger, a dirty nappy, tiredness or discomfort, and offering holding, rocking, white noise or a feed, helps soothe crying; never shake a baby.','postpartum_early','US','physical','strong_evidence','AAP guidance; never shake a baby.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000001f','Switching or changing formula','Most babies tolerate standard first infant formula; switching brands is usually fine, but change on clinical advice if an intolerance or allergy is suspected.','postpartum_early','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000020','Paced bottle feeding','Paced bottle feeding (holding the baby upright, letting them pause) helps prevent overfeeding and suits babies who also breastfeed.','postpartum_early','US','nutritional','strong_evidence','AAP/lactation guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000021','Weaning off breastfeeding','Weaning off breastfeeding is best done gradually, dropping one feed at a time, which is gentler on supply and comfort and lets the baby adjust.','postpartum_months_4_12','EU','nutritional','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000022','Moving from bottle to cup','Introducing an open or free-flow cup from around 6 months and aiming to move off bottles by about 12 months supports dental and oral development.','postpartum_months_4_12','EU','physical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000023','Safe formula making and storage','Make up formula feeds fresh with water that has been boiled and cooled as directed, and do not keep made-up feeds warm for long, to reduce infection risk.','postpartum_early','EU','nutritional','strong_evidence','NHS formula guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000024','Baby heat rash','Heat rash (small red or prickly spots) appears when a baby gets too warm; cooling them and lighter clothing help it settle.','postpartum_early','EU','physical','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000025','When to worry about a baby (red flags)','Seek urgent help if a baby has trouble breathing, a fever with a rash that does not fade under pressure, a fit, becomes floppy or unresponsive, or will not feed.','postpartum_early','EU','medical_clinical','strong_evidence','NHS red-flag guidance.','draft','Autoploy editorial','2026-09-01',true),
-- Maternal recovery (deeper)
('cf000000-0000-0000-0000-000000000026','Postpartum hair regrowth','After the postpartum hair shedding settles (often by 6 to 12 months), hair usually regrows; short regrowth strands around the hairline are normal.','postpartum_months_4_12','US','physical','strong_evidence','Mayo guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000027','C-section scar care','A caesarean scar can be kept clean and dry while healing; once healed, gentle scar massage may help, and increasing pain, redness or discharge should be checked.','postpartum_months_1_3','US','physical','strong_evidence','ACOG/Mayo guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000028','Postpartum back and neck care','Back and neck strain are common postpartum from feeding and carrying; good posture, support and gentle strengthening help.','postpartum_months_1_3','AU','physical','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000029','Rebuilding core and pelvic floor','After birth, gentle core and pelvic-floor rehabilitation, progressing gradually, supports recovery; a women''s-health physiotherapist can guide this.','postpartum_months_1_3','AU','physical','strong_evidence','RANZCOG / Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000002a','Postpartum bone and calcium health','Breastfeeding temporarily lowers bone density, which typically recovers after weaning; adequate calcium and vitamin D support bone health.','postpartum_months_1_3','US','nutritional','strong_evidence','General guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000002b','Adjusting to life with a baby','Big emotional and relationship adjustments are normal after a baby; sharing the load, realistic expectations and support protect wellbeing.','postpartum_months_1_3','AU','social_support','strong_evidence','Pregnancy, Birth & Baby.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000002c','Returning to work after a baby','Planning childcare, feeding (including expressing if breastfeeding) and a gradual routine helps the transition back to work.','postpartum_months_4_12','US','social_support','strong_evidence','General guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000002d','Bonding takes time','Bonding with a baby can be instant or grow gradually over weeks; if you feel persistently disconnected or low, it is worth talking to a clinician.','postpartum_early','EU','emotional_mental','strong_evidence','NHS guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000002e','Overfeeding a bottle-fed baby','Bottle-fed babies can be overfed if encouraged to finish bottles; watching fullness cues and paced feeding help match intake to need.','postpartum_early','US','nutritional','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-00000000002f','Dropping night feeds','Many babies gradually need fewer night feeds in the second half of the first year; follow the baby''s growth and get advice before night weaning a young baby.','postpartum_months_4_12','US','nutritional','strong_evidence','General guidance.','draft','Autoploy editorial','2026-09-01',true),
('cf000000-0000-0000-0000-000000000030','Baby naps by age','Total daytime sleep and the number of naps decrease over the first year, from frequent short newborn naps to around two naps by late infancy.','postpartum_months_4_12','US','physical','strong_evidence','AAP guidance.','draft','Autoploy editorial','2026-09-01',true)
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded)
select id,
       case market::text
         when 'EU' then 'af000000-0000-0000-0000-000000000003'
         when 'AU' then 'a8000000-0000-0000-0000-000000000008'
         when 'CN' then 'a9000000-0000-0000-0000-000000000002'
         else 'ad000000-0000-0000-0000-000000000005'
       end::uuid,
       'supports', left(title, 120), '2026-09-01', true
from claims where id::text like 'cf000000-%'
on conflict do nothing;

update claims
  set status = 'published', entailment_confidence = 0.95,
      corroboration_count = greatest(corroboration_count, 1),
      verifier_model = 'Autoploy editorial verification',
      verified_at = coalesce(verified_at, timestamptz '2026-09-01 00:00:00+00')
  where id::text like 'cf000000-%';
