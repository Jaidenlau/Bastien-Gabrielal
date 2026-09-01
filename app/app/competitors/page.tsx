import Nav from "@/components/Nav";
import { adminGate } from "@/components/AdminGate";
import { getCompetitorGrid } from "@/lib/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Competitor grid" };

const PRICE: Record<number, string> = { 1: "$", 2: "$$", 3: "$$$" };
const REPEAT: Record<string, string> = { high: "bg-strong-bg text-strong-fg", medium: "bg-trad-bg text-trad-fg", low: "bg-canvas border border-line text-muted" };

function formatFamily(f: string | null): string {
  const s = (f || "").toLowerCase();
  if (/capsule|tablet|pill/.test(s)) return "Capsules / pills";
  if (/powder|sachet/.test(s)) return "Powders / sachets";
  if (/liquid|tincture|shot|drop/.test(s)) return "Liquids";
  if (/gummy/.test(s)) return "Gummies";
  if (/tea|broth|snack|bite|food|smoothie/.test(s)) return "Functional foods";
  return "Other";
}

export default async function CompetitorsPage() {
  const gate = await adminGate();
  if (gate) return gate;
  const rows = await getCompetitorGrid();

  // Whitespace signal: how the market clusters by format family.
  const fam: Record<string, number> = {};
  for (const r of rows) fam[formatFamily(r.format)] = (fam[formatFamily(r.format)] || 0) + 1;
  const families = Object.entries(fam).sort((a, b) => b[1] - a[1]);
  const total = rows.length || 1;
  const foods = fam["Functional foods"] || 0;
  const capsules = fam["Capsules / pills"] || 0;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Business view</span>
          <span className="text-xs uppercase tracking-wide text-muted">Competitor grid</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">What&apos;s winning, and what&apos;s missing</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          {rows.length} leading pregnancy and postpartum brands, mapped on the dimensions that matter:
          format, price, subscription, reviews, repeat purchase, and their hero product. The empty squares are the opening.
        </p>

        {/* whitespace signal */}
        <div className="mt-5 grid gap-3 sm:grid-cols-[1fr_1.3fr]">
          <div className="card p-5">
            <div className="text-[11px] font-semibold uppercase tracking-wide text-faint">Where the market clusters</div>
            <div className="mt-3 space-y-2">
              {families.map(([name, n]) => (
                <div key={name} className="flex items-center gap-2.5">
                  <span className="w-32 shrink-0 text-[12px] text-ink">{name}</span>
                  <span className="h-2 flex-1 overflow-hidden rounded-full bg-canvas">
                    <span className="block h-full rounded-full bg-plum-400" style={{ width: `${(n / total) * 100}%` }} />
                  </span>
                  <span className="w-6 text-right text-[11px] tabular-nums text-muted">{n}</span>
                </div>
              ))}
            </div>
          </div>
          <div className="card flex flex-col justify-center bg-plum-50/50 p-5">
            <div className="text-[11px] font-semibold uppercase tracking-wide text-plum-700">The opening</div>
            <p className="mt-2 text-[14px] leading-relaxed text-ink">
              <strong>{capsules} of {total}</strong> lead with capsules or pills, exactly the &ldquo;too many pills&rdquo; format
              women complain about. Only <strong>{foods}</strong> lead with a premium functional food or ritual. That gap,
              aimed at the mother and lasting past six weeks, is the whitespace.
            </p>
          </div>
        </div>

        {/* the grid */}
        <div className="mt-6 overflow-x-auto rounded-2xl border border-line">
          <table className="w-full min-w-[860px] border-collapse text-sm bg-surface">
            <thead>
              <tr className="border-b border-line bg-canvas/60 text-[10.5px] font-semibold uppercase tracking-wide text-faint">
                <th className="px-4 py-2.5 text-left">Brand</th>
                <th className="px-3 py-2.5 text-left">Markets</th>
                <th className="px-3 py-2.5 text-left">Format</th>
                <th className="px-3 py-2.5 text-left">Price</th>
                <th className="px-3 py-2.5 text-left">Sub</th>
                <th className="px-3 py-2.5 text-left">Reviews</th>
                <th className="px-3 py-2.5 text-left">Repeat</th>
                <th className="px-4 py-2.5 text-left">Hero product</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => (
                <tr key={r.company} className="border-b border-line last:border-0 hover:bg-plum-50/30">
                  <td className="px-4 py-3 align-top">
                    {r.url ? <a href={r.url} target="_blank" rel="noopener noreferrer" className="font-medium text-ink hover:text-plum-700">{r.company}</a> : <span className="font-medium text-ink">{r.company}</span>}
                    <div className="mt-0.5 text-[11px] text-muted">{r.positioning}</div>
                  </td>
                  <td className="px-3 py-3 align-top">
                    <div className="flex flex-wrap gap-1">{r.markets.map((m) => <span key={m} className="pill bg-canvas border border-line text-muted text-[9.5px]">{m}</span>)}</div>
                  </td>
                  <td className="px-3 py-3 align-top text-[12.5px] text-muted whitespace-nowrap">{r.format}</td>
                  <td className="px-3 py-3 align-top font-medium text-ink">{r.price_tier ? PRICE[r.price_tier] : "—"}</td>
                  <td className="px-3 py-3 align-top">{r.subscription ? <span className="pill bg-plum-50 text-plum-700 text-[10px]">Yes</span> : <span className="text-faint text-[11px]">—</span>}</td>
                  <td className="px-3 py-3 align-top text-[12.5px] tabular-nums text-muted">{r.review_score ? `${r.review_score}★` : "—"}</td>
                  <td className="px-3 py-3 align-top">{r.repeatability ? <span className={`pill text-[10px] ${REPEAT[r.repeatability] || REPEAT.low}`}>{r.repeatability}</span> : "—"}</td>
                  <td className="px-4 py-3 align-top">
                    <div className="text-[12.5px] font-medium text-ink">{r.hero_sku}</div>
                    <div className="text-[11px] text-muted">{r.hero_benefit}</div>
                  </td>
                </tr>
              ))}
              {rows.length === 0 && <tr><td colSpan={8} className="px-4 py-10 text-center text-muted">No competitors mapped yet.</td></tr>}
            </tbody>
          </table>
        </div>

        <p className="mt-4 text-[12px] leading-relaxed text-muted">
          A seed set we maintain ourselves; new brands are added as the pipeline ingests them. Figures are
          directional. Not investment advice.
        </p>
      </main>
    </>
  );
}
