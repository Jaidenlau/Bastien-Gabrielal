import Nav from "@/components/Nav";
import Link from "next/link";
import MarketToggle from "@/components/MarketToggle";
import MarketTag from "@/components/MarketTag";
import { VerdictBar } from "@/components/VerdictBadge";
import { getCompetitorsList, getCompetitorStats } from "@/lib/data";
import { isMarket, marketLabel, MARKETS, Market } from "@/lib/types";

export const dynamic = "force-dynamic";
export const metadata = { title: "Competitors" };

const TIER_LABEL: Record<string, string> = { free: "Free", budget: "Budget", mid: "Mid", premium: "Premium" };

export default async function CompetitorsPage({
  searchParams,
}: {
  searchParams: { market?: string };
}) {
  const view: Market | null = isMarket(searchParams.market) ? searchParams.market : null;
  const [competitors, stats] = await Promise.all([getCompetitorsList(view), getCompetitorStats()]);
  const claimsChecked = stats.verdicts.supported + stats.verdicts.partial + stats.verdicts.unsupported + stats.verdicts.positioning;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        {/* Hero */}
        <section className="relative mb-6 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6 py-8 md:px-10 md:py-9">
          <div className="pointer-events-none absolute -top-16 -right-8 h-56 w-56 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative">
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">The competitor landscape</p>
            <h1 className="font-serif text-3xl md:text-[2.3rem] font-semibold tracking-tight leading-[1.08] max-w-2xl">
              Who&apos;s out there — and do their <span className="text-plum-700">claims hold up?</span>
            </h1>
            <p className="mt-3 text-muted max-w-2xl">
              {stats.total} companies across pregnancy, postpartum and adjacent categories. We check the claims
              they make against our rated evidence. Click any company for the full breakdown.
            </p>
            <div className="mt-4 flex flex-wrap items-center gap-x-4 gap-y-1.5 text-sm text-muted">
              <span><strong className="text-ink font-semibold">{stats.total}</strong> companies</span>
              <span className="text-line">·</span>
              <span><strong className="text-ink font-semibold">{claimsChecked}</strong> claims checked</span>
              <span className="text-line">·</span>
              <span className="inline-flex items-center gap-1.5"><span className="h-1.5 w-1.5 rounded-full bg-strong-dot" /> {stats.verdicts.supported} supported</span>
              <span className="inline-flex items-center gap-1.5"><span className="h-1.5 w-1.5 rounded-full bg-trad-dot" /> {stats.verdicts.partial} partial</span>
              <span className="inline-flex items-center gap-1.5"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" /> {stats.verdicts.unsupported} unsupported</span>
            </div>
          </div>
        </section>

        {/* Filter */}
        <div className="card p-4 mb-6">
          <div className="text-xs font-medium uppercase tracking-wide text-muted mb-2">Market</div>
          <MarketToggle />
        </div>

        <div className="text-sm text-muted mb-4">
          {competitors.length} {view ? `in ${marketLabel(view)}` : "companies"}
        </div>

        {/* Clean, clickable cards */}
        <div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-3">
          {competitors.map((c) => (
            <Link
              key={c.id}
              href={`/competitors/${c.id}`}
              className="card p-5 flex flex-col hover:border-plum-400 hover:-translate-y-0.5 transition-all group"
            >
              <div className="flex items-start justify-between gap-2 mb-2">
                <h3 className="font-semibold tracking-tight group-hover:text-plum-700">{c.company}</h3>
                <div className="flex flex-wrap justify-end gap-1">
                  {MARKETS.filter((m) => c.markets.includes(m.code)).map((m) => (
                    <span key={m.code} title={m.label}>{m.flag}</span>
                  ))}
                </div>
              </div>
              <div className="flex flex-wrap items-center gap-1.5 mb-3">
                {c.price_tier && (
                  <span className="pill bg-canvas border border-line text-muted">{TIER_LABEL[c.price_tier] || c.price_tier}</span>
                )}
                {(c.categories || []).slice(0, 2).map((cat) => (
                  <span key={cat} className="pill bg-canvas border border-line text-muted">{cat.replace(/_/g, " ")}</span>
                ))}
              </div>
              {c.positioning && <p className="text-sm text-muted line-clamp-2 mb-3">{c.positioning}</p>}
              <div className="mt-auto">
                <VerdictBar v={c.verdicts} />
                <div className="mt-2 flex items-center justify-between">
                  <span className="text-[11px] text-muted">{c.claim_count} claims checked</span>
                  <span className="text-[11px] text-plum-700 opacity-0 group-hover:opacity-100 transition-opacity">View profile →</span>
                </div>
              </div>
            </Link>
          ))}
          {competitors.length === 0 && <p className="text-muted">No competitors match this filter.</p>}
        </div>
      </main>
    </>
  );
}
