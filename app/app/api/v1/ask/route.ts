import { NextRequest, NextResponse } from "next/server";
import { verifyApiKey, keyFromRequest, CORS } from "@/lib/apikeys";
import { answer } from "@/lib/rag";
import type { Market } from "@/lib/types";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export const maxDuration = 60;

export async function OPTIONS() {
  return new NextResponse(null, { status: 204, headers: CORS });
}

// POST /api/v1/ask  { "query": "...", "markets": ["US","EU"] }
export async function POST(req: NextRequest) {
  const key = await verifyApiKey(keyFromRequest(req));
  if (!key) return NextResponse.json({ error: "Invalid or missing API key." }, { status: 401, headers: CORS });

  const body = await req.json().catch(() => ({}));
  const query = typeof body.query === "string" ? body.query.trim() : "";
  if (!query) return NextResponse.json({ error: "Missing query." }, { status: 400, headers: CORS });
  const markets = Array.isArray(body.markets) ? (body.markets as Market[]) : [];

  try {
    const result = await answer(query, markets);
    return NextResponse.json(
      {
        answer: result.answer,
        grounded: result.grounded,
        disclaimer: result.disclaimer,
        sources: (result.sources || []).map((s: any) => ({
          id: s.id, market: s.market, evidence_level: s.evidence_level,
          publishers: (s.sources || []).map((x: any) => x.publisher),
        })),
      },
      { headers: CORS }
    );
  } catch (e: any) {
    return NextResponse.json({ error: String(e?.message || e).slice(0, 160) }, { status: 500, headers: CORS });
  }
}
