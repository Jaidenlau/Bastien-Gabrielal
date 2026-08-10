import Nav from "@/components/Nav";
import MarketToggle from "@/components/MarketToggle";
import SearchBar from "@/components/SearchBar";
import Link from "next/link";
import TopicAccordion, { Topic } from "@/components/TopicAccordion";
import { getPublishedClaims, getConflictClaimIds } from "@/lib/data";
import { isMarket, stageLabel, marketLabel, LIFE_STAGES, Market, Claim } from "@/lib/types";

export const dynamic = "force-dynamic";

const EVIDENCE_RANK: Record<string, number> = { strong_evidence: 0, traditional_practice: 1, anecdotal: 2 };

function sourceLine(c: Claim): string {
  const pubs = (c.sources || []).map((s) => (s.publisher || "").replace(/\s*\(.*?\)\s*/g, "").trim()).filter(Boolean);
  return Array.from(new Set(pubs)).join(" · ");
}

export default async function DatabasePage({
  searchParams,
}: {
  searchParams: { market?: string; stage?: string };
}) {
  const view: Market | null = isMarket(searchParams.market) ? searchParams.market : null;
  const combined = view === null;
  const stageFilter = searchParams.stage && LIFE_STAGES.some((s) => s.code === searchParams.stage) ? searchParams.stage : null;

  const [all, conflictIds] = await Promise.all([getPublishedClaims(view), getConflictClaimIds()]);
  const claims = stageFilter ? all.filter((c) => c.life_stage === stageFilter) : all;

  const counts = { strong_evidence: 0, traditional_practice: 0, anecdotal: 0 } as Record<string, number>;
  for (const c of claims) counts[c.evidence_level] = (counts[c.evidence_level] || 0) + 1;

  // Group into topics (one per life_stage × topic_domain), lean + serializable.
  const map = new Map<string, { life_stage: string; topic_domain: string; claims: Claim[] }>();
  for (const c of claims) {
    const key = `${c.life_stage}::${c.topic_domain}`;
    (map.get(key) ?? map.set(key, { life_stage: c.life_stage, topic_domain: c.topic_domain, claims: [] }).get(key)!).claims.push(c);
  }
  const topics: Topic[] = Array.from(map.entries()).map(([key, g]) => {
    const claimsSorted = [...g.claims].sort((a, b) => (EVIDENCE_RANK[a.evidence_level] ?? 9) - (EVIDENCE_RANK[b.evidence_level] ?? 9));
    const markets = Array.from(new Set(g.claims.map((c) => c.market))) as Market[];
    const levels = new Set(g.claims.map((c) => c.evidence_level));
    const divergent = g.claims.some((c) => conflictIds.has(c.id)) || levels.size > 1;
    return {
      key,
      life_stage: g.life_stage,
      topic_domain: g.topic_domain,
      markets,
      divergent,
      consensus: combined && !divergent && markets.length >= 3,
      claims: claimsSorted.map((c) => ({
        id: c.id, market: c.market, evidence_level: c.evidence_level,
        title: c.title || c.statement, statement: c.statement, source: sourceLine(c) || null,
      })),
    };
  });
  const divergentCount = topics.filter((t) => t.divergent).length;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        {/* Colored hero */}
        <section className="relative mb-6 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6 py-7 md:px-10">
          <div className="pointer-events-none absolute -top-16 -right-8 h-56 w-56 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative flex flex-wrap items-start justify-between gap-4">
            <div>
              <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">The verified database</p>
              <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight max-w-2xl leading-tight">
                Every claim, sourced, dated &amp; rated
              </h1>
              <p className="mt-2 text-muted max-w-2xl text-sm">
                {stageFilter ? <>Filtered to <strong>{stageLabel(stageFilter)}</strong>. </> : combined ? <>The <strong>combined</strong> cross-market view. </> : <>Viewing <strong>{marketLabel(view!)}</strong>. </>}
                Tap a topic to expand its entries; tap an entry for full provenance.
              </p>
            </div>
            <Link href="/review" className="shrink-0 flex flex-col rounded-xl border border-line bg-surface/80 px-4 py-2.5 hover:border-plum-400 transition-colors">
              <span className="flex items-center gap-1.5 text-sm font-medium text-plum-700">🛡️ Verification audit</span>
              <span className="text-[11px] text-muted">See how every claim is checked</span>
            </Link>
          </div>
        </section>

        <div className="mb-5 max-w-2xl"><SearchBar /></div>

        <div className="card p-4 mb-6 flex flex-wrap items-center gap-x-6 gap-y-3">
          <div>
            <div className="text-xs font-medium uppercase tracking-wide text-muted mb-2">View</div>
            <MarketToggle />
          </div>
          {stageFilter && (
            <Link href="/database" className="text-xs text-plum-700 underline underline-offset-2 self-end mb-1">clear stage filter ✕</Link>
          )}
          <div className="ml-auto flex items-center gap-4 text-sm text-muted self-end">
            <span><strong className="text-ink">{claims.length}</strong> entries</span>
            <span className="inline-flex items-center gap-1.5"><span className="h-1.5 w-1.5 rounded-full bg-strong-dot" />{counts.strong_evidence}</span>
            <span className="inline-flex items-center gap-1.5"><span className="h-1.5 w-1.5 rounded-full bg-trad-dot" />{counts.traditional_practice}</span>
            <span className="inline-flex items-center gap-1.5"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" />{divergentCount} divergent</span>
          </div>
        </div>

        {topics.length === 0 ? (
          <p className="text-muted">No verified entries for this view yet.</p>
        ) : (
          <TopicAccordion topics={topics} combined={combined} />
        )}

        <footer className="mt-10 border-t border-line pt-6 text-[11px] text-muted">
          Evidence-strength curation, not medical advice. Verify with a qualified clinician.
        </footer>
      </main>
    </>
  );
}
