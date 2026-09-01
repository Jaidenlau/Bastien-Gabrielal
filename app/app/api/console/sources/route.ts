import { NextRequest, NextResponse } from "next/server";
import crypto from "node:crypto";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import { pool } from "@/lib/db";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const VALID_MARKETS = new Set(["US", "EU", "CN", "AU"]);
const VALID_SOURCE_TYPES = new Set([
  "clinical_guideline", "peer_reviewed", "public_health_body", "professional_org", "textbook", "news",
]);

function guard(req: NextRequest): string | null {
  return readSession(req.cookies.get(SESSION_COOKIE)?.value);
}

// Add a trusted source to the registry.
export async function POST(req: NextRequest) {
  const email = guard(req);
  if (!(await isAdmin(email))) return NextResponse.json({ ok: false, error: "Please log in." }, { status: 401 });
  const b = await req.json().catch(() => ({}));
  const publisher = String(b.publisher || "").trim();
  const url = String(b.url || "").trim();
  const sourceType = VALID_SOURCE_TYPES.has(b.source_type) ? b.source_type : "public_health_body";
  const markets = Array.isArray(b.markets) ? b.markets.filter((m: string) => VALID_MARKETS.has(m)) : [];
  const tier = [1, 2, 3, 4].includes(Number(b.credibility_tier)) ? Number(b.credibility_tier) : 2;
  if (!publisher) return NextResponse.json({ ok: false, error: "Publisher is required." }, { status: 400 });
  if (!markets.length) return NextResponse.json({ ok: false, error: "Pick at least one market." }, { status: 400 });
  try {
    // Reuse an existing row for the same URL rather than duplicating.
    if (url) {
      const ex = await pool().query(`select id from sources where url = $1 limit 1`, [url]);
      if (ex.rows.length) {
        await pool().query(`update sources set publisher=$2, source_type=$3, markets=$4, credibility_tier=$5, enabled=true where id=$1`,
          [ex.rows[0].id, publisher, sourceType, `{${markets.join(",")}}`, tier]);
        return NextResponse.json({ ok: true, id: ex.rows[0].id, updated: true });
      }
    }
    const id = crypto.randomUUID();
    await pool().query(
      `insert into sources (id, title, publisher, url, source_type, markets, credibility_tier, enabled, notes)
       values ($1,$2,$3,$4,$5,$6,$7,true,$8)`,
      [id, publisher, publisher, url || null, sourceType, `{${markets.join(",")}}`, tier, "Added via the registry."]
    );
    return NextResponse.json({ ok: true, id });
  } catch (e: any) {
    return NextResponse.json({ ok: false, error: String(e?.message || e).slice(0, 160) }, { status: 500 });
  }
}

// Update tier / enabled on an existing source.
export async function PATCH(req: NextRequest) {
  const email = guard(req);
  if (!(await isAdmin(email))) return NextResponse.json({ ok: false, error: "Please log in." }, { status: 401 });
  const b = await req.json().catch(() => ({}));
  const id = String(b.id || "");
  if (!id) return NextResponse.json({ ok: false, error: "Missing id." }, { status: 400 });
  const sets: string[] = [];
  const vals: any[] = [id];
  if (b.credibility_tier != null && [1, 2, 3, 4].includes(Number(b.credibility_tier))) {
    vals.push(Number(b.credibility_tier)); sets.push(`credibility_tier = $${vals.length}`);
  }
  if (typeof b.enabled === "boolean") {
    vals.push(b.enabled); sets.push(`enabled = $${vals.length}`);
  }
  if (!sets.length) return NextResponse.json({ ok: false, error: "Nothing to update." }, { status: 400 });
  try {
    await pool().query(`update sources set ${sets.join(", ")} where id = $1`, vals);
    return NextResponse.json({ ok: true });
  } catch (e: any) {
    return NextResponse.json({ ok: false, error: String(e?.message || e).slice(0, 160) }, { status: 500 });
  }
}
