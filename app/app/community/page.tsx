import Nav from "@/components/Nav";
import Link from "next/link";
import MarketToggle from "@/components/MarketToggle";
import MarketTag from "@/components/MarketTag";
import { getCommunitySignals, getCommunityStats, CommunitySignal } from "@/lib/data";
import { isMarket, topicLabel, stageLabel, marketLabel, Market } from "@/lib/types";

export const dynamic = "force-dynamic";
export const metadata = { title: "Community voice" };

// The four verdicts, with the visual language already used across the site
// (green = supported, amber = mixed, red = contradicted, neutral = not-yet).
const VERDICT: Record<string, { label: string; pill: string; dot: string; blurb: string }> = {
  supported: { label: "Supported by evidence", pill: "bg-strong-bg text-strong-fg", dot: "bg-strong-dot", blurb: "What people say lines up with our verified sources." },
  mixed: { label: "Mixed / partly true", pill: "bg-trad-bg text-trad-fg", dot: "bg-trad-dot", blurb: "Some of it holds up; some of it doesn't." },
  contradicted: { label: "Contradicted by evidence", pill: "bg-anec-bg text-anec-fg", dot: "bg-anec-dot", blurb: "A common belief our verified sources contradict." },
  unverified: { label: "Not yet verified", pill: "bg-canvas border border-line text-muted", dot: "bg-line", blurb: "No verified entry yet. This is our queue of what to check next." },
};

const PREVALENCE: Record<string, string> = { dominant: "Everywhere", common: "Common", emerging: "Emerging" };

export default async function CommunityPage({ searchParams }: { searchParams: { market?: string } }) {
  const marketParam = searchParams?.market;
  const market: Market | null = isMarket(marketParam) ? marketParam : null;
  const [signals, stats] = await Promise.all([getCommunitySignals(market), getCommunityStats()]);

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-5xl px-6 py-8">
        {/* Header */}
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">New</span>
          <span className="text-xs uppercase tracking-wide text-muted">Community &amp; social · evidence-checked</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Community voice</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          What people are actually saying, asking and believing on forums and social platforms (Reddit,
          Instagram, Facebook, TikTok and local communities across four markets), with every belief graded
          against our verified sources.
        </p>

        {/* What this is / isn't */}
        <div className="mt-5 rounded-2xl border border-line bg-surface p-4 md:p-5">
          <div className="grid gap-4 sm:grid-cols-2">
            <div>
              <div className="text-xs font-semibold uppercase tracking-wide text-plum-700 mb-1.5">What this is</div>
              <p className="text-[13.5px] leading-relaxed text-muted">
                A separate layer from the verified database: the lived questions and beliefs of real communities,
                paraphrased into themes and checked against the evidence. It shows where the conversation and the
                science agree, and where they don&apos;t.
              </p>
            </div>
            <div>
              <div className="text-xs font-semibold uppercase tracking-wide text-muted mb-1.5">What this isn&apos;t</div>
              <p className="text-[13.5px] leading-relaxed text-muted">
                Not verified fact, not medical advice, and never a real person&apos;s post. Themes are de-identified.
                Nothing here is treated as true on its own; the verdict always comes from our verified sources.
              </p>
            </div>
          </div>
        </div>

        {/* Stats */}
        <div className="mt-5 grid grid-cols-2 md:grid-cols-4 gap-3">
          <Stat n={stats.total} label="Community themes tracked" />
          <Stat n={stats.checked} label="Already evidence-checked" />
          <Stat n={stats.flagged} label="Flagged to verify next" />
          <Stat n={stats.platforms} label="Platforms &amp; forums" />
        </div>

        {/* Verdict legend */}
        <div className="mt-6 flex flex-wrap gap-2">
          {(["supported", "mixed", "contradicted", "unverified"] as const).map((v) => (
            <span key={v} className={`pill ${VERDICT[v].pill}`}>
              <span className={`h-1.5 w-1.5 rounded-full ${VERDICT[v].dot}`} /> {VERDICT[v].label}
            </span>
          ))}
        </div>

        {/* Market filter */}
        <div className="mt-6 flex items-center justify-between gap-3 flex-wrap">
          <MarketToggle />
          <span className="text-xs text-muted">{signals.length} theme{signals.length === 1 ? "" : "s"}{market ? ` · ${marketLabel(market)} + cross-market` : ""}</span>
        </div>

        {/* Cards */}
        <div className="mt-4 grid gap-3">
          {signals.map((s) => <SignalCard key={s.id} s={s} />)}
          {signals.length === 0 && (
            <p className="text-muted py-10 text-center">No community themes for this market yet.</p>
          )}
        </div>

        {/* Method note */}
        <p className="mt-8 border-t border-line pt-4 text-[12px] leading-relaxed text-muted">
          This first set is hand-curated and paraphrased. As the pipeline scales, themes are clustered from
          public forum and social conversations, de-identified, and each is graded against the verified base.
          The &ldquo;not yet verified&rdquo; items are the demand signal that drives what we verify next. See the{" "}
          <Link href="/methodology" className="text-plum-700 hover:underline">methodology</Link>.
        </p>
      </main>
    </>
  );
}

function Stat({ n, label }: { n: number; label: string }) {
  return (
    <div className="rounded-xl border border-line bg-surface p-4">
      <div className="text-2xl font-semibold tracking-tight text-plum-700 tabular-nums">{n}</div>
      <div className="mt-1 text-[12px] leading-snug text-muted" dangerouslySetInnerHTML={{ __html: label }} />
    </div>
  );
}

function SignalCard({ s }: { s: CommunitySignal }) {
  const v = VERDICT[s.verdict] ?? VERDICT.unverified;
  return (
    <div id={`theme-${s.id}`} className="card scroll-mt-24 p-5">
      {/* meta row */}
      <div className="flex flex-wrap items-center gap-2 mb-2.5">
        {s.market ? <MarketTag code={s.market} /> : <span className="pill bg-canvas border border-line text-muted">All markets</span>}
        <span className={`pill ${v.pill}`}><span className={`h-1.5 w-1.5 rounded-full ${v.dot}`} /> {v.label}</span>
        {s.prevalence && <span className="pill bg-canvas border border-line text-muted">{PREVALENCE[s.prevalence] ?? s.prevalence}</span>}
        {s.topic_domain && <span className="text-[11px] text-muted">{topicLabel(s.topic_domain)}</span>}
        {s.life_stage && <span className="text-[11px] text-muted">· {stageLabel(s.life_stage)}</span>}
      </div>

      {/* the belief */}
      <p className="text-[15px] font-medium leading-snug">&ldquo;{s.belief}&rdquo;</p>
      {s.summary && <p className="mt-1.5 text-[13px] text-muted">{s.summary}</p>}

      {/* example paraphrase */}
      {s.example_paraphrase && (
        <p className="mt-3 border-l-2 border-line pl-3 text-[13px] italic text-muted">
          {s.example_paraphrase}
          <span className="not-italic"> (paraphrased, de-identified)</span>
        </p>
      )}

      {/* platforms */}
      {s.platforms.length > 0 && (
        <div className="mt-3 flex flex-wrap items-center gap-1.5">
          <span className="text-[10px] uppercase tracking-wide text-muted mr-0.5">Seen on</span>
          {s.platforms.map((p) => (
            <span key={p} className="rounded-md bg-canvas border border-line px-2 py-0.5 text-[11px] text-ink">{p}</span>
          ))}
        </div>
      )}

      {/* evidence check */}
      <div className="mt-3.5 rounded-xl bg-plum-50/60 border border-plum-100 p-3">
        <div className="text-[10px] font-semibold uppercase tracking-wider text-plum-700 mb-1">The evidence check</div>
        <p className="text-[13.5px] leading-relaxed text-ink">{s.evidence_note}</p>
        {s.linked_claim_id && s.linked_claim_statement ? (
          <Link href={`/claim/${s.linked_claim_id}`} className="mt-2 flex items-start gap-1.5 text-[12.5px] text-plum-700 hover:underline">
            <span className="mt-px shrink-0">↳</span>
            <span>Verified entry: {s.linked_claim_title || s.linked_claim_statement.slice(0, 90)}</span>
          </Link>
        ) : (
          <Link href="/methodology" className="mt-2 inline-block text-[12px] text-muted hover:text-plum-700">
            No verified entry yet, on the queue to check →
          </Link>
        )}
      </div>
    </div>
  );
}
