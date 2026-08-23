import { NextRequest, NextResponse } from "next/server";
import { verifyApiKey, keyFromRequest, CORS } from "@/lib/apikeys";
import { q } from "@/lib/db";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export async function OPTIONS() {
  return new NextResponse(null, { status: 204, headers: CORS });
}

// GET /api/v1/claims?market=US&stage=pregnancy_t1&topic=nutritional&evidence=strong_evidence&limit=50
export async function GET(req: NextRequest) {
  const key = await verifyApiKey(keyFromRequest(req));
  if (!key) return NextResponse.json({ error: "Invalid or missing API key." }, { status: 401, headers: CORS });

  const sp = req.nextUrl.searchParams;
  const market = sp.get("market");
  const stage = sp.get("stage");
  const topic = sp.get("topic");
  const evidence = sp.get("evidence");
  const limit = Math.min(Math.max(Number(sp.get("limit")) || 50, 1), 200);

  try {
    const rows = await q<any>(
      `select c.id, c.statement, c.title, c.market::text as market, c.life_stage::text as life_stage,
              c.topic_domain::text as topic, c.evidence_level::text as evidence_level,
              round(c.entailment_confidence::numeric, 2) as entailment,
              coalesce(json_agg(json_build_object('publisher', s.publisher, 'url', s.url, 'quote', cs.excerpt))
                       filter (where s.id is not null), '[]') as sources
       from claims c
       left join claim_sources cs on cs.claim_id = c.id
       left join sources s on s.id = cs.source_id
       where c.status = 'published' and not coalesce(c.needs_review, false)
         and ($1::text is null or c.market::text = $1)
         and ($2::text is null or c.life_stage::text = $2)
         and ($3::text is null or c.topic_domain::text = $3)
         and ($4::text is null or c.evidence_level::text = $4)
       group by c.id
       order by c.market, c.life_stage
       limit $5`,
      [market, stage, topic, evidence, limit]
    );
    return NextResponse.json(
      { object: "list", count: rows.length, disclaimer: "Evidence-strength curation, not medical advice.", data: rows },
      { headers: CORS }
    );
  } catch (e: any) {
    return NextResponse.json({ error: String(e?.message || e).slice(0, 160) }, { status: 500, headers: CORS });
  }
}
