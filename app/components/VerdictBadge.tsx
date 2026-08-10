const MAP: Record<string, { label: string; cls: string; dot: string }> = {
  supported:   { label: "Supported",   cls: "bg-strong-bg text-strong-fg", dot: "bg-strong-dot" },
  partial:     { label: "Partial",     cls: "bg-trad-bg text-trad-fg",     dot: "bg-trad-dot" },
  unsupported: { label: "Unsupported", cls: "bg-anec-bg text-anec-fg",     dot: "bg-anec-dot" },
  positioning: { label: "Positioning", cls: "bg-plum-50 text-plum-700",    dot: "bg-plum-400" },
};

export default function VerdictBadge({ verdict }: { verdict: string }) {
  const v = MAP[verdict] || MAP.positioning;
  return (
    <span className={`pill ${v.cls}`}>
      <span className={`h-1.5 w-1.5 rounded-full ${v.dot}`} /> {v.label}
    </span>
  );
}

// A slim proportional bar of the four verdict types.
export function VerdictBar({ v }: { v: { supported: number; partial: number; unsupported: number; positioning: number } }) {
  const total = v.supported + v.partial + v.unsupported + v.positioning;
  if (!total) return <span className="text-[11px] text-muted">no claims checked yet</span>;
  const seg = [
    { n: v.supported, cls: "bg-strong-dot" },
    { n: v.partial, cls: "bg-trad-dot" },
    { n: v.unsupported, cls: "bg-anec-dot" },
    { n: v.positioning, cls: "bg-plum-400" },
  ].filter((s) => s.n > 0);
  return (
    <div className="flex h-1.5 w-full gap-[2px] overflow-hidden rounded-full bg-canvas">
      {seg.map((s, i) => (
        <div key={i} className={s.cls} style={{ width: `${(s.n / total) * 100}%` }} />
      ))}
    </div>
  );
}
