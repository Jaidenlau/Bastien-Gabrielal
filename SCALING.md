# Scaling the Verified Knowledge Base to thousands of claims

**Who this is for:** the engineer/operator running the content pipeline.
**Time:** ~1 hour to set up; then it runs mostly unattended.
**Goal:** take the base from ~91 hand-seeded claims to thousands of automatically
verified ones, and turn on semantic search.

---

## What's going on (read this first)

The app is already live and correct. What's thin is the *volume* of verified
content, for one simple reason: **the ingestion pipeline has never been run.**

Everything currently in the database was typed in by hand. There is a pipeline —
`npm run ingest` — that manufactures verified claims automatically:

```
source URL → fetch the real page → draft candidate claims (Claude)
           → keep ONLY quotes found word-for-word in the page (grounding)
           → adversarial check that the quote actually supports the claim (Claude)
           → publish if it passes; otherwise log it to the trash bin with a reason
```

Nothing ungrounded or unsupported can reach the published set — that's the whole
point of the product. Rejected candidates are recorded in the `rejected_candidates`
table and shown on the **Verification audit** page, so "denied" content is visible,
not silently dropped.

**Why it hasn't scaled yet — and the one real lever:**

1. It needs **open internet** to download source pages. The build/hosting
   environment is network-locked, so the pipeline has to run on a normal machine
   (your laptop or a small cloud VM).
2. It reads a **registry of source URLs** (`app/scripts/source-registry.json`,
   currently 71 sources). Each good page yields ~5–8 verified claims. So the
   registry size is the ceiling: **71 sources ≈ 570 claims. To get thousands,
   grow the registry to several hundred sources.** This is the main task.

---

## Prerequisites

- A machine with **open internet** and **Node 20+**.
- The repo checked out.
- The production **`DATABASE_URL`** (from Railway → Postgres → Connect).
- The **Anthropic API key** (drafting + verification).
- The **OpenAI API key** (semantic-search embeddings only). Optional but recommended.

---

## Step 1 — Configure

```bash
cd app
npm install

cat > .env.local <<'EOF'
DATABASE_URL=postgresql://postgres:PASSWORD@HOST.proxy.rlwy.net:PORT/railway
ANTHROPIC_API_KEY=<anthropic key>
CHAT_MODEL=claude-sonnet-5
VERIFIER_MODEL=claude-sonnet-5
INGEST_MODEL=claude-sonnet-5

# Semantic search (optional). MUST stay on text-embedding-3-small:
# the DB column is vector(1536); 3-large (3072) will NOT fit.
EMBEDDING_PROVIDER=openai
EMBEDDING_MODEL=text-embedding-3-small
OPENAI_API_KEY=<openai key>
EOF
```

## Step 2 — Make sure the schema is loaded (one-time)

If the database was set up from `db/deploy_all.sql`, you're done. If unsure, it's
idempotent — safe to run again:

```bash
psql "$DATABASE_URL" -f ../db/deploy_all.sql
```

## Step 3 — Grow the registry (THE lever)

Open `app/scripts/source-registry.json` and add authoritative pages. Each entry:

```json
{
  "publisher": "ACOG",
  "title": "Nutrition During Pregnancy",
  "url": "https://www.acog.org/womens-health/faqs/nutrition-during-pregnancy",
  "source_type": "professional_org",
  "market": "US",
  "life_stage_hint": "pregnancy_t2",
  "credibility_tier": 1,
  "maxClaims": 8
}
```

Good sources: **ACOG, CDC, NIH/MedlinePlus, FDA (US); NHS, NICE, RCOG, EFSA (EU/UK);
Pregnancy Birth & Baby, health.gov.au, RANZCOG, NHMRC (AU); WHO, UNICEF, Chinese
Nutrition Society, NHC, peer-reviewed reviews on PMC (CN)**. Prefer official
guidance pages; avoid blogs/forums/marketing (the pipeline will reject those anyway).

**Target math:** ~1 good page ≈ 5–8 claims. For **~2,000 claims**, aim for
**~300–400 sources.** Add them in batches; you don't need them all at once.
Tip: a domain's sitemap or A–Z topic index is a fast way to collect many real URLs.

## Step 4 — Run the pipeline

```bash
# smoke test on 5 sources first
npm run ingest -- --limit 5

# then the whole registry (safe to re-run — duplicates are skipped)
npm run ingest

# you can also run one market at a time
npm run ingest -- --market CN
```

Watch the summary: `PUBLISHED` is what went live; `REJECTED (trash)` is what the
gates denied (and it's all viewable on the Verification audit page). Rejections are
expected and healthy — that's the accuracy bar doing its job.

## Step 5 — Turn on semantic search

Only needs the OpenAI key from Step 1. Embeds every published claim not yet embedded:

```bash
npm run embed        # re-run after each big ingest to embed the new claims
```

Once populated, the chatbot automatically uses vector search (semantic) and falls
back to the topic-aware full-text search if a query returns nothing.

## Step 6 — Re-verify the hand-seeded claims

The original 91 were seeded "pending live re-verification." This re-runs them
through grounding + entailment against their live sources:

```bash
npm run verify
```

## Step 7 — Sanity check

```bash
psql "$DATABASE_URL" -c "select status, count(*) from claims group by status;"
psql "$DATABASE_URL" -c "select reason, count(*) from rejected_candidates group by reason;"
psql "$DATABASE_URL" -c "select count(*) from embeddings;"
```

---

## Cost (rough)

- **Embeddings** (`text-embedding-3-small`): fractions of a cent per claim — negligible.
- **Ingest/verify** (Claude): a few cents per source (drafting + entailment).
  A few hundred sources is low tens of dollars, one-time. Re-runs only process new items.

## Cadence

Re-run `ingest → embed → verify` whenever you add a batch of sources. The base
grows each time; nothing is reprocessed twice. That's how it reaches thousands.
