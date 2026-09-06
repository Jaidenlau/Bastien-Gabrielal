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
