import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { saveNote } from "@/lib/data";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

// POST { claimId, body } -> upserts the note (empty body deletes it). Returns { body }.
export async function POST(req: NextRequest) {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  if (!email) return NextResponse.json({ error: "Log in to add notes." }, { status: 401 });
  const { claimId, body } = (await req.json().catch(() => ({}))) as { claimId?: string; body?: string };
  if (!claimId) return NextResponse.json({ error: "claimId required" }, { status: 400 });
  const saved = await saveNote(email, claimId, body || "");
  return NextResponse.json({ body: saved });
}
