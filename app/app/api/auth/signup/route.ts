import { NextRequest, NextResponse } from "next/server";
import crypto from "crypto";
import { q } from "@/lib/db";
import { hashPassword, makeSession, SESSION_COOKIE } from "@/lib/auth";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export async function POST(req: NextRequest) {
  const { email, password } = (await req.json().catch(() => ({}))) as { email?: string; password?: string };
  if (!email || !password || password.length < 6) {
    return NextResponse.json({ error: "Enter an email and a password of at least 6 characters." }, { status: 400 });
  }
  try {
    const existing = await q(`select 1 from users where lower(email) = lower($1)`, [email]);
    if (existing.length) {
      return NextResponse.json({ error: "That email is already registered — try signing in." }, { status: 409 });
    }
    // New public sign-ups are viewers by default; admins are seeded in migrations.
    await q(`insert into users (id, email, pass_hash, role) values ($1, $2, $3, 'viewer')`, [
      crypto.randomUUID(),
      email.toLowerCase(),
      hashPassword(password),
    ]);
  } catch {
    return NextResponse.json({ error: "Sign-up isn't available right now. Please try again." }, { status: 500 });
  }
  const res = NextResponse.json({ ok: true });
  res.cookies.set(SESSION_COOKIE, makeSession(email), {
    httpOnly: true, path: "/", sameSite: "lax", secure: true, maxAge: 60 * 60 * 24 * 30,
  });
  return res;
}
