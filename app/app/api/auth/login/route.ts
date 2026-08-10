import { NextRequest, NextResponse } from "next/server";
import { q } from "@/lib/db";
import { verifyPassword, makeSession, SESSION_COOKIE } from "@/lib/auth";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export async function POST(req: NextRequest) {
  const { email, password } = (await req.json().catch(() => ({}))) as { email?: string; password?: string };
  if (!email || !password) {
    return NextResponse.json({ error: "Enter your email and password." }, { status: 400 });
  }
  try {
    const rows = await q<{ pass_hash: string }>(`select pass_hash from users where lower(email) = lower($1)`, [email]);
    if (!rows.length || !verifyPassword(password, rows[0].pass_hash)) {
      return NextResponse.json({ error: "Wrong email or password." }, { status: 401 });
    }
  } catch {
    return NextResponse.json({ error: "Sign-in isn't available right now. Please try again." }, { status: 500 });
  }
  const res = NextResponse.json({ ok: true });
  res.cookies.set(SESSION_COOKIE, makeSession(email), {
    httpOnly: true, path: "/", sameSite: "lax", secure: true, maxAge: 60 * 60 * 24 * 30,
  });
  return res;
}
