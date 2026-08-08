import Nav from "@/components/Nav";
import Link from "next/link";
import JourneyMap from "@/components/JourneyMap";
import { getJourneyData } from "@/lib/data";

export const dynamic = "force-dynamic";

export default async function JourneyPage() {
  const data = await getJourneyData();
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
