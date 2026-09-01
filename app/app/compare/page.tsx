import Nav from "@/components/Nav";
import Link from "next/link";
import { adminGate } from "@/components/AdminGate";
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
export const metadata = { title: "Compare markets" };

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
  const gate = await adminGate();
  if (gate) return gate;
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
                Compare markets side by side
              </h1>
              <p className="mt-2 text-muted max-w-2xl text-sm">
                Where coverage is deep, where it&apos;s thin, and most importantly where the markets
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

        {/* Coverage — plain numbers, one gentle bar on the totals. No colour to decode. */}
        <section className="card p-5 md:p-6 mb-6">
          <h2 className="text-sm font-semibold tracking-tight">How much we cover, by stage</h2>
          <p className="text-xs text-muted mt-0.5 mb-4">Verified entries in each life stage, per market. Click any number to open those entries.</p>
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead>
                <tr className="border-b border-line">
                  <th className="py-2 pr-3 text-left text-[11px] font-semibold uppercase tracking-wide text-faint">Life stage</th>
                  {MARKETS.map((m) => (
                    <th key={m.code} className="px-2 py-2 text-center text-xs font-medium text-muted">
                      <span className="mr-1">{m.flag}</span>{m.code}
                    </th>
                  ))}
                  <th className="w-40 py-2 pl-3 text-left text-[11px] font-semibold uppercase tracking-wide text-faint">All markets</th>
                </tr>
              </thead>
              <tbody>
                {LIFE_STAGES.map((s, i) => {
                  const stotal = stageTotals.get(s.code) || 0;
                  const stageMax = Math.max(1, ...LIFE_STAGES.map((x) => stageTotals.get(x.code) || 0));
                  return (
                    <tr key={s.code} className={i % 2 ? "bg-canvas/50" : ""}>
                      <td className="py-2.5 pr-3 text-[13px] text-ink whitespace-nowrap">{s.label}</td>
                      {MARKETS.map((m) => {
                        const n = cov.get(`${s.code}::${m.code}`) || 0;
                        return (
                          <td key={m.code} className="px-2 py-2.5 text-center">
                            {n ? (
                              <Link href={`/database?market=${m.code}&stage=${s.code}`}
                                className="inline-block min-w-[2ch] rounded-md px-1.5 py-0.5 font-semibold text-plum-700 tabular-nums hover:bg-plum-50"
                                title={`${n} verified · ${m.label} · ${s.label}`}>{n}</Link>
                            ) : (
                              <span className="text-faint">·</span>
                            )}
                          </td>
                        );
                      })}
                      <td className="py-2.5 pl-3">
                        <div className="flex items-center gap-2">
                          <span className="w-6 shrink-0 text-right text-[13px] font-semibold tabular-nums">{stotal}</span>
                          <span className="h-1.5 flex-1 overflow-hidden rounded-full bg-line/50">
                            <span className="block h-full rounded-full bg-plum-400" style={{ width: `${(stotal / stageMax) * 100}%` }} />
                          </span>
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </section>

        {/* Evidence mix — one card, one thin bar per market (was four boxes). */}
        <section className="card p-5 md:p-6 mb-6">
          <h2 className="text-sm font-semibold tracking-tight">What kind of evidence each market runs on</h2>
          <p className="text-xs text-muted mt-0.5 mb-4">Every market&apos;s entries, split by how strong the evidence is.</p>
          <div className="space-y-3">
            {MARKETS.map((m) => {
              const d = dist.get(m.code)!;
              const tot = d.strong_evidence + d.traditional_practice + d.anecdotal;
              const segs = (["strong_evidence", "traditional_practice", "anecdotal"] as const).filter((k) => d[k] > 0);
              return (
                <div key={m.code} className="flex items-center gap-3">
                  <span className="w-28 shrink-0 text-[13px] font-medium">{m.flag} {m.label}</span>
                  <span className="flex h-3 flex-1 gap-[2px] overflow-hidden rounded-full bg-line/40">
                    {segs.map((k) => (
                      <span key={k} className={EV_DOT[k]} style={{ width: `${(d[k] / Math.max(1, tot)) * 100}%` }} title={`${EV_LABEL[k]}: ${d[k]}`} />
                    ))}
                  </span>
                  <span className="w-16 shrink-0 text-right text-[11px] text-muted tabular-nums">{tot} entries</span>
                </div>
              );
            })}
          </div>
          <div className="mt-3 flex flex-wrap gap-x-4 gap-y-1 border-t border-line pt-3 text-[11px] text-muted">
            <span className="inline-flex items-center gap-1"><span className="h-1.5 w-1.5 rounded-full bg-strong-dot" />Strong evidence</span>
            <span className="inline-flex items-center gap-1"><span className="h-1.5 w-1.5 rounded-full bg-trad-dot" />Traditional practice</span>
            <span className="inline-flex items-center gap-1"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" />Anecdotal</span>
          </div>
        </section>

        {/* Where markets disagree — a readable list, not a grid of dots. */}
        <section className="card p-5 md:p-6">
          <h2 className="text-sm font-semibold tracking-tight">Where the markets disagree</h2>
          <p className="text-xs text-muted mt-0.5 mb-4">
            Read each row like a sentence: what kind of evidence each market has on that topic. Rows flagged
            <span className="mx-1 pill bg-anec-bg text-anec-fg text-[10px]"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" /> Diverges</span>
            are where they don&apos;t line up. Those are the valuable ones for a market-aware product.
          </p>
          <div className="divide-y divide-line">
            {topicRows.map((row) => (
              <div key={row.topic} className="flex flex-col gap-2 py-3 md:flex-row md:items-start md:gap-4">
                <div className="flex w-full items-center gap-2 md:w-48 md:shrink-0">
                  <span className="text-[13px] font-medium text-ink">{topicLabel(row.topic)}</span>
                  {row.divergent && (
                    <span className="pill bg-anec-bg text-anec-fg text-[10px]"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" /> Diverges</span>
                  )}
                </div>
                <div className="flex flex-1 flex-wrap gap-1.5">
                  {MARKETS.map((m) => {
                    const cell = row.cells.get(m.code)!;
                    if (!cell.count) {
                      return (
                        <span key={m.code} className="inline-flex items-center gap-1 rounded-lg border border-dashed border-line px-2 py-1 text-[11.5px] text-faint">
                          {m.flag} {m.code}: none yet
                        </span>
                      );
                    }
                    return (
                      <Link key={m.code} href={`/database?market=${m.code}`}
                        className="inline-flex items-center gap-1.5 rounded-lg border border-line bg-surface px-2 py-1 text-[11.5px] transition-colors hover:border-plum-400"
                        title={`${cell.count} entries in ${m.label}`}>
                        <span className={`h-1.5 w-1.5 rounded-full ${EV_DOT[cell.dominant!] || "bg-ink/30"}`} />
                        <span className="font-medium text-ink">{m.code}</span>
                        <span className="text-muted">{EV_LABEL[cell.dominant!]}</span>
                        <span className="text-faint tabular-nums">({cell.count})</span>
                      </Link>
                    );
                  })}
                </div>
              </div>
            ))}
          </div>
        </section>
      </main>
    </>
  );
}
