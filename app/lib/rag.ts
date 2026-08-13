import { q } from "./db";
import type { Claim, Market } from "./types";

const DISCLAIMER =
  "This is evidence-strength curation, not medical advice. Always verify with a qualified clinician.";

export interface Retrieved extends Claim {
  score?: number;
}

// --- Embedding (optional; never required, never OpenAI unless explicitly chosen)
// EMBEDDING_PROVIDER defaults to "none" → keyword search. Set to "openai" only if
// you deliberately want to use an OpenAI key. Returns null → callers fall back to
// keyword retrieval, so the app always works with just Claude/Kimi keys.
async function embed(text: string): Promise<number[] | null> {
  const provider = (process.env.EMBEDDING_PROVIDER || "none").toLowerCase();
  if (provider !== "openai" || !process.env.OPENAI_API_KEY) return null;
  const { default: OpenAI } = await import("openai");
  const client = new OpenAI({ apiKey: process.env.OPENAI_API_KEY });
  const model = process.env.EMBEDDING_MODEL || "text-embedding-3-small";
  const r = await client.embeddings.create({ model, input: text });
  return r.data[0].embedding as number[];
}

function toVectorLiteral(v: number[]): string {
  return "[" + v.join(",") + "]";
}

// --- Topic / synonym expansion ----------------------------------------------
// The knowledge base tags every claim with a topic_domain, but a user's words
// rarely match a statement verbatim ("nutrition" appears in zero statements even
// though 17 nutritional claims exist). This map lets a concept word pull in the
// whole relevant topic, so retrieval works without an embedding model.
const TOPIC_KEYWORDS: Record<string, string[]> = {
  nutritional: ["nutrition", "nutritional", "diet", "dietary", "eat", "eating", "food", "foods", "meal", "vitamin", "vitamins", "supplement", "supplements", "prenatal vitamin", "folic", "folate", "iron", "calcium", "iodine", "vitamin d", "omega", "dha", "fish", "caffeine", "coffee", "alcohol", "protein", "fibre", "fiber", "hydration", "water", "breastfeeding", "breast milk", "formula", "weaning", "solids"],
  physical: ["recovery", "recover", "healing", "pelvic", "pelvic floor", "bleeding", "lochia", "pain", "exercise", "body", "weight", "c-section", "caesarean", "cesarean", "incision", "stitches", "perineum", "back pain", "swelling", "movements", "kicks"],
  emotional_mental: ["mood", "depression", "depressed", "anxiety", "anxious", "mental", "emotional", "baby blues", "postnatal depression", "postpartum depression", "stress", "sleep", "overwhelmed", "bonding", "wellbeing"],
  medical_clinical: ["screening", "screen", "test", "scan", "ultrasound", "vaccine", "vaccination", "immunisation", "warning", "warning signs", "symptom", "symptoms", "danger", "emergency", "gestational diabetes", "group b strep", "blood pressure", "preeclampsia", "pre-eclampsia", "infection", "fever", "checkup", "appointment"],
  hormonal: ["hormone", "hormones", "hormonal", "thyroid", "hcg", "estrogen", "oestrogen", "progesterone", "prolactin"],
  social_support: ["support", "confinement", "zuo yuezi", "family", "culture", "cultural", "care", "help", "community", "partner", "visitors", "tradition", "traditional"],
};

// Which topic_domains does this query touch? (substring match on the query text)
function expandTopics(query: string): string[] {
  const ql = " " + query.toLowerCase() + " ";
  const hits = new Set<string>();
  for (const [topic, words] of Object.entries(TOPIC_KEYWORDS)) {
    if (words.some((w) => ql.includes(w))) hits.add(topic);
  }
  return [...hits];
}

// --- Retrieval --------------------------------------------------------------
// Vector search when embeddings + OpenAI key exist; otherwise Postgres full-text
// search over title+statement, UNIONed with topic/synonym expansion so concept
// questions resolve even when the exact word never appears in a statement.
export async function retrieve(query: string, markets: Market[], k = 10): Promise<Retrieved[]> {
  const vec = await embed(query);
  const marketFilter = markets.length ? markets : null;

  if (vec) {
    try {
      const rows = await q<Retrieved>(
        `select c.id, c.statement, c.title, c.life_stage, c.market, c.topic_domain,
                c.evidence_level, c.confidence_note, c.status,
                1 - (e.embedding <=> $1::vector) as score
         from embeddings e
         join claims c on c.id = e.entity_id
         where e.entity_type = 'claim' and c.status = 'published'
           and ($2::market[] is null or c.market = any($2::market[]))
         order by e.embedding <=> $1::vector
         limit $3`,
        [toVectorLiteral(vec), marketFilter, k]
      );
      if (rows.length) return attachSources(rows);
    } catch { /* fall through to full-text */ }
  }

  // Full-text + topic expansion. websearch_to_tsquery drops stopwords for us, so
  // "should"/"take"/"what" no longer create noise matches. A claim qualifies if
  // its text matches the query OR it sits in a topic the query is about; results
  // are ranked text-match first, then by evidence strength, then text relevance.
  // The search index (search_tsv) may not exist on an un-migrated DB — if this
  // query throws for any reason, fall through to the plain fallback below rather
  // than failing the whole chat.
  const topics = expandTopics(query);
  try {
    const rows = await q<Retrieved>(
      `with tq as (select websearch_to_tsquery('english', $1) as query)
       select c.id, c.statement, c.title, c.life_stage, c.market, c.topic_domain,
              c.evidence_level, c.confidence_note, c.status,
              ts_rank(c.search_tsv, tq.query) as score,
              (c.search_tsv @@ tq.query) as text_hit
       from claims c, tq
       where c.status = 'published'
         and ($2::market[] is null or c.market = any($2::market[]))
         and (
           c.search_tsv @@ tq.query
           or ($3::text[] is not null and c.topic_domain::text = any($3::text[]))
         )
       order by
         (c.search_tsv @@ tq.query) desc,
         array_position(array['strong_evidence','traditional_practice','anecdotal']::text[], c.evidence_level::text),
         ts_rank(c.search_tsv, tq.query) desc,
         c.market
       limit $4`,
      [query, marketFilter, topics.length ? topics : null, k]
    );
    if (rows.length) return attachSources(rows);
  } catch { /* fall through to plain fallback */ }

  // Last resort: return the strongest-evidence claims so the assistant still has
  // grounded material even before the search index exists.
  try {
    const fallback = await q<Retrieved>(
      `select c.id, c.statement, c.title, c.life_stage, c.market, c.topic_domain,
              c.evidence_level, c.confidence_note, c.status
       from claims c
       where c.status = 'published'
         and ($1::market[] is null or c.market = any($1::market[]))
       order by array_position(array['strong_evidence','traditional_practice','anecdotal']::text[], c.evidence_level::text)
       limit $2`,
      [marketFilter, k]
    );
    return attachSources(fallback);
  } catch {
    return [];
  }
}

async function attachSources(claims: Retrieved[]): Promise<Retrieved[]> {
  if (!claims.length) return claims;
  const ids = claims.map((c) => c.id);
  const srcs = await q<any>(
    `select cs.claim_id, s.publisher, s.title, s.url, cs.relation, s.published_date
     from claim_sources cs join sources s on s.id = cs.source_id
     where cs.claim_id = any($1::uuid[])`,
    [ids]
  );
  const byClaim: Record<string, any[]> = {};
  for (const s of srcs) (byClaim[s.claim_id] ||= []).push(s);
  return claims.map((c) => ({ ...c, sources: byClaim[c.id] || [] }));
}

// A user-attached image, decoded from a data URL into the parts an LLM needs.
export interface InputImage {
  media_type: string; // e.g. "image/jpeg"
  data: string; // base64, no data-URL prefix
}

// Split a `data:image/…;base64,…` URL into its media type and raw base64.
// Returns null for anything that isn't a base64 image data URL.
export function parseDataUrl(url: string | null | undefined): InputImage | null {
  if (!url) return null;
  const m = /^data:(image\/[a-zA-Z0-9.+-]+);base64,([A-Za-z0-9+/=]+)$/.exec(url.trim());
  if (!m) return null;
  return { media_type: m[1], data: m[2] };
}

// --- Chat provider (Anthropic default; Kimi/Moonshot switchable) ------------
// Returns generated text, or null if no provider is configured / the call fails.
// An optional attached image is passed to vision-capable providers (Anthropic).
async function generateAnswer(system: string, user: string, image?: InputImage | null): Promise<string | null> {
  const provider = (process.env.CHAT_PROVIDER || "anthropic").toLowerCase();

  // Kimi (Moonshot) — OpenAI-compatible chat completions. Text only here; if an
  // image was attached we still answer from the passages and note we can't see it.
  if (provider === "kimi") {
    const key = process.env.KIMI_API_KEY || process.env.MOONSHOT_API_KEY;
    if (!key) return null;
    const base = process.env.KIMI_BASE_URL || "https://api.moonshot.ai/v1";
    const model = process.env.CHAT_MODEL || "kimi-k2-0711-preview";
    try {
      const res = await fetch(`${base}/chat/completions`, {
        method: "POST",
        headers: { "content-type": "application/json", Authorization: `Bearer ${key}` },
        body: JSON.stringify({
          model,
          max_tokens: 700,
          temperature: 0.3,
          messages: [
            { role: "system", content: system },
            { role: "user", content: user },
          ],
        }),
      });
      if (!res.ok) return null;
      const data = await res.json();
      return data.choices?.[0]?.message?.content ?? null;
    } catch {
      return null;
    }
  }

  // Anthropic (default; vision-capable).
  if (process.env.ANTHROPIC_API_KEY) {
    try {
      const { default: Anthropic } = await import("@anthropic-ai/sdk");
      const client = new Anthropic({ apiKey: process.env.ANTHROPIC_API_KEY });
      const model = process.env.CHAT_MODEL || "claude-sonnet-5";
      const content: any[] = [];
      if (image) {
        content.push({ type: "image", source: { type: "base64", media_type: image.media_type, data: image.data } });
      }
      content.push({ type: "text", text: user });
      const msg = await client.messages.create({
        model,
        max_tokens: 700,
        system,
        messages: [{ role: "user", content }],
      });
      return msg.content.map((b: any) => (b.type === "text" ? b.text : "")).join("");
    } catch {
      return null;
    }
  }

  return null;
}

// --- Answer generation ------------------------------------------------------
export interface ChatResult {
  answer: string;
  disclaimer: string;
  sources: Retrieved[];
  grounded: boolean;
}

export async function answer(query: string, markets: Market[], image?: InputImage | null): Promise<ChatResult> {
  // When only an image is sent, retrieval has no words to work with, so fall back
  // to the strongest-evidence entries; the model reads the image and connects it
  // to whatever verified material is relevant.
  const retrievalQuery = query.trim() || "pregnancy postpartum nutrition recovery";
  const retrieved = await retrieve(retrievalQuery, markets);

  if (!retrieved.length) {
    return {
      answer:
        "I don't have verified information on that in the knowledge base yet. As the base grows this will improve — for now I only answer from checked, sourced entries.",
      disclaimer: DISCLAIMER,
      sources: [],
      grounded: false,
    };
  }

  const context = retrieved
    .map(
      (c, i) =>
        `[${i + 1}] (market: ${c.market}, evidence: ${c.evidence_level}) ${c.statement}` +
        (c.sources?.length ? ` — source: ${c.sources.map((s) => s.publisher).join(", ")}` : "")
    )
    .join("\n");

  // Generate with the configured chat provider (Anthropic by default; Kimi/Moonshot
  // when CHAT_PROVIDER=kimi). Falls back to an extractive answer if no key/provider
  // is available, so the flow is always demoable.
  let system =
    "You answer strictly from the provided verified passages. Never use outside knowledge. " +
    "Cite passages as [n]. When markets differ, present each market's guidance separately and " +
    "state the evidence level (strong evidence / traditional practice / anecdotal). Never give " +
    "medical advice — describe what the evidence says. Be concise.";
  if (image) {
    system +=
      " The user has attached an image for context — typically a product label, ingredient list, " +
      "leaflet, or document. Read it carefully and use what it says to focus your answer, but ground " +
      "every health statement strictly in the verified passages above; do not treat text printed on a " +
      "product as verified evidence. If the image is a clinical or personal medical photograph (a wound, " +
      "rash, scan, or body part) or asks you to diagnose, do not interpret it — say it can't be assessed " +
      "here and to consult a qualified clinician.";
  }
  const user = `Question: ${query || "(no text — please read the attached image and tell me what the verified knowledge base says about it)"}\n\nVerified passages:\n${context}`;
  const generated = await generateAnswer(system, user, image);
  if (generated) {
    return { answer: generated, disclaimer: DISCLAIMER, sources: retrieved, grounded: true };
  }

  const extractive =
    "Based on the verified knowledge base:\n\n" +
    retrieved
      .map((c) => `• (${c.market}, ${c.evidence_level.replace("_", " ")}) ${c.statement}`)
      .join("\n");
  return { answer: extractive, disclaimer: DISCLAIMER, sources: retrieved, grounded: true };
}
