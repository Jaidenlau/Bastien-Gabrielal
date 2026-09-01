import Nav from "@/components/Nav";
import Link from "next/link";
import { adminGate } from "@/components/AdminGate";
import { getCommunityIntelligence, IntelSignal } from "@/lib/data";
import { MARKETS, topicLabel, marketLabel, TOPIC_LABELS, Market } from "@/lib/types";

export const dynamic = "force-dynamic";
export const metadata = { title: "Trends" };

const VERDICT: Record<string, { label: string; pill: string; dot: string; bar: string }> = {
  supported: { label: "Supported", pill: "bg-strong-bg text-strong-fg", dot: "bg-strong-dot", bar: "bg-strong-dot" },
  mixed: { label: "Mixed", pill: "bg-trad-bg text-trad-fg", dot: "bg-trad-dot", bar: "bg-trad-dot" },
  contradicted: { label: "Contradicted", pill: "bg-anec-bg text-anec-fg", dot: "bg-anec-dot", bar: "bg-anec-dot" },
  unverified: { label: "Not yet verified", pill: "bg-canvas border border-line text-muted", dot: "bg-line", bar: "bg-line" },
};

const TOPICS = Object.keys(TOPIC_LABELS);

function fmt(n: number) {
  return n >= 1000 ? (n / 1000).toFixed(n >= 10000 ? 0 : 1) + "k" : String(n);
}
function fmtDate(s: string | null) {
  if (!s) return "—";
  try { return new Date(s).toLocaleDateString(undefined, { month: "short", day: "numeric", year: "numeric" }); } catch { return "—"; }
}

export default async function IntelligencePage() {
  const gate = await adminGate();
  if (gate) return gate;
  const d = await getCommunityIntelligence();
  const totalVerdicts = d.verdicts.supported + d.verdicts.mixed + d.verdicts.contradicted + d.verdicts.unverified || 1;
  const maxLoud = Math.max(1, ...d.loudest.map((s) => s.observed_count || 0));
  const maxCell = Math.max(1, ...Object.values(d.matrix).flatMap((row) => Object.values(row)));
  // Market rows for the heatmap: the four markets that have data, plus cross-market.
  const marketRows = [...MARKETS.map((m) => m.code as string), "ALL"].filter((m) => d.matrix[m]);

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        {/* Header */}
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Business view</span>
          <span className="text-xs uppercase tracking-wide text-muted">Trends</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">What the market is saying</h1>
        <p className="mt-2 max-w-3xl text-[15px] leading-relaxed text-muted">
          The community-voice layer, read as market intelligence: what parents are talking about, how loud it is,
          how it splits across markets, and (the money question) <strong>what we should verify next</strong>.
        </p>

        {/* provenance / last run */}
        <div className="mt-4 flex flex-wrap items-center gap-x-5 gap-y-1 text-[12px] text-muted">
          <span><strong className="text-ink">{fmt(d.totals.posts)}</strong> est. discussion volume</span>
          <span><strong className="text-ink">{d.totals.curated}</strong> curated · <strong className="text-ink">{d.totals.ingested}</strong> auto-ingested</span>
          {d.totals.pending > 0 && <span><strong className="text-ink">{d.totals.pending}</strong> pending review</span>}
          {d.lastRun && (
            <span>Last pipeline run: <strong className="text-ink">{d.lastRun.source_kind}</strong> · {d.lastRun.raw_count} posts → {d.lastRun.theme_count} themes · {fmtDate(d.lastRun.finished_at)}</span>
          )}
        </div>

        {/* Headline tiles */}
        <div className="mt-5 grid grid-cols-2 md:grid-cols-4 gap-3">
          <Tile n={d.totals.total} label="Themes tracked" />
          <Tile n={d.totals.checked} label="Evidence-checked" tone="good" />
          <Tile n={d.totals.flagged} label="To verify next" tone="warn" />
          <Tile n={d.totals.platforms} label="Platforms & forums" />
        </div>

        <div className="mt-8 grid gap-6 lg:grid-cols-2">
          {/* Verdict distribution */}
          <section className="card p-5">
            <h2 className="text-base font-semibold tracking-tight">How the talk holds up to evidence</h2>
            <p className="text-[13px] text-muted mt-0.5 mb-4">Every theme graded against the verified base.</p>
            <div className="space-y-2.5">
              {(["supported", "mixed", "contradicted", "unverified"] as const).map((v) => {
                const n = d.verdicts[v];
                const pct = Math.round((n / totalVerdicts) * 100);
                return (
                  <div key={v} className="flex items-center gap-3">
                    <span className="w-28 shrink-0 text-[12.5px] text-muted">{VERDICT[v].label}</span>
                    <div className="flex-1 h-5 rounded-md bg-canvas overflow-hidden">
                      <div className={`h-full ${VERDICT[v].bar} rounded-md`} style={{ width: `${Math.max(pct, n ? 3 : 0)}%` }} />
                    </div>
                    <span className="w-14 shrink-0 text-right text-[12.5px] tabular-nums"><strong>{n}</strong> <span className="text-muted">{pct}%</span></span>
                  </div>
                );
              })}
            </div>
            <p className="mt-4 text-[12px] text-muted border-t border-line pt-3">
              A big “not yet verified” slice isn’t a gap in the site. It’s the pipeline surfacing demand faster than
              we’ve verified it. That slice is the roadmap.
            </p>
          </section>

          {/* Loudest */}
          <section className="card p-5">
            <h2 className="text-base font-semibold tracking-tight">Loudest right now</h2>
            <p className="text-[13px] text-muted mt-0.5 mb-3">Themes ranked by how much they&rsquo;re discussed. Click any to open it on Community voice, with its evidence check.</p>
            {/* what the coloured dot means */}
            <div className="mb-3 flex flex-wrap gap-x-3 gap-y-1 border-y border-line py-2">
              {(["supported", "mixed", "contradicted", "unverified"] as const).map((v) => (
                <span key={v} className="inline-flex items-center gap-1.5 text-[11px] text-muted">
                  <span className={`h-1.5 w-1.5 rounded-full ${VERDICT[v].dot}`} />{VERDICT[v].label}
                </span>
              ))}
            </div>
            <div className="space-y-2.5">
              {d.loudest.map((s) => (
                <Link key={s.id} href={`/community#theme-${s.id}`} title={`${VERDICT[s.verdict]?.label ?? ""}: open on Community voice`} className="block group">
                  <div className="flex items-center gap-2 mb-1">
                    <span className={`h-1.5 w-1.5 shrink-0 rounded-full ${VERDICT[s.verdict]?.dot ?? "bg-line"}`} />
                    <span className="flex-1 truncate text-[13px] group-hover:text-plum-700">{s.belief}</span>
                    <span className="shrink-0 text-[11px] tabular-nums text-muted">{fmt(s.observed_count || 0)}</span>
                  </div>
                  <div className="h-1.5 rounded-full bg-canvas overflow-hidden">
                    <div className="h-full bg-plum-400 rounded-full" style={{ width: `${Math.round(((s.observed_count || 0) / maxLoud) * 100)}%` }} />
                  </div>
                </Link>
              ))}
              {d.loudest.length === 0 && <p className="text-muted text-sm">No themes yet.</p>}
            </div>
          </section>
        </div>

        {/* Heatmap */}
        <section className="card p-5 mt-6 overflow-x-auto">
          <h2 className="text-base font-semibold tracking-tight">Where the conversation sits: market × topic</h2>
          <p className="text-[13px] text-muted mt-0.5 mb-4">Darker = more themes. Shows where each market’s talk concentrates.</p>
          <table className="w-full border-collapse text-[12px]">
            <thead>
              <tr>
                <th className="text-left font-medium text-muted p-1.5 w-28"></th>
                {TOPICS.map((t) => (
                  <th key={t} className="p-1.5 text-center font-medium text-muted align-bottom">
                    <span className="block leading-tight">{topicLabel(t)}</span>
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {marketRows.map((m) => (
                <tr key={m}>
                  <td className="p-1.5 text-[12.5px] font-medium whitespace-nowrap">{m === "ALL" ? "Cross-market" : marketLabel(m as Market)}</td>
                  {TOPICS.map((t) => {
                    const n = d.matrix[m]?.[t] || 0;
                    const intensity = n ? 0.15 + 0.85 * (n / maxCell) : 0;
                    return (
                      <td key={t} className="p-1">
                        <div className="grid h-9 place-items-center rounded-md text-[12px] font-medium"
                          style={{ backgroundColor: n ? `rgba(124,63,98,${intensity})` : "var(--canvas, #f5f0f1)", color: intensity > 0.55 ? "#fff" : "inherit" }}>
                          {n || ""}
                        </div>
                      </td>
                    );
                  })}
                </tr>
              ))}
            </tbody>
          </table>
        </section>

        {/* Verify-next queue */}
        <section className="mt-6">
          <div className="mb-3 flex items-center gap-2">
            <span className="h-4 w-1 rounded-full bg-plum-500" />
            <h2 className="text-lg font-semibold tracking-tight">The verify-next queue</h2>
          </div>
          <p className="text-[13px] text-muted mb-3 max-w-3xl">
            The most-talked-about beliefs we haven’t verified yet, ranked by volume. This is the demand-driven
            content roadmap: verify from the top and the knowledge base grows toward what people actually ask.
          </p>
          <div className="grid gap-2">
            {d.gaps.map((s, i) => (
              <div key={s.id} className="card flex items-center gap-3 px-4 py-3">
                <span className="grid h-7 w-7 shrink-0 place-items-center rounded-full bg-plum-50 text-[12px] font-semibold text-plum-700 tabular-nums">{i + 1}</span>
                <div className="min-w-0 flex-1">
                  <p className="truncate text-[13.5px] font-medium">{s.belief}</p>
                  <div className="mt-0.5 flex flex-wrap items-center gap-x-2 gap-y-0.5 text-[11px] text-muted">
                    <span>{s.market ? marketLabel(s.market as Market) : "All markets"}</span>
                    {s.topic_domain && <><span>·</span><span>{topicLabel(s.topic_domain)}</span></>}
                    <span>·</span><span>{(s.platforms || []).slice(0, 3).join(", ")}</span>
                  </div>
                </div>
                <span className="shrink-0 text-right">
                  <span className="block text-[13px] font-semibold tabular-nums">{fmt(s.observed_count || 0)}</span>
                  <span className="block text-[10px] uppercase tracking-wide text-muted">posts</span>
                </span>
              </div>
            ))}
            {d.gaps.length === 0 && <p className="text-muted text-sm">Nothing outstanding. Everything tracked is evidence-checked.</p>}
          </div>
        </section>

        {/* Platforms */}
        {d.platforms.length > 0 && (
          <section className="card p-5 mt-6">
            <h2 className="text-base font-semibold tracking-tight mb-3">Where it’s coming from</h2>
            <div className="flex flex-wrap gap-2">
              {d.platforms.map((p) => (
                <span key={p.name} className="inline-flex items-center gap-1.5 rounded-lg border border-line bg-canvas px-2.5 py-1 text-[12px]">
                  {p.name} <span className="text-muted tabular-nums">{p.count}</span>
                </span>
              ))}
            </div>
          </section>
        )}

        {/* Mood + recent ingests */}
        <div className="mt-6 grid gap-6 lg:grid-cols-2">
          {d.sentiments.length > 0 && (
            <section className="card p-5">
              <h2 className="text-base font-semibold tracking-tight mb-3">The mood of the conversation</h2>
              <div className="flex flex-wrap gap-2">
                {d.sentiments.map((s) => (
                  <span key={s.name} className="inline-flex items-center gap-1.5 rounded-full bg-plum-50 px-2.5 py-1 text-[12px] text-plum-700">
                    {s.name} <span className="text-plum-700/60 tabular-nums">{s.count}</span>
                  </span>
                ))}
              </div>
              <p className="mt-3 text-[11px] text-muted">How people feel about each theme: useful for tone and messaging.</p>
            </section>
          )}
          {d.recentRuns.length > 0 && (
            <section className="card p-5">
              <h2 className="text-base font-semibold tracking-tight mb-3">Recent ingests</h2>
              <ul className="space-y-2">
                {d.recentRuns.map((r, i) => (
                  <li key={i} className="flex items-center justify-between gap-3 text-[12.5px]">
                    <span className="text-ink"><strong>{r.source_kind}</strong> <span className="text-muted">{r.source_note}</span></span>
                    <span className="shrink-0 text-muted tabular-nums">{r.raw_count} → {r.theme_count} · {fmtDate(r.finished_at)}</span>
                  </li>
                ))}
              </ul>
              <p className="mt-3 text-[11px] text-muted">Each run: posts read → themes produced. The pipeline&apos;s activity log.</p>
            </section>
          )}
        </div>

        <p className="mt-8 border-t border-line pt-4 text-[12px] leading-relaxed text-muted">
          Built from the community-voice layer. Themes are paraphrased and de-identified; volumes are estimated from
          how many posts cluster into each theme. See <Link href="/community" className="text-plum-700 hover:underline">Community voice</Link> for
          the themes themselves and <Link href="/methodology" className="text-plum-700 hover:underline">how it’s built</Link>.
        </p>
      </main>
    </>
  );
}

function Tile({ n, label, tone }: { n: number; label: string; tone?: "good" | "warn" }) {
  const color = tone === "good" ? "text-strong-fg" : tone === "warn" ? "text-trad-fg" : "text-plum-700";
  return (
    <div className="rounded-xl border border-line bg-surface p-4">
      <div className={`text-2xl font-semibold tracking-tight tabular-nums ${color}`}>{n}</div>
      <div className="mt-1 text-[12px] leading-snug text-muted">{label}</div>
    </div>
  );
}
