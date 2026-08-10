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

// A distinct ambient palette per stage — the background shifts as you scroll,
// with drifting aurora fields, glossy floating orbs and particles for depth.
const AMBIENT: Record<string, { bg: string; tones: [string, string, string] }> = {
  preconception:          { bg: "from-[#e9f9f0] via-[#d7f3e4] to-[#eafaf3]", tones: ["#6ee7b7", "#5eead4", "#34d399"] },
  pregnancy_t1:           { bg: "from-[#fdeef3] via-[#fbe0ea] to-[#fef1f5]", tones: ["#f9a8d4", "#fda4af", "#f472b6"] },
  pregnancy_t2:           { bg: "from-[#f7ecf5] via-[#efd9ec] to-[#f9eef7]", tones: ["#e9a8f0", "#d8b4fe", "#c084fc"] },
  pregnancy_t3:           { bg: "from-[#fdf3e6] via-[#f9e4c6] to-[#fef5ea]", tones: ["#fcd34d", "#fdba74", "#fbbf24"] },
  postpartum_early:       { bg: "from-[#e7f6f6] via-[#ccecec] to-[#eaf7f7]", tones: ["#67e8f9", "#5eead4", "#22d3ee"] },
  postpartum_months_1_3:  { bg: "from-[#efeefb] via-[#ded9f6] to-[#f2f0fc]", tones: ["#a5b4fc", "#c4b5fd", "#818cf8"] },
  postpartum_months_4_12: { bg: "from-[#fdf6e2] via-[#f6ecc0] to-[#fef8e8]", tones: ["#fde68a", "#fcd34d", "#facc15"] },
};

function AmbientLayer({ tones }: { tones: [string, string, string] }) {
  return (
    <div className="pointer-events-none absolute inset-0 overflow-hidden" style={{ perspective: "1000px" }}>
      {/* drifting aurora fields */}
      <span className="drift-a absolute -top-40 -left-32 h-[32rem] w-[32rem] rounded-full blur-3xl" style={{ background: tones[0], opacity: 0.42, mixBlendMode: "multiply" }} />
      <span className="drift-b absolute top-1/4 -right-40 h-[36rem] w-[36rem] rounded-full blur-3xl" style={{ background: tones[1], opacity: 0.34, mixBlendMode: "multiply" }} />
      <span className="drift-c absolute -bottom-44 left-1/4 h-[30rem] w-[30rem] rounded-full blur-3xl" style={{ background: tones[2], opacity: 0.32, mixBlendMode: "multiply" }} />
      {/* glossy floating 3D orbs */}
      <span className="gloss absolute top-[16%] right-[20%] h-28 w-28 rounded-full" style={{ background: `radial-gradient(circle at 32% 26%, rgba(255,255,255,0.95), ${tones[0]} 52%, ${tones[2]} 100%)`, boxShadow: "0 44px 80px -24px rgba(30,20,40,0.30), inset -7px -9px 22px rgba(0,0,0,0.12)" }} />
      <span className="gloss-2 absolute bottom-[18%] left-[13%] h-20 w-20 rounded-full" style={{ background: `radial-gradient(circle at 30% 30%, rgba(255,255,255,0.95), ${tones[1]} 58%)`, boxShadow: "0 30px 60px -20px rgba(30,20,40,0.26), inset -5px -6px 16px rgba(0,0,0,0.10)" }} />
      <span className="gloss absolute top-[62%] right-[34%] h-12 w-12 rounded-full" style={{ background: `radial-gradient(circle at 30% 30%, rgba(255,255,255,0.95), ${tones[2]} 60%)`, boxShadow: "0 20px 40px -16px rgba(30,20,40,0.22)", animationDelay: "-5s" }} />
      {/* particles */}
      {Array.from({ length: 7 }).map((_, k) => (
        <span key={k} className="twinkle absolute h-1.5 w-1.5 rounded-full bg-white/70" style={{ top: `${12 + k * 11}%`, left: `${(k * 19 + 6) % 92}%`, animationDelay: `${-k * 0.9}s` }} />
      ))}
    </div>
  );
}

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
              <AmbientLayer tones={amb.tones} />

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
                            <p className="text-sm font-medium leading-snug text-ink/90">{c.title}</p>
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
