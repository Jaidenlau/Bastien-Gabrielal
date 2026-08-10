// Ingestion drafting step — turns a retrieved source page into candidate claims.
//
// The drafter (Anthropic by default) is told to COPY quotes verbatim from the
// supplied source text. It is never trusted: every returned quote is then run
// through the deterministic grounding gate against that same text, so any
// paraphrased or hallucinated quote is dropped before it can become a claim.
// This is what lets the pipeline scale content without lowering the accuracy bar.

const VALID_STAGES = new Set([
  "preconception", "pregnancy_t1", "pregnancy_t2", "pregnancy_t3",
  "postpartum_early", "postpartum_months_1_3", "postpartum_months_4_12",
]);
const VALID_TOPICS = new Set([
  "physical", "hormonal", "nutritional", "emotional_mental", "medical_clinical", "social_support",
]);
const VALID_EVIDENCE = new Set(["strong_evidence", "traditional_practice", "anecdotal"]);

// Ask the drafting model to extract claims + verbatim quotes from one source text.
// Returns an array of raw candidates (unverified) — grounding happens after.
export async function draftClaims(sourceText, meta, { apiKey, model, maxClaims = 6 } = {}) {
  apiKey = apiKey || process.env.ANTHROPIC_API_KEY;
  model = model || process.env.INGEST_MODEL || process.env.CHAT_MODEL || "claude-sonnet-5";
  if (!apiKey) return { candidates: [], error: "no ANTHROPIC_API_KEY" };

  // Keep the prompt within a sane budget — a slice of the page is plenty.
  const text = String(sourceText).slice(0, 12000);

  const sys =
    "You extract verifiable factual claims from a single authoritative health source. " +
    "STRICT RULES: (1) Use ONLY the SOURCE TEXT provided — never outside knowledge. " +
    "(2) For each claim, copy a QUOTE from the source CHARACTER-FOR-CHARACTER that supports it — " +
    "do NOT paraphrase, correct grammar, translate, or add words. If you cannot find an exact " +
    "supporting sentence, skip the claim. (3) Write the claim as a neutral, self-contained statement. " +
    "(4) Classify life_stage, topic_domain, evidence_level. " +
    `(5) Give each claim a SHORT title (max 6 words, no trailing period). ` +
    `Return ONLY compact JSON: {"claims":[{"title":"...","statement":"...","quote":"...","life_stage":"...","topic_domain":"...","evidence_level":"..."}]}. ` +
    `life_stage in [${[...VALID_STAGES].join(", ")}]. topic_domain in [${[...VALID_TOPICS].join(", ")}]. ` +
    `evidence_level in [strong_evidence, traditional_practice, anecdotal]. At most ${maxClaims} claims.`;

  const user =
    `SOURCE: ${meta.publisher} (${meta.market})\nURL: ${meta.url}\n` +
    (meta.life_stage_hint ? `LIKELY STAGE: ${meta.life_stage_hint}\n` : "") +
    `\nSOURCE TEXT:\n${text}`;

  try {
    const res = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: { "content-type": "application/json", "x-api-key": apiKey, "anthropic-version": "2023-06-01" },
      body: JSON.stringify({ model, max_tokens: 2000, system: sys, messages: [{ role: "user", content: user }] }),
    });
    if (!res.ok) return { candidates: [], error: `anthropic ${res.status}: ${await res.text()}` };
    const data = await res.json();
    const out = (data.content || []).map((b) => (b.type === "text" ? b.text : "")).join("");
    const json = JSON.parse(out.slice(out.indexOf("{"), out.lastIndexOf("}") + 1));
    const candidates = (json.claims || [])
      .filter((c) => c && c.statement && c.quote)
      .filter((c) => VALID_STAGES.has(c.life_stage) && VALID_TOPICS.has(c.topic_domain) && VALID_EVIDENCE.has(c.evidence_level))
      .map((c) => ({ ...c, market: meta.market }));
    return { candidates, error: null };
  } catch (e) {
    return { candidates: [], error: "draft error: " + String(e?.message || e) };
  }
}

export { VALID_STAGES, VALID_TOPICS, VALID_EVIDENCE };
