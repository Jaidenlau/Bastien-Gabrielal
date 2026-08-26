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
