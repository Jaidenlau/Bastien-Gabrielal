import { NextRequest, NextResponse } from "next/server";
import { verifyApiKey, keyFromRequest, CORS } from "@/lib/apikeys";
import { retrieve } from "@/lib/rag";
import type { Market } from "@/lib/types";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export async function OPTIONS() {
  return new NextResponse(null, { status: 204, headers: CORS });
}

// GET /api/v1/search?q=folic%20acid&markets=US,EU&limit=10
export async function GET(req: NextRequest) {
  const key = await verifyApiKey(keyFromRequest(req));
  if (!key) return NextResponse.json({ error: "Invalid or missing API key." }, { status: 401, headers: CORS });

  const sp = req.nextUrl.searchParams;
  const query = (sp.get("q") || "").trim();
  if (!query) return NextResponse.json({ error: "Missing q." }, { status: 400, headers: CORS });
  const markets = (sp.get("markets") || "").split(",").map((s) => s.trim()).filter(Boolean) as Market[];
  const limit = Math.min(Math.max(Number(sp.get("limit")) || 10, 1), 50);

  try {
    const results = await retrieve(query, markets, limit);
    const data = results.map((c) => ({
      id: c.id, statement: c.statement, title: c.title, market: c.market, life_stage: c.life_stage,
      topic: c.topic_domain, evidence_level: c.evidence_level, score: (c as any).score ?? null,
      sources: (c.sources || []).map((s: any) => ({ publisher: s.publisher, url: s.url })),
    }));
    return NextResponse.json({ object: "list", query, count: data.length, data }, { headers: CORS });
  } catch (e: any) {
    return NextResponse.json({ error: String(e?.message || e).slice(0, 160) }, { status: 500, headers: CORS });
  }
}
