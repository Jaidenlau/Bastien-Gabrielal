import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE, consoleAllowed } from "@/lib/auth";
import { createApiKey, listApiKeys, revokeApiKey } from "@/lib/apikeys";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

function guard(req: NextRequest): string | null {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  return consoleAllowed(email) ? email : null;
}

export async function GET(req: NextRequest) {
  if (!guard(req)) return NextResponse.json({ error: "Please log in." }, { status: 401 });
  return NextResponse.json({ keys: await listApiKeys() });
}

export async function POST(req: NextRequest) {
  const email = guard(req);
  if (!email) return NextResponse.json({ error: "Please log in." }, { status: 401 });
  const b = await req.json().catch(() => ({}));
  const label = String(b.label || "").trim() || "Untitled key";
  const kind = b.kind === "embed" ? "embed" : "server";
  try {
    const { key, row } = await createApiKey(label, kind, email);
    return NextResponse.json({ ok: true, key, row });
  } catch (e: any) {
    return NextResponse.json({ ok: false, error: String(e?.message || e).slice(0, 160) }, { status: 500 });
  }
}

export async function DELETE(req: NextRequest) {
  if (!guard(req)) return NextResponse.json({ error: "Please log in." }, { status: 401 });
  const b = await req.json().catch(() => ({}));
  if (!b.id) return NextResponse.json({ ok: false, error: "Missing id." }, { status: 400 });
  try {
    await revokeApiKey(String(b.id));
    return NextResponse.json({ ok: true });
  } catch (e: any) {
    return NextResponse.json({ ok: false, error: String(e?.message || e).slice(0, 160) }, { status: 500 });
  }
}
