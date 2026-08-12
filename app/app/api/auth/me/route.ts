import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/admin";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

// Lightweight "am I logged in?" check for the nav. The site is public; this only
// decides whether to show "Log in / Sign up" or "Sign out" (and the Admin link).
export async function GET(req: NextRequest) {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  return NextResponse.json({ authed: !!email, email, admin: isAdmin(email) });
}
