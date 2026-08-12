import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { toggleSaved } from "@/lib/data";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

// POST { type, id } -> toggles a bookmark, returns { saved: boolean }.
export async function POST(req: NextRequest) {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  if (!email) return NextResponse.json({ error: "Log in to save items." }, { status: 401 });
  const { type, id } = (await req.json().catch(() => ({}))) as { type?: string; id?: string };
  if (!type || !id) return NextResponse.json({ error: "type and id required" }, { status: 400 });
  const saved = await toggleSaved(email, type, id);
  return NextResponse.json({ saved });
}
