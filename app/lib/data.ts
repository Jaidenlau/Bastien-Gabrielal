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

// --- Admin dashboard ---------------------------------------------------------
export interface AdminStats {
  published: number; held: number; rejected: number; sources: number;
  needs: number; competitors: number; users: number; chats: number; queued: number;
}
async function count(sql: string): Promise<number> {
  try { const [r] = await q<{ n: string }>(sql); return Number(r?.n || 0); } catch { return 0; }
}
export async function getAdminStats(): Promise<AdminStats> {
  const [published, held, rejected, sources, needs, competitors, users, chats, queued] = await Promise.all([
    count(`select count(*) n from claims where status='published'`),
    count(`select count(*) n from claims where status in ('in_review','draft')`),
    count(`select count(*) n from rejected_candidates`),
    count(`select count(*) n from sources`),
    count(`select count(*) n from needs`),
    count(`select count(*) n from competitors`),
    count(`select count(*) n from users`),
    count(`select count(*) n from chat_sessions`),
    count(`select count(*) n from source_queue where status='queued'`),
  ]);
  return { published, held, rejected, sources, needs, competitors, users, chats, queued };
}

export interface QueuedSource { id: string; url: string; publisher: string | null; market: string | null; note: string | null; status: string; created_at: string }
export async function listSourceQueue(): Promise<QueuedSource[]> {
  try {
    return await q<QueuedSource>(`select id, url, publisher, market, note, status, created_at from source_queue order by created_at desc limit 200`);
  } catch { return []; }
}
export async function addSourceQueue(url: string, publisher: string, market: string, note: string, addedBy: string): Promise<boolean> {
  try {
    await q(`insert into source_queue (url, publisher, market, note, added_by) values ($1,$2,$3,$4,$5)
             on conflict (url) do nothing`, [url.trim(), publisher || null, market || null, note || null, addedBy]);
    return true;
  } catch { return false; }
}
export async function removeSourceQueue(id: string): Promise<boolean> {
  try { await q(`delete from source_queue where id=$1`, [id]); return true; } catch { return false; }
}

export interface AdminClaimRow { id: string; title: string | null; statement: string; market: string; life_stage: string; status: string }
export async function getAdminClaims(search: string): Promise<AdminClaimRow[]> {
  try {
    const like = `%${(search || "").trim()}%`;
    return await q<AdminClaimRow>(
      `select id, title, statement, market::text, life_stage::text, status::text from claims
       where ($1='%%' or title ilike $1 or statement ilike $1)
       order by array_position(array['in_review','draft','published']::text[], status::text), market
       limit 60`,
      [like]
    );
  } catch { return []; }
}
export async function setClaimStatus(id: string, status: string): Promise<boolean> {
  if (!["published", "in_review"].includes(status)) return false;
  try { await q(`update claims set status=$2::claim_status where id=$1`, [id, status]); return true; } catch { return false; }
}
export async function deleteReject(id: string): Promise<boolean> {
  try { await q(`delete from rejected_candidates where id=$1`, [id]); return true; } catch { return false; }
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
export interface CompetitorDetail extends Competitor {
  branding_notes?: string | null;
  communication_notes?: string | null;
  price_tier: string | null;
  claims: CompetitorClaim[];
  needs: { id: string; need_description: string; life_stage: string; market: string }[];
}
export async function getCompetitorDetail(id: string): Promise<CompetitorDetail | null> {
 try {
  const [c] = await q<any>(
    `select id, company, markets::text[] as markets, categories, positioning, branding_notes,
            communication_notes, claims_made, evidence_check, price_tier
     from competitors where id = $1`,
    [id]
  );
  if (!c) return null;
  const claims = await q<CompetitorClaim>(
    `select id, claim, verdict, assessment from competitor_claims
     where competitor_id = $1
     order by array_position(array['unsupported','partial','positioning','supported']::text[], verdict)`,
    [id]
  );
  const needs = await q<any>(
    `select n.id, n.need_description, n.life_stage::text, n.market::text
     from need_solutions ns join needs n on n.id = ns.need_id where ns.competitor_id = $1`,
    [id]
  );
  return { ...c, claims, needs };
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
