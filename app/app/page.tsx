import Nav from "@/components/Nav";
import Link from "next/link";
import { getStageRollup, StageRollup } from "@/lib/data";
import { MARKETS, TOPIC_LABELS } from "@/lib/types";

export const dynamic = "force-dynamic";

// The journey, in order. Timeframes + icons give the map its spine.
// (Deeper stage content — Parts B & C — fills in behind these nodes.)
interface StageMeta {
  code: string;
  label: string;
  timeframe: string;
  icon: string;
}
const PHASES: { phase: string; blurb: string; stages: StageMeta[] }[] = [
  {
    phase: "Pregnancy",
    blurb: "Trimester by trimester — physical, hormonal, nutritional and emotional change.",
    stages: [
      { code: "preconception", label: "Preconception", timeframe: "Before pregnancy", icon: "🌱" },
      { code: "pregnancy_t1", label: "First trimester", timeframe: "Weeks 1–12", icon: "🤍" },
      { code: "pregnancy_t2", label: "Second trimester", timeframe: "Weeks 13–26", icon: "🌸" },
      { code: "pregnancy_t3", label: "Third trimester", timeframe: "Weeks 27–40", icon: "🤰" },
    ],
  },
  {
    phase: "Postpartum",
    blurb: "Early recovery through the first year — the stage most brands skip.",
    stages: [
      { code: "postpartum_early", label: "Early recovery", timeframe: "0–6 weeks", icon: "🩹" },
      { code: "postpartum_months_1_3", label: "Months 1–3", timeframe: "Settling in", icon: "🍼" },
      { code: "postpartum_months_4_12", label: "Months 4–12", timeframe: "The first year", icon: "👶" },
    ],
  },
];

export default async function JourneyPage() {
  const rollup = await getStageRollup();
  const totalVerified = Object.values(rollup).reduce((n, r) => n + r.count, 0);

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        {/* Hero */}
        <section className="mb-10">
          <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">The verified journey</p>
          <h1 className="font-serif text-3xl md:text-4xl font-semibold tracking-tight max-w-3xl leading-[1.1]">
            Walk the pregnancy &amp; postpartum journey —{" "}
            <span className="text-plum-700">every stage backed by checked, sourced evidence.</span>
          </h1>
          <p className="mt-4 text-muted max-w-2xl">
            A living map from preconception through the first year, across the US, Europe, China and
            Australia. Click any stage to open its verified entries. Where guidance differs by market,
            the map shows it rather than flattening it.
          </p>
          <div className="mt-5 flex flex-wrap items-center gap-3">
            <Link href="/database" className="btn-primary">Browse the full database →</Link>
            <Link href="/chat" className="inline-flex items-center gap-2 rounded-xl border border-line bg-surface px-4 py-2.5 text-sm font-medium hover:border-plum-400 transition-colors">
              Ask the chatbot
            </Link>
            <span className="text-sm text-muted">
              <strong className="text-ink">{totalVerified}</strong> verified entries and growing
            </span>
          </div>
        </section>

        {/* Legend */}
        <div className="flex flex-wrap items-center gap-x-5 gap-y-2 text-xs text-muted mb-8">
          <span className="inline-flex items-center gap-1.5"><span className="h-2 w-2 rounded-full bg-strong-dot" /> Strong evidence</span>
          <span className="inline-flex items-center gap-1.5"><span className="h-2 w-2 rounded-full bg-trad-dot" /> Traditional practice</span>
          <span className="inline-flex items-center gap-1.5"><span className="h-2 w-2 rounded-full bg-anec-dot" /> Anecdotal</span>
          <span className="text-line">|</span>
          <span>Click a stage to explore its verified entries</span>
        </div>

        {/* The map */}
        {PHASES.map((p) => (
          <section key={p.phase} className="mb-12">
            <div className="flex items-baseline gap-3 mb-1">
              <h2 className="text-lg font-semibold tracking-tight">{p.phase}</h2>
            </div>
            <p className="text-sm text-muted mb-5 max-w-2xl">{p.blurb}</p>

            {/* Connected stage nodes: a path on desktop, a stack on mobile */}
            <div className="relative">
              <div className="hidden md:block absolute left-6 right-6 top-7 h-0.5 bg-gradient-to-r from-plum-100 via-plum-400/70 to-plum-100" aria-hidden />
              <div className="relative grid grid-cols-1 sm:grid-cols-2 md:grid-cols-4 gap-4">
                {p.stages.map((s) => (
                  <StageNode key={s.code} meta={s} roll={rollup[s.code]} />
                ))}
                {/* pad postpartum row to keep the 4-col rhythm on desktop */}
                {p.stages.length < 4 &&
                  Array.from({ length: 4 - p.stages.length }).map((_, i) => (
                    <div key={`pad-${i}`} className="hidden md:block" aria-hidden />
                  ))}
              </div>
            </div>
          </section>
        ))}

        {/* Future lifecycle — reflects the roadmap without over-promising */}
        <section className="card p-5 mb-10">
          <div className="text-xs font-medium uppercase tracking-wide text-muted mb-2">Built to grow</div>
          <p className="text-sm text-muted max-w-3xl">
            This foundation extends up the full women&apos;s-health lifecycle. Coming stages —
          </p>
          <div className="mt-3 flex flex-wrap gap-2">
            {["Preconception & fertility", "Menstrual health", "Perimenopause", "Menopause", "Long-term wellness"].map((t) => (
              <span key={t} className="pill bg-canvas border border-line text-muted">{t}</span>
            ))}
          </div>
        </section>

        <footer className="mt-6 border-t border-line pt-6 text-[11px] text-muted">
          Evidence-strength curation, not medical advice. Verify with a qualified clinician.
        </footer>
      </main>
    </>
  );
}

function StageNode({ meta, roll }: { meta: StageMeta; roll?: StageRollup }) {
  const count = roll?.count ?? 0;
  const domains = roll?.domains ?? [];
  const markets = roll?.markets ?? [];
  const active = count > 0;

  return (
    <Link
      href={active ? `/database?stage=${meta.code}` : "/database"}
      className={`group relative rounded-2xl border p-4 transition-all ${
        active
          ? "bg-surface border-line shadow-card hover:-translate-y-0.5 hover:border-plum-400"
          : "bg-surface/60 border-dashed border-line hover:border-plum-400"
      }`}
    >
      {/* node dot sitting on the path */}
      <div className="flex items-center justify-between">
        <span className={`grid h-11 w-11 place-items-center rounded-full text-lg ring-4 ring-canvas ${active ? "bg-plum-50" : "bg-canvas border border-line"}`}>
          {meta.icon}
        </span>
        {active ? (
          <span className="pill bg-plum-50 text-plum-700">{count} verified</span>
        ) : (
          <span className="pill bg-canvas border border-line text-muted">Mapping…</span>
        )}
      </div>

      <div className="mt-3">
        <div className="font-semibold tracking-tight group-hover:text-plum-700">{meta.label}</div>
        <div className="text-xs text-muted">{meta.timeframe}</div>
      </div>

      {/* domain coverage */}
      {domains.length > 0 ? (
        <div className="mt-3 flex flex-wrap gap-1.5">
          {domains.slice(0, 4).map((d) => (
            <span key={d} className="inline-flex items-center gap-1 text-[11px] text-muted" title={TOPIC_LABELS[d]?.label ?? d}>
              <span>{TOPIC_LABELS[d]?.icon ?? "•"}</span>
            </span>
          ))}
        </div>
      ) : (
        <p className="mt-3 text-[11px] text-muted">Content in progress (Parts B–C)</p>
      )}

      {/* market coverage */}
      {markets.length > 0 && (
        <div className="mt-3 flex items-center gap-1 border-t border-line pt-3">
          {MARKETS.filter((m) => markets.includes(m.code)).map((m) => (
            <span key={m.code} className="text-sm" title={m.label}>{m.flag}</span>
          ))}
          <span className="ml-1 text-[11px] text-muted">
            {markets.length} market{markets.length > 1 ? "s" : ""}
          </span>
        </div>
      )}
    </Link>
  );
}
