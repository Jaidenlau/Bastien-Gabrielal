// Batch ingestion pipeline — the content engine.
//
//   registry source ──▶ fetch text ──▶ draft claims (LLM) ──▶ verbatim-ground each
//   quote ──▶ adversarial entailment ──▶ insert ONLY what passes (published), else
//   in_review / draft. Nothing ungrounded ever reaches `published`.
//
// Run:  npm run ingest                 # whole registry (needs open network)
//       npm run ingest -- --limit 5     # first 5 sources
//       npm run ingest -- --market EU   # one market
//       npm run ingest -- --sample      # bundled sample text only (no network)
//
// Requires DATABASE_URL (+ ANTHROPIC_API_KEY). Idempotent: a claim whose
// normalized statement+market already exists is skipped.

import pg from "pg";
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { retrieveSourceText, entailClaim, ENTAIL_THRESHOLD } from "../lib/verify.mjs";
import { groundQuote } from "../lib/grounding.mjs";
import { draftClaims } from "../lib/ingest.mjs";

// --- .env.local loader -------------------------------------------------------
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

// --- args --------------------------------------------------------------------
const args = process.argv.slice(2);
function argVal(name) {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : null;
}
const SAMPLE = args.includes("--sample");
const LIMIT = argVal("--limit") ? Number(argVal("--limit")) : Infinity;
const MARKET = argVal("--market");

function normStatement(s) {
  return String(s).toLowerCase().replace(/\s+/g, " ").replace(/[.,;]+$/g, "").trim();
}

// Record a denied candidate in the trash bin. Best-effort: if the table isn't
// present (older DB), we silently skip rather than break ingestion.
async function insertReject(pool, r) {
  try {
    await pool.query(
      `insert into rejected_candidates
         (statement, quote, market, life_stage, topic_domain, source_publisher, source_url, reason, reason_detail, entailment_confidence)
       values ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)`,
      [r.statement ?? null, r.quote ?? null, r.market ?? null, r.life_stage ?? null, r.topic_domain ?? null,
       r.source_publisher ?? null, r.source_url ?? null, r.reason,
       r.reason_detail ?? null, typeof r.entailment_confidence === "number" ? r.entailment_confidence : null]
    );
  } catch {}
}

async function main() {
  const registryPath = path.join(process.cwd(), "scripts", "source-registry.json");
  let registry = JSON.parse(fs.readFileSync(registryPath, "utf8"));
  if (MARKET) registry = registry.filter((r) => r.market === MARKET);
  if (SAMPLE) registry = registry.filter((r) => r.sampleFile);
  registry = registry.slice(0, LIMIT);

  if (!process.env.ANTHROPIC_API_KEY) {
    console.error("ANTHROPIC_API_KEY not set (needed for drafting + entailment). Add it to .env.local.");
    process.exit(1);
  }

  const pool = new Pool({
    connectionString: process.env.DATABASE_URL,
    ssl: process.env.DATABASE_URL?.includes("localhost") ? false : { rejectUnauthorized: false },
  });

  let totals = { sources: 0, drafted: 0, grounded: 0, published: 0, rejected: 0, skipped_dup: 0 };

  for (const src of registry) {
    // Gate 1 — get the source text (bundled sample, or live fetch).
    let text = "";
    if (SAMPLE && src.sampleFile) {
      const p = path.join(process.cwd(), "scripts", "samples", src.sampleFile);
      text = fs.existsSync(p) ? fs.readFileSync(p, "utf8") : "";
    } else {
      const got = await retrieveSourceText(src.url);
      text = got.ok ? got.text : "";
    }
    if (!text || text.length < 200) {
      console.log(`✗ ${src.publisher} — source unretrievable, skipped`);
      await insertReject(pool, {
        source_publisher: src.publisher, source_url: src.url,
        reason: "unretrievable_source",
        reason_detail: "Source text unretrievable or too short to draft from.",
      });
      totals.rejected++;
      continue;
    }
    totals.sources++;

    // Ensure the source row exists (reuse by URL).
    let sourceId;
    const existing = await pool.query(`select id from sources where url = $1 limit 1`, [src.url]);
    if (existing.rows.length) {
      sourceId = existing.rows[0].id;
    } else {
      sourceId = crypto.randomUUID();
      await pool.query(
        `insert into sources (id, title, publisher, url, source_type, markets, retrieved_date, credibility_tier, notes)
         values ($1,$2,$3,$4,$5,$6, current_date, $7, $8)`,
        [sourceId, src.title || src.publisher, src.publisher, src.url, src.source_type,
         `{${src.market}}`, src.credibility_tier || 2, "Ingested via pipeline."]
      );
    }

    // Draft candidates from the text.
    const { candidates, error } = await draftClaims(text, src, { maxClaims: src.maxClaims || 6 });
    if (error) { console.log(`✗ ${src.publisher} — draft error: ${error}`); continue; }
    totals.drafted += candidates.length;

    for (const c of candidates) {
      // Gate 2 — deterministic verbatim grounding (drops paraphrase/hallucination).
      if (!groundQuote(text, c.quote).grounded) {
        await insertReject(pool, {
          statement: c.statement, quote: c.quote, market: c.market,
          life_stage: c.life_stage, topic_domain: c.topic_domain,
          source_publisher: src.publisher, source_url: src.url,
          reason: "ungrounded_quote",
          reason_detail: "Drafted quote was not found verbatim in the source.",
        });
        totals.rejected++;
        continue;
      }
      totals.grounded++;

      // Dedupe — robust: the quote is verbatim, so if this exact excerpt is already
      // recorded against this source, we've ingested it before. Also guard against a
      // near-identical statement in the same market.
      const dup = await pool.query(
        `select 1 from claim_sources where source_id = $1 and btrim(excerpt) = btrim($2)
         union
         select 1 from claims where market = $3
           and lower(regexp_replace(statement, '\\s+', ' ', 'g')) like $4
         limit 1`,
        [sourceId, c.quote, c.market, "%" + normStatement(c.statement).slice(0, 50) + "%"]
      );
      if (dup.rows.length) {
        await insertReject(pool, {
          statement: c.statement, quote: c.quote, market: c.market,
          life_stage: c.life_stage, topic_domain: c.topic_domain,
          source_publisher: src.publisher, source_url: src.url,
          reason: "duplicate",
          reason_detail: "The same fact is already present in the base.",
        });
        totals.skipped_dup++;
        continue;
      }

      // Gate 3 — adversarial entailment. Below threshold → rejected, not published.
      const e = await entailClaim(c.statement, [c.quote]);
      const conf = typeof e.confidence === "number" ? e.confidence : 0;
      if (conf < ENTAIL_THRESHOLD) {
        await insertReject(pool, {
          statement: c.statement, quote: c.quote, market: c.market,
          life_stage: c.life_stage, topic_domain: c.topic_domain,
          source_publisher: src.publisher, source_url: src.url,
          reason: "failed_entailment",
          reason_detail: (e.reason || "Scored below the entailment threshold.").slice(0, 300),
          entailment_confidence: conf,
        });
        totals.rejected++;
        console.log(`  ✗ REJECTED (entailment ${Math.round(conf * 100)}%) ${c.statement.slice(0, 70)}`);
        continue;
      }
      const status = "published";

      // Insert claim + supporting source in ONE transaction. The publish gate is a
      // deferred constraint trigger that checks at COMMIT — so the supporting source
      // must land in the same transaction as the published claim.
      const claimId = crypto.randomUUID();
      const client = await pool.connect();
      try {
        await client.query("begin");
        await client.query(
          `insert into claims
             (id, statement, title, life_stage, market, topic_domain, evidence_level, confidence_note,
              status, reviewer, review_date, grounded, entailment_confidence, corroboration_count,
              verifier_model, verified_at)
           values ($1,$2,$11,$3,$4,$5,$6,$7,$8,'Automated pipeline',current_date,true,$9,1,$10,now())`,
          [claimId, c.statement, c.life_stage, c.market, c.topic_domain, c.evidence_level,
           `Ingested from ${src.publisher}; ${e.reason || ""}`.slice(0, 400),
           status, conf, e.model || process.env.VERIFIER_MODEL || "claude-sonnet-5",
           (c.title || null)]
        );
        await client.query(
          `insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded)
           values ($1,$2,'supports',$3,current_date,true)
           on conflict (claim_id, source_id) do nothing`,
          [claimId, sourceId, c.quote]
        );
        await client.query("commit");
      } catch (err) {
        await client.query("rollback");
        console.log(`  ! insert failed for "${c.statement.slice(0, 50)}": ${err.message}`);
        client.release();
        continue;
      }
      client.release();
      totals.published++;
      console.log(`  ✓ PUBLISHED [${c.market}/${c.life_stage}/${c.topic_domain}] ${c.statement.slice(0, 80)}`);
    }
    console.log(`— ${src.publisher} (${src.market}) done`);
  }

  console.log(
    `\nIngestion complete:\n` +
    `  sources processed : ${totals.sources}\n` +
    `  claims drafted    : ${totals.drafted}\n` +
    `  verbatim-grounded : ${totals.grounded}\n` +
    `  duplicates skipped: ${totals.skipped_dup}\n` +
    `  PUBLISHED         : ${totals.published}\n` +
    `  REJECTED (trash)  : ${totals.rejected}`
  );
  await pool.end();
}

main().catch((e) => { console.error(e); process.exit(1); });
