import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import { pool } from "@/lib/db";
import { getPendingCount } from "@/lib/data";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

// GET → the pending count (drives the nav badge and the tabs).
export async function GET(req: NextRequest) {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  if (!(await isAdmin(email))) return NextResponse.json({ count: 0 });
  return NextResponse.json({ count: await getPendingCount() });
}

// POST { kind, id, action } → approve or reject one item.
export async function POST(req: NextRequest) {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  if (!(await isAdmin(email))) return NextResponse.json({ ok: false, error: "Please log in." }, { status: 401 });
  const { kind, id, action } = (await req.json().catch(() => ({}))) as { kind?: string; id?: string; action?: string };
  if (!id || (action !== "approve" && action !== "reject")) {
    return NextResponse.json({ ok: false, error: "Bad request." }, { status: 400 });
  }
  const p = pool();
  try {
    if (kind === "community") {
      const status = action === "approve" ? "published" : "rejected";
      await p.query(`update community_signals set review_status = $2 where id = $1`, [id, status]);
      return NextResponse.json({ ok: true });
    }
    if (kind === "flagged") {
      // A published claim flagged for re-verification by the freshness job.
      if (action === "approve") {
        // Re-confirmed — clear the flag and stamp the check.
        await p.query(`update claims set needs_review=false, stale_reason=null, review_date=current_date, reviewer=$2, last_freshness_check=now() where id=$1`, [id, `Re-confirmed — ${email}`]);
      } else {
        // Pull it from the public base until it can be fixed.
        await p.query(`update claims set status='in_review' where id=$1`, [id]);
      }
      return NextResponse.json({ ok: true });
    }
    if (kind === "claim") {
      if (action === "approve") {
        try {
          await p.query(
            `update claims set status='published', reviewer=$2, review_date=current_date where id=$1 and status in ('draft','in_review')`,
            [id, `Review — ${email}`]
          );
        } catch (e: any) {
          // The publish gate (needs rating + ≥1 source) rejected it.
          return NextResponse.json({ ok: false, error: "Can't publish yet — it needs an evidence rating and at least one source." }, { status: 409 });
        }
      } else {
        // Reject a draft: remove it (only ever touches un-published drafts).
        await p.query(`delete from claims where id=$1 and status in ('draft','in_review')`, [id]);
      }
      return NextResponse.json({ ok: true });
    }
    return NextResponse.json({ ok: false, error: "Unknown item type." }, { status: 400 });
  } catch (e: any) {
    return NextResponse.json({ ok: false, error: String(e?.message || e).slice(0, 160) }, { status: 500 });
  }
}
