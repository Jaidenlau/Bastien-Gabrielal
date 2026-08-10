import Nav from "@/components/Nav";
import SearchBar from "@/components/SearchBar";
import Link from "next/link";
import { searchAll } from "@/lib/data";
import { isMarket, Market, MARKETS, stageLabel, topicLabel } from "@/lib/types";

export const dynamic = "force-dynamic";

const EV_DOT: Record<string, string> = {
  strong_evidence: "bg-strong-dot",
  traditional_practice: "bg-trad-dot",
  anecdotal: "bg-anec-dot",
};

function flag(code: string) {
  return MARKETS.find((m) => m.code === code)?.flag ?? "";
}

export default async function SearchPage({
  searchParams,
}: {
  searchParams: { q?: string; market?: string };
}) {
  const query = (searchParams.q || "").trim();
  const market: Market | null = isMarket(searchParams.market) ? searchParams.market : null;
  const res = query ? await searchAll(query, market) : { claims: [], competitors: [], needs: [] };
  const total = res.claims.length + res.competitors.length + res.needs.length;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-4xl px-6 py-8">
        <section className="relative mb-6 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6 py-7 md:px-8">
          <div className="pointer-events-none absolute -top-16 -right-8 h-48 w-48 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative">
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">Search everything</p>
            <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight mb-1">
              One search, the whole system
            </h1>
            <p className="text-sm text-muted max-w-2xl mb-4">
              Verified entries, competitors and market opportunities — in one place.
            </p>
            <SearchBar initial={query} autoFocus />
          </div>
        </section>

        {/* Market scope pills */}
        <div className="mb-6 flex flex-wrap items-center gap-1.5">
          <span className="text-xs font-medium uppercase tracking-wide text-muted mr-1">Scope</span>
          <ScopePill label="All markets" href={scopeHref(query, null)} active={market === null} />
          {MARKETS.map((m) => (
            <ScopePill key={m.code} label={`${m.flag} ${m.code}`} href={scopeHref(query, m.code)} active={market === m.code} />
          ))}
        </div>

        {!query && (
          <p className="text-muted">Type above to search verified claims, competitors and opportunities.</p>
        )}

        {query && (
          <p className="mb-5 text-sm text-muted">
            <strong className="text-ink">{total}</strong> result{total === 1 ? "" : "s"} for “{query}”
            {market ? <> in {flag(market)} {market}</> : null}
          </p>
        )}

        {query && total === 0 && (
          <div className="card p-8 text-center text-muted">
            Nothing matched that yet. Try a broader term, or{" "}
            <Link href="/database" className="text-plum-700 underline underline-offset-2">browse the database</Link>.
          </div>
        )}

        <div className="space-y-8">
          {/* Verified claims */}
          {res.claims.length > 0 && (
            <Group title="Verified entries" count={res.claims.length} accent="plum">
              <div className="space-y-2">
                {res.claims.map((c) => (
                  <Link
                    key={c.id}
                    href={`/claim/${c.id}`}
                    className="group flex items-start gap-3 rounded-xl border border-line bg-surface p-3.5 hover:border-plum-400 transition-colors"
                  >
                    <span className={`mt-1.5 h-2 w-2 shrink-0 rounded-full ${EV_DOT[c.evidence_level] || "bg-ink/30"}`} />
                    <div className="min-w-0 flex-1">
                      <p className="text-sm font-medium leading-snug text-ink group-hover:text-plum-700">{c.title || c.statement}</p>
                      <p className="mt-1 text-[11px] uppercase tracking-wide text-muted">
                        {flag(c.market)} {c.market} · {stageLabel(c.life_stage)} · {topicLabel(c.topic_domain)}
                      </p>
                    </div>
                    <span className="mt-0.5 text-muted transition-transform group-hover:translate-x-0.5">→</span>
                  </Link>
                ))}
              </div>
            </Group>
          )}

          {/* Competitors */}
          {res.competitors.length > 0 && (
            <Group title="Competitors" count={res.competitors.length} accent="amber">
              <div className="grid gap-2 sm:grid-cols-2">
                {res.competitors.map((c) => (
                  <Link
                    key={c.id}
                    href={`/competitors/${c.id}`}
                    className="group rounded-xl border border-line bg-surface p-3.5 hover:border-amber-400 transition-colors"
                  >
                    <p className="text-sm font-semibold text-ink group-hover:text-amber-700">{c.company}</p>
                    {c.positioning && <p className="mt-1 text-xs text-muted line-clamp-2">{c.positioning}</p>}
                  </Link>
                ))}
              </div>
            </Group>
          )}

          {/* Opportunities / needs */}
          {res.needs.length > 0 && (
            <Group title="Market opportunities" count={res.needs.length} accent="emerald">
              <div className="space-y-2">
                {res.needs.map((n) => (
                  <Link
                    key={n.id}
                    href={`/opportunities?market=${n.market}`}
                    className="group flex items-start gap-3 rounded-xl border border-line bg-surface p-3.5 hover:border-emerald-400 transition-colors"
                  >
                    <span className="mt-0.5 text-lg">🎯</span>
                    <div className="min-w-0 flex-1">
                      <p className="text-sm leading-snug text-ink group-hover:text-emerald-700">{n.need_description}</p>
                      <p className="mt-1 text-[11px] uppercase tracking-wide text-muted">
                        {flag(n.market)} {n.market} · {stageLabel(n.life_stage)}
                      </p>
                    </div>
                  </Link>
                ))}
              </div>
            </Group>
          )}
        </div>

        <footer className="mt-12 border-t border-line pt-6 text-[11px] text-muted">
          Keyword search across the verified knowledge base. Evidence-strength curation, not medical advice.
        </footer>
      </main>
    </>
  );
}

function scopeHref(query: string, market: Market | null) {
  const p = new URLSearchParams();
  if (query) p.set("q", query);
  if (market) p.set("market", market);
  const s = p.toString();
  return `/search${s ? `?${s}` : ""}`;
}

function ScopePill({ label, href, active }: { label: string; href: string; active: boolean }) {
  return (
    <Link
      href={href}
      className={`rounded-full px-3 py-1 text-xs font-medium transition-colors ${
        active ? "bg-plum-600 text-white" : "border border-line bg-surface text-muted hover:text-ink hover:border-plum-300"
      }`}
    >
      {label}
    </Link>
  );
}

const ACCENT: Record<string, string> = {
  plum: "bg-plum-500",
  amber: "bg-amber-500",
  emerald: "bg-emerald-500",
};

function Group({
  title,
  count,
  accent,
  children,
}: {
  title: string;
  count: number;
  accent: keyof typeof ACCENT;
  children: React.ReactNode;
}) {
  return (
    <section>
      <div className="mb-3 flex items-center gap-2">
        <span className={`h-4 w-1 rounded-full ${ACCENT[accent]}`} />
        <h2 className="text-sm font-semibold tracking-tight">{title}</h2>
        <span className="rounded-full bg-line/70 px-2 py-0.5 text-[11px] font-medium text-muted">{count}</span>
      </div>
      {children}
    </section>
  );
}
