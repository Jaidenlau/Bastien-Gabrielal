# Activating the live site (Section A)

For the engineer who set up Railway. Goal: turn on the AI features and load the
verified content into the **live** database. ~15 minutes. **No OpenAI needed** —
everything runs on the Anthropic (Claude) key. Kimi is optional.

## Prerequisites
- Access to the GitHub repo (this repo) and Node 20+ on your machine.
- The Anthropic API key (from the client).
- The Railway **public** Postgres connection string (Railway → Postgres service →
  **Variables** → `DATABASE_PUBLIC_URL`; if it's missing, Postgres → **Settings →
  Networking → Add TCP Proxy**, then it appears). It looks like
  `postgresql://postgres:PASSWORD@<host>.proxy.rlwy.net:PORT/railway`.

---

## 1. Environment variables on the Railway **app** service
Railway → the **app** service (the Next.js app, *not* the Postgres box) →
**Variables** → add, then let it redeploy:

```
ANTHROPIC_API_KEY = <the Anthropic key>
CHAT_MODEL        = claude-sonnet-5
VERIFIER_MODEL    = claude-sonnet-5
```
Optional (use the client's Kimi credits for the chatbot instead of Claude):
```
CHAT_PROVIDER = kimi
KIMI_API_KEY  = <the Kimi key>
```
Do **not** set any OpenAI variable. `EMBEDDING_PROVIDER` defaults to `none`
(keyword search). After the redeploy, the live chatbot and the language
translator work.

---

## 2. Load the verified content into the live database
The two files below are **additive and idempotent** (safe to re-run — they use
`ON CONFLICT DO NOTHING`). Do **not** re-run `db/deploy_all.sql` on an existing
database (its `CREATE TABLE`s will error); only run these two seeds.

From the repo root, with the public URL exported, run **every** seed file in
`db/seed/` in numeric order (there may be more over time):
```bash
export DATABASE_URL="postgresql://postgres:PASSWORD@HOST.proxy.rlwy.net:PORT/railway"

for f in db/seed/*.sql; do
  echo "loading $f"
  psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f "$f"
done

# verify — should print 50 (or more, as content grows)
psql "$DATABASE_URL" -c "select count(*) from claims where status='published';"
```
> Note: use `psql`, not Railway's in-dashboard **Query** tab — that tab appends
> its own `LIMIT` and can't run multi-statement scripts (you'll get
> "syntax error at or near LIMIT"). If you don't have `psql`, install libpq
> (`brew install libpq` on macOS) or use `railway connect Postgres`.

If the database was empty (fresh Postgres), instead run the all-in-one once:
`psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f db/deploy_all.sql` (also lands at 36).

---

## 3. Generate more content + confirm every claim (Claude only)
This runs the automated pipeline against the **live** DB. It needs open internet
(it fetches the source pages) and the Anthropic key.

```bash
cd app
npm install

cat > .env.local <<'EOF'
DATABASE_URL=postgresql://postgres:PASSWORD@HOST.proxy.rlwy.net:PORT/railway
ANTHROPIC_API_KEY=<the Anthropic key>
CHAT_MODEL=claude-sonnet-5
VERIFIER_MODEL=claude-sonnet-5
INGEST_MODEL=claude-sonnet-5
EMBEDDING_PROVIDER=none
EOF

npm run ingest    # drafts claims from the source registry → grounds → entails → publishes only what passes
npm run verify    # re-fetches each source, re-checks the quote verbatim + adversarial entailment
# npm run embed   # SKIP — semantic search is off by design (no OpenAI). Keyword search is active.
```
Expected after this:
- `ingest` prints a summary (sources processed, claims published/held).
- `verify` prints one line per claim (`grounded=… entail=… -> published/in_review/draft`).
- Content count grows and every published claim is pipeline-confirmed, not just seeded.

Check:
```bash
psql "$DATABASE_URL" -c "select status, count(*) from claims group by status;"
```

---

## Notes
- **Nothing here needs OpenAI.** Chatbot, verification, ingestion and translation
  all run on Claude (Kimi optional for chat).
- Re-running any step is safe.
- To add more coverage before ingesting, add authoritative source URLs to
  `app/scripts/source-registry.json` and re-run `npm run ingest`.
- Semantic (vector) search is intentionally off. It can be enabled later with a
  free local embedding model — still no OpenAI — ask the builder to switch it on.
