import Nav from "@/components/Nav";
import Link from "next/link";
import { adminGate } from "@/components/AdminGate";
import { getCompetitorGrid } from "@/lib/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Competitors" };

const PRICE: Record<number, string> = { 1: "$", 2: "$$", 3: "$$$" };

export default async function CompetitorsPage() {
  const gate = await adminGate();
  if (gate) return gate;
  const rows = await getCompetitorGrid();

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-5xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Business view</span>
          <span className="text-xs uppercase tracking-wide text-muted">Competitors</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">The competitor shelf</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          {rows.length} leading pregnancy and postpartum brands. Click any brand to see exactly what they sell:
          their products and bundles, what&apos;s inside, the price, how popular it is, and what it does for the mother.
        </p>

        <div className="mt-6 overflow-hidden rounded-2xl border border-line bg-surface">
          <div className="hidden sm:grid grid-cols-[1.6fr_0.8fr_0.9fr_0.5fr_0.7fr] gap-3 border-b border-line bg-canvas/60 px-4 py-2.5 text-[10.5px] font-semibold uppercase tracking-wide text-faint">
            <span>Brand</span>
            <span>Markets</span>
            <span>Format</span>
            <span>Price</span>
            <span className="text-right">Products</span>
          </div>
          {rows.map((r) => (
            <Link
              key={r.id}
              href={`/competitors/${r.id}`}
              className="group grid grid-cols-1 sm:grid-cols-[1.6fr_0.8fr_0.9fr_0.5fr_0.7fr] items-center gap-1.5 sm:gap-3 border-b border-line px-4 py-3 last:border-0 transition-colors hover:bg-plum-50/40"
            >
              <div className="min-w-0">
                <div className="flex items-center gap-1.5">
                  <span className="font-medium text-ink group-hover:text-plum-700">{r.company}</span>
                  <span className="text-plum-500 opacity-0 transition-opacity group-hover:opacity-100">→</span>
                </div>
                <div className="mt-0.5 truncate text-[11.5px] text-muted">{r.positioning}</div>
              </div>
              <div className="flex flex-wrap gap-1">
                {r.markets.map((m) => (
                  <span key={m} className="pill bg-canvas border border-line text-muted text-[9.5px]">{m}</span>
                ))}
              </div>
              <div className="text-[12.5px] text-muted">{r.format}</div>
              <div className="text-[13px] font-medium text-ink">{r.price_tier ? PRICE[r.price_tier] : "—"}</div>
              <div className="text-left sm:text-right text-[12.5px] tabular-nums text-muted">
                {r.product_count > 0
                  ? <span className="text-plum-700 font-medium">{r.product_count} listed</span>
                  : <span className="text-faint">—</span>}
              </div>
            </Link>
          ))}
          {rows.length === 0 && <div className="px-4 py-10 text-center text-muted">No competitors mapped yet.</div>}
        </div>

        <p className="mt-4 text-[12px] leading-relaxed text-muted">
          A research set we maintain; new brands are added as the pipeline ingests them. Prices and popularity are
          directional estimates for comparison, not the companies&apos; official figures.
        </p>
      </main>
    </>
  );
}
