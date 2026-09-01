import Nav from "@/components/Nav";
import Link from "next/link";
import { adminGate } from "@/components/AdminGate";
import MarketToggle from "@/components/MarketToggle";
import LensToggle from "@/components/LensToggle";
import MarketTag from "@/components/MarketTag";
import NeedsAccordion from "@/components/NeedsAccordion";
import { getNeeds, OpportunityNeed } from "@/lib/data";
import { isMarket, marketLabel, Market } from "@/lib/types";

export const dynamic = "force-dynamic";
export const metadata = { title: "Opportunities" };

const STAGE_ORDER = [
  "preconception", "pregnancy_t1", "pregnancy_t2", "pregnancy_t3",
  "postpartum_early", "postpartum_months_1_3", "postpartum_months_4_12",
];
const STAGE_LABEL: Record<string, string> = {
  preconception: "Preconception",
  pregnancy_t1: "First trimester",
  pregnancy_t2: "Second trimester",
  pregnancy_t3: "Third trimester",
  postpartum_early: "Early recovery (0–6 wks)",
  postpartum_months_1_3: "Months 1–3",
  postpartum_months_4_12: "Months 4–12",
};
const SEV_RANK: Record<string, number> = { high: 0, medium: 1, low: 2 };

function SeverityBadge({ s }: { s: string | null }) {
  if (!s) return null;
  const map: Record<string, string> = {
    high: "bg-anec-bg text-anec-fg",
    medium: "bg-trad-bg text-trad-fg",
    low: "bg-canvas border border-line text-muted",
  };
  const dot: Record<string, string> = { high: "bg-anec-dot", medium: "bg-trad-dot", low: "bg-line" };
  return (
    <span className={`pill ${map[s] || map.low}`}>
      <span className={`h-1.5 w-1.5 rounded-full ${dot[s] || dot.low}`} /> {s} gap
    </span>
  );
}

function CompetitorChips({ need }: { need: OpportunityNeed }) {
  if (!need.competitors.length) {
    return <span className="pill bg-plum-50 text-plum-700">No established solution yet</span>;
  }
  return (
    <>
      {need.competitors.map((c) => (
        <Link key={c.id} href="/competitors" className="chip py-1 text-xs">{c.company}</Link>
      ))}
    </>
  );
}

function groupByStage(needs: OpportunityNeed[]): [string, OpportunityNeed[]][] {
  const m = new Map<string, OpportunityNeed[]>();
  for (const n of needs) (m.get(n.life_stage) ?? m.set(n.life_stage, []).get(n.life_stage)!).push(n);
  return Array.from(m.entries()).sort((a, b) => STAGE_ORDER.indexOf(a[0]) - STAGE_ORDER.indexOf(b[0]));
}

export default async function OpportunitiesPage({
  searchParams,
}: {
  searchParams: { market?: string; lens?: string };
}) {
  const gate = await adminGate();
  if (gate) return gate;
  const view: Market | null = isMarket(searchParams.market) ? searchParams.market : null;
  const lens = searchParams.lens === "solutions" ? "solutions" : "opportunity";
  const needs = await getNeeds(view);
  needs.sort((a, b) => (SEV_RANK[a.gap_severity || "low"] ?? 9) - (SEV_RANK[b.gap_severity || "low"] ?? 9));

  const whitespace = needs.filter((n) => n.competitors.length === 0);
  const highCount = needs.filter((n) => n.gap_severity === "high").length;
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        {/* Hero */}
        <section className="relative mb-6 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6 py-8 md:px-10 md:py-9">
          <div className="pointer-events-none absolute -top-16 -right-8 h-56 w-56 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative">
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">The market map</p>
            <h1 className="font-serif text-3xl md:text-[2.3rem] font-semibold tracking-tight leading-[1.08] max-w-2xl">
              {lens === "opportunity" ? (
                <>Where the real <span className="text-plum-700">opportunities</span> are.</>
              ) : (
                <>What exists to <span className="text-plum-700">help</span> at every stage.</>
              )}
            </h1>
            <p className="mt-3 text-muted max-w-2xl">
              {lens === "opportunity"
                ? "Every stage's unmet needs, how big the gap is, and the whitespace nobody is addressing well. The map of where to build."
                : "For each stage and market: what women need, what products and support exist today, and where they fall short."}
            </p>
          </div>
        </section>

        {/* Controls */}
        <div className="card p-4 mb-6 flex flex-wrap items-center gap-x-6 gap-y-3">
          <div>
            <div className="text-xs font-medium uppercase tracking-wide text-muted mb-2">Lens</div>
            <LensToggle />
          </div>
          <div>
            <div className="text-xs font-medium uppercase tracking-wide text-muted mb-2">Market</div>
            <MarketToggle />
          </div>
        </div>

        {needs.length === 0 && <p className="text-muted">No needs mapped for this market yet.</p>}

        {/* ===================== OPPORTUNITY LENS ===================== */}
        {lens === "opportunity" && needs.length > 0 && (
          <>
            <div className="card mb-8 flex flex-wrap divide-x divide-line p-0">
              <StatInline label="Needs mapped" value={needs.length} accent="plum" />
              <StatInline label="High-severity gaps" value={highCount} accent="anec" />
              <StatInline label="Whitespace (no solution)" value={whitespace.length} accent="strong" />
            </div>

            {whitespace.length > 0 && (
              <section className="mb-10">
                <h2 className="text-lg font-semibold tracking-tight">Open whitespace</h2>
                <p className="text-sm text-muted mb-4 max-w-2xl">
                  Needs with no established solution in our competitor set. The clearest openings to build into.
                </p>
                <div className="card divide-y divide-line p-0">
                  {whitespace.map((n) => (
                    <div key={n.id} className="flex flex-col gap-1.5 p-4 sm:flex-row sm:items-start sm:gap-4">
                      <div className="flex items-center gap-2 sm:w-44 sm:shrink-0">
                        <MarketTag code={n.market} />
                        <span className="text-[11px] uppercase tracking-wide text-muted">{STAGE_LABEL[n.life_stage]}</span>
                      </div>
                      <div className="flex-1">
                        <p className="font-medium leading-snug">{n.need_description}</p>
                        {n.opportunity_note && <p className="mt-1 text-sm text-plum-700">{n.opportunity_note}</p>}
                      </div>
                    </div>
                  ))}
                </div>
              </section>
            )}

            <NeedsAccordion needs={needs} lens="opportunity" />
          </>
        )}

        {/* ===================== SOLUTIONS LENS ===================== */}
        {lens === "solutions" && needs.length > 0 && (
          <NeedsAccordion needs={needs} lens="solutions" />
        )}

        <footer className="mt-10 border-t border-line pt-6 text-[11px] text-muted">
          Market map derived from the verified knowledge base and competitor research.
          {view ? ` Filtered to ${marketLabel(view)}.` : ""} Evidence-strength curation, not investment advice.
        </footer>
      </main>
    </>
  );
}

function StatInline({ label, value, accent }: { label: string; value: number; accent: string }) {
  const dot: Record<string, string> = { plum: "bg-plum-600", anec: "bg-anec-dot", strong: "bg-strong-dot" };
  return (
    <div className="min-w-[9rem] flex-1 px-5 py-4">
      <div className="text-2xl font-semibold tracking-tight tabular-nums">{value}</div>
      <div className="mt-1 flex items-center gap-1.5">
        <span className={`h-2 w-2 rounded-full ${dot[accent]}`} />
        <span className="text-xs text-muted">{label}</span>
      </div>
    </div>
  );
}
