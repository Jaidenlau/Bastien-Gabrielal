import Nav from "@/components/Nav";
import Link from "next/link";
import MarketTag from "@/components/MarketTag";
import VerdictBadge, { VerdictBar } from "@/components/VerdictBadge";
import { getCompetitorDetail } from "@/lib/data";
import { MARKETS } from "@/lib/types";
import { notFound } from "next/navigation";

export const dynamic = "force-dynamic";

const TIER_LABEL: Record<string, string> = { free: "Free", budget: "Budget", mid: "Mid", premium: "Premium" };
const STAGE_LABEL: Record<string, string> = {
  preconception: "Preconception", pregnancy_t1: "First trimester", pregnancy_t2: "Second trimester",
  pregnancy_t3: "Third trimester", postpartum_early: "Early recovery",
  postpartum_months_1_3: "Months 1–3", postpartum_months_4_12: "Months 4–12",
};

export default async function CompetitorPage({ params }: { params: { id: string } }) {
  const c = await getCompetitorDetail(params.id);
  if (!c) notFound();

  const counts = c.claims.reduce(
    (a, x) => ((a as any)[x.verdict] = ((a as any)[x.verdict] || 0) + 1, a),
    { supported: 0, partial: 0, unsupported: 0, positioning: 0 } as any
  );

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-5xl px-6 py-8">
        <Link href="/competitors" className="text-sm text-muted hover:text-ink">← Competitor landscape</Link>

        {/* Header */}
        <div className="mt-3 flex flex-wrap items-start justify-between gap-4">
          <div>
            <h1 className="font-serif text-3xl font-semibold tracking-tight">{c.company}</h1>
            <div className="mt-2 flex flex-wrap items-center gap-1.5">
              {MARKETS.filter((m) => c.markets.includes(m.code)).map((m) => (
                <MarketTag key={m.code} code={m.code} />
              ))}
              {c.price_tier && (
                <span className="pill bg-canvas border border-line text-muted">{TIER_LABEL[c.price_tier] || c.price_tier}</span>
              )}
            </div>
          </div>
        </div>
        {c.categories?.length > 0 && (
          <div className="mt-3 flex flex-wrap gap-1.5">
            {c.categories.map((cat) => (
              <span key={cat} className="pill bg-canvas border border-line text-muted">{cat.replace(/_/g, " ")}</span>
            ))}
          </div>
        )}

        <div className="mt-6 grid lg:grid-cols-[1fr_300px] gap-8 items-start">
          {/* Main: claims checked */}
          <div>
            {c.positioning && <p className="text-[15px] leading-relaxed mb-6">{c.positioning}</p>}

            <h2 className="text-sm font-semibold uppercase tracking-wide text-muted mb-3">Claims, checked</h2>
            <div className="space-y-3">
              {c.claims.map((cl) => (
                <div key={cl.id} className="border-l-2 border-line pl-4">
                  <div className="flex items-start justify-between gap-3">
                    <p className="text-[15px] leading-snug">“{cl.claim}”</p>
                    <div className="shrink-0"><VerdictBadge verdict={cl.verdict} /></div>
                  </div>
                  {cl.assessment && <p className="mt-1.5 text-sm text-muted">{cl.assessment}</p>}
                </div>
              ))}
              {c.claims.length === 0 && <p className="text-sm text-muted">No claims checked yet.</p>}
            </div>

            {(c.branding_notes || c.communication_notes) && (
              <div className="mt-8 grid sm:grid-cols-2 gap-4">
                {c.branding_notes && (
                  <div>
                    <h3 className="text-sm font-semibold uppercase tracking-wide text-muted mb-1">Branding</h3>
                    <p className="text-sm">{c.branding_notes}</p>
                  </div>
                )}
                {c.communication_notes && (
                  <div>
                    <h3 className="text-sm font-semibold uppercase tracking-wide text-muted mb-1">Communication</h3>
                    <p className="text-sm">{c.communication_notes}</p>
                  </div>
                )}
              </div>
            )}
          </div>

          {/* Sidebar */}
          <aside className="space-y-4">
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

            {c.needs.length > 0 && (
              <div className="card p-5">
                <div className="text-xs font-semibold uppercase tracking-widest text-plum-600 mb-3">Needs they address</div>
                <div className="space-y-2">
                  {c.needs.map((n) => (
                    <Link key={n.id} href="/opportunities" className="block text-sm hover:text-plum-700">
                      <span className="text-[11px] uppercase tracking-wide text-muted mr-1">{n.market} · {STAGE_LABEL[n.life_stage] || n.life_stage}</span>
                      <br />
                      {n.need_description}
                    </Link>
                  ))}
                </div>
              </div>
            )}
          </aside>
        </div>

        <footer className="mt-12 border-t border-line pt-6 text-[11px] text-muted">
          Competitor research and evidence-check are Autoploy&apos;s editorial assessment, not the company&apos;s own claims.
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
