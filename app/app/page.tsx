import Nav from "@/components/Nav";
import Link from "next/link";
import JourneyMap from "@/components/JourneyMap";
import MarketTag from "@/components/MarketTag";
import { getJourneyData, getMyths, getDataPoints } from "@/lib/data";

export const dynamic = "force-dynamic";

export default async function JourneyPage() {
  const [data, myths, dataPoints] = await Promise.all([
    getJourneyData(),
    getMyths(),
    getDataPoints(),
  ]);
  const vals = Object.values(data);
  const totalVerified = vals.reduce((n, r) => n + r.count, 0);
  const marketsCovered = new Set(vals.flatMap((r) => r.markets)).size;
  const stagesMapped = vals.filter((r) => r.count > 0).length;
  const strong = vals.reduce((n, r) => n + r.evidence.strong_evidence, 0);
  const strongShare = totalVerified ? Math.round((strong / totalVerified) * 100) : 0;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        {/* Hero — soft, warm, data-forward without boxes */}
        <section className="relative mb-7 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6 py-8 md:px-10 md:py-9">
          <div className="pointer-events-none absolute -top-16 -right-8 h-56 w-56 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="pointer-events-none absolute -bottom-24 left-1/4 h-52 w-52 rounded-full bg-[#F3C7A6]/25 blur-3xl" aria-hidden />
          <div className="relative">
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">The verified journey</p>
            <div className="flex flex-wrap items-end justify-between gap-4">
              <h1 className="font-serif text-3xl md:text-[2.5rem] font-semibold tracking-tight leading-[1.05]">
                Pregnancy &amp; postpartum, <span className="text-plum-700">verified.</span>
              </h1>
              <div className="flex gap-2">
                <Link href="/database" className="btn-primary">Database →</Link>
                <Link href="/chat" className="inline-flex items-center rounded-xl border border-line bg-surface px-4 py-2.5 text-sm font-medium hover:border-plum-400 transition-colors">Chatbot</Link>
              </div>
            </div>
            <p className="mt-3 max-w-xl text-muted">
              A living, source-checked map of the journey across four markets. Click any stage to see what the
              evidence actually says.
            </p>

            {/* Inline stats — no boxes */}
            <div className="mt-5 flex flex-wrap items-center gap-x-4 gap-y-1.5 text-sm text-muted">
              <span><strong className="text-ink font-semibold">{totalVerified}</strong> verified entries</span>
              <span className="text-line">·</span>
              <span><strong className="text-ink font-semibold">{marketsCovered}</strong> markets</span>
              <span className="text-line">·</span>
              <span><strong className="text-ink font-semibold">{stagesMapped}/7</strong> stages mapped</span>
              <span className="text-line">·</span>
              <span className="inline-flex items-center gap-1.5">
                <span className="h-1.5 w-1.5 rounded-full bg-strong-dot" />
                <strong className="text-ink font-semibold">{strongShare}%</strong> strong evidence
              </span>
              <span className="text-line">·</span>
              <span><strong className="text-ink font-semibold">100%</strong> source-grounded</span>
            </div>
          </div>
        </section>

        {/* The interactive map */}
        <JourneyMap data={data} />

        {/* By the numbers — key quantified facts, each sourced */}
        {dataPoints.length > 0 && (
          <section className="mt-10">
            <div className="flex items-baseline gap-3 mb-4">
              <h2 className="text-lg font-semibold tracking-tight">By the numbers</h2>
              <span className="text-xs text-muted">the figures that matter, each sourced</span>
            </div>
            <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
              {dataPoints.map((d) => (
                <div key={d.id} className="card p-4">
                  <div className="flex items-center justify-between mb-1">
                    <div className="font-serif text-2xl font-semibold tracking-tight text-plum-700">{d.value}</div>
                    {d.market && <MarketTag code={d.market} />}
                  </div>
                  <div className="text-xs text-ink leading-snug">{d.label}</div>
                  {d.source_publisher && (
                    <div className="mt-1.5 text-[10px] uppercase tracking-wide text-muted">{d.source_publisher}</div>
                  )}
                </div>
              ))}
            </div>
          </section>
        )}

        {/* Myths, checked — belief vs. evidence */}
        {myths.length > 0 && (
          <section className="mt-10">
            <div className="flex items-baseline gap-3 mb-1">
              <h2 className="text-lg font-semibold tracking-tight">Myths, checked</h2>
            </div>
            <p className="text-sm text-muted mb-4 max-w-2xl">
              The wellness internet is full of confident half-truths. Here&apos;s what the evidence actually says.
            </p>
            <div className="grid md:grid-cols-2 gap-3">
              {myths.map((m) => (
                <div key={m.id} className="card p-5">
                  <div className="flex items-start gap-2">
                    <span className="pill bg-anec-bg text-anec-fg shrink-0 mt-0.5">Myth</span>
                    <p className="text-sm text-muted line-through decoration-anec-dot/40">{m.myth}</p>
                  </div>
                  <div className="mt-3 flex items-start gap-2 border-t border-line pt-3">
                    <span className="pill bg-strong-bg text-strong-fg shrink-0 mt-0.5">Evidence</span>
                    <div className="min-w-0">
                      <p className="text-sm leading-snug text-ink">{m.reality}</p>
                      <p className="mt-1.5 text-[11px] text-muted">
                        {m.market ? `${m.market} · ` : ""}{m.source_publisher}
                      </p>
                    </div>
                  </div>
                </div>
              ))}
            </div>
          </section>
        )}

        {/* Future lifecycle */}
        <section className="mt-8 card p-5">
          <div className="text-xs font-medium uppercase tracking-wide text-muted mb-2">Built to grow</div>
          <p className="text-sm text-muted max-w-3xl">
            This foundation extends up the full women&apos;s-health lifecycle. Coming stages —
          </p>
          <div className="mt-3 flex flex-wrap gap-2">
            {["Fertility", "Menstrual health", "Perimenopause", "Menopause", "Long-term wellness"].map((t) => (
              <span key={t} className="pill bg-canvas border border-line text-muted">{t}</span>
            ))}
          </div>
        </section>

        <footer className="mt-10 border-t border-line pt-6 text-[11px] text-muted">
          Evidence-strength curation, not medical advice. Verify with a qualified clinician.
        </footer>
      </main>
    </>
  );
}
