# Master Progress List

**Project:** The Verified Pregnancy & Postpartum Knowledge System (for Bastien)
**Note:** The original proposal is treated as the **bare-minimum** scope. Focus right
now is a **rock-solid, fully-traceable foundation** — not breadth. Everything below
is oriented to that.

Legend: ✅ done · 🟡 partial / in progress · ⬜ to do · 🔑 needs something from client

---

## 1. Foundation & planning
- ✅ Proposal digested, scope + decisions locked
- ✅ `PLAN.md` — roadmap, architecture, vertical-slice strategy
- ✅ `SCHEMA.md` — data model
- ✅ `EVIDENCE-RUBRIC.md` — 3-level rating method
- ✅ `VERIFICATION.md` — verification process + two-level trust model
- 🟡 Per-market trusted-source registry (`app/scripts/source-registry.json` — real curated list started, US/EU/AU; grow it to scale coverage)

## 2. Database spine (`db/`)
- ✅ Full schema (enums, tables, cross-links, vector layer) — validated on PG16 + pgvector
- ✅ Publish invariant: no publish without source + rating + reviewer (DB-enforced, tested)
- ✅ Provenance columns: source `excerpt` + `checked_on`; `human_confirmed` flag
- ✅ Strengthened rule: no publish without a recorded verifying **quote** (tested)

## 3. Verification & accuracy — THE differentiator (fully automated, no human step)
- ✅ Four-gate automated pipeline: Retrievable → Grounded (verbatim) → Entailed (adversarial) → Corroborated
- ✅ Deterministic grounding gate (`lib/grounding.mjs`) — makes fabrication mechanically impossible
- ✅ Grounding **unit-tested** (`scripts/test-grounding.mjs`): accepts real quotes, rejects fabricated + wrong ones
- ✅ Adversarial entailment via a separate verifier model (`lib/verify.mjs`); runs on deploy with keys
- ✅ Gates enforced by the database (no publish unless grounded + entailment ≥ 0.7) — tested
- ✅ Pilot verified against REAL sources (ACOG, CDC, NHS, PMC) — real URLs, verbatim quotes, dates
- ✅ Pipeline caught a fabricated "quote" and a wrong threshold; AU claim held back as hidden draft
- ✅ Automated **audit view** (`/review`) + `npm run verify` runner + per-claim re-verify
- ✅ **Content ingestion engine** (`npm run ingest`): source → draft → verbatim-ground → entail →
  publish only what passes. Validated live on Anthropic `claude-sonnet-5` (one page → ~6 verified claims)
- ✅ Provider layer made configurable: chatbot = Anthropic (default) or Kimi/Moonshot (switchable);
  verifier kept independent on Anthropic. Fixed dead default model (`claude-3-5-sonnet-latest` → `claude-sonnet-5`)
- 🔑 Live re-verification / ingestion run where the network is open (your machine or a Vercel job);
  needs `ANTHROPIC_API_KEY` (+ `OPENAI_API_KEY` for embeddings)
- ⬜ Source + verify the AU postnatal-depression claim (RANZCOG / COPE) so it can pass the gates

## 4. Web app (`app/`)
- ✅ Single shared-password gate (HMAC cookie, edge middleware)
- ✅ Dashboard: stat tiles, market filter, cross-market divergence view, journey cards
- ✅ Stage detail with full provenance (quote, date, source link, verification badge)
- ✅ Competitor landscape (their claims vs our evidence check)
- ✅ Chatbot: RAG, cited, market-aware — with keyword/extractive fallback
- ✅ Verification audit view (`/review`) — automated gate results, re-verify
- ⬜ Dashboard **semantic search bar** (proposal feature; chatbot covers querying for now)
- ⬜ UI cross-linking click-through (stage → needs → competitor); data links already exist
- ⬜ Turn on **real RAG** (needs keys) + run embed pipeline so chatbot uses vector search + Claude 🔑

## 5. Content — Section B (the verified knowledge base)
- ✅ **64 published claims** across all 7 life stages and all 4 markets (was 4), each sourced + dated + evidence-rated
- ✅ Coverage matrix balanced — **China now spans the whole journey** (was postpartum-only)
- ✅ **"When to seek care" red-flag entries** across stages (overdeliver: pre-eclampsia, bleeding, reduced fetal movements, urgent postpartum signs)
- ✅ **5 cross-market divergences** recorded as analytic relations (confinement vs gradual recovery, GBS universal vs risk-based, hygiene, activity)
- ✅ Source registry expanded to **40 authoritative pages** → deep, genuinely pipeline-verified content when `npm run ingest` runs
- ✅ Full integrity audit clean (every published claim grounded + entailed; no duplicates/orphans)
- ✅ **Myths, checked** — 6 belief-vs-evidence cards on the Journey page (cuts through wellness noise)
- ✅ **By the numbers** — 8 sourced quantified data points as stat tiles on the Journey page
- 🟡 Bulk verified generation pending `npm run ingest` on open network (Section A activation)
- ⬜ Section B overdeliver still open: deeper native-language CN sourcing (more real Chinese-language sources)
- 🟡 Target ~10–15 **human-confirmed** entries for the sign-off gate
- 🟡 Competitor profiles: 2, illustrative + flagged — need real, source-verified research
- 🟡 Needs-to-solutions map: 2 illustrative entries — need real ones per stage/market
- ⬜ **You + your wife react** to the pilot (product/direction feedback — not verification; the pipeline handles accuracy)

## 5b. Section C — Needs-to-Solutions / Opportunity map ✅
- ✅ Enriched needs model (gap severity, opportunity note, demand note) + **17 real needs** across all stages/markets
- ✅ New **Opportunities** tab with two lenses: **strategic** (gaps, severity, whitespace, where-to-build) + **consumer** (what exists, players, shortfalls)
- ✅ **Whitespace surfacing** — needs no competitor addresses (the clearest openings) flagged automatically
- ✅ Cross-linked needs → competitors; market-filterable; validated + render-checked

## 5c. Section D — Competitor landscape ✅
- ✅ **20 real companies** (placeholder stubs removed), each with market coverage, price tier, categories
- ✅ **Claim-by-claim evidence check** — 40 marketing claims verdicted (supported / partial / unsupported / positioning) with assessments
- ✅ Redesigned for clarity: clean clickable cards → a **competitor detail page** (claims checked, evidence-check summary, needs they address)
- ✅ Cross-linked competitors ↔ needs; market-filterable; validated + render-checked

## 6. Scale (after the gate — the bulk content work)
- ⬜ Full trimester-by-trimester pregnancy map (all 4 markets)
- ⬜ Broad-stage postpartum overview (early recovery → first year)
- ⬜ Full needs-to-solutions map across stages/markets
- ⬜ Full competitor landscape across US/EU/CN/AU

## 7. Deployment & handoff
- ⬜ Provision Supabase + Vercel, connect GitHub auto-deploy → private URL (parked until you say go) 🔑
- ⬜ Plug in your OpenAI + Anthropic keys (swap to client's on handoff) 🔑
- ⬜ "What we need from Bastien" onboarding checklist
- ⬜ Deploy runbook

---

## What's genuinely usable today
The whole system runs locally against a seeded Postgres: dashboard, chatbot,
competitor view, and the reviewer cockpit — all real. What it is **not** yet:
deployed to a URL you can open, and not yet human-confirmed content. Those two are
the immediate next steps.
