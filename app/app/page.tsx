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

  const stats = [
    { value: totalVerified, label: "Verified entries" },
    { value: marketsCovered, label: "Markets" },
    { value: `${stagesMapped}/7`, label: "Stages mapped" },
    { value: "100%", label: "Source-grounded" },
    { value: `${strongShare}%`, label: "Strong evidence" },
  ];

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        {/* Hero — tight headline + a data strip */}
        <section className="mb-6">
          <div className="flex flex-wrap items-end justify-between gap-4">
            <div>
              <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-1.5">The verified journey</p>
              <h1 className="font-serif text-3xl md:text-[2.4rem] font-semibold tracking-tight leading-[1.05]">
                Pregnancy &amp; postpartum, <span className="text-plum-700">verified.</span>
              </h1>
            </div>
            <div className="flex gap-2">
              <Link href="/database" className="btn-primary">Database →</Link>
              <Link href="/chat" className="inline-flex items-center rounded-xl border border-line bg-surface px-4 py-2.5 text-sm font-medium hover:border-plum-400 transition-colors">Chatbot</Link>
            </div>
          </div>

          {/* Data strip */}
          <div className="mt-5 grid grid-cols-2 sm:grid-cols-5 divide-x divide-line rounded-2xl border border-line bg-surface overflow-hidden">
            {stats.map((s) => (
              <div key={s.label} className="px-4 py-3">
                <div className="font-serif text-2xl font-semibold tracking-tight text-plum-700">{s.value}</div>
                <div className="text-[11px] uppercase tracking-wide text-muted mt-0.5">{s.label}</div>
              </div>
            ))}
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
