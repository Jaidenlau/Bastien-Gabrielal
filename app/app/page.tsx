import Nav from "@/components/Nav";
import Link from "next/link";
import JourneyMap from "@/components/JourneyMap";
import { getJourneyData } from "@/lib/data";

export const dynamic = "force-dynamic";

export default async function JourneyPage() {
  const data = await getJourneyData();
  const totalVerified = Object.values(data).reduce((n, r) => n + r.count, 0);
  const marketsCovered = new Set(Object.values(data).flatMap((r) => r.markets)).size;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        {/* Hero */}
        <section className="mb-8">
          <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">The verified journey</p>
          <h1 className="font-serif text-3xl md:text-[2.6rem] font-semibold tracking-tight max-w-3xl leading-[1.08]">
            Walk the pregnancy &amp; postpartum journey —{" "}
            <span className="text-plum-700">every stage backed by checked, sourced evidence.</span>
          </h1>
          <p className="mt-4 text-muted max-w-2xl">
            A living map from preconception through the first year, across {marketsCovered} markets. Click any
            stage to see what the evidence says — and where guidance genuinely differs by market, the map shows
            it rather than flattening it.
          </p>
          <div className="mt-5 flex flex-wrap items-center gap-3">
            <Link href="/database" className="btn-primary">Browse the full database →</Link>
            <Link
              href="/chat"
              className="inline-flex items-center gap-2 rounded-xl border border-line bg-surface px-4 py-2.5 text-sm font-medium hover:border-plum-400 transition-colors"
            >
              Ask the chatbot
            </Link>
            <span className="text-sm text-muted">
              <strong className="text-ink">{totalVerified}</strong> verified entries and growing
            </span>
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
