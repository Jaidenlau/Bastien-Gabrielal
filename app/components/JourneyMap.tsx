"use client";

import { useMemo, useState } from "react";
import Link from "next/link";
import { MARKETS } from "@/lib/types";
import type { JourneyStageData } from "@/lib/data";
import ImmersiveJourney from "./ImmersiveJourney";

interface StageMeta {
  code: string;
  label: string;
  timeframe: string;
  icon: string;
  phase: "Pregnancy" | "Postpartum";
}

const STAGES: StageMeta[] = [
  { code: "preconception", label: "Preconception", timeframe: "Before pregnancy", icon: "🌱", phase: "Pregnancy" },
  { code: "pregnancy_t1", label: "First trimester", timeframe: "Weeks 1–12", icon: "🤍", phase: "Pregnancy" },
  { code: "pregnancy_t2", label: "Second trimester", timeframe: "Weeks 13–26", icon: "🌸", phase: "Pregnancy" },
  { code: "pregnancy_t3", label: "Third trimester", timeframe: "Weeks 27–40", icon: "🤰", phase: "Pregnancy" },
  { code: "postpartum_early", label: "Early recovery", timeframe: "0–6 weeks", icon: "🩹", phase: "Postpartum" },
  { code: "postpartum_months_1_3", label: "Months 1–3", timeframe: "Settling in", icon: "🍼", phase: "Postpartum" },
  { code: "postpartum_months_4_12", label: "Months 4–12", timeframe: "The first year", icon: "👶", phase: "Postpartum" },
];

const EV = {
  strong_evidence: { label: "Strong", cls: "bg-strong-dot", fg: "text-strong-fg", bg: "bg-strong-bg" },
  traditional_practice: { label: "Traditional", cls: "bg-trad-dot", fg: "text-trad-fg", bg: "bg-trad-bg" },
  anecdotal: { label: "Anecdotal", cls: "bg-anec-dot", fg: "text-anec-fg", bg: "bg-anec-bg" },
};

function catmullRom(points: { x: number; y: number }[]): string {
  if (points.length < 2) return "";
  const p = points;
  let d = `M ${p[0].x} ${p[0].y}`;
  for (let i = 0; i < p.length - 1; i++) {
    const p0 = p[i - 1] || p[i];
    const p1 = p[i];
    const p2 = p[i + 1];
    const p3 = p[i + 2] || p2;
    const c1x = p1.x + (p2.x - p0.x) / 6;
    const c1y = p1.y + (p2.y - p0.y) / 6;
    const c2x = p2.x - (p3.x - p1.x) / 6;
    const c2y = p2.y - (p3.y - p1.y) / 6;
    d += ` C ${c1x.toFixed(2)} ${c1y.toFixed(2)}, ${c2x.toFixed(2)} ${c2y.toFixed(2)}, ${p2.x} ${p2.y}`;
  }
  return d;
}

export default function JourneyMap({ data }: { data: Record<string, JourneyStageData> }) {
  const firstWithContent = STAGES.find((s) => (data[s.code]?.count ?? 0) > 0)?.code || STAGES[0].code;
  const [selected, setSelected] = useState(firstWithContent);
  const maxCount = Math.max(1, ...STAGES.map((s) => data[s.code]?.count ?? 0));

  // Node positions along a gentle winding trail (viewBox 0..100 in both axes).
  const nodes = useMemo(() => {
    const n = STAGES.length;
    return STAGES.map((s, i) => ({
      stage: s,
      x: 7 + (i * 86) / (n - 1),
      y: 50 + 27 * Math.sin(i * 0.95 + 0.4),
    }));
  }, []);
  const pathD = useMemo(() => catmullRom(nodes.map((p) => ({ x: p.x, y: p.y }))), [nodes]);

  const sel = data[selected];
  const selMeta = STAGES.find((s) => s.code === selected)!;
  const selectedIdx = Math.max(0, STAGES.findIndex((s) => s.code === selected));
  const [immersiveAt, setImmersiveAt] = useState<number | null>(null);

  return (
    <div>
      {/* ---- The map ---- */}
      <div className="relative rounded-3xl border border-line bg-gradient-to-b from-plum-50/60 to-surface overflow-hidden">
        {/* faint dotted texture */}
        <div
          className="pointer-events-none absolute inset-0 opacity-[0.4]"
          style={{ backgroundImage: "radial-gradient(circle, #EAE4DD 1px, transparent 1px)", backgroundSize: "22px 22px" }}
          aria-hidden
        />
        {/* phase labels */}
        <div className="relative z-10 flex justify-between px-6 pt-5 text-[11px] font-medium uppercase tracking-widest text-plum-600/70">
          <span>Pregnancy</span>
          <span>Postpartum</span>
        </div>

        {/* Desktop: SVG winding trail with nodes */}
        <div className="relative hidden md:block h-[300px]">
          <svg className="absolute inset-0 h-full w-full" viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden>
            <defs>
              <linearGradient id="trail" x1="0" y1="0" x2="1" y2="0">
                <stop offset="0%" stopColor="#EBD9E4" />
                <stop offset="50%" stopColor="#A96E8E" />
                <stop offset="100%" stopColor="#7C3F62" />
              </linearGradient>
            </defs>
            <path d={pathD} fill="none" stroke="#EBD9E4" strokeWidth="7" strokeLinecap="round" vectorEffect="non-scaling-stroke" />
            <path
              d={pathD}
              fill="none"
              stroke="url(#trail)"
              strokeWidth="2.5"
              strokeLinecap="round"
              strokeDasharray="1 6"
              vectorEffect="non-scaling-stroke"
              className="journey-flow"
            />
          </svg>
          {nodes.map(({ stage, x, y }) => (
            <StageNode
              key={stage.code}
              meta={stage}
              d={data[stage.code]}
              maxCount={maxCount}
              selected={selected === stage.code}
              onSelect={() => setSelected(stage.code)}
              style={{ left: `${x}%`, top: `${y}%` }}
            />
          ))}
        </div>

        {/* Mobile: vertical trail */}
        <div className="md:hidden px-4 py-4 space-y-1.5">
          {STAGES.map((stage) => {
            const d = data[stage.code];
            const active = selected === stage.code;
            return (
              <button
                key={stage.code}
                onClick={() => setSelected(stage.code)}
                className={`flex w-full items-center gap-3 rounded-xl border px-3 py-2.5 text-left transition-colors ${
                  active ? "border-plum-400 bg-plum-50" : "border-line bg-surface"
                }`}
              >
                <span className="grid h-9 w-9 shrink-0 place-items-center rounded-full bg-plum-50 text-base">{stage.icon}</span>
                <div className="min-w-0 flex-1">
                  <div className="text-sm font-medium truncate">{stage.label}</div>
                  <div className="text-[11px] text-muted">{stage.timeframe}</div>
                </div>
                <span className="pill bg-plum-50 text-plum-700 shrink-0">{d?.count ?? 0}</span>
              </button>
            );
          })}
        </div>

        {/* legend */}
        <div className="relative z-10 flex flex-wrap items-center gap-x-4 gap-y-1.5 border-t border-line/70 px-6 py-3 text-[11px] text-muted">
          <span className="inline-flex items-center gap-1.5"><span className="h-2 w-2 rounded-full bg-strong-dot" /> Strong</span>
          <span className="inline-flex items-center gap-1.5"><span className="h-2 w-2 rounded-full bg-trad-dot" /> Traditional</span>
          <span className="inline-flex items-center gap-1.5"><span className="h-2 w-2 rounded-full bg-anec-dot" /> Anecdotal</span>
          <span className="text-line">•</span>
          <span>Bigger node = more verified evidence · click a stage</span>
          <button
            onClick={() => setImmersiveAt(selectedIdx)}
            className="ml-auto inline-flex items-center gap-1 rounded-full border border-plum-200 bg-plum-50 px-3 py-1 text-[11px] font-medium text-plum-700 hover:bg-plum-100 transition-colors"
          >
            ⤢ Immersive view
          </button>
        </div>
      </div>

      {/* ---- Detail panel for the selected stage ---- */}
      <div className="mt-4 card p-6">
        <StageDetail meta={selMeta} d={sel} onImmersive={() => setImmersiveAt(selectedIdx)} />
      </div>

      {immersiveAt !== null && (
        <ImmersiveJourney data={data} startIndex={immersiveAt} onClose={() => setImmersiveAt(null)} />
      )}
    </div>
  );
}

function StageNode({
  meta,
  d,
  maxCount,
  selected,
  onSelect,
  style,
}: {
  meta: StageMeta;
  d?: JourneyStageData;
  maxCount: number;
  selected: boolean;
  onSelect: () => void;
  style: React.CSSProperties;
}) {
  const count = d?.count ?? 0;
  const size = 46 + Math.round((count / maxCount) * 30); // 46–76px by magnitude
  return (
    <button
      onClick={onSelect}
      style={style}
      className="group absolute -translate-x-1/2 -translate-y-1/2 flex flex-col items-center focus:outline-none"
    >
      <span
        style={{ width: size, height: size }}
        className={`grid place-items-center rounded-full text-lg ring-4 transition-all duration-200 group-hover:-translate-y-0.5 ${
          selected
            ? "bg-plum-600 text-white ring-plum-100 shadow-card scale-105"
            : count > 0
            ? "bg-surface ring-canvas shadow-card group-hover:ring-plum-100"
            : "bg-surface/70 ring-canvas border border-dashed border-line"
        }`}
      >
        {meta.icon}
      </span>
      <span className={`mt-2 whitespace-nowrap text-[11px] font-medium ${selected ? "text-plum-700" : "text-ink"}`}>
        {meta.label}
      </span>
      <span className="text-[10px] text-muted">{count > 0 ? `${count} verified` : "soon"}</span>
    </button>
  );
}

function StageDetail({ meta, d, onImmersive }: { meta: StageMeta; d?: JourneyStageData; onImmersive?: () => void }) {
  if (!d || d.count === 0) {
    return (
      <div className="flex items-center gap-4">
        <span className="grid h-12 w-12 place-items-center rounded-full bg-canvas border border-line text-xl">{meta.icon}</span>
        <div>
          <h3 className="font-semibold tracking-tight">{meta.label}</h3>
          <p className="text-sm text-muted">Content for this stage is in progress (Parts B–C).</p>
        </div>
      </div>
    );
  }
  const total = d.count;
  const segs = (["strong_evidence", "traditional_practice", "anecdotal"] as const).filter((k) => d.evidence[k] > 0);

  return (
    <div>
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div className="flex items-center gap-4">
          <span className="grid h-14 w-14 place-items-center rounded-2xl bg-plum-50 text-2xl">{meta.icon}</span>
          <div>
            <div className="text-[11px] font-medium uppercase tracking-widest text-plum-600">{meta.phase} · {meta.timeframe}</div>
            <h3 className="text-xl font-semibold tracking-tight">{meta.label}</h3>
            <p className="text-sm text-muted mt-0.5">
              <strong className="text-ink">{total}</strong> verified {total === 1 ? "entry" : "entries"} across{" "}
              <strong className="text-ink">{d.markets.length}</strong> market{d.markets.length > 1 ? "s" : ""}
            </p>
          </div>
        </div>
        <div className="flex shrink-0 gap-2">
          {onImmersive && (
            <button onClick={onImmersive} className="inline-flex items-center gap-1 rounded-xl border border-line bg-surface px-3.5 py-2.5 text-sm font-medium hover:border-plum-400 transition-colors">
              ⤢ Expand
            </button>
          )}
          <Link href={`/database?stage=${meta.code}`} className="btn-primary">
            Explore all {total} →
          </Link>
        </div>
      </div>

      {/* Evidence-mix meter */}
      <div className="mt-5">
        <div className="flex h-2.5 w-full gap-[2px] overflow-hidden rounded-full bg-canvas">
          {segs.map((k) => (
            <div
              key={k}
              className={EV[k].cls}
              style={{ width: `${(d.evidence[k] / total) * 100}%` }}
              title={`${EV[k].label}: ${d.evidence[k]}`}
            />
          ))}
        </div>
        <div className="mt-2 flex flex-wrap gap-x-4 gap-y-1 text-[11px] text-muted">
          {segs.map((k) => (
            <span key={k} className="inline-flex items-center gap-1.5">
              <span className={`h-2 w-2 rounded-full ${EV[k].cls}`} /> {EV[k].label} · {d.evidence[k]}
            </span>
          ))}
        </div>
      </div>

      {/* Market coverage */}
      <div className="mt-4 flex flex-wrap items-center gap-1.5">
        <span className="text-[11px] uppercase tracking-wide text-muted mr-1">Markets</span>
        {MARKETS.filter((m) => d.markets.includes(m.code)).map((m) => (
          <span key={m.code} className="pill bg-plum-50 text-plum-700">{m.flag} {m.code}</span>
        ))}
      </div>

      {/* Representative claims — click through to full provenance */}
      <div className="mt-5 space-y-1">
        {d.topClaims.map((c) => (
          <Link
            key={c.id}
            href={`/claim/${c.id}`}
            className="group/c flex gap-3 rounded-lg -mx-2 px-2 py-2 hover:bg-plum-50/50 transition-colors"
          >
            <span className={`mt-1.5 h-2 w-2 shrink-0 rounded-full ${EV[c.evidence_level as keyof typeof EV]?.cls || "bg-line"}`} />
            <div className="min-w-0 flex-1">
              <p className="text-sm font-medium leading-snug">{c.title}</p>
              <p className="text-[11px] text-muted mt-0.5">{c.market}{c.source ? ` · ${c.source}` : ""}</p>
            </div>
            <span className="self-center text-xs text-muted opacity-0 group-hover/c:opacity-100 transition-opacity">→</span>
          </Link>
        ))}
      </div>
    </div>
  );
}
