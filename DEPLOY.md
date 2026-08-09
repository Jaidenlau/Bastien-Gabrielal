# Deploy Runbook — Railway (database) + Vercel (app)

Goal: the app live at a private URL, auto-deploying on every push. ~20 minutes.
Follow in order. Each step says exactly what to click and what to paste.

The app lives in the repo subfolder **`app`** — that detail matters
in two places below (marked ⚠️).

---

## 0. What you need first
- The GitHub repo connected (you have it).
- An **OpenAI API key** (embeddings) and an **Anthropic API key** (chatbot + verifier).
- `psql` on your machine to load the schema (macOS: `brew install libpq` then
  `brew link --force libpq`; or use Railway's built-in **Query** tab instead — noted below).

---

## 1. Database on Railway (Postgres + pgvector)

1. Go to **railway.app → New Project → Deploy PostgreSQL**.
2. Open the Postgres service → **Variables** tab → copy **`DATABASE_URL`** (the public one).
3. Confirm pgvector is available. In the Postgres service → **Data**/**Query** tab, run:
   ```sql
   create extension if not exists vector;
   ```
   - ✅ If it succeeds, continue.
   - ❌ If it errors (`could not open extension control file`), delete this service and
     instead do **New → Deploy from Docker Image → `pgvector/pgvector:pg16`**, set a
     `POSTGRES_PASSWORD` variable, and use that service's connection string. (This image
     ships pgvector.) Then re-run the `create extension` line.

4. Load the schema, verification layer, and pilot data. The **simplest** way is the
   single bundled file — paste the entire contents of **`db/deploy_all.sql`** into
   Railway's **Query** tab and run it. That one file sets up the whole database
   (schema + provenance + automated verification + pilot seed).

   Alternatively, run each file in order from your machine:
   ```bash
   cd db
   export DATABASE_URL="postgresql://…"   # the Railway public URL
   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f deploy_all.sql
   # (or the individual migrations/ + seed/ files, in filename order)
   ```
   Sanity check: `psql "$DATABASE_URL" -c "select count(*) from claims where status='published';"`
   → should return **4**.

---

## 2. App on Vercel

1. **vercel.com → Add New → Project → import the GitHub repo.**
2. ⚠️ **Set Root Directory to `app`** (Edit next to Root Directory during
   import). Framework preset auto-detects **Next.js**. Leave build/output commands default.
3. Add **Environment Variables** (Settings → Environment Variables), for Production:

   | Name | Value |
   |---|---|
   | `DATABASE_URL` | the Railway connection string from step 1 |
   | `ANTHROPIC_API_KEY` | your Anthropic key (chatbot default + verifier) |
   | `CHAT_PROVIDER` | `anthropic` (default) — or `kimi` to use Moonshot for chat |
   | `CHAT_MODEL` | `claude-sonnet-5` (Anthropic) — or a Kimi model if `CHAT_PROVIDER=kimi` |
   | `VERIFIER_MODEL` | `claude-sonnet-5` (adversarial verifier, kept on Anthropic) |
   | `KIMI_API_KEY` / `KIMI_BASE_URL` | *(optional)* only if `CHAT_PROVIDER=kimi` |
   | `EMBEDDING_PROVIDER` | `none` (default) — keyword search, **no OpenAI needed** |

   > **No OpenAI required.** Everything runs on Claude (+ Kimi optional). Semantic
   > search embeddings are optional and default to off (keyword search); they can be
   > enabled later with a free local model — still no OpenAI.

   > **Model note:** `claude-3-5-sonnet-latest` is **not** on every account — use
   > `claude-sonnet-5` (or `claude-opus-5`). The app works with **no** AI keys too
   > (keyword search + extractive answers); keys upgrade it to full RAG + live verification.

4. Click **Deploy**. First build takes ~1–2 min. When it's green, open the URL → the site
   loads straight to the knowledge base. There is no password gate: anyone with the URL
   can read it, so treat the URL itself as the only thing keeping it private.

The build does **not** touch the database (all data pages are server-rendered on demand),
so a missing/locked DB can't fail the build.

---

## 3. Turn on real RAG (embeddings) and live verification

These use the hosted DB + your keys. Run from your machine (or any box with network):

```bash
cd app
npm install
# point at the hosted DB + keys (or copy .env.example to .env.local and fill it)
export DATABASE_URL="postgresql://…"       # Railway
export OPENAI_API_KEY="sk-…"
export ANTHROPIC_API_KEY="sk-ant-…"

npm run embed     # embeds published claims -> chatbot & search use vector search
npm run verify    # re-runs the 4-gate pipeline against LIVE sources
```

- After `npm run embed`, the chatbot and the search bar use semantic vector search
  (before it, they fall back to keyword search — still functional). **Needs `OPENAI_API_KEY`.**
- `npm run verify` re-grounds every quote against the live pages and re-runs adversarial
  entailment; it only updates a claim when its sources are reachable (never falsely demotes).

---

## 3b. Scale the content — the ingestion engine (`npm run ingest`)

This is the machine that grows the knowledge base without lowering the accuracy bar.
For every source in `app/scripts/source-registry.json` it: fetches the page → asks the
drafting model to extract claims **with verbatim quotes** → verbatim-grounds each quote
(deterministic — paraphrase/hallucination is dropped) → runs adversarial entailment →
inserts **only what passes** as `published`, everything else as `in_review`.

```bash
cd app
npm run ingest                 # whole registry (needs an open network for fetching)
npm run ingest -- --market EU  # one market
npm run ingest -- --limit 5    # first 5 sources
npm run ingest -- --sample     # bundled sample text only (no network needed)
```

- Add more authoritative pages to `scripts/source-registry.json` to grow coverage.
- Re-running is safe: an already-ingested quote for a source is skipped (deduped).
- One typical authoritative page yields ~5–10 verified claims, so the registry is the
  dial for going from dozens to hundreds of entries.

---

## 4. Auto-deploy (already on)

Vercel is now connected to the repo. **Every push to the branch auto-builds and deploys** —
no manual step. That's the workflow you wanted: changes go live on push.

---

## Troubleshooting
- **Build fails "No Next.js detected"** → Root Directory isn't `app` (step 2.2).
- **App loads but 500 on every page** → `DATABASE_URL` wrong, or the schema wasn't loaded
  (step 1.4). Check the Vercel **Functions** logs.
- **`create extension vector` errors** → use the `pgvector/pgvector` image (step 1.3).
- **Chatbot says "I don't have verified info"** → embeddings not populated; run `npm run embed`.
