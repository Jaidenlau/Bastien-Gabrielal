// Shared visual language for ingredient safety & evidence, reusing the site's
// existing evidence tokens (green = safe/strong, amber = caution, red = avoid).

export const SAFETY: Record<string, { label: string; cls: string; dot: string }> = {
  safe: { label: "Safe", cls: "bg-strong-bg text-strong-fg", dot: "bg-strong-dot" },
  caution: { label: "Caution", cls: "bg-trad-bg text-trad-fg", dot: "bg-trad-dot" },
  avoid: { label: "Avoid", cls: "bg-anec-bg text-anec-fg", dot: "bg-anec-dot" },
  insufficient: { label: "Insufficient data", cls: "bg-canvas border border-line text-muted", dot: "bg-line" },
};

export function safety(v: string | null | undefined) {
  return SAFETY[v || "insufficient"] || SAFETY.insufficient;
}

export const EVIDENCE_LABEL: Record<string, string> = {
  strong_evidence: "Strong evidence",
  traditional_practice: "Traditional practice",
  anecdotal: "Anecdotal",
};
