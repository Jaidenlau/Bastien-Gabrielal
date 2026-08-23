// Console ingestion — the same pipeline as `npm run ingest`, callable from an
// API route so Bastien & Gabriela can add knowledge with a button instead of a
// terminal. Rigor is unchanged: draft → verbatim-ground → dedupe → adversarial
// entailment → publish only what passes; everything else is recorded in the
// rejection ledger. Newly published claims are embedded (best-effort) so
// semantic search coverage grows as they ingest.
import crypto from "node:crypto";
import { pool } from "./db";
// Plain-JS ESM pipeline helpers (shared with the CLI scripts).
import { draftClaims } from "./ingest.mjs";
import { groundQuote } from "./grounding.mjs";
import { entailClaim, retrieveSourceText, ENTAIL_THRESHOLD } from "./verify.mjs";

export type CandidateStatus = "published" | "rejected";
export interface CandidateResult {
  statement: string;
  quote: string;
  market: string;
  life_stage: string;
  topic_domain: string;
  status: CandidateStatus;
  reason?: string;
  detail?: string;
  entailment?: number | null;
  claimId?: string;
  embedded?: boolean;
}
export interface IngestResult {
  ok: boolean;
  error?: string;
  publisher?: string;
  url?: string;
  market?: string;
  sourceChars?: number;
  totals?: { drafted: number; grounded: number; duplicates: number; published: number; rejected: number; embedded: number };
  candidates?: CandidateResult[];
}

const VALID_MARKETS = new Set(["US", "EU", "CN", "AU"]);
const VALID_SOURCE_TYPES = new Set([
  "clinical_guideline", "peer_reviewed", "public_health_body", "professional_org", "textbook", "news",
]);

function normStatement(s: string) {
  return String(s).toLowerCase().replace(/\s+/g, " ").replace(/[.,;]+$/g, "").trim();
}

// Embed a published claim into pgvector. Best-effort: no key / wrong provider /
// blocked network simply skips (keyword retrieval still works everywhere).
async function embedClaim(claimId: string, text: string, meta: { life_stage: string; market: string; evidence_level: string }): Promise<boolean> {
  const provider = (process.env.EMBEDDING_PROVIDER || "none").toLowerCase();
  if (provider !== "openai" || !process.env.OPENAI_API_KEY) return false;
  try {
    const res = await fetch("https://api.openai.com/v1/embeddings", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${process.env.OPENAI_API_KEY}` },
      body: JSON.stringify({ model: process.env.EMBEDDING_MODEL || "text-embedding-3-small", input: text }),
    });
    if (!res.ok) return false;
    const data = await res.json();
    const emb = data.data?.[0]?.embedding;
    if (!Array.isArray(emb)) return false;
    await pool().query(
      `insert into embeddings (entity_type, entity_id, chunk_text, embedding, life_stage, market, evidence_level)
       values ('claim', $1, $2, $3::vector, $4::life_stage, $5::market, $6::evidence_level)`,
      [claimId, text, "[" + emb.join(",") + "]", meta.life_stage, meta.market, meta.evidence_level]
    );
    return true;
  } catch {
    return false;
  }
}

async function insertReject(r: any) {
  try {
    await pool().query(
      `insert into rejected_candidates
         (statement, quote, market, life_stage, topic_domain, source_publisher, source_url, reason, reason_detail, entailment_confidence)
       values ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)`,
      [r.statement ?? null, r.quote ?? null, r.market ?? null, r.life_stage ?? null, r.topic_domain ?? null,
       r.source_publisher ?? null, r.source_url ?? null, r.reason, r.reason_detail ?? null,
       typeof r.entailment_confidence === "number" ? r.entailment_confidence : null]
    );
  } catch { /* older DB without the ledger — skip */ }
}

export interface IngestInput {
  url: string;
  publisher: string;
  market: string;
  sourceType?: string;
  text?: string;         // paste-text mode; if absent we fetch the URL
  maxClaims?: number;
  actor?: string | null; // the logged-in email, recorded as reviewer
}

export async function ingestSource(input: IngestInput): Promise<IngestResult> {
  const publisher = (input.publisher || "").trim();
  const url = (input.url || "").trim();
  const market = (input.market || "").trim().toUpperCase();
  const sourceType = VALID_SOURCE_TYPES.has(input.sourceType || "") ? input.sourceType! : "public_health_body";
  const maxClaims = Math.min(Math.max(input.maxClaims || 8, 1), 12);

  if (!VALID_MARKETS.has(market)) return { ok: false, error: "Pick a market: US, EU, CN or AU." };
  if (!publisher) return { ok: false, error: "Add the source publisher (e.g. NHS, ACOG)." };
  if (!url || !/^https?:\/\//i.test(url)) return { ok: false, error: "Add the source URL (https://…) — every claim links back to it." };

  // Get the source text: pasted, or fetched from the URL (fetch needs open egress).
  let text = (input.text || "").trim();
  if (!text) {
    try {
      const fetched = await retrieveSourceText(url);
      if (!fetched?.ok || !fetched.text) {
        return { ok: false, error: "Couldn't fetch that URL from the server. Switch to “Paste the text” and paste the page content." };
      }
      text = fetched.text as string;
    } catch (e: any) {
      return { ok: false, error: "Couldn't fetch that URL (" + String(e?.message || e).slice(0, 100) + "). Paste the page text instead." };
    }
  }
  if (!text || text.length < 200) return { ok: false, error: "The source text is too short to draft from. Paste the full page text." };

  const p = pool();

  // Ensure the source row (reuse by URL).
  let sourceId: string;
  const ex = await p.query(`select id from sources where url = $1 limit 1`, [url]);
  if (ex.rows.length) {
    sourceId = ex.rows[0].id;
    await p.query(`update sources set retrieved_date = current_date where id = $1`, [sourceId]);
  } else {
    sourceId = crypto.randomUUID();
    await p.query(
      `insert into sources (id, title, publisher, url, source_type, markets, retrieved_date, credibility_tier, notes)
       values ($1,$2,$3,$4,$5,$6, current_date, $7, $8)`,
      [sourceId, publisher, publisher, url, sourceType, `{${market}}`, sourceType === "public_health_body" || sourceType === "clinical_guideline" ? 1 : 2, "Added via the ingest console."]
    );
  }

  const { candidates, error } = await draftClaims(text, { publisher, market, url }, { maxClaims });
  if (error) return { ok: false, error: "Drafting failed: " + error, publisher, url, market };

  const totals = { drafted: candidates.length, grounded: 0, duplicates: 0, published: 0, rejected: 0, embedded: 0 };
  const results: CandidateResult[] = [];

  for (const c of candidates) {
    const base = { statement: c.statement, quote: c.quote, market: c.market, life_stage: c.life_stage, topic_domain: c.topic_domain };

    // Gate 2 — verbatim grounding.
    if (!groundQuote(text, c.quote).grounded) {
      await insertReject({ ...base, source_publisher: publisher, source_url: url, reason: "ungrounded_quote", reason_detail: "Drafted quote was not found word-for-word in the source." });
      totals.rejected++;
      results.push({ ...base, status: "rejected", reason: "No matching quote", detail: "The quote wasn't found word-for-word in the source, so it was dropped." });
      continue;
    }
    totals.grounded++;

    // Dedupe against existing claims/excerpts.
    const dup = await p.query(
      `select 1 from claim_sources where source_id = $1 and btrim(excerpt) = btrim($2)
       union
       select 1 from claims where market = $3 and lower(regexp_replace(statement,'\\s+',' ','g')) like $4
       limit 1`,
      [sourceId, c.quote, c.market, "%" + normStatement(c.statement).slice(0, 50) + "%"]
    );
    if (dup.rows.length) {
      totals.duplicates++;
      results.push({ ...base, status: "rejected", reason: "Duplicate", detail: "This fact is already in the knowledge base." });
      continue;
    }

    // Gate 3 — adversarial entailment.
    const e = await entailClaim(c.statement, [c.quote]);
    const conf = typeof e.confidence === "number" ? e.confidence : 0;
    if (conf < ENTAIL_THRESHOLD) {
      await insertReject({ ...base, source_publisher: publisher, source_url: url, reason: "failed_entailment", reason_detail: (e.reason || "Below the entailment threshold.").slice(0, 300), entailment_confidence: conf });
      totals.rejected++;
      results.push({ ...base, status: "rejected", reason: `Low entailment (${Math.round(conf * 100)}%)`, detail: (e.reason || "The quote didn't clearly support the claim.").slice(0, 200), entailment: conf });
      continue;
    }

    // Publish — claim + supporting source in one transaction (deferred publish gate).
    const claimId = crypto.randomUUID();
    const client = await p.connect();
    try {
      await client.query("begin");
      await client.query(
        `insert into claims
           (id, statement, title, life_stage, market, topic_domain, evidence_level, confidence_note,
            status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at)
         values ($1,$2,$3,$4,$5,$6,$7,$8,'published',$9,current_date,true,$10,1,$11,now())`,
        [claimId, c.statement, c.title || null, c.life_stage, c.market, c.topic_domain, c.evidence_level,
         `Ingested from ${publisher} via console${input.actor ? " by " + input.actor : ""}. ${e.reason || ""}`.slice(0, 400),
         input.actor ? `Console — ${input.actor}` : "Automated pipeline", conf,
         e.model || process.env.VERIFIER_MODEL || "claude-sonnet-5"]
      );
      await client.query(
        `insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded)
         values ($1,$2,'supports',$3,current_date,true) on conflict (claim_id, source_id) do nothing`,
        [claimId, sourceId, c.quote]
      );
      await client.query("commit");
    } catch (err: any) {
      await client.query("rollback").catch(() => {});
      client.release();
      totals.rejected++;
      results.push({ ...base, status: "rejected", reason: "Save failed", detail: String(err?.message || err).slice(0, 160) });
      continue;
    }
    client.release();
    totals.published++;

    const embedded = await embedClaim(claimId, c.statement, { life_stage: c.life_stage, market: c.market, evidence_level: c.evidence_level });
    if (embedded) totals.embedded++;
    results.push({ ...base, status: "published", claimId, entailment: conf, embedded });
  }

  return { ok: true, publisher, url, market, sourceChars: text.length, totals, candidates: results };
}
