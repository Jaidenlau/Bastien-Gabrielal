import Nav from "@/components/Nav";
import MarketToggle from "@/components/MarketToggle";
import MarketTag from "@/components/MarketTag";
import { getCompetitors } from "@/lib/data";
import { isMarket, marketLabel, Market } from "@/lib/types";

export const dynamic = "force-dynamic";

export default async function CompetitorsPage({
  searchParams,
}: {
  searchParams: { market?: string };
}) {
  const view: Market | null = isMarket(searchParams.market) ? searchParams.market : null;
  const competitors = await getCompetitors(view ? [view] : []);

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        <h1 className="text-2xl font-semibold tracking-tight mb-1">Competitor landscape</h1>
        <p className="text-muted mb-6 max-w-2xl">
          Structured profiles of the companies operating across pregnancy, postpartum, and adjacent
          categories — their positioning and the claims they make, checked against our rated evidence.
          {view ? ` Filtered to ${marketLabel(view)}.` : " Showing all markets."}
        </p>

        <div className="card p-4 mb-6">
          <div className="text-xs font-medium uppercase tracking-wide text-muted mb-2.5">Market</div>
          <MarketToggle />
        </div>

        <div className="flex items-center gap-2 mb-4">
          <span className="text-sm font-medium">{competitors.length}</span>
          <span className="text-sm text-muted">companies profiled</span>
        </div>

        <div className="grid md:grid-cols-2 gap-3">
          {competitors.map((c) => (
            <div key={c.id} className="card p-5 flex flex-col">
              <div className="flex items-start justify-between gap-3 mb-2">
                <h3 className="font-semibold tracking-tight">{c.company}</h3>
                <div className="flex flex-wrap gap-1 justify-end">
                  {c.markets.map((m) => (
                    <MarketTag key={m} code={m} />
                  ))}
                </div>
              </div>
              {c.categories?.length > 0 && (
                <div className="flex flex-wrap gap-1.5 mb-3">
                  {c.categories.map((cat) => (
                    <span key={cat} className="pill bg-canvas border border-line text-muted">
                      {cat.replace(/_/g, " ")}
                    </span>
                  ))}
                </div>
              )}
              {c.positioning && <p className="text-sm mb-3">{c.positioning}</p>}
              <div className="mt-auto space-y-2">
                {c.claims_made && (
                  <div className="rounded-lg bg-canvas border border-line p-3">
                    <div className="text-[11px] font-medium uppercase tracking-wide text-muted mb-1">
                      They claim
                    </div>
                    <p className="text-sm">{c.claims_made}</p>
                  </div>
                )}
                {c.evidence_check && (
                  <div className="rounded-lg bg-plum-50 border border-plum-100 p-3">
                    <div className="text-[11px] font-medium uppercase tracking-wide text-plum-700 mb-1">
                      Evidence check
                    </div>
                    <p className="text-sm text-plum-700">{c.evidence_check}</p>
                  </div>
                )}
              </div>
            </div>
          ))}
          {competitors.length === 0 && (
            <p className="text-muted">No competitors match this filter.</p>
          )}
        </div>
      </main>
    </>
  );
}
