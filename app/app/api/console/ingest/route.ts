import { NextRequest, NextResponse } from "next/server";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import { ingestSource } from "@/lib/console_ingest";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export const maxDuration = 300; // the pipeline makes several LLM calls per source

export async function POST(req: NextRequest) {
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  if (!(await isAdmin(email))) {
    return NextResponse.json({ ok: false, error: "Please log in to use the ingest console." }, { status: 401 });
  }
  const body = await req.json().catch(() => ({}));
  const { url, publisher, market, sourceType, text, maxClaims } = body as Record<string, any>;
  const result = await ingestSource({ url, publisher, market, sourceType, text, maxClaims, actor: email });
  return NextResponse.json(result);
}
