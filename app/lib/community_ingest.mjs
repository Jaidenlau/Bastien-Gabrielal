// Community-voice ingestion engine — the LLM steps of the pipeline.
//
//   raw posts ──▶ [clusterAndSynthesize] ──▶ themes (paraphrased, de-identified,
//   tagged) ──▶ [evidenceCheck] ──▶ verdict + note + optional linked verified claim
//
// Everything here is text-in / structured-JSON-out. No real post is ever stored:
// the model is required to PARAPHRASE and DE-IDENTIFY. Grading is done ONLY against
// the verified claims we pass in, so a belief is never asserted as fact.

const VALID_STAGES = new Set([
  "preconception", "pregnancy_t1", "pregnancy_t2", "pregnancy_t3",
  "postpartum_early", "postpartum_months_1_3", "postpartum_months_4_12",
]);
const VALID_TOPICS = new Set([
  "physical", "hormonal", "nutritional", "emotional_mental", "medical_clinical", "social_support",
]);
const VALID_MARKETS = new Set(["US", "EU", "CN", "AU"]);
const VALID_PREVALENCE = new Set(["dominant", "common", "emerging"]);
const VALID_VERDICTS = new Set(["supported", "mixed", "contradicted", "unverified"]);

// Thin Anthropic Messages call that returns the concatenated text (or throws).
async function callClaude(apiKey, model, system, user, maxTokens = 4000) {
  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": apiKey, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({ model, max_tokens: maxTokens, system, messages: [{ role: "user", content: user }] }),
  });
  if (!res.ok) throw new Error(`anthropic ${res.status}: ${(await res.text()).slice(0, 300)}`);
  const data = await res.json();
  return (data.content || []).map((b) => (b.type === "text" ? b.text : "")).join("");
}

// Pull the first {...} JSON object out of a model response, tolerant of prose.
function extractJson(text) {
  const a = text.indexOf("{");
  const b = text.lastIndexOf("}");
  if (a < 0 || b < 0) throw new Error("no JSON in model output");
  return JSON.parse(text.slice(a, b + 1));
}

// STEP 2–3: cluster raw posts into recurring themes and, in the same pass,
// paraphrase + de-identify + tag each theme. One call keeps it cheap and coherent.
export async function clusterAndSynthesize(posts, { apiKey, model } = {}) {
  apiKey = apiKey || process.env.ANTHROPIC_API_KEY;
  model = model || process.env.INGEST_MODEL || process.env.CHAT_MODEL || "claude-sonnet-5";
  if (!apiKey) return { themes: [], error: "no ANTHROPIC_API_KEY" };
  if (!posts.length) return { themes: [], error: "no posts" };

  const numbered = posts
    .map((p, i) => `[${i}] (platform: ${p.platform || "unknown"}${p.market ? `, market: ${p.market}` : ""}) ${String(p.text).replace(/\s+/g, " ").slice(0, 500)}`)
    .join("\n");

  const system =
    "You analyse posts from parenting forums and social media and group them into recurring THEMES " +
    "(a shared belief, worry, or question). You are building a 'what parents say' layer for a verified " +
    "pregnancy & postpartum knowledge base. STRICT RULES: " +
    "(1) NEVER copy a post verbatim and NEVER include names, handles, or identifying detail — PARAPHRASE into a " +
    "neutral theme. (2) Merge posts that express the same underlying belief into ONE theme. Ignore one-off noise. " +
    "(3) For each theme write: belief (the belief/question in neutral words, first line), summary (one sentence on " +
    "what people are saying), example_paraphrase (a short, invented, de-identified paraphrase of the kind of thing " +
    "people say — NOT a real quote), market (US/EU/CN/AU, or null if it spans markets), topic_domain, life_stage " +
    "(or null), platforms (array, from the member posts), prevalence (dominant/common/emerging based on how many " +
    "posts and how universal it is), sentiment (2-4 words, e.g. 'anxious, guilty'), and member_indices (array of the " +
    "post numbers). " +
    `Return ONLY compact JSON: {"themes":[{"belief":"...","summary":"...","example_paraphrase":"...","market":"US|EU|CN|AU|null","topic_domain":"...","life_stage":"...|null","platforms":["..."],"prevalence":"dominant|common|emerging","sentiment":"...","member_indices":[0,1]}]}. ` +
    `topic_domain in [${[...VALID_TOPICS].join(", ")}]. life_stage in [${[...VALID_STAGES].join(", ")}] or null. ` +
    "Produce as many distinct themes as the data genuinely supports.";

  const user = `POSTS:\n${numbered}`;
  let out;
  try {
    // Generous budget: a full batch of themes with all fields can run long, and a
    // truncated response is unparseable JSON. Scale loosely with the input size.
    const maxTokens = Math.min(16000, 4000 + posts.length * 200);
    out = await callClaude(apiKey, model, system, user, maxTokens);
  } catch (e) {
    return { themes: [], error: String(e?.message || e) };
  }

  let json;
  try { json = extractJson(out); } catch (e) { return { themes: [], error: "parse: " + String(e?.message || e) }; }

  const themes = (json.themes || [])
    .filter((t) => t && t.belief && t.topic_domain)
    .map((t) => {
      const idx = Array.isArray(t.member_indices) ? t.member_indices.filter((n) => Number.isInteger(n) && posts[n]) : [];
      // Platforms: trust the model, but backfill from the actual member posts.
      const platforms = Array.isArray(t.platforms) && t.platforms.length
        ? [...new Set(t.platforms.map(String))]
        : [...new Set(idx.map((n) => posts[n].platform).filter(Boolean))];
      const market = VALID_MARKETS.has(t.market) ? t.market : null;
      const life_stage = VALID_STAGES.has(t.life_stage) ? t.life_stage : null;
      const prevalence = VALID_PREVALENCE.has(t.prevalence) ? t.prevalence : "emerging";
      return {
        belief: String(t.belief).trim(),
        summary: t.summary ? String(t.summary).trim() : null,
        example_paraphrase: t.example_paraphrase ? String(t.example_paraphrase).trim() : null,
        market,
        topic_domain: VALID_TOPICS.has(t.topic_domain) ? t.topic_domain : null,
        life_stage,
        platforms,
        prevalence,
        sentiment: t.sentiment ? String(t.sentiment).trim().slice(0, 60) : null,
        observed_count: Math.max(idx.length, 1),
      };
    })
    .filter((t) => t.topic_domain);

  return { themes, error: null };
}

// STEP 4: grade one theme against a shortlist of verified claims. The model may
// only link a claim id we handed it (or null), so it can never invent provenance.
export async function evidenceCheck(theme, candidateClaims, { apiKey, model } = {}) {
  apiKey = apiKey || process.env.ANTHROPIC_API_KEY;
  model = model || process.env.INGEST_MODEL || process.env.CHAT_MODEL || "claude-sonnet-5";
  if (!apiKey) return { verdict: "unverified", evidence_note: "No verified entry yet — flagged to check.", linked_claim_id: null };

  const validIds = new Set(candidateClaims.map((c) => c.id));
  const list = candidateClaims.length
    ? candidateClaims.map((c) => `- id:${c.id} (market:${c.market}, evidence:${c.evidence_level}) ${c.statement}`).join("\n")
    : "(none found)";

  const system =
    "You grade a COMMUNITY BELIEF against a shortlist of VERIFIED claims from a curated knowledge base. " +
    "You may use ONLY these claims as evidence — never outside knowledge. Choose a verdict: " +
    "'supported' (a claim backs the belief), 'contradicted' (a claim shows the belief is wrong), 'mixed' " +
    "(partly true / partly not), or 'unverified' (no provided claim settles it). Write a plain-English " +
    "evidence_note (one or two sentences) describing what the evidence says; if unverified, say there is no " +
    "verified entry yet and it is flagged to check. If (and only if) a specific claim is the basis, set " +
    "linked_claim_id to THAT claim's id; otherwise null. " +
    `Return ONLY JSON: {"verdict":"supported|mixed|contradicted|unverified","evidence_note":"...","linked_claim_id":"<id or null>"}.`;

  const user = `COMMUNITY BELIEF: "${theme.belief}"\nMarket: ${theme.market || "all"}\n\nVERIFIED CLAIMS AVAILABLE:\n${list}`;

  let out;
  try {
    out = await callClaude(apiKey, model, system, user, 600);
  } catch {
    return { verdict: "unverified", evidence_note: "No verified entry yet — flagged to check.", linked_claim_id: null };
  }
  let json;
  try { json = extractJson(out); } catch {
    return { verdict: "unverified", evidence_note: "No verified entry yet — flagged to check.", linked_claim_id: null };
  }
  const verdict = VALID_VERDICTS.has(json.verdict) ? json.verdict : "unverified";
  const linked = json.linked_claim_id && validIds.has(json.linked_claim_id) ? json.linked_claim_id : null;
  // Integrity guard: a non-unverified verdict must rest on a real linked claim.
  const finalVerdict = verdict !== "unverified" && !linked ? "unverified" : verdict;
  const note = json.evidence_note
    ? String(json.evidence_note).trim()
    : "No verified entry yet — flagged to check.";
  return { verdict: finalVerdict, evidence_note: note, linked_claim_id: linked };
}

export { VALID_STAGES, VALID_TOPICS, VALID_MARKETS, VALID_PREVALENCE, VALID_VERDICTS };
