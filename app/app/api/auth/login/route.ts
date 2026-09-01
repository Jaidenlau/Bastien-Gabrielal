import { NextRequest, NextResponse } from "next/server";
import { q } from "@/lib/db";
import { verifyPassword, makeSession, SESSION_COOKIE } from "@/lib/auth";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

// Accepts either a username or an email in `identifier` (falls back to `email`
// for older clients). The session is always keyed by the account's email.
export async function POST(req: NextRequest) {
  const body = (await req.json().catch(() => ({}))) as { identifier?: string; email?: string; password?: string };
  const identifier = (body.identifier || body.email || "").trim();
  const password = body.password || "";
  if (!identifier || !password) {
    return NextResponse.json({ error: "Enter your username or email, and your password." }, { status: 400 });
  }
  let account: { email: string; pass_hash: string } | undefined;
  try {
    const rows = await q<{ email: string; pass_hash: string }>(
      `select email, pass_hash from users where lower(email) = lower($1) or lower(username) = lower($1) limit 1`,
      [identifier],
    );
    account = rows[0];
    if (!account || !verifyPassword(password, account.pass_hash)) {
      return NextResponse.json({ error: "Wrong username/email or password." }, { status: 401 });
    }
  } catch {
    return NextResponse.json({ error: "Sign-in isn't available right now. Please try again." }, { status: 500 });
  }
  const res = NextResponse.json({ ok: true });
  res.cookies.set(SESSION_COOKIE, makeSession(account.email), {
    httpOnly: true, path: "/", sameSite: "lax", secure: true, maxAge: 60 * 60 * 24 * 30,
  });
  return res;
}
