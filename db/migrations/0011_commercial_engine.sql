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
