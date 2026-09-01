import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import { q } from "@/lib/db";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const MARKETS = new Set(["US", "EU", "CN", "AU"]);

function csvCell(v: any): string {
  if (v == null) return "";
  const s = Array.isArray(v) ? v.join("; ") : String(v);
  return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}
function toCsv(rows: any[]): string {
  if (!rows.length) return "";
  const cols = Object.keys(rows[0]);
  const head = cols.join(",");
  const body = rows.map((r) => cols.map((c) => csvCell(r[c])).join(",")).join("\n");
  return head + "\n" + body + "\n";
}

async function rowsFor(type: string, market: string | null): Promise<any[]> {
  const mf = market && MARKETS.has(market) ? market : null;
  if (type === "community") {
    return q(
      `select belief, summary, market::text as market, topic_domain::text as topic, life_stage::text as life_stage,
              verdict, evidence_note, array_to_string(platforms, '; ') as platforms, prevalence, observed_count, origin
       from community_signals where review_status='published'
         and ($1::text is null or market::text = $1) order by observed_count desc nulls last`,
      [mf]
    );
  }
  if (type === "sources") {
    return q(
      `select s.publisher, s.source_type::text as source_type, array_to_string(s.markets::text[], '; ') as markets,
              s.credibility_tier, s.enabled, s.url, s.retrieved_date::text as last_checked,
              count(cs.claim_id)::int as claim_count
       from sources s left join claim_sources cs on cs.source_id = s.id
       group by s.id order by count(cs.claim_id) desc`
    );
  }
  // default: claims
  return q(
    `select c.statement, c.title, c.market::text as market, c.life_stage::text as life_stage,
            c.topic_domain::text as topic, c.evidence_level::text as evidence_level,
            round(c.entailment_confidence::numeric, 2) as entailment, c.grounded,
            s.publisher as source, s.url as source_url, cs.excerpt as quote,
            c.review_date::text as reviewed, c.verified_at::text as verified
     from claims c
     left join claim_sources cs on cs.claim_id = c.id
     left join sources s on s.id = cs.source_id
     where c.status='published' and not coalesce(c.needs_review,false)
       and ($1::text is null or c.market::text = $1)
     order by c.market, c.life_stage`,
    [mf]
  );
}

export async function GET(req: NextRequest) {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  if (!(await isAdmin(email))) return NextResponse.json({ error: "Please log in." }, { status: 401 });

  const sp = req.nextUrl.searchParams;
  const type = ["claims", "community", "sources"].includes(sp.get("type") || "") ? sp.get("type")! : "claims";
  const format = sp.get("format") === "json" ? "json" : "csv";
  const market = sp.get("market");
  const stamp = new Date().toISOString().slice(0, 10);
  const scope = market && MARKETS.has(market) ? `-${market}` : "";
  const fname = `verified-${type}${scope}-${stamp}.${format}`;

  let rows: any[];
  try {
    rows = await rowsFor(type, market);
  } catch (e: any) {
    return NextResponse.json({ error: String(e?.message || e).slice(0, 160) }, { status: 500 });
  }

  const body = format === "json" ? JSON.stringify({ type, market: market || "all", generated: stamp, count: rows.length, rows }, null, 2) : toCsv(rows);
  return new NextResponse(body, {
    status: 200,
    headers: {
      "Content-Type": format === "json" ? "application/json; charset=utf-8" : "text/csv; charset=utf-8",
      "Content-Disposition": `attachment; filename="${fname}"`,
      "Cache-Control": "no-store",
    },
  });
}
