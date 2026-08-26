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
