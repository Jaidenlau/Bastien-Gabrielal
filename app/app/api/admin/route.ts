import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/admin";
import { addSourceQueue, removeSourceQueue, setClaimStatus, deleteReject } from "@/lib/data";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

// One admin endpoint; every action is gated by isAdmin.
export async function POST(req: NextRequest) {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  if (!isAdmin(email)) return NextResponse.json({ error: "Not authorized" }, { status: 403 });

  const body = await req.json().catch(() => ({}));
  const { action } = body as { action?: string };

  switch (action) {
    case "queue-add": {
      const { url, publisher, market, note } = body;
      if (!url) return NextResponse.json({ error: "url required" }, { status: 400 });
      const ok = await addSourceQueue(url, publisher || "", market || "", note || "", email!);
      return NextResponse.json({ ok });
    }
    case "queue-remove":
      return NextResponse.json({ ok: await removeSourceQueue(body.id) });
    case "claim-status":
      return NextResponse.json({ ok: await setClaimStatus(body.id, body.status) });
    case "reject-delete":
      return NextResponse.json({ ok: await deleteReject(body.id) });
    default:
      return NextResponse.json({ error: "unknown action" }, { status: 400 });
  }
}
