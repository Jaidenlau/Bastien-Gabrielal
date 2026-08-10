# Employee Tasks — Verified Pregnancy & Postpartum KB

**Purpose:** the single running list of everything that must be done *outside* the
build environment — i.e. on Railway, the live database, or a machine with open
internet. Forward this to the engineer. It's updated as new sections need work.

**Key facts**
- **No OpenAI needed.** Everything runs on the Anthropic (Claude) key; Kimi optional.
- All SQL seeds are **additive and idempotent** — safe to re-run.
- Prereqs: repo access, Node 20+, `psql`, the Anthropic API key, and the Railway
  **public** Postgres URL (Postgres service → Variables → `DATABASE_PUBLIC_URL`;
  if absent, Postgres → Settings → Networking → Add TCP Proxy).

Legend: `[ ]` to do · `[x]` done

---

## ▶ DO NOW — activate Sections A & B

### 1. Railway env vars (on the **app** service, not Postgres)
`[ ]` Add and let it redeploy:
```
ANTHROPIC_API_KEY = <the Anthropic key>
CHAT_MODEL        = claude-sonnet-5
VERIFIER_MODEL    = claude-sonnet-5
AUTH_SECRET       = <a long random string, e.g. `openssl rand -hex 32`>
```
`AUTH_SECRET` signs the login session — set it to a real random value (the site now
has a simple email/password **login + sign-up gate**; on first visit, create an account).
Optional (use the client's Kimi credits for the chatbot): `CHAT_PROVIDER=kimi` + `KIMI_API_KEY`.
Do **not** set any OpenAI variable. → turns on the live chatbot + language translation.

### 2. Load all content into the live database
`[ ]` Run every seed file in `db/seed/` in order (creates the myths/data-point
tables too), then confirm the counts:
```bash
export DATABASE_URL="postgresql://postgres:PASSWORD@HOST.proxy.rlwy.net:PORT/railway"
for f in db/seed/*.sql; do echo "loading $f"; psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f "$f"; done

psql "$DATABASE_URL" -c "select count(*) from claims where status='published';"   # expect 64+
psql "$DATABASE_URL" -c "select count(*) from myths;"                              # expect 6+
psql "$DATABASE_URL" -c "select count(*) from data_points;"                        # expect 8+
```
> Use `psql`, not Railway's in-dashboard Query tab (it appends its own `LIMIT` and
> can't run multi-statement scripts). If the DB was totally empty, you can instead
> run `db/deploy_all.sql` once (same result).

### 3. Generate + verify content — Claude only (needs open internet)
`[ ]`
```bash
cd app && npm install
cat > .env.local <<'EOF'
DATABASE_URL=postgresql://postgres:PASSWORD@HOST.proxy.rlwy.net:PORT/railway
ANTHROPIC_API_KEY=<the Anthropic key>
CHAT_MODEL=claude-sonnet-5
VERIFIER_MODEL=claude-sonnet-5
INGEST_MODEL=claude-sonnet-5
EMBEDDING_PROVIDER=none
EOF

npm run ingest    # THE volume lever: generates verified claims from the 71-source
                  #   registry (~570-claim ceiling per run). Run it repeatedly and
                  #   keep adding sources — this is how the base grows into the
                  #   hundreds. Every denied candidate is logged to the trash bin
                  #   (rejected_candidates), visible on the Verification audit page.
npm run verify    # re-confirms every claim against its live source (seeded → verified)
# npm run embed   # SKIP — semantic search off by design (no OpenAI); topic-aware
                  #   full-text search is active and handles concept queries.
```
`[ ]` Sanity check afterward:
```bash
psql "$DATABASE_URL" -c "select status, count(*) from claims group by status;"
```

---

## ↻ ONGOING / OPTIONAL
- `[ ]` Grow coverage: add authoritative URLs to `app/scripts/source-registry.json`
  (now 71 sources), then re-run `npm run ingest`. (One good page ≈ 5–8 verified
  claims.) This is the single biggest lever on total verified count.
- `[ ]` Later: enable free **local** semantic-search embeddings (no OpenAI) — ask the
  builder to switch it on; then run `npm run embed`.

---

## Per-section task log
- **Section A (engine + activation):** items 1–3 above.
- **Section B (verified content):** delivered by the same steps — loading the seeds
  brings in the 91 curated claims + myths + data points; `npm run ingest` produces
  the deep verified bulk. Optionally curate more Chinese-language sources.
- **Section C (needs / opportunity map):** delivered by the same "load all seeds"
  step — `0007_needs_opportunities.sql` adds the needs/opportunity columns + data.
  No new employee action; just make sure step 2 runs every file in `db/seed/`.
- **Section D (competitor depth):** same — `0008_competitor_depth.sql` adds price
  tiers + the claim-by-claim evidence check and removes the placeholder stubs.
  No new employee action.

---

### Change log
- 2026-08-09 — Created. Sections A & B activation steps.
- 2026-08-09 — Section C added (needs/opportunities); rides the existing load-seeds step.
