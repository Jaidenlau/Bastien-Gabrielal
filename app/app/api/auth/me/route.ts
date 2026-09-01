import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { getRole } from "@/lib/roles";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

// Lightweight "am I logged in?" check for the nav. The site is public; this
// decides whether to show "Log in / Sign up" or "Sign out", and whether to
// reveal the admin-only nav groups (business + console).
export async function GET(req: NextRequest) {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  const role = await getRole(email);
  return NextResponse.json({ authed: !!email, email, role, admin: role === "admin" });
}
