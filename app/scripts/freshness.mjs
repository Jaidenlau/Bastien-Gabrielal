// Freshness monitoring — keeps the knowledge base honest over time.
//
//   for each published claim:  re-fetch its source URL  →  is the page still
//   there?  is our verbatim quote still in it?  If not, flag the claim
//   `needs_review` (it drops out of the chatbot until a human re-confirms it).
//   Plus an aging rule: anything not checked in N months is flagged regardless.
//
// Run:  npm run freshness                 # full re-check (needs open network)
//       npm run freshness -- --aging-only  # just the aging rule (no network)
//       npm run freshness -- --months 6 --limit 50
//
// Meant to run on a schedule (cron / Railway scheduled job). Requires DATABASE_URL.

import pg from "pg";
import fs from "node:fs";
import path from "node:path";
import { groundQuote } from "../lib/grounding.mjs";
import { retrieveSourceText } from "../lib/verify.mjs";

try {
  const envPath = path.join(process.cwd(), ".env.local");
  if (fs.existsSync(envPath)) {
    for (const line of fs.readFileSync(envPath, "utf8").split("\n")) {
      const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);
      if (m && !process.env[m[1]]) process.env[m[1]] = m[2].replace(/^["']|["']$/g, "");
    }
  }
} catch {}

const args = process.argv.slice(2);
const argVal = (n) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : null; };
const AGING_ONLY = args.includes("--aging-only");
const MONTHS = argVal("--months") ? Number(argVal("--months")) : 12;
const LIMIT = argVal("--limit") ? Number(argVal("--limit")) : Infinity;

const url = process.env.DATABASE_URL;
if (!url) { console.error("[freshness] DATABASE_URL not set."); process.exit(1); }
function useSsl(u) { const o = process.env.DATABASE_SSL; if (o) return o.toLowerCase() === "true"; return !/localhost|127\.0\.0\.1|\.railway\.internal/.test(u); }
const pool = new pg.Pool({ connectionString: url, ssl: useSsl(url) ? { rejectUnauthorized: false } : false });

async function flag(id, reason) {
  await pool.query(`update claims set needs_review=true, stale_reason=$2, last_freshness_check=now() where id=$1`, [id, reason]);
}

(async () => {
  const t0 = Date.now();
  let aged = 0, dead = 0, missing = 0, checked = 0;
  try {
    // 1) Aging rule — pure SQL, no network.
    const ag = await pool.query(
      `update claims set needs_review=true, stale_reason=$1
       where status='published' and not needs_review
         and coalesce(verified_at, review_date::timestamptz, created_at) < now() - make_interval(months => $2)
       returning id`,
      [`Not re-checked in over ${MONTHS} months`, MONTHS]
    );
    aged = ag.rowCount;
    console.log(`[freshness] aging rule: flagged ${aged} claim(s) older than ${MONTHS} months`);

    if (!AGING_ONLY) {
      // 2) Live re-check — re-fetch each source and confirm the quote still grounds.
      const rows = await pool.query(
        `select c.id, s.url, cs.excerpt
         from claims c
         join claim_sources cs on cs.claim_id = c.id
         join sources s on s.id = cs.source_id
         where c.status='published' and not c.needs_review and s.url is not null
         order by c.last_freshness_check nulls first
         limit $1`,
        [Number.isFinite(LIMIT) ? LIMIT : 100000]
      );
      console.log(`[freshness] re-checking ${rows.rows.length} source-backed claim(s)…`);
      for (const r of rows.rows) {
        checked++;
        try {
          const res = await retrieveSourceText(r.url, { timeoutMs: 20000 });
          if (!res?.ok || !res.text) { await flag(r.id, "Source page unreachable"); dead++; continue; }
          if (r.excerpt && !groundQuote(res.text, r.excerpt).grounded) { await flag(r.id, "Source quote no longer found"); missing++; continue; }
          await pool.query(`update claims set last_freshness_check=now() where id=$1`, [r.id]);
        } catch {
          await flag(r.id, "Source check failed");
          dead++;
        }
      }
    }

    console.log(
      `\n[freshness] done in ${((Date.now() - t0) / 1000).toFixed(1)}s\n` +
      `  aging-flagged      : ${aged}\n` +
      (AGING_ONLY ? "" : `  re-checked         : ${checked}\n  source unreachable : ${dead}\n  quote missing      : ${missing}\n`) +
      `  → flagged claims are held out of the chatbot until re-confirmed in the review queue.`
    );
  } catch (e) {
    console.error("[freshness] error:", String(e?.message || e));
    process.exitCode = 1;
  } finally {
    await pool.end().catch(() => {});
  }
})();
