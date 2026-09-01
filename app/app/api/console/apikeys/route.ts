import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import { createApiKey, listApiKeys, revokeApiKey } from "@/lib/apikeys";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

async function guard(req: NextRequest): Promise<string | null> {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  return (await isAdmin(email)) ? email : null;
}

export async function GET(req: NextRequest) {
  if (!(await guard(req))) return NextResponse.json({ error: "Please log in." }, { status: 401 });
  return NextResponse.json({ keys: await listApiKeys() });
}

export async function POST(req: NextRequest) {
  const email = await guard(req);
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
  if (!(await guard(req))) return NextResponse.json({ error: "Please log in." }, { status: 401 });
  const b = await req.json().catch(() => ({}));
  if (!b.id) return NextResponse.json({ ok: false, error: "Missing id." }, { status: 400 });
  try {
    await revokeApiKey(String(b.id));
    return NextResponse.json({ ok: true });
  } catch (e: any) {
    return NextResponse.json({ ok: false, error: String(e?.message || e).slice(0, 160) }, { status: 500 });
  }
}
