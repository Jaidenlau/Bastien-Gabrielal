import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import { embedStatus, embedBackfill } from "@/lib/embed_backfill";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export const maxDuration = 300;

async function guard(req: NextRequest): Promise<boolean> {
  return isAdmin(readSession(req.cookies.get(SESSION_COOKIE)?.value));
}

export async function GET(req: NextRequest) {
  if (!(await guard(req))) return NextResponse.json({ error: "Please log in." }, { status: 401 });
  return NextResponse.json(await embedStatus());
}

export async function POST(req: NextRequest) {
  if (!(await guard(req))) return NextResponse.json({ error: "Please log in." }, { status: 401 });
  return NextResponse.json(await embedBackfill());
}
