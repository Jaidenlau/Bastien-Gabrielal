import { NextResponse } from "next/server";

// TEMPORARY diagnostic. Reports whether the deployment actually received
// SITE_PASSWORD / AUTH_SECRET — never their values. Delete this route once
// login is confirmed working.
export const dynamic = "force-dynamic";

export async function GET() {
  const raw = process.env.SITE_PASSWORD;
  const secret = process.env.AUTH_SECRET;
  return NextResponse.json({
    site_password_configured: typeof raw === "string" && raw.trim().length > 0,
    site_password_length: typeof raw === "string" ? raw.trim().length : 0,
    site_password_had_surrounding_whitespace:
      typeof raw === "string" && raw !== raw.trim(),
    auth_secret_configured: typeof secret === "string" && secret.length > 0,
    node_env: process.env.NODE_ENV ?? null,
  });
}
