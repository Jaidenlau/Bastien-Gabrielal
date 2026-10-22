import { q } from "./db";
import type { Claim, Market } from "./types";
import { stageLabel } from "./types";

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
  // Never let an embeddings hiccup take down chat: if OpenAI errors or is
  // unreachable, return null so retrieval falls back to keyword search.
  try {
    const { default: OpenAI } = await import("openai");
    const client = new OpenAI({ apiKey: process.env.OPENAI_API_KEY });
    const model = process.env.EMBEDDING_MODEL || "text-embedding-3-small";
    const r = await client.embeddings.create({ model, input: text });
    return r.data[0].embedding as number[];
  } catch {
    return null;
  }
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
  const marketFilter = markets.length ? markets : null;
  const topics = expandTopics(query);
  const vec = await embed(query);

  // HYBRID retrieval. We run BOTH semantic (vector) and keyword (full-text)
  // search and merge them, rather than returning on the first that has rows.
  // This is deliberate: newly added claims have no embedding yet, so a pure
  // vector search cannot see them — merging with keyword search guarantees any
  // published claim is findable the moment it exists, embedding or not. Exact
  // keyword matches lead (highest precision), then semantic matches, then
  // topic-related matches.
  let vecRows: (Retrieved & { text_hit?: boolean })[] = [];
  if (vec) {
    try {
      vecRows = await q<Retrieved>(
        `select c.id, c.statement, c.title, c.life_stage, c.market, c.topic_domain,
                c.evidence_level, c.confidence_note, c.status,
                1 - (e.embedding <=> $1::vector) as score
         from embeddings e
         join claims c on c.id = e.entity_id
         where e.entity_type = 'claim' and c.status = 'published' and not coalesce(c.needs_review, false)
           and ($2::market[] is null or c.market = any($2::market[]))
         order by e.embedding <=> $1::vector
         limit $3`,
        [toVectorLiteral(vec), marketFilter, k]
      );
    } catch { /* vector unavailable — keyword search below still runs */ }
  }

  let ftRows: (Retrieved & { text_hit?: boolean })[] = [];
  // Build an OR keyword query instead of requiring every word (the default
  // websearch_to_tsquery ANDs terms, so "baby poop" missed a claim that says
  // "newborn ... stools"). We drop ultra-common question/domain words so the
  // query keys on the distinctive terms (poop, sex, pineapple, miscarriage),
  // then rank by how well each claim matches.
  // We drop only function words and the few domain words that appear in almost
  // every claim ("pregnant"/"pregnancy"), so matching keys on distinctive terms
  // (poop, sex, birth, pineapple, miscarriage). OR semantics + ts_rank then rank
  // claims by how many distinctive, rare query terms they contain.
  const STOP = new Set([
    "the","and","for","are","can","could","should","would","will","what","when","which","who","why","how",
    "does","did","doing","is","was","being","have","has","had","having","with","without","about","from",
    "your","you","yours","our","this","that","these","those","there","here","into","onto","over","under",
    "while","during","then","than","not","but","any","some","all","get","getting","got","give","giving",
    "make","making","take","taking","need","needs","want","still","just","like","also","out","off","too",
    "pregnant","pregnancy","pregnancies",
  ]);
  const kw = (query.toLowerCase().match(/[a-z0-9]{3,}/g) || []).filter((w) => !STOP.has(w));
  const orQ = kw.length ? kw.join(" | ") : "zzzznomatchzzzz";
  try {
    ftRows = await q<Retrieved & { text_hit?: boolean }>(
      `with tq as (select to_tsquery('english', $1) as query)
       select c.id, c.statement, c.title, c.life_stage, c.market, c.topic_domain,
              c.evidence_level, c.confidence_note, c.status,
              ts_rank(c.search_tsv, tq.query) as score,
              (c.search_tsv @@ tq.query) as text_hit
       from claims c, tq
       where c.status = 'published' and not coalesce(c.needs_review, false)
         and ($2::market[] is null or c.market = any($2::market[]))
         and (
           c.search_tsv @@ tq.query
           or ($3::text[] is not null and c.topic_domain::text = any($3::text[]))
         )
       order by
         (c.search_tsv @@ tq.query) desc,
         ts_rank(c.search_tsv, tq.query) desc,
         array_position(array['strong_evidence','traditional_practice','anecdotal']::text[], c.evidence_level::text),
         c.market
       limit $4`,
      [orQ, marketFilter, topics.length ? topics : null, k]
    );
  } catch { /* fall through to plain fallback */ }

  // Merge: exact keyword hits first, then semantic, then topic-only. Dedupe by id.
  const seen = new Set<string>();
  const merged: Retrieved[] = [];
  const add = (rows: (Retrieved & { text_hit?: boolean })[]) => {
    for (const r of rows) {
      if (!seen.has(r.id)) { seen.add(r.id); merged.push(r); }
    }
  };
  add(ftRows.filter((r) => r.text_hit));   // precise keyword matches (incl. brand-new claims)
  add(vecRows);                             // semantic matches
  add(ftRows);                              // remaining topic-related matches
  if (merged.length) return attachSources(merged.slice(0, Math.max(k, 10)));

  // Last resort: return the strongest-evidence claims so the assistant still has
  // grounded material even before the search index exists.
  try {
    const fallback = await q<Retrieved>(
      `select c.id, c.statement, c.title, c.life_stage, c.market, c.topic_domain,
              c.evidence_level, c.confidence_note, c.status
       from claims c
       where c.status = 'published' and not coalesce(c.needs_review, false)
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

// --- Competitor / market retrieval ------------------------------------------
// The verified-claims layer deliberately holds no brand/commercial info, so a
// question like "which brands help pregnant women?" would otherwise dead-end.
// This pulls from the competitor catalog we maintain so the assistant can answer
// brand/product/supplement questions with real market data.
export interface CompetitorHit {
  company: string; about: string | null; positioning: string | null; brand_url: string | null;
  markets: string[]; name: string; format: string | null; price: number | null; currency: string | null;
  benefit: string | null; nutrition: string | null; key_ingredients: string[];
}
const COMMERCIAL_RE = /\b(brand|brands|company|companies|competitor|competitors|product|products|supplement|supplements|buy|purchase|shop|sell|sells|selling|recommend|which.*(brand|product|supplement))\b/i;

export function isCommercialQuery(query: string): boolean {
  return COMMERCIAL_RE.test(query || "");
}

export async function retrieveCompetitors(query: string, markets: Market[], k = 8): Promise<CompetitorHit[]> {
  const marketFilter = markets.length ? markets : null;
  let rows: (CompetitorHit & { sort?: number })[] = [];
  try {
    rows = await q<CompetitorHit>(
      `select c.company, c.about, c.positioning, c.url as brand_url, c.markets::text[] as markets,
              p.name, p.format, p.price, p.currency, p.benefit, p.nutrition,
              coalesce(p.key_ingredients,'{}') as key_ingredients, p.sort
       from competitor_products p join competitors c on c.id = p.competitor_id
       where ($1::market[] is null or c.markets && $1::market[])`,
      [marketFilter]
    );
  } catch {
    return [];
  }
  if (!rows.length) return [];
  const words = (query.toLowerCase().match(/[a-z一-鿿]{3,}/g) || []);
  const scored = rows.map((r) => {
    const hay = `${r.company} ${r.about || ""} ${r.positioning || ""} ${r.name} ${r.benefit || ""} ${r.nutrition || ""} ${(r.key_ingredients || []).join(" ")}`.toLowerCase();
    let s = 0;
    for (const w of words) if (hay.includes(w)) s += 1;
    // A generic brand question ("which brands…") has few content words; give every
    // row a small floor so we still surface a spread of well-known brands.
    return { r, s: s + 0.1 };
  });
  // Highest-scoring first, but keep variety (at most 2 products per brand).
  const perBrand: Record<string, number> = {};
  const out: CompetitorHit[] = [];
  for (const { r } of scored.sort((a, b) => b.s - a.s)) {
    if ((perBrand[r.company] || 0) >= 2) continue;
    perBrand[r.company] = (perBrand[r.company] || 0) + 1;
    out.push(r);
    if (out.length >= k) break;
  }
  return out;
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

export async function answer(query: string, markets: Market[], image?: InputImage | null, opts?: { stage?: string }): Promise<ChatResult> {
  // When only an image is sent, retrieval has no words to work with, so fall back
  // to the strongest-evidence entries; the model reads the image and connects it
  // to whatever verified material is relevant. A stated stage biases retrieval
  // toward stage-relevant claims.
  const stageWords = opts?.stage ? " " + stageLabel(opts.stage) : "";
  const retrievalQuery = (query.trim() || "pregnancy postpartum nutrition recovery") + stageWords;
  const retrieved = await retrieve(retrievalQuery, markets);

  // Brand / product / supplement questions can't be answered from the verified
  // clinical claims (which hold no commercial info), so pull the competitor
  // catalog too when the question is commercial.
  const commercial = isCommercialQuery(query);
  const competitors = commercial ? await retrieveCompetitors(query, markets) : [];

  if (!retrieved.length && !competitors.length) {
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

  const cur: Record<string, string> = { USD: "$", EUR: "€", GBP: "£", AUD: "A$", CAD: "C$" };
  const competitorContext = competitors.length
    ? "\n\nCompetitor products (market research we maintain — real brands and offerings, NOT medical endorsements):\n" +
      competitors
        .map((p) => {
          const price = p.price != null ? `${cur[p.currency || "USD"] || "$"}${p.price}` : "price n/a";
          const ing = (p.key_ingredients || []).slice(0, 4).join(", ");
          return `• ${p.company} — ${p.name} (${p.format || "product"}, ${price}${p.markets?.length ? `, ${p.markets.join("/")}` : ""}): ${p.benefit || p.positioning || ""}${ing ? ` Key ingredients: ${ing}.` : ""}`;
        })
        .join("\n")
    : "";

  // Generate with the configured chat provider (Anthropic by default; Kimi/Moonshot
  // when CHAT_PROVIDER=kimi). Falls back to an extractive answer if no key/provider
  // is available, so the flow is always demoable.
  let system =
    "You answer health questions strictly from the provided verified passages. Never use outside " +
    "knowledge for health facts. Cite passages as [n]. When markets differ, present each market's " +
    "guidance separately and state the evidence level (strong evidence / traditional practice / " +
    "anecdotal). Never give medical advice — describe what the evidence says. Be concise.";
  if (competitors.length) {
    system +=
      " You are ALSO given a list of Competitor products from our own market research. When the user " +
      "asks which brands, companies, products or supplements exist or what they offer, you MAY name " +
      "these specific brands and describe their products, formats, prices and ingredients from that " +
      "list. Make clear these are competitor/market offerings we track for reference, not medical " +
      "endorsements, and keep any health guidance grounded in the verified passages. If the verified " +
      "passages are empty, still answer the brand/product question from the competitor list.";
  }
  if (opts?.stage) {
    system += ` The person says they are currently at this stage: ${stageLabel(opts.stage)}. When guidance differs by stage, prioritise what is relevant to that stage, but still answer the question asked.`;
  }
  if (image) {
    system +=
      " The user has attached an image for context — typically a product label, ingredient list, " +
      "leaflet, or document. Read it carefully and use what it says to focus your answer, but ground " +
      "every health statement strictly in the verified passages above; do not treat text printed on a " +
      "product as verified evidence. If the image is a clinical or personal medical photograph (a wound, " +
      "rash, scan, or body part) or asks you to diagnose, do not interpret it — say it can't be assessed " +
      "here and to consult a qualified clinician.";
  }
  const user = `Question: ${query || "(no text — please read the attached image and tell me what the verified knowledge base says about it)"}\n\nVerified passages:\n${context || "(none for this question)"}${competitorContext}`;
  const generated = await generateAnswer(system, user, image);
  if (generated) {
    return { answer: generated, disclaimer: DISCLAIMER, sources: retrieved, grounded: true };
  }

  const parts: string[] = [];
  if (retrieved.length) {
    parts.push(
      "Based on the verified knowledge base:\n" +
        retrieved.map((c) => `• (${c.market}, ${c.evidence_level.replace("_", " ")}) ${c.statement}`).join("\n")
    );
  }
  if (competitors.length) {
    parts.push(
      "Brands in this space we track (market reference, not endorsements):\n" +
        competitors.map((p) => `• ${p.company} — ${p.name}: ${p.benefit || p.positioning || ""}`).join("\n")
    );
  }
  const extractive = parts.join("\n\n");
  return { answer: extractive, disclaimer: DISCLAIMER, sources: retrieved, grounded: true };
}

// --- Community-voice mode ("what parents say", evidence-checked) -------------
// A separate answering path over the community_signals layer. It reports what
// people say on forums/social, but every theme is paired with its evidence
// check so belief is never mistaken for verified fact.
export interface CommunityHit {
  id: string;
  kind: "community";
  belief: string;
  summary: string | null;
  market: string | null;
  topic_domain: string | null;
  life_stage: string | null;
  platforms: string[];
  prevalence: string | null;
  verdict: string;
  evidence_note: string | null;
  linked_claim_id: string | null;
}

// The table is small and curated, so we fetch the market-scoped set and rank in
// JS: keyword overlap on belief/summary/evidence + topic-domain match. Handles
// English and CJK query words. Falls back to the most prevalent themes.
export async function retrieveCommunity(query: string, markets: Market[], k = 8): Promise<CommunityHit[]> {
  const marketFilter = markets.length ? markets : null;
  let rows: CommunityHit[] = [];
  try {
    rows = await q<CommunityHit>(
      `select id, 'community'::text as kind, belief, summary, market::text, topic_domain::text,
              life_stage::text, platforms, prevalence, verdict, evidence_note, linked_claim_id, sort
       from community_signals
       where ($1::market[] is null or market = any($1::market[]) or market is null)`,
      [marketFilter]
    );
  } catch {
    return [];
  }
  if (!rows.length) return [];

  const words = (query.toLowerCase().match(/[a-z一-鿿]{3,}/g) || []);
  const topics = new Set(expandTopics(query));
  const prevRank: Record<string, number> = { dominant: 0, common: 1, emerging: 2 };

  const scored = rows.map((r) => {
    const hay = `${r.belief || ""} ${r.summary || ""} ${r.evidence_note || ""}`.toLowerCase();
    let s = 0;
    for (const w of words) if (hay.includes(w)) s += 2;
    if (r.topic_domain && topics.has(r.topic_domain)) s += 3;
    return { r, s };
  });
  const hits = scored.filter((x) => x.s > 0).sort((a, b) => b.s - a.s).slice(0, k).map((x) => x.r);
  if (hits.length) return hits;

  // Nothing matched — return what's most talked about so the mode still answers.
  return rows
    .slice()
    .sort((a, b) => (prevRank[a.prevalence ?? "common"] ?? 1) - (prevRank[b.prevalence ?? "common"] ?? 1))
    .slice(0, k);
}

export async function answerCommunity(query: string, markets: Market[]): Promise<ChatResult> {
  const hits = await retrieveCommunity(query, markets);
  if (!hits.length) {
    return {
      answer:
        "I don't have community themes on that yet. This “what parents say” layer is still small and hand-curated — as it grows I'll be able to tell you what people are discussing on more topics.",
      disclaimer: DISCLAIMER,
      sources: [],
      grounded: false,
    };
  }
  const context = hits
    .map(
      (h, i) =>
        `[${i + 1}] (market: ${h.market ?? "all"}; seen on: ${h.platforms.join(", ")}; how common: ${h.prevalence ?? "—"}) ` +
        `People say: "${h.belief}". Evidence check — ${h.verdict}: ${h.evidence_note ?? "no verified entry yet"}`
    )
    .join("\n");

  const system =
    "You report WHAT PEOPLE SAY on parenting forums and social media, using ONLY the provided community themes. " +
    "These are NOT verified facts — they are beliefs, questions and experiences people share. For every theme " +
    "you mention you MUST also give its evidence check (supported / mixed / contradicted / not yet verified), so the " +
    "reader never mistakes belief for fact. Never state a community belief as if it were true on its own; lead with " +
    "“parents often say…” and follow with what the evidence shows. Cite themes as [n]. Be warm, concise, " +
    "and clear. This is not medical advice.";
  const user = `Question: ${query}\n\nCommunity themes:\n${context}`;
  const generated = await generateAnswer(system, user);
  if (generated) {
    return { answer: generated, disclaimer: DISCLAIMER, sources: hits as any, grounded: true };
  }
  const extractive =
    "What parents are saying (each with its evidence check):\n\n" +
    hits
      .map((h) => `• "${h.belief}" — seen on ${h.platforms.join(", ")}. Evidence check (${h.verdict}): ${h.evidence_note ?? "no verified entry yet"}`)
      .join("\n");
  return { answer: extractive, disclaimer: DISCLAIMER, sources: hits as any, grounded: true };
}
