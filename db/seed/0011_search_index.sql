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
