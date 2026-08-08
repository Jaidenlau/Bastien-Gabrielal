import Nav from "@/components/Nav";
import MarketToggle from "@/components/MarketToggle";
import SearchBar from "@/components/SearchBar";
import EvidenceBadge from "@/components/EvidenceBadge";
import MarketTag from "@/components/MarketTag";
import Link from "next/link";
import { getPublishedClaims, getConflictClaimIds } from "@/lib/data";
import {
  isMarket,
  stageLabel,
  topicLabel,
  marketLabel,
  TOPIC_LABELS,
  LIFE_STAGES,
  Market,
  Claim,
  EvidenceLevel,
} from "@/lib/types";

export const dynamic = "force-dynamic";

interface Insight {
  key: string;
  life_stage: string;
  topic_domain: string;
  claims: Claim[];
  markets: Market[];
  divergent: boolean;
  consensus: boolean;
}

const EVIDENCE_RANK: Record<string, number> = {
  strong_evidence: 0,
  traditional_practice: 1,
  anecdotal: 2,
};

export default async function DatabasePage({
  searchParams,
}: {
  searchParams: { market?: string; stage?: string };
}) {
  const view: Market | null = isMarket(searchParams.market) ? searchParams.market : null;
  const combined = view === null;
  const stageFilter = searchParams.stage && LIFE_STAGES.some((s) => s.code === searchParams.stage)
    ? searchParams.stage
    : null;

  const [allClaims, conflictIds] = await Promise.all([
    getPublishedClaims(view),
    getConflictClaimIds(),
  ]);
  const claims = stageFilter ? allClaims.filter((c) => c.life_stage === stageFilter) : allClaims;

  // Counts from the filtered set so the tiles reflect the current view.
  const counts = { strong_evidence: 0, traditional_practice: 0, anecdotal: 0 } as Record<string, number>;
  for (const c of claims) counts[c.evidence_level] = (counts[c.evidence_level] || 0) + 1;
  const total = claims.length;

  // Synthesise market-specific claims into one insight per (life_stage × topic).
  const map = new Map<string, Insight>();
  for (const c of claims) {
    const key = `${c.life_stage}::${c.topic_domain}`;
    let ins = map.get(key);
    if (!ins) {
      ins = { key, life_stage: c.life_stage, topic_domain: c.topic_domain, claims: [], markets: [], divergent: false, consensus: false };
      map.set(key, ins);
    }
    ins.claims.push(c);
    if (!ins.markets.includes(c.market)) ins.markets.push(c.market);
  }
  const insights = Array.from(map.values());
  for (const ins of insights) {
    const levels = new Set(ins.claims.map((c) => c.evidence_level));
    const hasConflict = ins.claims.some((c) => conflictIds.has(c.id));
    ins.divergent = hasConflict || levels.size > 1;
    ins.consensus = combined && !ins.divergent && ins.markets.length >= 3;
    ins.claims.sort((a, b) => (EVIDENCE_RANK[a.evidence_level] ?? 9) - (EVIDENCE_RANK[b.evidence_level] ?? 9));
  }

  const stageOrder = LIFE_STAGES.map((s) => s.code);
  insights.sort((a, b) => stageOrder.indexOf(a.life_stage) - stageOrder.indexOf(b.life_stage));
  const bands: { group: string; items: Insight[] }[] = [];
  for (const grp of ["Pregnancy", "Postpartum"]) {
    const codes = LIFE_STAGES.filter((s) => s.group === grp).map((s) => s.code);
    const items = insights.filter((i) => codes.includes(i.life_stage));
    if (items.length) bands.push({ group: grp, items });
  }
  const divergentCount = insights.filter((i) => i.divergent).length;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        {/* Header */}
        <div className="flex flex-wrap items-start justify-between gap-4 mb-6">
          <div>
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">The verified database</p>
            <h1 className="text-2xl font-semibold tracking-tight max-w-2xl leading-tight">
              Every claim, sourced, dated, and rated by evidence strength
            </h1>
            <p className="mt-2 text-muted max-w-2xl text-sm">
              {stageFilter ? (
                <>Filtered to <strong>{stageLabel(stageFilter)}</strong>. </>
              ) : combined ? (
                <>The <strong>combined</strong> cross-market view — each topic synthesised across markets, divergences flagged. </>
              ) : (
                <>Viewing <strong>{marketLabel(view!)}</strong> only. </>
              )}
              Toggle a flag to drill into a single market.
            </p>
          </div>
          <Link
            href="/review"
            className="shrink-0 flex flex-col rounded-xl border border-line bg-surface px-4 py-2.5 hover:border-plum-400 transition-colors"
          >
            <span className="flex items-center gap-1.5 text-sm font-medium text-plum-700">🛡️ Verification audit</span>
            <span className="text-[11px] text-muted">See how every claim is checked</span>
          </Link>
        </div>

        <div className="mb-6 max-w-2xl">
          <SearchBar />
        </div>

        {/* Filters */}
        <div className="card p-4 mb-6 flex flex-wrap items-center gap-x-6 gap-y-3">
          <div>
            <div className="text-xs font-medium uppercase tracking-wide text-muted mb-2">View</div>
            <MarketToggle />
          </div>
          {stageFilter && (
            <Link href="/database" className="text-xs text-plum-700 underline underline-offset-2 self-end mb-1">
              clear stage filter ({stageLabel(stageFilter)}) ✕
            </Link>
          )}
        </div>

        {/* Stat tiles */}
        <div className="grid grid-cols-2 md:grid-cols-4 gap-3 mb-8">
          <StatTile label="Verified entries" value={total} accent="plum" />
          <StatTile label="Strong evidence" value={counts.strong_evidence} accent="strong" />
          <StatTile label="Traditional practice" value={counts.traditional_practice} accent="trad" />
          <StatTile label="Cross-market divergences" value={divergentCount} accent="anec" />
        </div>

        {bands.length === 0 && <p className="text-muted">No verified entries for this view yet.</p>}
        {bands.map((band) => (
          <section key={band.group} className="mb-10">
            <div className="flex items-baseline gap-3 mb-4">
              <h2 className="text-lg font-semibold tracking-tight">{band.group}</h2>
              <span className="text-xs text-muted">{band.items.length} topic areas</span>
            </div>
            {groupByStage(band.items).map(([lifeStage, items]) => (
              <div key={lifeStage} className="mb-6">
                <div className="text-xs font-medium uppercase tracking-wide text-muted mb-2.5">{stageLabel(lifeStage)}</div>
                <div className="grid md:grid-cols-2 gap-3">
                  {items.map((ins) => (
                    <InsightCard key={ins.key} ins={ins} combined={combined} />
                  ))}
                </div>
              </div>
            ))}
          </section>
        ))}

        <footer className="mt-14 border-t border-line pt-6 text-[11px] text-muted">
          Evidence-strength curation, not medical advice. Verify with a qualified clinician.
        </footer>
      </main>
    </>
  );
}

function groupByStage(items: Insight[]): [string, Insight[]][] {
  const m = new Map<string, Insight[]>();
  for (const i of items) (m.get(i.life_stage) ?? m.set(i.life_stage, []).get(i.life_stage)!).push(i);
  return Array.from(m.entries());
}

function sourceLine(claim: Claim): string {
  const pubs = (claim.sources || [])
    .map((s) => (s.publisher || "").replace(/\s*\(.*?\)\s*/g, "").trim())
    .filter(Boolean);
  return Array.from(new Set(pubs)).join(" · ");
}

function InsightCard({ ins, combined }: { ins: Insight; combined: boolean }) {
  const topic = TOPIC_LABELS[ins.topic_domain];
  return (
    <div className="card p-5">
      <div className="flex items-start justify-between gap-3 mb-3">
        <div className="flex items-center gap-2 min-w-0">
          <span className="text-lg leading-none">{topic?.icon ?? "•"}</span>
          <h3 className="font-semibold tracking-tight truncate">{topicLabel(ins.topic_domain)}</h3>
        </div>
        {ins.divergent && (
          <span className="pill bg-anec-bg text-anec-fg shrink-0" title="Guidance differs across markets or evidence levels">
            <span className="h-1.5 w-1.5 rounded-full bg-anec-dot" /> Divergent
          </span>
        )}
        {ins.consensus && (
          <span className="pill bg-strong-bg text-strong-fg shrink-0" title="Markets agree at the same evidence level">
            <span className="h-1.5 w-1.5 rounded-full bg-strong-dot" /> Consensus
          </span>
        )}
      </div>
      {combined && (
        <div className="flex flex-wrap gap-1.5 mb-3">
          {ins.markets.map((m) => (
            <MarketTag key={m} code={m} />
          ))}
        </div>
      )}
      <div className="space-y-1">
        {ins.claims.map((c) => (
          <Link
            key={c.id}
            href={`/claim/${c.id}`}
            className="group/claim block rounded-lg -mx-2 px-2 py-2 border-l-2 border-line hover:border-plum-400 hover:bg-plum-50/40 transition-colors"
          >
            <div className="flex items-center gap-2 mb-1">
              {combined && <MarketTag code={c.market} />}
              <EvidenceBadge level={c.evidence_level as EvidenceLevel} />
              <span className="ml-auto text-muted opacity-0 group-hover/claim:opacity-100 transition-opacity text-xs">
                details →
              </span>
            </div>
            <p className="text-sm leading-snug">{c.statement}</p>
            {sourceLine(c) && <p className="mt-1 text-[11px] text-muted">{sourceLine(c)}</p>}
          </Link>
        ))}
      </div>
    </div>
  );
}

function StatTile({ label, value, accent }: { label: string; value: number; accent: string }) {
  const dot: Record<string, string> = {
    plum: "bg-plum-600",
    strong: "bg-strong-dot",
    trad: "bg-trad-dot",
    anec: "bg-anec-dot",
  };
  return (
    <div className="card p-4">
      <div className="flex items-center gap-1.5 mb-2">
        <span className={`h-2 w-2 rounded-full ${dot[accent]}`} />
        <span className="text-xs text-muted">{label}</span>
      </div>
      <div className="text-2xl font-semibold tracking-tight">{value}</div>
    </div>
  );
}
