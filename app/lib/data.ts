import { q } from "./db";
import type { Claim, Competitor, JourneyStage, Market } from "./types";

// --- Saved chat history (logged-in users) -----------------------------------
export interface ChatSessionSummary { id: string; title: string | null; updated_at: string }
export interface StoredMessage { role: string; content: string; sources: any[] | null }

// Persist one Q&A turn. Creates a session on first turn (title = the question).
// Best-effort: never throws into the chat flow.
export async function saveChatTurn(
  email: string, sessionId: string | null, userText: string, assistantText: string, sources: any
): Promise<string | null> {
  try {
    let sid = sessionId;
    if (!sid) {
      const title = userText.trim().slice(0, 80);
      const [row] = await q<{ id: string }>(
        `insert into chat_sessions (user_email, title) values ($1, $2) returning id`,
        [email.toLowerCase(), title]
      );
      sid = row.id;
    } else {
      // Ownership check + bump updated_at.
      const owned = await q(`update chat_sessions set updated_at = now() where id = $1 and user_email = $2 returning id`,
        [sid, email.toLowerCase()]);
      if (!owned.length) return null;
    }
    await q(
      `insert into chat_messages (session_id, role, content, sources) values
         ($1,'user',$2,null), ($1,'assistant',$3,$4::jsonb)`,
      [sid, userText, assistantText, sources ? JSON.stringify(sources) : null]
    );
    return sid;
  } catch {
    return null;
  }
}

export async function listChatSessions(email: string): Promise<ChatSessionSummary[]> {
  try {
    return await q<ChatSessionSummary>(
      `select id, title, updated_at from chat_sessions
       where user_email = $1 order by updated_at desc limit 50`,
      [email.toLowerCase()]
    );
  } catch { return []; }
}

export async function getChatSessionMessages(email: string, sessionId: string): Promise<StoredMessage[] | null> {
  try {
    const owned = await q(`select 1 from chat_sessions where id = $1 and user_email = $2`, [sessionId, email.toLowerCase()]);
    if (!owned.length) return null;
    return await q<StoredMessage>(
      `select role, content, sources from chat_messages where session_id = $1 order by created_at`,
      [sessionId]
    );
  } catch { return null; }
}

// --- Week-by-week: lean claims grouped by life stage ------------------------
export interface LiteClaim {
  id: string; title: string | null; statement: string; market: string;
  life_stage: string; topic_domain: string; evidence_level: string;
}
export async function getStageClaimsLite(): Promise<Record<string, LiteClaim[]>> {
  const out: Record<string, LiteClaim[]> = {};
  try {
    const rows = await q<LiteClaim>(
      `select id, title, statement, market::text, life_stage::text, topic_domain::text, evidence_level::text
       from claims where status='published'
       order by array_position(array['medical_clinical','physical','hormonal','nutritional','emotional_mental','social_support']::text[], topic_domain::text),
                array_position(array['strong_evidence','traditional_practice','anecdotal']::text[], evidence_level::text)`
    );
    for (const r of rows) (out[r.life_stage] ||= []).push(r);
  } catch { /* empty */ }
  return out;
}

// Verified warning-sign / emergency claims for the red-flag guide.
export async function getRedFlagClaims(): Promise<LiteClaim[]> {
  try {
    return await q<LiteClaim>(
      `select id, title, statement, market::text, life_stage::text, topic_domain::text, evidence_level::text
       from claims where status='published'
         and (
           statement ilike any(array['%warning sign%','%urgent%','%emergency%','%immediately%','%heavy bleeding%','%pre-eclampsia%','%preeclampsia%','%psychosis%','%contact%provider%','%seek%help%','%movements%'])
           or title ilike any(array['%warning%','%urgent%','%emergency%','%bleeding%','%pre-eclampsia%','%psychosis%'])
         )
       order by array_position(array['preconception','pregnancy_t1','pregnancy_t2','pregnancy_t3','postpartum_early','postpartum_months_1_3','postpartum_months_4_12']::text[], life_stage::text),
                market`
    );
  } catch { return []; }
}

// --- My Library: bookmarks + private notes ----------------------------------
const SAVE_TYPES = new Set(["claim", "competitor", "need"]);

// Toggle a bookmark; returns the new saved state.
export async function toggleSaved(email: string, type: string, id: string): Promise<boolean> {
  if (!SAVE_TYPES.has(type)) return false;
  try {
    const del = await q(
      `delete from saved_items where user_email=$1 and entity_type=$2 and entity_id=$3 returning id`,
      [email.toLowerCase(), type, id]
    );
    if (del.length) return false; // was saved -> now removed
    await q(
      `insert into saved_items (user_email, entity_type, entity_id) values ($1,$2,$3)
       on conflict (user_email, entity_type, entity_id) do nothing`,
      [email.toLowerCase(), type, id]
    );
    return true;
  } catch { return false; }
}

export async function isSaved(email: string, type: string, id: string): Promise<boolean> {
  try {
    const r = await q(`select 1 from saved_items where user_email=$1 and entity_type=$2 and entity_id=$3`,
      [email.toLowerCase(), type, id]);
    return r.length > 0;
  } catch { return false; }
}

export interface SavedGroup {
  claims: { id: string; title: string | null; statement: string; market: string; life_stage: string; evidence_level: string }[];
  competitors: { id: string; company: string; positioning: string | null }[];
  needs: { id: string; need_description: string; market: string; life_stage: string }[];
}
export async function listSaved(email: string): Promise<SavedGroup> {
  const empty: SavedGroup = { claims: [], competitors: [], needs: [] };
  try {
    const [claims, competitors, needs] = await Promise.all([
      q<any>(`select c.id, c.title, c.statement, c.market::text, c.life_stage::text, c.evidence_level::text
              from saved_items s join claims c on c.id = s.entity_id
              where s.user_email=$1 and s.entity_type='claim' order by s.created_at desc`, [email.toLowerCase()]),
      q<any>(`select c.id, c.company, c.positioning
              from saved_items s join competitors c on c.id = s.entity_id
              where s.user_email=$1 and s.entity_type='competitor' order by s.created_at desc`, [email.toLowerCase()]),
      q<any>(`select n.id, n.need_description, n.market::text, n.life_stage::text
              from saved_items s join needs n on n.id = s.entity_id
              where s.user_email=$1 and s.entity_type='need' order by s.created_at desc`, [email.toLowerCase()]),
    ]);
    return { claims, competitors, needs };
  } catch { return empty; }
}

export async function getNote(email: string, claimId: string): Promise<string | null> {
  try {
    const [r] = await q<{ body: string }>(`select body from claim_notes where user_email=$1 and claim_id=$2`,
      [email.toLowerCase(), claimId]);
    return r?.body ?? null;
  } catch { return null; }
}

// Upsert a note; empty body deletes it. Returns the saved body ("" if deleted).
export async function saveNote(email: string, claimId: string, body: string): Promise<string> {
  const trimmed = (body || "").trim();
  try {
    if (!trimmed) {
      await q(`delete from claim_notes where user_email=$1 and claim_id=$2`, [email.toLowerCase(), claimId]);
      return "";
    }
    await q(
      `insert into claim_notes (user_email, claim_id, body, updated_at) values ($1,$2,$3, now())
       on conflict (user_email, claim_id) do update set body=excluded.body, updated_at=now()`,
      [email.toLowerCase(), claimId, trimmed.slice(0, 2000)]
    );
    return trimmed.slice(0, 2000);
  } catch { return ""; }
}

export interface SavedNote { claim_id: string; title: string | null; statement: string; body: string; updated_at: string }
export async function listNotes(email: string): Promise<SavedNote[]> {
  try {
    return await q<SavedNote>(
      `select n.claim_id, c.title, c.statement, n.body, n.updated_at
       from claim_notes n join claims c on c.id = n.claim_id
       where n.user_email=$1 order by n.updated_at desc`,
      [email.toLowerCase()]
    );
  } catch { return []; }
}

export async function getStages(markets: Market[]): Promise<JourneyStage[]> {
  const filter = markets.length ? markets : null;
  return q<JourneyStage>(
    `select js.id, js.life_stage, js.market, js.title, js.overview, js.physical, js.emotional,
            (select count(*) from stage_claims sc where sc.journey_stage_id = js.id) as claim_count
     from journey_stages js
     where ($1::market[] is null or js.market = any($1::market[]))
     order by js.life_stage, js.market`,
    [filter]
  );
}

export interface NeedWithSolutions {
  id: string;
  need_description: string;
  gap_analysis: string | null;
  competitors: { id: string; company: string }[];
}

export async function getStage(
  id: string
): Promise<{ stage: JourneyStage; claims: Claim[]; needs: NeedWithSolutions[] } | null> {
  const [stage] = await q<JourneyStage>(`select * from journey_stages where id = $1`, [id]);
  if (!stage) return null;
  const claims = await getClaimsForStage(id);

  // Cross-linking: needs attached to this stage, and the competitors that address them.
  const needs = await q<NeedWithSolutions>(
    `select n.id, n.need_description, n.gap_analysis,
            coalesce(
              (select json_agg(json_build_object('id', c.id, 'company', c.company))
               from need_solutions ns join competitors c on c.id = ns.competitor_id
               where ns.need_id = n.id),
              '[]'::json
            ) as competitors
     from needs n
     join stage_needs sn on sn.need_id = n.id
     where sn.journey_stage_id = $1`,
    [id]
  );
  return { stage, claims, needs };
}

export async function getClaimsForStage(stageId: string): Promise<Claim[]> {
  const claims = await q<Claim>(
    `select c.* from claims c
     join stage_claims sc on sc.claim_id = c.id
     where sc.journey_stage_id = $1 and c.status = 'published'
     order by array_position(array['strong_evidence','traditional_practice','anecdotal']::text[], c.evidence_level::text)`,
    [stageId]
  );
  return attachSources(claims);
}

// Combined-first: published claims for the whole KB, or a single market drill-down.
// `market = null` returns every market (the default combined lens).
export async function getPublishedClaims(market: Market | null): Promise<Claim[]> {
  const rows = await q<Claim>(
    `select * from claims
     where status='published' and ($1::market is null or market = $1::market)
     order by life_stage, topic_domain,
              array_position(array['strong_evidence','traditional_practice','anecdotal']::text[], evidence_level::text),
              market`,
    [market]
  );
  return attachSources(rows);
}

// Claim ids that participate in a recorded cross-market conflict — used to flag
// divergence on a combined insight card.
export async function getConflictClaimIds(): Promise<Set<string>> {
  const rows = await q<{ id: string }>(
    `select claim_a as id from claim_relations where relation='conflicts'
     union
     select claim_b as id from claim_relations where relation='conflicts'`
  );
  return new Set(rows.map((r) => r.id));
}

// Per-stage rollup for the Journey map: how many verified insights sit at each
// life stage, across how many markets and topic domains.
export interface StageRollup {
  life_stage: string;
  count: number;
  markets: string[];
  domains: string[];
}
export async function getStageRollup(): Promise<Record<string, StageRollup>> {
  const rows = await q<{ life_stage: string; count: string; markets: string[]; domains: string[] }>(
    `select life_stage,
            count(*)::int as count,
            array_agg(distinct market::text) as markets,
            array_agg(distinct topic_domain::text) as domains
     from claims
     where status = 'published'
     group by life_stage`
  );
  const out: Record<string, StageRollup> = {};
  for (const r of rows) {
    out[r.life_stage] = {
      life_stage: r.life_stage,
      count: Number(r.count),
      markets: r.markets || [],
      domains: r.domains || [],
    };
  }
  return out;
}

// Rich per-stage payload for the interactive Journey map: counts, market coverage,
// evidence mix, and a few representative claims for the detail panel.
export interface JourneyStageData {
  life_stage: string;
  count: number;
  markets: string[];
  evidence: { strong_evidence: number; traditional_practice: number; anecdotal: number };
  domains: string[];
  topClaims: {
    id: string;
    title: string;
    statement: string;
    market: string;
    evidence_level: string;
    source: string | null;
  }[];
}

export async function getJourneyData(): Promise<Record<string, JourneyStageData>> {
  const claims = await getPublishedClaims(null);
  const out: Record<string, JourneyStageData> = {};
  for (const c of claims) {
    const s = (out[c.life_stage] ||= {
      life_stage: c.life_stage,
      count: 0,
      markets: [],
      evidence: { strong_evidence: 0, traditional_practice: 0, anecdotal: 0 },
      domains: [],
      topClaims: [],
    });
    s.count++;
    if (!s.markets.includes(c.market)) s.markets.push(c.market);
    if (!s.domains.includes(c.topic_domain)) s.domains.push(c.topic_domain);
    s.evidence[c.evidence_level as keyof typeof s.evidence]++;
  }
  // Attach up to 4 representative claims per stage, strongest evidence first.
  const rank: Record<string, number> = { strong_evidence: 0, traditional_practice: 1, anecdotal: 2 };
  const byStage: Record<string, typeof claims> = {};
  for (const c of claims) (byStage[c.life_stage] ||= []).push(c);
  for (const [stage, list] of Object.entries(byStage)) {
    list.sort((a, b) => (rank[a.evidence_level] ?? 9) - (rank[b.evidence_level] ?? 9));
    out[stage].topClaims = list.slice(0, 4).map((c) => ({
      id: c.id,
      title: c.title || c.statement,
      statement: c.statement,
      market: c.market,
      evidence_level: c.evidence_level,
      source: (c.sources?.[0]?.publisher || "").replace(/\s*\(.*?\)\s*/g, "").trim() || null,
    }));
  }
  return out;
}

// --- Needs / Opportunities (Section C) ---------------------------------------
export interface OpportunityNeed {
  id: string;
  life_stage: string;
  market: Market;
  topic_domain: string | null;
  need_description: string;
  existing_solutions: string | null;
  gap_analysis: string | null;
  gap_severity: string | null;
  opportunity_note: string | null;
  demand_note: string | null;
  competitors: { id: string; company: string }[];
}
export async function getNeeds(market: Market | null): Promise<OpportunityNeed[]> {
  try {
    return await q<OpportunityNeed>(
      `select n.id, n.life_stage, n.market, n.topic_domain, n.need_description,
              n.existing_solutions, n.gap_analysis, n.gap_severity, n.opportunity_note, n.demand_note,
              coalesce(
                json_agg(json_build_object('id', c.id, 'company', c.company))
                  filter (where c.id is not null),
                '[]'::json
              ) as competitors
       from needs n
       left join need_solutions ns on ns.need_id = n.id
       left join competitors c on c.id = ns.competitor_id
       where ($1::market is null or n.market = $1::market)
       group by n.id
       order by n.life_stage, n.gap_severity`,
      [market]
    );
  } catch {
    return [];
  }
}

// --- Myths (belief vs evidence) & data points (by the numbers) --------------
// Resilient: if the tables aren't loaded on the live DB yet, return [] rather
// than erroring, so the pages still render.
export interface Myth {
  id: string;
  life_stage: string | null;
  market: Market | null;
  topic_domain: string | null;
  myth: string;
  reality: string;
  evidence_note: string | null;
  source_publisher: string | null;
  source_url: string | null;
}
export async function getMyths(): Promise<Myth[]> {
  try {
    return await q<Myth>(
      `select id, life_stage, market, topic_domain, myth, reality, evidence_note,
              source_publisher, source_url
       from myths order by created_at`
    );
  } catch {
    return [];
  }
}

export interface DataPoint {
  id: string;
  label: string;
  value: string;
  market: Market | null;
  life_stage: string | null;
  source_publisher: string | null;
  source_url: string | null;
}
export async function getDataPoints(): Promise<DataPoint[]> {
  try {
    return await q<DataPoint>(
      `select id, label, value, market, life_stage, source_publisher, source_url
       from data_points order by sort, created_at`
    );
  } catch {
    return [];
  }
}

export async function getCounts(market: Market | null): Promise<Record<string, number>> {
  const rows = await q<{ evidence_level: string; n: string }>(
    `select evidence_level, count(*) as n from claims
     where status='published' and ($1::market is null or market = $1::market)
     group by evidence_level`,
    [market]
  );
  const out: Record<string, number> = { strong_evidence: 0, traditional_practice: 0, anecdotal: 0 };
  for (const r of rows) out[r.evidence_level] = Number(r.n);
  return out;
}

export async function getEvidenceCounts(markets: Market[]): Promise<Record<string, number>> {
  const filter = markets.length ? markets : null;
  const rows = await q<{ evidence_level: string; n: string }>(
    `select evidence_level, count(*) as n from claims
     where status='published' and ($1::market[] is null or market = any($1::market[]))
     group by evidence_level`,
    [filter]
  );
  const out: Record<string, number> = { strong_evidence: 0, traditional_practice: 0, anecdotal: 0 };
  for (const r of rows) out[r.evidence_level] = Number(r.n);
  return out;
}

// --- Section D: competitor depth --------------------------------------------
export interface Verdicts { supported: number; partial: number; unsupported: number; positioning: number }
export interface CompetitorSummary {
  id: string;
  company: string;
  markets: Market[];
  categories: string[];
  positioning: string | null;
  price_tier: string | null;
  verdicts: Verdicts;
  claim_count: number;
}
export async function getCompetitorsList(market: Market | null): Promise<CompetitorSummary[]> {
  const filter = market ? [market] : null;
  try {
    const rows = await q<any>(
      `select c.id, c.company, c.markets::text[] as markets, c.categories, c.positioning, c.price_tier,
              count(cc.id)::int as claim_count,
              count(*) filter (where cc.verdict='supported')::int   as v_supported,
              count(*) filter (where cc.verdict='partial')::int     as v_partial,
              count(*) filter (where cc.verdict='unsupported')::int as v_unsupported,
              count(*) filter (where cc.verdict='positioning')::int as v_positioning
       from competitors c
       left join competitor_claims cc on cc.competitor_id = c.id
       where ($1::market[] is null or c.markets && $1::market[])
       group by c.id
       order by c.company`,
      [filter]
    );
    return rows.map((r) => ({
      id: r.id, company: r.company, markets: r.markets as Market[], categories: r.categories || [],
      positioning: r.positioning, price_tier: r.price_tier, claim_count: r.claim_count,
      verdicts: {
        supported: r.v_supported, partial: r.v_partial,
        unsupported: r.v_unsupported, positioning: r.v_positioning,
      },
    }));
  } catch {
    return [];
  }
}

export interface CompetitorClaim { id: string; claim: string; verdict: string; assessment: string | null }
export interface CompetitorProduct {
  id: string; name: string; kind: string; format: string | null;
  price: number | null; currency: string | null; size: string | null;
  rating: number | null; review_count: number | null; popularity: string | null;
  nutrition: string | null; benefit: string | null;
  key_ingredients: string[]; contents: string[]; url: string | null;
}
export interface CompetitorDetail extends Competitor {
  branding_notes?: string | null;
  communication_notes?: string | null;
  price_tier: string | null;
  about: string | null;
  url: string | null;
  claims: CompetitorClaim[];
  products: CompetitorProduct[];
  needs: { id: string; need_description: string; life_stage: string; market: string }[];
}
export async function getCompetitorDetail(id: string): Promise<CompetitorDetail | null> {
 try {
  const [c] = await q<any>(
    `select id, company, markets::text[] as markets, categories, positioning, branding_notes,
            communication_notes, claims_made, evidence_check, price_tier, about, url
     from competitors where id = $1`,
    [id]
  );
  if (!c) return null;
  const products = await q<CompetitorProduct>(
    `select id, name, kind, format, price, currency, size, rating, review_count, popularity,
            nutrition, benefit, coalesce(key_ingredients,'{}') as key_ingredients,
            coalesce(contents,'{}') as contents, url
     from competitor_products where competitor_id = $1
     order by sort, name`,
    [id]
  ).catch(() => []);
  const claims = await q<CompetitorClaim>(
    `select id, claim, verdict, assessment from competitor_claims
     where competitor_id = $1
     order by array_position(array['unsupported','partial','positioning','supported']::text[], verdict)`,
    [id]
  ).catch(() => []);
  const needs = await q<any>(
    `select n.id, n.need_description, n.life_stage::text, n.market::text
     from need_solutions ns join needs n on n.id = ns.need_id where ns.competitor_id = $1`,
    [id]
  ).catch(() => []);
  return { ...c, products, claims, needs };
 } catch {
  return null;
 }
}

export async function getCompetitorStats(): Promise<{
  total: number; verdicts: Verdicts; density: Record<string, number>; tiers: Record<string, number>;
}> {
 try {
  const [tot] = await q<{ n: string }>(`select count(*) n from competitors`);
  const vv = await q<{ verdict: string; n: string }>(`select verdict, count(*) n from competitor_claims group by verdict`);
  const verdicts: Verdicts = { supported: 0, partial: 0, unsupported: 0, positioning: 0 };
  for (const r of vv) (verdicts as any)[r.verdict] = Number(r.n);
  const dens = await q<{ m: string; n: string }>(
    `select unnest(markets)::text as m, count(*) n from competitors group by 1`
  );
  const density: Record<string, number> = {};
  for (const r of dens) density[r.m] = Number(r.n);
  const tt = await q<{ price_tier: string; n: string }>(
    `select coalesce(price_tier,'—') price_tier, count(*) n from competitors group by 1`
  );
  const tiers: Record<string, number> = {};
  for (const r of tt) tiers[r.price_tier] = Number(r.n);
  return { total: Number(tot.n), verdicts, density, tiers };
 } catch {
  return { total: 0, verdicts: { supported: 0, partial: 0, unsupported: 0, positioning: 0 }, density: {}, tiers: {} };
 }
}

export async function getCompetitors(markets: Market[]): Promise<Competitor[]> {
  const filter = markets.length ? markets : null;
  // Cast the enum array to text[] so the pg driver returns a JS array
  // (custom enum arrays come back as a raw "{US,CN}" string otherwise).
  try {
    return await q<Competitor>(
      `select id, company, markets::text[] as markets, categories,
              positioning, branding_notes, communication_notes, claims_made, evidence_check
       from competitors
       where ($1::market[] is null or markets && $1::market[])
       order by company`,
      [filter]
    );
  } catch {
    return [];
  }
}

// Claims involved in an analytic cross-market conflict relation (AI-derived,
// between two independently-grounded claims — not fabricated source quotes).
export async function getConflicts(): Promise<Claim[]> {
  const claims = await q<Claim>(
    `select distinct c.* from claims c
     join (
       select claim_a as id from claim_relations where relation='conflicts'
       union
       select claim_b as id from claim_relations where relation='conflicts'
     ) r on r.id = c.id
     where c.status='published'
     order by c.market`
  );
  return attachSources(claims);
}

// All claims, any status, for the reviewer cockpit — ordered draft → pending → confirmed.
export async function getReviewClaims(): Promise<Claim[]> {
  const claims = await q<Claim>(
    `select * from claims
     order by array_position(array['published','in_review','draft']::text[], status::text),
              grounded desc, market, life_stage`
  );
  return attachSources(claims);
}

// The rejection ledger ("trash bin") — candidates the pipeline denied, with why.
export interface RejectedCandidate {
  id: string;
  statement: string | null;
  quote: string | null;
  market: string | null;
  life_stage: string | null;
  topic_domain: string | null;
  source_publisher: string | null;
  source_url: string | null;
  reason: string;
  reason_detail: string | null;
  entailment_confidence: number | null;
  created_at: string | null;
}
export async function getRejectedCandidates(): Promise<RejectedCandidate[]> {
  try {
    return await q<RejectedCandidate>(
      `select id, statement, quote, market::text, life_stage::text, topic_domain::text,
              source_publisher, source_url, reason, reason_detail, entailment_confidence, created_at
       from rejected_candidates
       order by array_position(
         array['failed_entailment','ungrounded_quote','duplicate','unretrievable_source']::text[], reason),
         created_at desc
       limit 500`
    );
  } catch {
    return [];
  }
}

// --- Community voice (forums & social, evidence-checked) --------------------
// A separate layer from claims: paraphrased community themes, each graded
// against the verified base. Never presented as fact. `linked_claim_id` is a
// soft link (no FK) resolved here to show the verified entry behind a verdict.
export interface CommunitySignal {
  id: string;
  belief: string;
  summary: string | null;
  market: Market | null;
  topic_domain: string | null;
  life_stage: string | null;
  platforms: string[];
  prevalence: string | null;
  sentiment: string | null;
  verdict: string; // supported | mixed | contradicted | unverified
  evidence_note: string | null;
  example_paraphrase: string | null;
  linked_claim_id: string | null;
  linked_claim_title: string | null;
  linked_claim_statement: string | null;
}

// Passing a market returns that market's themes PLUS cross-market ones (market
// is null), because a belief like "eating for two" isn't market-specific.
export async function getCommunitySignals(market: Market | null): Promise<CommunitySignal[]> {
  try {
    return await q<CommunitySignal>(
      `select cs.id, cs.belief, cs.summary, cs.market::text, cs.topic_domain::text,
              cs.life_stage::text, cs.platforms, cs.prevalence, cs.sentiment,
              cs.verdict, cs.evidence_note, cs.example_paraphrase, cs.linked_claim_id,
              c.title as linked_claim_title, c.statement as linked_claim_statement
       from community_signals cs
       left join claims c on c.id = cs.linked_claim_id and c.status = 'published'
       where cs.review_status = 'published'
         and ($1::market is null or cs.market = $1::market or cs.market is null)
       order by array_position(
         array['contradicted','mixed','supported','unverified']::text[], cs.verdict),
         cs.observed_count desc nulls last, cs.sort, cs.created_at`,
      [market]
    );
  } catch {
    return [];
  }
}

export interface CommunityStats { total: number; checked: number; flagged: number; platforms: number }
export async function getCommunityStats(): Promise<CommunityStats> {
  try {
    const [row] = await q<{ total: string; checked: string; flagged: string; platforms: string }>(
      `select count(*) as total,
              count(*) filter (where verdict <> 'unverified') as checked,
              count(*) filter (where verdict = 'unverified') as flagged,
              (select count(distinct p) from community_signals, unnest(platforms) as p where review_status='published') as platforms
       from community_signals where review_status = 'published'`
    );
    return {
      total: Number(row?.total || 0),
      checked: Number(row?.checked || 0),
      flagged: Number(row?.flagged || 0),
      platforms: Number(row?.platforms || 0),
    };
  } catch {
    return { total: 0, checked: 0, flagged: 0, platforms: 0 };
  }
}

// --- Community intelligence dashboard ---------------------------------------
// Aggregates the community_signals layer into the numbers the trends dashboard
// shows. Reads published themes for the public picture, plus governance counts
// (pending review, origin split) and the last pipeline run.
export interface IntelSignal {
  id: string; belief: string; market: string | null; topic_domain: string | null;
  verdict: string; observed_count: number | null; prevalence: string | null;
  platforms: string[]; origin: string; linked_claim_id: string | null;
}
export interface CommunityIntelligence {
  totals: { total: number; checked: number; flagged: number; pending: number; ingested: number; curated: number; platforms: number; posts: number };
  verdicts: { supported: number; mixed: number; contradicted: number; unverified: number };
  byMarket: { market: string; total: number; loud: number }[];
  byTopic: { topic: string; total: number }[];
  matrix: Record<string, Record<string, number>>; // market -> topic -> count
  loudest: IntelSignal[];
  gaps: IntelSignal[];      // unverified, ranked by loudness = the verify-next queue
  platforms: { name: string; count: number }[];
  sentiments: { name: string; count: number }[];
  recentRuns: { source_kind: string | null; source_note: string | null; raw_count: number; theme_count: number; finished_at: string | null }[];
  lastRun: { source_kind: string | null; source_note: string | null; raw_count: number; theme_count: number; finished_at: string | null } | null;
}

const EMPTY_INTEL: CommunityIntelligence = {
  totals: { total: 0, checked: 0, flagged: 0, pending: 0, ingested: 0, curated: 0, platforms: 0, posts: 0 },
  verdicts: { supported: 0, mixed: 0, contradicted: 0, unverified: 0 },
  byMarket: [], byTopic: [], matrix: {}, loudest: [], gaps: [], platforms: [], sentiments: [], recentRuns: [], lastRun: null,
};

export async function getCommunityIntelligence(): Promise<CommunityIntelligence> {
  try {
    const pub = "review_status = 'published'";
    const [
      totals, verdicts, byMarket, byTopic, matrix, loudest, gaps, platforms, lastRun, sentiments, recentRuns,
    ] = await Promise.all([
      q<any>(`select
          count(*) filter (where ${pub}) as total,
          count(*) filter (where ${pub} and verdict <> 'unverified') as checked,
          count(*) filter (where ${pub} and verdict = 'unverified') as flagged,
          count(*) filter (where review_status = 'pending') as pending,
          count(*) filter (where origin = 'ingested' and ${pub}) as ingested,
          count(*) filter (where origin = 'curated' and ${pub}) as curated,
          (select count(distinct p) from community_signals, unnest(platforms) as p where ${pub}) as platforms,
          coalesce(sum(observed_count) filter (where ${pub}), 0) as posts
        from community_signals`),
      q<any>(`select verdict, count(*) as n from community_signals where ${pub} group by verdict`),
      q<any>(`select coalesce(market::text,'ALL') as market, count(*) as total,
                     count(*) filter (where coalesce(observed_count,0) >= 500) as loud
              from community_signals where ${pub} group by 1 order by 2 desc`),
      q<any>(`select topic_domain::text as topic, count(*) as total from community_signals
              where ${pub} and topic_domain is not null group by 1 order by 2 desc`),
      q<any>(`select coalesce(market::text,'ALL') as market, topic_domain::text as topic, count(*) as n
              from community_signals where ${pub} and topic_domain is not null group by 1,2`),
      q<IntelSignal>(`select id, belief, market::text, topic_domain::text, verdict, observed_count,
                             prevalence, platforms, origin, linked_claim_id
                      from community_signals where ${pub}
                      order by observed_count desc nulls last limit 8`),
      q<IntelSignal>(`select id, belief, market::text, topic_domain::text, verdict, observed_count,
                             prevalence, platforms, origin, linked_claim_id
                      from community_signals where ${pub} and verdict = 'unverified'
                      order by observed_count desc nulls last limit 10`),
      q<any>(`select p as name, count(*) as count from community_signals, unnest(platforms) as p
              where ${pub} group by 1 order by 2 desc limit 12`),
      q<any>(`select source_kind, source_note, raw_count, theme_count, finished_at
              from community_ingest_runs where finished_at is not null order by started_at desc limit 1`),
      q<any>(`select sentiment as name, count(*) as count from community_signals
              where ${pub} and sentiment is not null and sentiment <> '' group by 1 order by 2 desc limit 8`),
      q<any>(`select source_kind, source_note, raw_count, theme_count, finished_at::text as finished_at
              from community_ingest_runs where finished_at is not null order by started_at desc limit 5`),
    ]);

    const t = totals[0] || {};
    const vmap: Record<string, number> = { supported: 0, mixed: 0, contradicted: 0, unverified: 0 };
    for (const r of verdicts) vmap[r.verdict] = Number(r.n);
    const mtx: Record<string, Record<string, number>> = {};
    for (const r of matrix) { (mtx[r.market] ||= {})[r.topic] = Number(r.n); }

    return {
      totals: {
        total: Number(t.total || 0), checked: Number(t.checked || 0), flagged: Number(t.flagged || 0),
        pending: Number(t.pending || 0), ingested: Number(t.ingested || 0), curated: Number(t.curated || 0),
        platforms: Number(t.platforms || 0), posts: Number(t.posts || 0),
      },
      verdicts: { supported: vmap.supported, mixed: vmap.mixed, contradicted: vmap.contradicted, unverified: vmap.unverified },
      byMarket: byMarket.map((r: any) => ({ market: r.market, total: Number(r.total), loud: Number(r.loud) })),
      byTopic: byTopic.map((r: any) => ({ topic: r.topic, total: Number(r.total) })),
      matrix: mtx,
      loudest: loudest.map((r) => ({ ...r, observed_count: r.observed_count == null ? null : Number(r.observed_count) })),
      gaps: gaps.map((r) => ({ ...r, observed_count: r.observed_count == null ? null : Number(r.observed_count) })),
      platforms: platforms.map((r: any) => ({ name: r.name, count: Number(r.count) })),
      sentiments: sentiments.map((r: any) => ({ name: r.name, count: Number(r.count) })),
      recentRuns: recentRuns.map((r: any) => ({ source_kind: r.source_kind, source_note: r.source_note, raw_count: Number(r.raw_count), theme_count: Number(r.theme_count), finished_at: r.finished_at })),
      lastRun: lastRun[0] || null,
    };
  } catch {
    return EMPTY_INTEL;
  }
}

// --- Printable report (branded "Verified Guidance" document) ----------------
export interface ReportClaim {
  statement: string;
  market: string;
  life_stage: string;
  topic: string;
  evidence_level: string;
  publisher: string | null;
}
export async function getReportClaims(market: string | null): Promise<ReportClaim[]> {
  const mf = market && ["US", "EU", "CN", "AU"].includes(market) ? market : null;
  try {
    return await q<ReportClaim>(
      `select c.statement, c.market::text as market, c.life_stage::text as life_stage,
              c.topic_domain::text as topic, c.evidence_level::text as evidence_level,
              (select s.publisher from claim_sources cs join sources s on s.id = cs.source_id where cs.claim_id = c.id limit 1) as publisher
       from claims c
       where c.status = 'published' and not coalesce(c.needs_review, false)
         and ($1::text is null or c.market::text = $1)
       order by c.market, c.life_stage`,
      [mf]
    );
  } catch {
    return [];
  }
}

// --- Source registry (editorial policy: which publishers we trust) ----------
export interface RegistrySource {
  id: string;
  publisher: string;
  title: string | null;
  url: string | null;
  source_type: string;
  markets: string[];
  credibility_tier: number | null;
  enabled: boolean;
  retrieved_date: string | null;
  claim_count: number;
}
export async function getSourceRegistry(): Promise<RegistrySource[]> {
  try {
    return await q<RegistrySource>(
      `select s.id, s.publisher, s.title, s.url, s.source_type::text as source_type, s.markets::text[] as markets,
              s.credibility_tier, s.enabled, s.retrieved_date::text as retrieved_date,
              count(cs.claim_id)::int as claim_count
       from sources s
       left join claim_sources cs on cs.source_id = s.id
       group by s.id
       order by s.enabled desc,
                coalesce(s.credibility_tier, 5),
                count(cs.claim_id) desc,
                s.publisher`
    );
  } catch {
    return [];
  }
}
export interface RegistryStats { total: number; enabled: number; tier1: number; markets: number; claims: number }
export async function getRegistryStats(): Promise<RegistryStats> {
  try {
    const [r] = await q<any>(
      `select count(*) as total,
              count(*) filter (where enabled) as enabled,
              count(*) filter (where credibility_tier = 1) as tier1,
              (select count(distinct m) from sources, unnest(markets) as m) as markets,
              (select count(*) from claim_sources) as claims
       from sources`
    );
    return { total: Number(r?.total || 0), enabled: Number(r?.enabled || 0), tier1: Number(r?.tier1 || 0), markets: Number(r?.markets || 0), claims: Number(r?.claims || 0) };
  } catch {
    return { total: 0, enabled: 0, tier1: 0, markets: 0, claims: 0 };
  }
}

// --- Review queue (things needing a human eye) ------------------------------
export interface ReviewItem {
  kind: "community" | "claim" | "flagged";
  id: string;
  title: string;        // the belief, or the claim statement
  detail: string | null; // summary / evidence note, or the source quote
  market: string | null;
  topic: string | null;
  extra: string | null;  // verdict + platforms, or source publisher
}
export async function getReviewQueue(): Promise<ReviewItem[]> {
  const items: ReviewItem[] = [];
  try {
    const comm = await q<any>(
      `select id, belief, coalesce(evidence_note, summary) as detail, market::text as market,
              topic_domain::text as topic, verdict, platforms, observed_count
       from community_signals where review_status = 'pending'
       order by observed_count desc nulls last, created_at desc limit 100`
    );
    for (const r of comm) items.push({
      kind: "community", id: r.id, title: r.belief, detail: r.detail, market: r.market, topic: r.topic,
      extra: `${r.verdict}${r.platforms?.length ? " · " + r.platforms.slice(0, 3).join(", ") : ""}`,
    });
  } catch { /* table may predate the layer */ }
  try {
    const drafts = await q<any>(
      `select c.id, c.statement, c.market::text as market, c.topic_domain::text as topic,
              c.evidence_level::text as evidence_level,
              (select s.publisher from claim_sources cs join sources s on s.id = cs.source_id where cs.claim_id = c.id limit 1) as publisher,
              (select cs.excerpt from claim_sources cs where cs.claim_id = c.id limit 1) as excerpt
       from claims c where c.status in ('draft','in_review')
       order by c.created_at desc limit 100`
    );
    for (const r of drafts) items.push({
      kind: "claim", id: r.id, title: r.statement, detail: r.excerpt, market: r.market, topic: r.topic,
      extra: `${r.evidence_level || "unrated"}${r.publisher ? " · " + r.publisher : ""}`,
    });
  } catch { /* ignore */ }
  try {
    const flagged = await q<any>(
      `select c.id, c.statement, c.market::text as market, c.topic_domain::text as topic, c.stale_reason,
              (select cs.excerpt from claim_sources cs where cs.claim_id = c.id limit 1) as excerpt
       from claims c where c.status='published' and c.needs_review = true
       order by c.last_freshness_check nulls first limit 100`
    );
    for (const r of flagged) items.push({
      kind: "flagged", id: r.id, title: r.statement, detail: r.excerpt, market: r.market, topic: r.topic,
      extra: `needs re-verification${r.stale_reason ? " · " + r.stale_reason : ""}`,
    });
  } catch { /* pre-freshness DB */ }
  return items;
}
export async function getPendingCount(): Promise<number> {
  try {
    const [r] = await q<{ n: string }>(
      `select (select count(*) from community_signals where review_status='pending')
            + (select count(*) from claims where status in ('draft','in_review'))
            + (select count(*) from claims where status='published' and needs_review=true) as n`
    );
    return Number(r?.n || 0);
  } catch {
    return 0;
  }
}
export interface ContentHealth { total: number; fresh: number; aging: number; flagged: number }
export async function getContentHealth(): Promise<ContentHealth> {
  try {
    const [r] = await q<any>(
      `select count(*) filter (where status='published') as total,
              count(*) filter (where status='published' and not needs_review
                     and coalesce(verified_at, review_date::timestamptz, created_at) >= now() - interval '12 months') as fresh,
              count(*) filter (where status='published' and not needs_review
                     and coalesce(verified_at, review_date::timestamptz, created_at) < now() - interval '12 months') as aging,
              count(*) filter (where status='published' and needs_review) as flagged
       from claims`
    );
    return { total: Number(r?.total || 0), fresh: Number(r?.fresh || 0), aging: Number(r?.aging || 0), flagged: Number(r?.flagged || 0) };
  } catch {
    return { total: 0, fresh: 0, aging: 0, flagged: 0 };
  }
}

// --- Per-claim version history (audit trail) --------------------------------
export interface ClaimVersion {
  version: number;
  statement: string | null;
  evidence_level: string | null;
  status: string | null;
  reviewer: string | null;
  entailment_confidence: number | null;
  change_kind: string | null;
  changed_at: string;
}
export async function getClaimVersions(claimId: string): Promise<ClaimVersion[]> {
  try {
    return await q<ClaimVersion>(
      `select version, statement, evidence_level, status, reviewer, entailment_confidence,
              change_kind, changed_at::text as changed_at
       from claim_versions where claim_id = $1 order by version desc`,
      [claimId]
    );
  } catch {
    return [];
  }
}

// Full provenance for one claim: the claim, all its sources with quotes, and
// related claims (conflicting, or peers on the same topic/stage in other markets).
export interface ClaimDetail {
  claim: Claim;
  related: { claim: Claim; relation: "conflicts" | "peer" }[];
}
export async function getClaimDetail(id: string): Promise<ClaimDetail | null> {
  const [claim] = await q<Claim>(`select * from claims where id = $1`, [id]);
  if (!claim) return null;
  const [withSources] = await attachSources([claim]);

  // Explicit conflict relations.
  const conflictRows = await q<{ id: string }>(
    `select claim_b as id from claim_relations where claim_a = $1 and relation='conflicts'
     union
     select claim_a as id from claim_relations where claim_b = $1 and relation='conflicts'`,
    [id]
  );
  const conflictIds = new Set(conflictRows.map((r) => r.id));

  // Peers: same topic + life stage, other markets, published — the cross-market view.
  const peers = await q<Claim>(
    `select * from claims
     where status='published' and id <> $1 and life_stage = $2 and topic_domain = $3`,
    [id, claim.life_stage, claim.topic_domain]
  );
  const relatedClaims = await attachSources(peers);
  const related = relatedClaims.map((c) => ({
    claim: c,
    relation: (conflictIds.has(c.id) ? "conflicts" : "peer") as "conflicts" | "peer",
  }));
  // Surface conflicts first.
  related.sort((a, b) => (a.relation === "conflicts" ? -1 : 1) - (b.relation === "conflicts" ? -1 : 1));

  return { claim: withSources, related };
}

async function attachSources(claims: Claim[]): Promise<Claim[]> {
  if (!claims.length) return claims;
  const ids = claims.map((c) => c.id);
  const srcs = await q<any>(
    `select cs.claim_id, s.publisher, s.title, s.url, cs.relation, s.published_date,
            cs.excerpt, cs.checked_on, cs.grounded
     from claim_sources cs join sources s on s.id = cs.source_id
     where cs.claim_id = any($1::uuid[])`,
    [ids]
  );
  const byClaim: Record<string, any[]> = {};
  for (const s of srcs) (byClaim[s.claim_id] ||= []).push(s);
  return claims.map((c) => ({ ...c, sources: byClaim[c.id] || [] }));
}

// =============================================================================
// Product foundation — ingredients & concerns (Phase 1)
// =============================================================================
export interface IngredientLite {
  slug: string; name: string; category: string | null; what_it_does: string | null;
  evidence_level: string | null; preg_safety: string | null; lactation_safety: string | null;
  is_tcm: boolean; concern_count: number;
}

// The Ingredient Library list, optionally filtered to one concern.
export async function getIngredients(concern?: string | null): Promise<IngredientLite[]> {
  try {
    return await q<IngredientLite>(
      `select i.slug, i.name, i.category, i.what_it_does,
              i.evidence_level::text as evidence_level, i.preg_safety::text as preg_safety,
              i.lactation_safety::text as lactation_safety, i.is_tcm,
              (select count(*) from concern_ingredients ci where ci.ingredient_id = i.id)::int as concern_count
       from ingredients i
       where ($1::text is null or exists (
         select 1 from concern_ingredients ci join concerns c on c.id = ci.concern_id
         where ci.ingredient_id = i.id and c.slug = $1))
       order by i.sort, i.name`,
      [concern || null]
    );
  } catch { return []; }
}

export interface IngredientDetail extends IngredientLite {
  aliases: string[]; dose_low: number | null; dose_high: number | null; dose_unit: string | null;
  food_sources: string | null; interactions: string | null; cost_tier: number | null; notes: string | null;
  concerns: { slug: string; name: string; strength: number }[];
  markets: { market: string; status: string | null; claim_rules: string | null }[];
}

export async function getIngredient(slug: string): Promise<IngredientDetail | null> {
  try {
    const [ing] = await q<any>(
      `select id, slug, name, aliases, category, what_it_does,
              evidence_level::text as evidence_level, preg_safety::text as preg_safety,
              lactation_safety::text as lactation_safety, dose_low, dose_high, dose_unit,
              food_sources, interactions, cost_tier, is_tcm, notes
       from ingredients where slug = $1`,
      [slug]
    );
    if (!ing) return null;
    const concerns = await q<any>(
      `select c.slug, c.name, ci.strength from concern_ingredients ci
       join concerns c on c.id = ci.concern_id
       where ci.ingredient_id = $1 order by ci.strength desc, c.sort`,
      [ing.id]
    );
    const markets = await q<any>(
      `select market::text as market, status, claim_rules from ingredient_markets where ingredient_id = $1 order by market`,
      [ing.id]
    );
    return { ...ing, concern_count: concerns.length, concerns, markets };
  } catch { return null; }
}

export interface ConcernLite {
  slug: string; name: string; category: string | null; blurb: string | null;
  score: number; top_ingredients: string[];
}

// Concerns with their first-pass Opportunity Score (product of the five factors)
// and their strongest ingredients. Ranked by score.
export async function getConcerns(): Promise<ConcernLite[]> {
  try {
    return await q<ConcernLite>(
      `select c.slug, c.name, c.category, c.blurb,
              (c.desire * c.willingness * c.repeatability * c.whitespace * c.provability)::int as score,
              array(select i.name from concern_ingredients ci join ingredients i on i.id = ci.ingredient_id
                    where ci.concern_id = c.id order by ci.strength desc, i.sort limit 4) as top_ingredients
       from concerns c order by c.sort`
    );
  } catch { return []; }
}

// =============================================================================
// Phase 2 — the commercial engine (opportunity map, spend map, competitors)
// =============================================================================
export interface OppRow {
  slug: string; name: string; category: string | null; blurb: string | null;
  desire: number; willingness: number; repeatability: number; whitespace: number; provability: number;
  score: number; ingredient_count: number; safe_count: number; top_ingredients: string[];
}

// Concerns ranked by Opportunity Score (product of the five factors), enriched
// with how buildable each is: how many mapped ingredients are pregnancy-usable.
export async function getOpportunityMap(): Promise<OppRow[]> {
  try {
    return await q<OppRow>(
      `select c.slug, c.name, c.category, c.blurb,
              c.desire, c.willingness, c.repeatability, c.whitespace, c.provability,
              (c.desire*c.willingness*c.repeatability*c.whitespace*c.provability)::int as score,
              (select count(*) from concern_ingredients ci where ci.concern_id=c.id)::int as ingredient_count,
              (select count(*) from concern_ingredients ci join ingredients i on i.id=ci.ingredient_id
                 where ci.concern_id=c.id and i.preg_safety in ('safe','caution'))::int as safe_count,
              array(select i.name from concern_ingredients ci join ingredients i on i.id=ci.ingredient_id
                    where ci.concern_id=c.id order by ci.strength desc, i.sort limit 5) as top_ingredients
       from concerns c order by score desc, c.sort`
    );
  } catch { return []; }
}

export const SPEND_STAGES: { key: string; label: string }[] = [
  { key: "t1", label: "Tri 1" }, { key: "t2", label: "Tri 2" }, { key: "t3", label: "Tri 3" },
  { key: "pp_0_6w", label: "0–6 wk" }, { key: "pp_6w_3m", label: "6wk–3mo" }, { key: "pp_3_6m", label: "3–6 mo" },
  { key: "pp_6_12m", label: "6–12 mo" }, { key: "pp_12_24m", label: "12–24 mo" },
];
export interface SpendCategoryRow { slug: string; name: string; recurrence: string | null; cells: Record<string, number> }
export async function getSpendMap(): Promise<SpendCategoryRow[]> {
  try {
    const cats = await q<any>(`select slug, name, recurrence from spend_categories order by sort`);
    const cells = await q<any>(`select stage, category_slug, spend_index from spend_map`);
    const byCat: Record<string, Record<string, number>> = {};
    for (const c of cells) (byCat[c.category_slug] ||= {})[c.stage] = Number(c.spend_index);
    return cats.map((c) => ({ ...c, cells: byCat[c.slug] || {} }));
  } catch { return []; }
}

export interface GridCompetitor {
  id: string;
  company: string; markets: string[]; categories: string[]; positioning: string | null;
  format: string | null; price_tier: number | null; subscription: boolean; review_score: number | null;
  repeatability: string | null; hero_sku: string | null; hero_benefit: string | null; url: string | null;
  product_count: number;
}
export async function getCompetitorGrid(): Promise<GridCompetitor[]> {
  try {
    return await q<GridCompetitor>(
      `select c.id, c.company, c.markets::text[] as markets, c.categories, c.positioning, c.format,
              c.price_tier, c.subscription, c.review_score, c.repeatability, c.hero_sku, c.hero_benefit, c.url,
              (select count(*) from competitor_products cp where cp.competitor_id = c.id)::int as product_count
       from competitors c where c.format is not null
       order by c.price_tier desc nulls last, c.company`
    );
  } catch { return []; }
}

export interface ComplaintRow { gripe: string; design_principle: string | null; frequency: string | null }
export async function getComplaints(): Promise<ComplaintRow[]> {
  try { return await q<ComplaintRow>(`select gripe, design_principle, frequency from complaints order by sort`); }
  catch { return []; }
}

export interface MomentRow { name: string; stage: string | null; concern_slug: string | null; channel: string | null; note: string | null }
export async function getMoments(): Promise<MomentRow[]> {
  try { return await q<MomentRow>(`select name, stage, concern_slug, channel, note from moments order by sort`); }
  catch { return []; }
}

// =============================================================================
// Phase 3 — products, the System, and the advisor
// =============================================================================
export interface ProductIngredient { name: string; preg: string | null; lact: string | null }
export interface ProductRow {
  slug: string; name: string; tagline: string | null; is_kit: boolean; format: string | null;
  price: number | null; subscription: boolean; stages: string[]; concerns: string[]; hero: boolean;
  ingredients: ProductIngredient[];
}

// Full (small) catalogue with each product's ingredients + safety, used by the
// advisor and the catalogue pages.
export async function getCatalog(): Promise<ProductRow[]> {
  try {
    return await q<ProductRow>(
      `select p.slug, p.name, p.tagline, p.is_kit, p.format, p.price::float as price, p.subscription,
              p.stages::text[] as stages, p.concerns, p.hero,
              coalesce(json_agg(json_build_object('name', i.name, 'preg', i.preg_safety::text, 'lact', i.lactation_safety::text)
                       order by i.sort) filter (where i.id is not null), '[]') as ingredients
       from products p
       left join product_ingredients pi on pi.product_id = p.id
       left join ingredients i on i.id = pi.ingredient_id
       group by p.id
       order by p.is_kit desc, p.sort`
    );
  } catch { return []; }
}

export async function getProduct(slug: string): Promise<ProductRow | null> {
  try {
    const [p] = await q<ProductRow>(
      `select p.slug, p.name, p.tagline, p.is_kit, p.format, p.price::float as price, p.subscription,
              p.stages::text[] as stages, p.concerns, p.hero,
              coalesce(json_agg(json_build_object('name', i.name, 'slug', i.slug, 'preg', i.preg_safety::text, 'lact', i.lactation_safety::text)
                       order by i.sort) filter (where i.id is not null), '[]') as ingredients
       from products p
       left join product_ingredients pi on pi.product_id = p.id
       left join ingredients i on i.id = pi.ingredient_id
       where p.slug = $1 group by p.id`,
      [slug]
    );
    return p || null;
  } catch { return null; }
}

// =============================================================================
// Phase 4 — markets (the 8 live/launching + parked China), with coverage
// =============================================================================
export interface MarketRow {
  code: string; label: string; region: string | null; status: string | null;
  regulator: string | null; languages: string | null; halal: boolean; currency: string | null;
  flag: string | null; claims: number; sources: number;
}
export async function getMarkets(): Promise<MarketRow[]> {
  try {
    return await q<MarketRow>(
      `select m.code::text as code, m.label, m.region, m.status, m.regulator, m.languages,
              m.halal, m.currency, m.flag,
              (select count(*) from claims c where c.market = m.code and c.status='published')::int as claims,
              (select count(*) from sources s where m.code = any(s.markets))::int as sources
       from market_meta m order by m.sort`
    );
  } catch { return []; }
}
