import Nav from "@/components/Nav";
import Link from "next/link";
import { getPublishedClaims, getConflictClaimIds } from "@/lib/data";
import {
  Claim,
  Market,
  MARKETS,
  LIFE_STAGES,
  TOPIC_LABELS,
  stageLabel,
  topicLabel,
} from "@/lib/types";

export const dynamic = "force-dynamic";

const EV_RANK: Record<string, number> = { strong_evidence: 0, traditional_practice: 1, anecdotal: 2 };
const EV_DOT: Record<string, string> = {
  strong_evidence: "bg-strong-dot",
  traditional_practice: "bg-trad-dot",
  anecdotal: "bg-anec-dot",
};
const EV_LABEL: Record<string, string> = {
  strong_evidence: "Strong evidence",
  traditional_practice: "Traditional practice",
  anecdotal: "Anecdotal",
};

// Sequential intensity for the coverage heatmap — deeper plum = denser coverage.
function heatClass(count: number, max: number): string {
  if (count === 0) return "bg-line/40 text-muted";
  const r = count / Math.max(1, max);
  if (r > 0.75) return "bg-plum-600 text-white";
  if (r > 0.5) return "bg-plum-500 text-white";
  if (r > 0.28) return "bg-plum-400 text-white";
  if (r > 0.12) return "bg-plum-200 text-plum-800";
  return "bg-plum-100 text-plum-700";
}

export default async function ComparePage() {
  const [claims, conflictIds] = await Promise.all([getPublishedClaims(null), getConflictClaimIds()]);

  // --- Coverage heatmap: stage × market -------------------------------------
  const cov = new Map<string, number>(); // `${stage}::${market}` -> count
  const stageTotals = new Map<string, number>();
  const marketTotals = new Map<string, number>();
  for (const c of claims) {
    cov.set(`${c.life_stage}::${c.market}`, (cov.get(`${c.life_stage}::${c.market}`) || 0) + 1);
    stageTotals.set(c.life_stage, (stageTotals.get(c.life_stage) || 0) + 1);
    marketTotals.set(c.market, (marketTotals.get(c.market) || 0) + 1);
  }
  const cellMax = Math.max(1, ...Array.from(cov.values()));

  // --- Evidence distribution per market -------------------------------------
  const dist = new Map<string, { strong_evidence: number; traditional_practice: number; anecdotal: number }>();
  for (const m of MARKETS) dist.set(m.code, { strong_evidence: 0, traditional_practice: 0, anecdotal: 0 });
  for (const c of claims) {
    const d = dist.get(c.market);
    if (d) d[c.evidence_level] = (d[c.evidence_level] || 0) + 1;
  }

  // --- Topic × market matrix, with divergence detection ---------------------
  type Cell = { count: number; dominant: string | null };
  const topicRows = Object.keys(TOPIC_LABELS).map((topic) => {
    const cells = new Map<string, Cell>();
    let anyConflict = false;
    const dominants = new Set<string>();
    for (const m of MARKETS) {
      const inCell = claims.filter((c) => c.topic_domain === topic && c.market === m.code);
      let dominant: string | null = null;
      if (inCell.length) {
        dominant = [...inCell].sort((a, b) => (EV_RANK[a.evidence_level] ?? 9) - (EV_RANK[b.evidence_level] ?? 9))[0].evidence_level;
        dominants.add(dominant);
      }
      if (inCell.some((c) => conflictIds.has(c.id))) anyConflict = true;
      cells.set(m.code, { count: inCell.length, dominant });
    }
    const present = MARKETS.filter((m) => (cells.get(m.code)?.count ?? 0) > 0).length;
    // Divergent = markets disagree on evidence strength, or an explicit conflict exists.
    const divergent = anyConflict || (present >= 2 && dominants.size > 1);
    const total = MARKETS.reduce((n, m) => n + (cells.get(m.code)?.count ?? 0), 0);
    return { topic, cells, present, divergent, total };
  }).filter((r) => r.total > 0)
    .sort((a, b) => Number(b.divergent) - Number(a.divergent) || b.total - a.total);

  const divergentTopics = topicRows.filter((r) => r.divergent).length;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        {/* Hero */}
        <section className="relative mb-6 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#EEF2FB] to-canvas px-6 py-7 md:px-10">
          <div className="pointer-events-none absolute -top-16 -right-8 h-56 w-56 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative flex flex-wrap items-start justify-between gap-4">
            <div>
              <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">Market intelligence</p>
              <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight max-w-2xl leading-tight">
                Compare the four markets side by side
              </h1>
              <p className="mt-2 text-muted max-w-2xl text-sm">
                Where coverage is deep, where it&apos;s thin, and — most importantly — where the markets
                <strong className="text-ink"> disagree</strong>. {divergentTopics} topic{divergentTopics === 1 ? "" : "s"} diverge across markets.
              </p>
            </div>
            <div className="flex gap-2">
              {MARKETS.map((m) => (
                <div key={m.code} className="flex flex-col items-center rounded-xl border border-line bg-surface/80 px-3 py-2">
                  <span className="text-lg leading-none">{m.flag}</span>
                  <span className="mt-1 text-sm font-semibold">{marketTotals.get(m.code) || 0}</span>
                  <span className="text-[10px] uppercase tracking-wide text-muted">{m.code}</span>
                </div>
              ))}
            </div>
          </div>
        </section>

        {/* Coverage heatmap */}
        <section className="card p-5 md:p-6 mb-6">
          <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
            <div>
              <h2 className="text-sm font-semibold tracking-tight">Coverage heatmap</h2>
              <p className="text-xs text-muted mt-0.5">Verified entries by life stage and market. Deeper = denser. Tap a cell to open it.</p>
            </div>
            <div className="flex items-center gap-1.5 text-[10px] text-muted">
              <span>fewer</span>
              <span className="h-3 w-4 rounded bg-plum-100" />
              <span className="h-3 w-4 rounded bg-plum-300" />
              <span className="h-3 w-4 rounded bg-plum-500" />
              <span className="h-3 w-4 rounded bg-plum-600" />
              <span>more</span>
            </div>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full border-separate border-spacing-1 text-sm">
              <thead>
                <tr>
                  <th className="w-44 text-left text-xs font-medium uppercase tracking-wide text-muted"></th>
                  {MARKETS.map((m) => (
                    <th key={m.code} className="px-1 pb-1 text-center text-xs font-medium text-muted">
                      <span className="mr-1">{m.flag}</span>{m.code}
                    </th>
                  ))}
                  <th className="px-1 pb-1 text-center text-xs font-medium text-muted">All</th>
                </tr>
              </thead>
              <tbody>
                {LIFE_STAGES.map((s) => (
                  <tr key={s.code}>
                    <td className="pr-2 text-right text-xs text-muted whitespace-nowrap">{s.label}</td>
                    {MARKETS.map((m) => {
                      const n = cov.get(`${s.code}::${m.code}`) || 0;
                      return (
                        <td key={m.code} className="p-0">
                          <Link
                            href={`/database?market=${m.code}&stage=${s.code}`}
                            className={`grid h-11 place-items-center rounded-lg font-semibold transition-transform hover:scale-[1.06] ${heatClass(n, cellMax)}`}
                            title={`${n} verified · ${m.label} · ${s.label}`}
                          >
                            {n || "·"}
                          </Link>
                        </td>
                      );
                    })}
                    <td className="p-0">
                      <div className="grid h-11 place-items-center rounded-lg bg-canvas font-semibold text-ink">
                        {stageTotals.get(s.code) || 0}
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>

        {/* Evidence distribution per market */}
        <section className="card p-5 md:p-6 mb-6">
          <h2 className="text-sm font-semibold tracking-tight">Evidence mix by market</h2>
          <p className="text-xs text-muted mt-0.5 mb-4">How each market&apos;s verified entries split across evidence strength.</p>
          <div className="grid gap-4 sm:grid-cols-2">
            {MARKETS.map((m) => {
              const d = dist.get(m.code)!;
              const tot = d.strong_evidence + d.traditional_practice + d.anecdotal;
              const segs = (["strong_evidence", "traditional_practice", "anecdotal"] as const).filter((k) => d[k] > 0);
              return (
                <div key={m.code} className="rounded-xl border border-line bg-surface p-4">
                  <div className="mb-2 flex items-center justify-between">
                    <span className="text-sm font-medium">{m.flag} {m.label}</span>
                    <span className="text-xs text-muted">{tot} entries</span>
                  </div>
                  <div className="flex h-2.5 w-full gap-[2px] overflow-hidden rounded-full bg-line/50">
                    {segs.map((k) => (
                      <div key={k} className={EV_DOT[k]} style={{ width: `${(d[k] / Math.max(1, tot)) * 100}%` }} title={`${EV_LABEL[k]}: ${d[k]}`} />
                    ))}
                  </div>
                  <div className="mt-2 flex flex-wrap gap-x-3 gap-y-1 text-[11px] text-muted">
                    <span className="inline-flex items-center gap-1"><span className="h-1.5 w-1.5 rounded-full bg-strong-dot" />{d.strong_evidence} strong</span>
                    <span className="inline-flex items-center gap-1"><span className="h-1.5 w-1.5 rounded-full bg-trad-dot" />{d.traditional_practice} traditional</span>
                    <span className="inline-flex items-center gap-1"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" />{d.anecdotal} anecdotal</span>
                  </div>
                </div>
              );
            })}
          </div>
        </section>

        {/* Topic × market matrix */}
        <section className="card p-5 md:p-6">
          <div className="mb-4">
            <h2 className="text-sm font-semibold tracking-tight">Where the markets diverge</h2>
            <p className="text-xs text-muted mt-0.5">
              By topic, the dominant evidence level in each market. A <span className="pill bg-anec-bg text-anec-fg"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" /> Diverges</span> flag means markets disagree — the most valuable rows for a market-aware product.
            </p>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full border-separate border-spacing-1 text-sm">
              <thead>
                <tr>
                  <th className="w-52 text-left text-xs font-medium uppercase tracking-wide text-muted"></th>
                  {MARKETS.map((m) => (
                    <th key={m.code} className="px-1 pb-1 text-center text-xs font-medium text-muted">
                      <span className="mr-1">{m.flag}</span>{m.code}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {topicRows.map((row) => (
                  <tr key={row.topic}>
                    <td className="pr-2 py-1 align-middle">
                      <div className="flex items-center gap-2">
                        <span className="text-xs text-ink leading-tight">{topicLabel(row.topic)}</span>
                        {row.divergent && (
                          <span className="pill bg-anec-bg text-anec-fg text-[10px]"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" /> Diverges</span>
                        )}
                      </div>
                    </td>
                    {MARKETS.map((m) => {
                      const cell = row.cells.get(m.code)!;
                      if (!cell.count) {
                        return (
                          <td key={m.code} className="p-0">
                            <div className="grid h-11 place-items-center rounded-lg bg-line/30 text-[11px] text-muted">—</div>
                          </td>
                        );
                      }
                      return (
                        <td key={m.code} className="p-0">
                          <Link
                            href={`/database?market=${m.code}`}
                            className="grid h-11 place-items-center rounded-lg border border-line bg-surface transition-colors hover:border-plum-400"
                            title={`${cell.count} entries · dominant: ${EV_LABEL[cell.dominant!]}`}
                          >
                            <span className="flex items-center gap-1.5">
                              <span className={`h-2 w-2 rounded-full ${EV_DOT[cell.dominant!] || "bg-ink/30"}`} />
                              <span className="text-xs font-medium">{cell.count}</span>
                            </span>
                          </Link>
                        </td>
                      );
                    })}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <div className="mt-4 flex flex-wrap gap-x-4 gap-y-1 text-[11px] text-muted">
            <span className="inline-flex items-center gap-1"><span className="h-1.5 w-1.5 rounded-full bg-strong-dot" />Strong evidence</span>
            <span className="inline-flex items-center gap-1"><span className="h-1.5 w-1.5 rounded-full bg-trad-dot" />Traditional practice</span>
            <span className="inline-flex items-center gap-1"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" />Anecdotal</span>
            <span className="ml-auto">Dot = dominant evidence level in that market · number = entries</span>
          </div>
        </section>

        <footer className="mt-10 border-t border-line pt-6 text-[11px] text-muted">
          Evidence-strength curation, not medical advice. Verify with a qualified clinician.
        </footer>
      </main>
    </>
  );
}
