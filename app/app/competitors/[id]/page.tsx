import Nav from "@/components/Nav";
import Link from "next/link";
import MarketTag from "@/components/MarketTag";
import VerdictBadge, { VerdictBar } from "@/components/VerdictBadge";
import { getCompetitorDetail, CompetitorProduct } from "@/lib/data";
import { MARKETS } from "@/lib/types";
import { notFound } from "next/navigation";

export const dynamic = "force-dynamic";

const TIER_LABEL: Record<string, string> = { free: "Free", budget: "Budget", mid: "Mid", premium: "Premium" };
const CUR: Record<string, string> = { USD: "$", EUR: "€", GBP: "£", AUD: "A$", CAD: "C$" };

function price(p: CompetitorProduct): string {
  if (p.price == null) return "—";
  const sym = CUR[p.currency || "USD"] || "$";
  return `${sym}${Number(p.price) % 1 === 0 ? Number(p.price).toFixed(0) : Number(p.price).toFixed(2)}`;
}
function reviews(n: number | null): string {
  if (!n) return "";
  return n >= 1000 ? `${(n / 1000).toFixed(n >= 10000 ? 0 : 1)}k` : String(n);
}

export default async function CompetitorPage({ params }: { params: { id: string } }) {
  const c = await getCompetitorDetail(params.id);
  if (!c) notFound();

  const products = c.products || [];
  const counts = c.claims.reduce(
    (a, x) => ((a as any)[x.verdict] = ((a as any)[x.verdict] || 0) + 1, a),
    { supported: 0, partial: 0, unsupported: 0, positioning: 0 } as any
  );
  const host = c.url ? c.url.replace(/^https?:\/\//, "").replace(/\/$/, "") : null;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-5xl px-6 py-8">
        <Link href="/competitors" className="text-sm text-muted hover:text-ink">← All competitors</Link>

        {/* Header */}
        <div className="mt-3">
          <h1 className="font-serif text-3xl font-semibold tracking-tight">{c.company}</h1>
          <div className="mt-2 flex flex-wrap items-center gap-1.5">
            {MARKETS.filter((m) => c.markets.includes(m.code)).map((m) => <MarketTag key={m.code} code={m.code} />)}
            {c.price_tier && <span className="pill bg-canvas border border-line text-muted">{TIER_LABEL[c.price_tier] || c.price_tier}</span>}
            {host && (
              <a href={c.url!} target="_blank" rel="noopener noreferrer" className="text-[12px] text-plum-600 hover:text-plum-700 hover:underline">
                {host} ↗
              </a>
            )}
          </div>
          {c.about && <p className="mt-3 max-w-3xl text-[15px] leading-relaxed text-ink">{c.about}</p>}
          {c.positioning && <p className="mt-1.5 max-w-3xl text-[13.5px] italic text-muted">&ldquo;{c.positioning}&rdquo;</p>}
        </div>

        {/* Products & packages — the main event */}
        <section className="mt-8">
          <div className="flex items-baseline justify-between">
            <h2 className="text-sm font-semibold uppercase tracking-wide text-muted">What they sell</h2>
            <span className="text-[12px] text-faint">{products.length} product{products.length === 1 ? "" : "s"} &amp; packages</span>
          </div>

          {products.length === 0 ? (
            <p className="mt-3 text-sm text-muted">Product catalog not mapped for this brand yet.</p>
          ) : (
            <div className="mt-4 grid gap-4 md:grid-cols-2">
              {products.map((p) => (
                <div key={p.id} className="card flex flex-col p-5">
                  <div className="flex items-start justify-between gap-3">
                    <div className="min-w-0">
                      <div className="flex items-center gap-2">
                        <h3 className="text-[15.5px] font-semibold text-ink">{p.name}</h3>
                        {p.kind === "bundle" && <span className="pill bg-plum-100 text-plum-700 text-[9.5px]">Bundle</span>}
                      </div>
                      <div className="mt-0.5 text-[12px] text-muted">{p.format}{p.size ? ` · ${p.size}` : ""}</div>
                    </div>
                    <div className="shrink-0 text-right">
                      <div className="text-[17px] font-semibold tracking-tight text-ink">{price(p)}</div>
                      {p.rating != null && (
                        <div className="mt-0.5 text-[11.5px] text-muted whitespace-nowrap">
                          <span className="text-plum-600">★</span> {Number(p.rating).toFixed(1)}
                          {p.review_count ? <span className="text-faint"> · {reviews(p.review_count)}</span> : null}
                        </div>
                      )}
                    </div>
                  </div>

                  {p.popularity && (
                    <div className="mt-2">
                      <span className="pill bg-strong-bg text-strong-fg text-[10px]">{p.popularity}</span>
                    </div>
                  )}

                  {p.kind === "bundle" && p.contents?.length > 0 && (
                    <div className="mt-3">
                      <div className="text-[10.5px] font-semibold uppercase tracking-wide text-faint">What&apos;s in the box</div>
                      <ul className="mt-1 space-y-0.5">
                        {p.contents.map((x) => <li key={x} className="text-[13px] text-ink flex gap-1.5"><span className="text-plum-400">•</span>{x}</li>)}
                      </ul>
                    </div>
                  )}

                  {p.key_ingredients?.length > 0 && (
                    <div className="mt-3">
                      <div className="text-[10.5px] font-semibold uppercase tracking-wide text-faint">Key ingredients</div>
                      <div className="mt-1.5 flex flex-wrap gap-1">
                        {p.key_ingredients.map((ing) => <span key={ing} className="pill bg-canvas border border-line text-ink text-[10.5px]">{ing}</span>)}
                      </div>
                    </div>
                  )}

                  {p.nutrition && (
                    <div className="mt-3">
                      <div className="text-[10.5px] font-semibold uppercase tracking-wide text-faint">What&apos;s in it</div>
                      <p className="mt-1 text-[13px] leading-relaxed text-muted">{p.nutrition}</p>
                    </div>
                  )}

                  {p.benefit && (
                    <div className="mt-3 rounded-lg bg-plum-50/60 px-3 py-2">
                      <div className="text-[10.5px] font-semibold uppercase tracking-wide text-plum-700">What it does for her</div>
                      <p className="mt-0.5 text-[13px] leading-relaxed text-ink">{p.benefit}</p>
                    </div>
                  )}

                  {p.url && (
                    <a href={p.url} target="_blank" rel="noopener noreferrer" className="mt-3 inline-block text-[12px] text-plum-600 hover:text-plum-700 hover:underline">
                      View on their site ↗
                    </a>
                  )}
                </div>
              ))}
            </div>
          )}
          <p className="mt-3 text-[11.5px] text-muted">
            Prices, ratings and review counts are directional estimates gathered for comparison, not the brand&apos;s
            official figures. Review counts stand in for relative popularity.
          </p>
        </section>

        {/* Secondary: evidence check, if we've assessed their claims */}
        {c.claims.length > 0 && (
          <section className="mt-10 grid lg:grid-cols-[1fr_260px] gap-8 items-start border-t border-line pt-8">
            <div>
              <h2 className="text-sm font-semibold uppercase tracking-wide text-muted mb-3">Their claims, checked</h2>
              <div className="space-y-3">
                {c.claims.map((cl) => (
                  <div key={cl.id} className="border-l-2 border-line pl-4">
                    <div className="flex items-start justify-between gap-3">
                      <p className="text-[14.5px] leading-snug">&ldquo;{cl.claim}&rdquo;</p>
                      <div className="shrink-0"><VerdictBadge verdict={cl.verdict} /></div>
                    </div>
                    {cl.assessment && <p className="mt-1.5 text-sm text-muted">{cl.assessment}</p>}
                  </div>
                ))}
              </div>
            </div>
            <aside>
              <div className="card p-5">
                <div className="text-xs font-semibold uppercase tracking-widest text-plum-600 mb-3">Evidence check</div>
                <VerdictBar v={counts} />
                <dl className="mt-3 space-y-1.5 text-sm">
                  <Row label="Supported" n={counts.supported} dot="bg-strong-dot" />
                  <Row label="Partial" n={counts.partial} dot="bg-trad-dot" />
                  <Row label="Unsupported" n={counts.unsupported} dot="bg-anec-dot" />
                  <Row label="Positioning" n={counts.positioning} dot="bg-plum-400" />
                </dl>
              </div>
            </aside>
          </section>
        )}

        <footer className="mt-12 border-t border-line pt-6 text-[11px] text-muted">
          Competitor research is Autoploy&apos;s editorial assessment for the team, not the company&apos;s own claims.
        </footer>
      </main>
    </>
  );
}

function Row({ label, n, dot }: { label: string; n: number; dot: string }) {
  return (
    <div className="flex items-center justify-between">
      <dt className="inline-flex items-center gap-1.5 text-muted"><span className={`h-2 w-2 rounded-full ${dot}`} /> {label}</dt>
      <dd className="font-medium">{n}</dd>
    </div>
  );
}
