import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE, consoleAllowed } from "@/lib/auth";
import { embedStatus, embedBackfill } from "@/lib/embed_backfill";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export const maxDuration = 300;

function guard(req: NextRequest): boolean {
  return consoleAllowed(readSession(req.cookies.get(SESSION_COOKIE)?.value));
}

export async function GET(req: NextRequest) {
  if (!guard(req)) return NextResponse.json({ error: "Please log in." }, { status: 401 });
  return NextResponse.json(await embedStatus());
}

export async function POST(req: NextRequest) {
  if (!guard(req)) return NextResponse.json({ error: "Please log in." }, { status: 401 });
  return NextResponse.json(await embedBackfill());
}
