"use client";

import { useEffect, useMemo, useState } from "react";
import Link from "next/link";
import { MARKETS, TOPIC_LABELS, stageLabel } from "@/lib/types";
import type { LiteClaim, ProductRow } from "@/lib/data";
import Advisor from "./Advisor";

const DUE_KEY = "whkb_due";

const EV_DOT: Record<string, string> = {
  strong_evidence: "bg-strong-dot", traditional_practice: "bg-trad-dot", anecdotal: "bg-anec-dot",
};

const PP_STAGES = [
  { code: "postpartum_early", label: "Early recovery", note: "0–6 weeks" },
  { code: "postpartum_months_1_3", label: "Months 1–3", note: "Settling in" },
  { code: "postpartum_months_4_12", label: "Months 4–12", note: "The first year" },
];

function weekToStage(week: number): string {
  if (week <= 13) return "pregnancy_t1";
  if (week <= 27) return "pregnancy_t2";
  return "pregnancy_t3";
}
function trimesterLabel(week: number): string {
  if (week <= 13) return "First trimester";
  if (week <= 27) return "Second trimester";
  return "Third trimester";
}
function flag(code: string) { return MARKETS.find((m) => m.code === code)?.flag ?? ""; }

export default function WeekJourney({ claimsByStage, catalog = [], concerns = [] }: { claimsByStage: Record<string, LiteClaim[]>; catalog?: ProductRow[]; concerns?: { slug: string; name: string }[] }) {
  const [phase, setPhase] = useState<"pregnancy" | "postpartum">("pregnancy");
  const [week, setWeek] = useState(12);
  const [ppStage, setPpStage] = useState("postpartum_early");
  const [due, setDue] = useState("");
  const [fromDue, setFromDue] = useState(false);

  // Load a saved due date and jump to the current week/stage.
  useEffect(() => {
    const saved = localStorage.getItem(DUE_KEY) || "";
    if (saved) { setDue(saved); applyDue(saved); }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  function applyDue(value: string) {
    const dueMs = Date.parse(value);
    if (Number.isNaN(dueMs)) return;
    const diffDays = (dueMs - Date.now()) / 86400000;
    setFromDue(true);
    if (diffDays > 0) {
      const w = Math.min(40, Math.max(1, Math.round(40 - diffDays / 7)));
      setPhase("pregnancy"); setWeek(w);
    } else {
      const weeksSince = -diffDays / 7;
      setPhase("postpartum");
      setPpStage(weeksSince < 6 ? "postpartum_early" : weeksSince < 13 ? "postpartum_months_1_3" : "postpartum_months_4_12");
    }
  }

  function onDueChange(value: string) {
    setDue(value);
    if (value) { localStorage.setItem(DUE_KEY, value); applyDue(value); }
    else { localStorage.removeItem(DUE_KEY); setFromDue(false); }
  }

  const stageCode = phase === "pregnancy" ? weekToStage(week) : ppStage;
  const claims = claimsByStage[stageCode] || [];

  // Group by topic, keeping the sorted order (clinical/warning first).
  const groups = useMemo(() => {
    const map = new Map<string, LiteClaim[]>();
    for (const c of claims) (map.get(c.topic_domain) ?? map.set(c.topic_domain, []).get(c.topic_domain)!).push(c);
    return Array.from(map.entries());
  }, [claims]);

  const progress = phase === "pregnancy" ? (week / 40) * 100 : 100;

  return (
    <div>
      {/* Controls */}
      <div className="card p-5 mb-6">
        <div className="flex flex-wrap items-end justify-between gap-4">
          <div>
            <label className="block text-xs font-medium uppercase tracking-wide text-muted mb-1.5">Your due date (optional)</label>
            <input
              type="date"
              value={due}
              onChange={(e) => onDueChange(e.target.value)}
              className="rounded-xl border border-line bg-surface px-3 py-2 text-sm outline-none focus:border-plum-400"
            />
            <p className="mt-1 text-[11px] text-muted">Saved on this device only. Jumps you to the right week.</p>
          </div>
          <div className="inline-flex rounded-xl border border-line bg-surface p-1">
            {(["pregnancy", "postpartum"] as const).map((ph) => (
              <button key={ph} onClick={() => { setPhase(ph); setFromDue(false); }}
                className={`rounded-lg px-3 py-1.5 text-sm font-medium capitalize transition-colors ${phase === ph ? "bg-plum-600 text-white" : "text-muted hover:text-ink"}`}>
                {ph}
              </button>
            ))}
          </div>
        </div>

        {phase === "pregnancy" ? (
          <div className="mt-5">
            <div className="flex items-baseline justify-between">
              <div className="font-serif text-2xl font-semibold tracking-tight">
                Week {week} <span className="text-base font-normal text-muted">· {trimesterLabel(week)}</span>
              </div>
              {fromDue && <span className="pill bg-plum-50 text-plum-700 text-[11px]">You&apos;re here</span>}
            </div>
            <div className="mt-3 h-2 w-full overflow-hidden rounded-full bg-line">
              <div className="h-full rounded-full bg-plum-500 transition-all" style={{ width: `${progress}%` }} />
            </div>
            <input
              type="range" min={1} max={40} value={week}
              onChange={(e) => { setWeek(Number(e.target.value)); setFromDue(false); }}
              aria-label="Pregnancy week"
              className="mt-3 w-full accent-plum-600"
            />
            <div className="flex justify-between text-[10px] text-muted"><span>Week 1</span><span>Week 20</span><span>Week 40</span></div>
          </div>
        ) : (
          <div className="mt-5 grid gap-2 sm:grid-cols-3">
            {PP_STAGES.map((s) => (
              <button key={s.code} onClick={() => { setPpStage(s.code); setFromDue(false); }}
                className={`rounded-xl border p-3 text-left transition-colors ${ppStage === s.code ? "border-plum-400 bg-plum-50" : "border-line bg-surface hover:border-plum-300"}`}>
                <div className={`text-sm font-semibold ${ppStage === s.code ? "text-plum-700" : "text-ink"}`}>{s.label}</div>
                <div className="text-[11px] text-muted">{s.note}</div>
              </button>
            ))}
          </div>
        )}
      </div>

      {/* Your plan — the advisor, matched to this stage */}
      {catalog.length > 0 && (
        <div className="mb-8">
          <Advisor stageCode={stageCode} catalog={catalog} concerns={concerns} />
        </div>
      )}

      {/* Stage content — the verified guidance for this stage */}
      <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
        <h2 className="font-serif text-xl font-semibold tracking-tight">What to know at {stageLabel(stageCode)}</h2>
        <div className="flex items-center gap-3 text-sm">
          <span className="text-muted">{claims.length} verified {claims.length === 1 ? "entry" : "entries"}</span>
          <Link href={`/database?stage=${stageCode}`} className="text-plum-700 hover:underline">Open in database →</Link>
        </div>
      </div>

      {claims.length === 0 ? (
        <div className="card p-8 text-center text-muted">No verified entries for this stage yet.</div>
      ) : (
        <div className="space-y-6">
          {groups.map(([topic, list]) => {
            const isClinical = topic === "medical_clinical";
            return (
              <section key={topic} className={`rounded-2xl border p-4 ${isClinical ? "border-anec-fg/25 bg-anec-bg/40" : "border-line bg-surface"}`}>
                <div className="mb-2 flex items-center gap-2">
                  <h3 className="text-sm font-semibold">{TOPIC_LABELS[topic]?.label ?? topic}</h3>
                  {isClinical && <span className="pill bg-anec-bg text-anec-fg text-[10px]">watch for these</span>}
                </div>
                <div className="space-y-1.5">
                  {list.map((c) => (
                    <Link key={c.id} href={`/claim/${c.id}`} className="flex items-start gap-2.5 rounded-lg px-2 py-1.5 hover:bg-canvas transition-colors">
                      <span className={`mt-1.5 h-2 w-2 shrink-0 rounded-full ${EV_DOT[c.evidence_level] || "bg-ink/30"}`} />
                      <div className="min-w-0">
                        <p className="text-sm font-medium leading-snug text-ink">{c.title || c.statement}</p>
                        <p className="text-[11px] text-muted">{flag(c.market)} {c.market}</p>
                      </div>
                    </Link>
                  ))}
                </div>
              </section>
            );
          })}
        </div>
      )}

      <p className="mt-8 rounded-xl border border-line bg-surface px-4 py-3 text-[13px] text-muted">
        This maps your stage to the verified guidance in the knowledge base. It is not personal medical advice.
        For anything urgent, contact your care provider. Guidance also varies by country. Use the market flags and the{" "}
        <Link href="/compare" className="text-plum-700 underline underline-offset-2">Compare</Link> view.
      </p>
    </div>
  );
}
