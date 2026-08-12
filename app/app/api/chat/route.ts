import { NextRequest, NextResponse } from "next/server";
import { answer } from "@/lib/rag";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { saveChatTurn } from "@/lib/data";

export const runtime = "nodejs";

export async function POST(req: NextRequest) {
  const body = await req.json().catch(() => ({}));
  const { query, markets, sessionId } = body as { query?: string; markets?: Market[]; sessionId?: string | null };
  if (!query || typeof query !== "string") {
    return NextResponse.json({ error: "Missing query" }, { status: 400 });
  }
  const result = await answer(query, Array.isArray(markets) ? markets : []);

  // Persist the turn for logged-in users so their history survives.
  let savedSessionId: string | null = null;
  const email = readSession(req.cookies.get(SESSION_COOKIE)?.value);
  if (email) {
    savedSessionId = await saveChatTurn(email, sessionId ?? null, query, result.answer, result.sources);
  }
  return NextResponse.json({ ...result, sessionId: savedSessionId });
}

type Market = "US" | "EU" | "CN" | "AU";
