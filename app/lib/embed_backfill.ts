import { q, pool } from "./db";

// Semantic-search backfill, runnable from the browser so no terminal is needed.
// Embeds published claims that don't yet have an embedding, using OpenAI. Runs
// only where OpenAI is reachable (production); best-effort per claim.

export interface EmbedStatus { total: number; embedded: number; remaining: number; hasKey: boolean }

export async function embedStatus(): Promise<EmbedStatus> {
  try {
    const [r] = await q<{ total: string; embedded: string }>(
      `select
         (select count(*) from claims where status='published' and not coalesce(needs_review,false)) as total,
         (select count(distinct entity_id) from embeddings where entity_type='claim') as embedded`
    );
    const total = Number(r?.total || 0);
    const embedded = Number(r?.embedded || 0);
    const hasKey = (process.env.EMBEDDING_PROVIDER || "").toLowerCase() === "openai" && !!process.env.OPENAI_API_KEY;
    return { total, embedded, remaining: Math.max(0, total - embedded), hasKey };
  } catch {
    return { total: 0, embedded: 0, remaining: 0, hasKey: false };
  }
}

export interface EmbedResult { ok: boolean; error?: string; embedded: number; failed: number; remaining: number }

export async function embedBackfill(max = 250): Promise<EmbedResult> {
  const provider = (process.env.EMBEDDING_PROVIDER || "none").toLowerCase();
  if (provider !== "openai" || !process.env.OPENAI_API_KEY) {
    return { ok: false, error: "Set OPENAI_API_KEY and EMBEDDING_PROVIDER=openai in your environment first.", embedded: 0, failed: 0, remaining: 0 };
  }
  let rows: any[] = [];
  try {
    rows = await q<any>(
      `select c.id, c.statement, c.market::text as market, c.life_stage::text as life_stage, c.evidence_level::text as evidence_level
       from claims c
       where c.status='published' and not coalesce(c.needs_review,false)
         and not exists (select 1 from embeddings e where e.entity_type='claim' and e.entity_id = c.id)
       limit $1`,
      [max]
    );
  } catch (e: any) {
    return { ok: false, error: String(e?.message || e).slice(0, 160), embedded: 0, failed: 0, remaining: 0 };
  }

  let embedded = 0, failed = 0;
  for (const c of rows) {
    try {
      const res = await fetch("https://api.openai.com/v1/embeddings", {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${process.env.OPENAI_API_KEY}` },
        body: JSON.stringify({ model: process.env.EMBEDDING_MODEL || "text-embedding-3-small", input: c.statement }),
      });
      if (!res.ok) { failed++; continue; }
      const d = await res.json();
      const emb = d.data?.[0]?.embedding;
      if (!Array.isArray(emb)) { failed++; continue; }
      await pool().query(
        `insert into embeddings (entity_type, entity_id, chunk_text, embedding, life_stage, market, evidence_level)
         values ('claim', $1, $2, $3::vector, $4::life_stage, $5::market, $6::evidence_level)`,
        [c.id, c.statement, "[" + emb.join(",") + "]", c.life_stage, c.market, c.evidence_level]
      );
      embedded++;
    } catch {
      failed++;
    }
  }
  const st = await embedStatus();
  return { ok: true, embedded, failed, remaining: st.remaining };
}
