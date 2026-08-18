// Community-voice ingestion pipeline — the runnable engine.
//
//   collect (file / reddit / sample) ──▶ cluster + paraphrase + tag (LLM) ──▶
//   evidence-check each theme vs the verified base (LLM) ──▶ write review-ready
//   community_signals + log the run.
//
// Run:
//   npm run ingest:community -- --sample                 # bundled sample posts (no network)
//   npm run ingest:community -- --file posts.json        # your own {posts:[{text,platform,market}]}
//   npm run ingest:community -- --reddit BabyBumps,beyondthebump   # live Reddit (needs open network)
//   ...add --publish to make results public immediately (default: pending review)
//
// Requires DATABASE_URL (+ ANTHROPIC_API_KEY). Idempotent: a theme whose belief
// already exists (same id hash) is left as-is.

import pg from "pg";
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { clusterAndSynthesize, evidenceCheck } from "../lib/community_ingest.mjs";

// --- .env.local loader (same convention as the other scripts) ----------------
try {
  const envPath = path.join(process.cwd(), ".env.local");
  if (fs.existsSync(envPath)) {
    for (const line of fs.readFileSync(envPath, "utf8").split("\n")) {
      const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);
      if (m && !process.env[m[1]]) process.env[m[1]] = m[2].replace(/^["']|["']$/g, "");
    }
  }
} catch {}

const { Pool } = pg;
const args = process.argv.slice(2);
const argVal = (name) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : null; };
const SAMPLE = args.includes("--sample");
const PUBLISH = args.includes("--publish");
const FILE = argVal("--file");
const REDDIT = argVal("--reddit");
const LIMIT = argVal("--limit") ? Number(argVal("--limit")) : Infinity;
const MODEL = argVal("--model") || process.env.INGEST_MODEL || process.env.CHAT_MODEL || "claude-sonnet-5";

const url = process.env.DATABASE_URL;
if (!url) { console.error("[ingest:community] DATABASE_URL not set."); process.exit(1); }

function useSsl(u) {
  const o = process.env.DATABASE_SSL;
  if (o) return o.toLowerCase() === "true";
  return !/localhost|127\.0\.0\.1|\.railway\.internal/.test(u);
}
const pool = new Pool({ connectionString: url, ssl: useSsl(url) ? { rejectUnauthorized: false } : false });

// A stable UUID derived from the belief text, so re-runs don't duplicate a theme.
function beliefId(belief) {
  const h = crypto.createHash("md5").update("community:" + belief.toLowerCase().replace(/\s+/g, " ").trim()).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20, 32)}`;
}

// --- collectors --------------------------------------------------------------
function resolveSample() {
  const cands = [
    path.join(process.cwd(), "db", "samples", "community_raw_sample.json"),
    path.join(process.cwd(), "..", "db", "samples", "community_raw_sample.json"),
  ];
  return cands.find((p) => { try { return fs.existsSync(p); } catch { return false; } });
}

async function fetchReddit(subs) {
  const posts = [];
  for (const sub of subs.split(",").map((s) => s.trim()).filter(Boolean)) {
    try {
      const res = await fetch(`https://www.reddit.com/r/${encodeURIComponent(sub)}/top.json?limit=50&t=year`, {
        headers: { "user-agent": "whkb-community-research/0.1 (evidence-checking parenting beliefs)" },
      });
      if (!res.ok) { console.warn(`[reddit] r/${sub} → HTTP ${res.status}, skipping`); continue; }
      const data = await res.json();
      for (const c of data?.data?.children || []) {
        const d = c.data || {};
        const text = `${d.title || ""}${d.selftext ? "\n" + d.selftext : ""}`.trim();
        if (text.length > 20) posts.push({ platform: "Reddit", market: null, text });
      }
      console.log(`[reddit] r/${sub} → ${data?.data?.children?.length || 0} posts`);
    } catch (e) {
      console.warn(`[reddit] r/${sub} failed: ${String(e?.message || e)}`);
    }
  }
  return posts;
}

async function collect() {
  if (SAMPLE) {
    const p = resolveSample();
    if (!p) throw new Error("sample file not found (db/samples/community_raw_sample.json)");
    return { kind: "sample", note: "bundled sample", posts: JSON.parse(fs.readFileSync(p, "utf8")).posts || [] };
  }
  if (FILE) {
    const raw = JSON.parse(fs.readFileSync(FILE, "utf8"));
    return { kind: "file", note: path.basename(FILE), posts: Array.isArray(raw) ? raw : raw.posts || [] };
  }
  if (REDDIT) {
    return { kind: "reddit", note: REDDIT, posts: await fetchReddit(REDDIT) };
  }
  throw new Error("choose a source: --sample | --file <path> | --reddit <sub,sub>");
}

// Shortlist verified claims for one theme: same topic (and market when the theme
// is market-specific), strongest evidence first. Small, focused, cheap to grade.
async function candidateClaims(theme) {
  const rows = await pool.query(
    `select id, statement, market::text, evidence_level::text
       from claims
      where status = 'published'
        and ($1::text is null or topic_domain::text = $1)
        and ($2::text is null or market::text = $2)
      order by array_position(array['strong_evidence','traditional_practice','anecdotal']::text[], evidence_level::text)
      limit 8`,
    [theme.topic_domain || null, theme.market || null]
  );
  // If a market-specific filter found nothing, widen to cross-market on the topic.
  if (!rows.rows.length && theme.market) {
    const wide = await pool.query(
      `select id, statement, market::text, evidence_level::text
         from claims where status='published' and ($1::text is null or topic_domain::text = $1)
         order by array_position(array['strong_evidence','traditional_practice','anecdotal']::text[], evidence_level::text)
         limit 8`,
      [theme.topic_domain || null]
    );
    return wide.rows;
  }
  return rows.rows;
}

(async () => {
  const t0 = Date.now();
  let runId = null;
  try {
    const { kind, note, posts: allPosts } = await collect();
    const posts = allPosts.slice(0, LIMIT);
    console.log(`[ingest:community] source=${kind} (${note}) · ${posts.length} posts · model=${MODEL}`);
    if (!posts.length) { console.error("no posts collected."); process.exit(1); }

    const run = await pool.query(
      `insert into community_ingest_runs (source_kind, source_note, raw_count, model)
       values ($1,$2,$3,$4) returning id`,
      [kind, note, posts.length, MODEL]
    );
    runId = run.rows[0].id;

    console.log("[ingest:community] clustering + paraphrasing…");
    const { themes, error } = await clusterAndSynthesize(posts, { model: MODEL });
    if (error) throw new Error("cluster step: " + error);
    console.log(`[ingest:community] → ${themes.length} themes`);

    // Semantic de-dup. The LLM re-words a belief slightly on every run, so an
    // exact-id match isn't enough — we compare normalized word-sets (Jaccard)
    // against everything already stored (curated + previously ingested), scoped
    // to the same topic. This keeps re-runs idempotent without a fuzzy-match
    // extension. New inserts are added to the set so within-run dups are caught too.
    const STOP = new Set(["the", "and", "for", "are", "with", "that", "this", "you", "your", "not", "can", "may", "any", "our", "their", "about", "than", "have", "has", "was", "but", "actually", "really", "whether", "some", "very", "just", "them", "they", "its", "his", "her"]);
    const tokset = (s) => new Set(String(s).toLowerCase().match(/[a-z一-鿿]{3,}/g)?.filter((w) => !STOP.has(w)) || []);
    // Overlap coefficient |A∩B| / min(|A|,|B|): robust to a re-worded belief being
    // longer/shorter across runs, while distinct subjects (different key nouns) stay low.
    const overlap = (a, b) => { if (!a.size || !b.size) return 0; let i = 0; for (const x of a) if (b.has(x)) i++; return i / Math.min(a.size, b.size); };
    const existing = (await pool.query(`select belief, topic_domain::text as topic from community_signals`)).rows
      .map((r) => ({ topic: r.topic, toks: tokset(r.belief) }));
    const isDup = (theme) => {
      const t = tokset(theme.belief);
      // Best-effort lexical guard. LLM phrasing drifts run-to-run, so this won't
      // catch every re-worded duplicate — the review queue (review_status) is the
      // real dedup point where a human confirms before anything goes public.
      return existing.some((e) => (!theme.topic_domain || e.topic === theme.topic_domain) && overlap(t, e.toks) >= 0.5);
    };

    let published = 0, pending = 0, skipped = 0;
    for (const theme of themes) {
      const id = beliefId(theme.belief);
      const exists = await pool.query(`select 1 from community_signals where id=$1`, [id]);
      if (exists.rows.length || isDup(theme)) { skipped++; console.log(`  · skip (near-duplicate): ${theme.belief.slice(0, 56)}`); continue; }
      existing.push({ topic: theme.topic_domain, toks: tokset(theme.belief) });

      const cands = await candidateClaims(theme);
      const ev = await evidenceCheck(theme, cands, { model: MODEL });
      const review = PUBLISH ? "published" : "pending";

      await pool.query(
        `insert into community_signals
           (id, belief, summary, market, topic_domain, life_stage, platforms, prevalence, sentiment,
            verdict, evidence_note, linked_claim_id, example_paraphrase, sort,
            origin, review_status, observed_count, ingested_at)
         values ($1,$2,$3,$4::market,$5::topic_domain,$6::life_stage,$7,$8,$9,$10,$11,$12,$13,$14,
                 'ingested',$15,$16, now())
         on conflict (id) do nothing`,
        [
          id, theme.belief, theme.summary, theme.market, theme.topic_domain, theme.life_stage,
          theme.platforms, theme.prevalence, theme.sentiment, ev.verdict, ev.evidence_note,
          ev.linked_claim_id, theme.example_paraphrase, 100, review, theme.observed_count,
        ]
      );
      if (review === "published") published++; else pending++;
      console.log(`  ✓ [${ev.verdict}] ${theme.belief.slice(0, 66)}${ev.linked_claim_id ? " → linked" : ""}`);
    }

    await pool.query(
      `update community_ingest_runs
          set finished_at = now(), theme_count=$2, published=$3, pending=$4,
              note=$5 where id=$1`,
      [runId, themes.length, published, pending,
       `${skipped} already existed; ${PUBLISH ? "auto-published" : "held for review"}`]
    );

    console.log(`\n[ingest:community] done in ${((Date.now() - t0) / 1000).toFixed(1)}s`);
    console.log(`  themes: ${themes.length} · new published: ${published} · new pending: ${pending} · skipped(existing): ${skipped}`);
    console.log(PUBLISH ? "  (results are live)" : "  (results are pending review — promote with SQL or re-run with --publish)");
  } catch (e) {
    console.error("[ingest:community] error:", String(e?.message || e));
    if (runId) await pool.query(`update community_ingest_runs set finished_at=now(), note=$2 where id=$1`, [runId, "error: " + String(e?.message || e)]).catch(() => {});
    process.exitCode = 1;
  } finally {
    await pool.end().catch(() => {});
  }
})();
