"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { MARKETS } from "@/lib/types";
import type { JourneyStageData } from "@/lib/data";

interface StageMeta { code: string; label: string; timeframe: string; icon: string; phase: string }
const STAGES: StageMeta[] = [
  { code: "preconception", label: "Preconception", timeframe: "Before pregnancy", icon: "🌱", phase: "Pregnancy" },
  { code: "pregnancy_t1", label: "First trimester", timeframe: "Weeks 1–12", icon: "🤍", phase: "Pregnancy" },
  { code: "pregnancy_t2", label: "Second trimester", timeframe: "Weeks 13–26", icon: "🌸", phase: "Pregnancy" },
  { code: "pregnancy_t3", label: "Third trimester", timeframe: "Weeks 27–40", icon: "🤰", phase: "Pregnancy" },
  { code: "postpartum_early", label: "Early recovery", timeframe: "0–6 weeks", icon: "🩹", phase: "Postpartum" },
  { code: "postpartum_months_1_3", label: "Months 1–3", timeframe: "Settling in", icon: "🍼", phase: "Postpartum" },
  { code: "postpartum_months_4_12", label: "Months 4–12", timeframe: "The first year", icon: "👶", phase: "Postpartum" },
];

// A distinct ambient palette per stage — the background shifts as you scroll.
const AMBIENT: Record<string, { bg: string; blobA: string; blobB: string }> = {
  preconception:          { bg: "from-[#e9f9f0] via-[#d7f3e4] to-[#eafaf3]", blobA: "bg-emerald-300/40", blobB: "bg-teal-200/40" },
  pregnancy_t1:           { bg: "from-[#fdeef3] via-[#fbe0ea] to-[#fef1f5]", blobA: "bg-pink-300/40",    blobB: "bg-rose-200/40" },
  pregnancy_t2:           { bg: "from-[#f7ecf5] via-[#efd9ec] to-[#f9eef7]", blobA: "bg-fuchsia-300/35", blobB: "bg-purple-300/35" },
  pregnancy_t3:           { bg: "from-[#fdf3e6] via-[#f9e4c6] to-[#fef5ea]", blobA: "bg-amber-300/40",   blobB: "bg-orange-200/40" },
  postpartum_early:       { bg: "from-[#e7f6f6] via-[#ccecec] to-[#eaf7f7]", blobA: "bg-teal-300/40",    blobB: "bg-cyan-200/40" },
  postpartum_months_1_3:  { bg: "from-[#efeefb] via-[#ded9f6] to-[#f2f0fc]", blobA: "bg-indigo-300/35",  blobB: "bg-violet-200/40" },
  postpartum_months_4_12: { bg: "from-[#fdf6e2] via-[#f6ecc0] to-[#fef8e8]", blobA: "bg-yellow-300/40",  blobB: "bg-amber-200/40" },
};

const EV: Record<string, string> = {
  strong_evidence: "bg-strong-dot", traditional_practice: "bg-trad-dot", anecdotal: "bg-anec-dot",
};

export default function ImmersiveJourney({
  data, startIndex, onClose,
}: {
  data: Record<string, JourneyStageData>;
  startIndex: number;
  onClose: () => void;
}) {
  const scroller = useRef<HTMLDivElement | null>(null);
  const sectionRefs = useRef<(HTMLElement | null)[]>([]);
  const [active, setActive] = useState(startIndex);

  // Lock body scroll while open.
  useEffect(() => {
    const prev = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    return () => { document.body.style.overflow = prev; };
  }, []);

  // Jump to the stage the user clicked.
  useEffect(() => {
    sectionRefs.current[startIndex]?.scrollIntoView({ behavior: "instant" as ScrollBehavior });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Track which stage is most in view.
  useEffect(() => {
    const io = new IntersectionObserver(
      (entries) => {
        entries.forEach((e) => {
          if (e.isIntersecting) {
            const idx = Number((e.target as HTMLElement).dataset.idx);
            setActive(idx);
          }
        });
      },
      { root: scroller.current, threshold: 0.6 }
    );
    sectionRefs.current.forEach((el) => el && io.observe(el));
    return () => io.disconnect();
  }, []);

  // Esc closes.
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === "Escape" && onClose();
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose]);

  function goTo(i: number) {
    sectionRefs.current[i]?.scrollIntoView({ behavior: "smooth" });
  }

  return (
    <div className="fixed inset-0 z-[60]" data-no-translate>
      {/* Close */}
      <button
        onClick={onClose}
        className="fixed top-5 right-5 z-[70] grid h-10 w-10 place-items-center rounded-full bg-white/70 text-ink backdrop-blur hover:bg-white shadow-card"
        aria-label="Close immersive view"
      >
        ✕
      </button>

      {/* Progress rail */}
      <div className="fixed right-5 top-1/2 -translate-y-1/2 z-[70] hidden md:flex flex-col gap-2.5">
        {STAGES.map((s, i) => (
          <button
            key={s.code}
            onClick={() => goTo(i)}
            title={s.label}
            className={`h-2.5 w-2.5 rounded-full transition-all ${i === active ? "bg-plum-600 scale-125" : "bg-ink/25 hover:bg-ink/50"}`}
          />
        ))}
      </div>

      <div ref={scroller} className="h-full overflow-y-auto snap-y snap-mandatory scroll-smooth">
        {STAGES.map((s, i) => {
          const d = data[s.code];
          const amb = AMBIENT[s.code];
          const total = d?.count ?? 0;
          const ev = d?.evidence ?? { strong_evidence: 0, traditional_practice: 0, anecdotal: 0 };
          const segs = (["strong_evidence", "traditional_practice", "anecdotal"] as const).filter((k) => ev[k] > 0);
          return (
            <section
              key={s.code}
              data-idx={i}
              ref={(el) => { sectionRefs.current[i] = el; }}
              className={`relative h-full min-h-screen snap-start grid place-items-center overflow-hidden bg-gradient-to-br ${amb.bg}`}
            >
              <div className={`ambient-blob pointer-events-none absolute -top-24 -left-16 h-80 w-80 rounded-full blur-3xl ${amb.blobA}`} />
              <div className={`ambient-blob-2 pointer-events-none absolute -bottom-24 -right-10 h-96 w-96 rounded-full blur-3xl ${amb.blobB}`} />

              <div className="relative w-full max-w-2xl px-6 rise-in">
                <div className="text-[11px] font-medium uppercase tracking-[0.2em] text-ink/50 mb-3">
                  {s.phase} · Stage {i + 1} of {STAGES.length}
                </div>
                <div className="flex items-center gap-4 mb-4">
                  <span className="grid h-16 w-16 place-items-center rounded-3xl bg-white/70 backdrop-blur text-3xl shadow-card">{s.icon}</span>
                  <div>
                    <h2 className="font-serif text-4xl md:text-5xl font-semibold tracking-tight leading-none">{s.label}</h2>
                    <p className="text-ink/60 mt-1">{s.timeframe}</p>
                  </div>
                </div>

                {total > 0 ? (
                  <div className="rounded-3xl bg-white/60 backdrop-blur-md border border-white/60 p-6 shadow-card">
                    <div className="flex flex-wrap items-center justify-between gap-3 mb-4">
                      <div className="text-sm text-ink/70">
                        <strong className="text-ink">{total}</strong> verified entries ·{" "}
                        <strong className="text-ink">{d!.markets.length}</strong> markets
                      </div>
                      <div className="flex gap-1">
                        {MARKETS.filter((m) => d!.markets.includes(m.code)).map((m) => (
                          <span key={m.code} title={m.label} className="text-lg">{m.flag}</span>
                        ))}
                      </div>
                    </div>
                    {segs.length > 0 && (
                      <div className="flex h-2 w-full gap-[2px] overflow-hidden rounded-full bg-white/50 mb-4">
                        {segs.map((k) => (
                          <div key={k} className={EV[k]} style={{ width: `${(ev[k] / total) * 100}%` }} />
                        ))}
                      </div>
                    )}
                    <div className="space-y-2.5">
                      {(d!.topClaims || []).map((c) => (
                        <Link
                          key={c.id}
                          href={`/claim/${c.id}`}
                          className="flex gap-2.5 rounded-xl px-3 py-2 hover:bg-white/70 transition-colors"
                        >
                          <span className={`mt-1.5 h-2 w-2 shrink-0 rounded-full ${EV[c.evidence_level] || "bg-ink/30"}`} />
                          <div className="min-w-0">
                            <p className="text-sm leading-snug text-ink/90">{c.statement}</p>
                            <p className="text-[11px] text-ink/50 mt-0.5">{c.market}{c.source ? ` · ${c.source}` : ""}</p>
                          </div>
                        </Link>
                      ))}
                    </div>
                    <Link href={`/database?stage=${s.code}`} className="mt-4 inline-flex items-center gap-1 text-sm font-medium text-plum-700 hover:underline">
                      Open all {total} in the database →
                    </Link>
                  </div>
                ) : (
                  <div className="rounded-3xl bg-white/50 backdrop-blur-md border border-white/60 p-6 shadow-card text-ink/60">
                    Content for this stage is in progress.
                  </div>
                )}

                {i < STAGES.length - 1 && (
                  <div className="mt-6 flex items-center gap-2 text-ink/50 text-sm animate-pulse">
                    <span>Scroll</span><span className="text-lg">↓</span>
                  </div>
                )}
              </div>
            </section>
          );
        })}
      </div>
    </div>
  );
}
