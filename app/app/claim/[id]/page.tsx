import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import MarketTag from "@/components/MarketTag";
import EvidenceBadge from "@/components/EvidenceBadge";
import SaveButton from "@/components/SaveButton";
import ClaimNote from "@/components/ClaimNote";
import { getClaimDetail, isSaved, getNote, getClaimVersions } from "@/lib/data";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { stageLabel, topicLabel, marketLabel, EvidenceLevel } from "@/lib/types";
import { notFound } from "next/navigation";

export const dynamic = "force-dynamic";

function fmt(d?: string | null) {
  if (!d) return null;
  try {
    return new Date(d).toISOString().slice(0, 10);
  } catch {
    return d;
  }
}

export default async function ClaimPage({ params }: { params: { id: string } }) {
  const detail = await getClaimDetail(params.id);
  if (!detail) notFound();
  const { claim, related } = detail;
  const conf = typeof claim.entailment_confidence === "number" ? Math.round(claim.entailment_confidence * 100) : null;
  const supporting = (claim.sources || []).filter((s) => s.relation === "supports" || !s.relation);
  const versions = await getClaimVersions(params.id);

  const email = readSession(cookies().get(SESSION_COOKIE)?.value);
  const [saved, note] = email
    ? await Promise.all([isSaved(email, "claim", claim.id), getNote(email, claim.id)])
    : [false, null];

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-5xl px-6 py-8">
        {/* Colored header */}
        <section className="relative overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6 py-6 md:px-8 mb-6">
          <div className="pointer-events-none absolute -top-16 -right-8 h-48 w-48 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative">
            <div className="flex items-center justify-between gap-3">
              <Link href="/database" className="text-sm text-muted hover:text-ink">← Database</Link>
              <SaveButton type="claim" id={claim.id} initialSaved={saved} size="sm" />
            </div>
            <div className="mt-3 flex flex-wrap items-center gap-2">
              <MarketTag code={claim.market} />
              {claim.evidence_level && <EvidenceBadge level={claim.evidence_level as EvidenceLevel} />}
              <span className="text-[11px] uppercase tracking-wide text-muted">
                {stageLabel(claim.life_stage)} · {topicLabel(claim.topic_domain)}
              </span>
            </div>
            <h1 className="mt-3 font-serif text-2xl md:text-3xl font-semibold tracking-tight leading-snug max-w-3xl">
              {claim.title || claim.statement}
            </h1>
          </div>
        </section>

        <div className="mt-6 grid lg:grid-cols-[1fr_300px] gap-8 items-start">
          {/* Main: sources */}
          <div>
            <p className="text-lg leading-relaxed text-ink mb-6">{claim.statement}</p>

            <div className="mb-8">
              <h2 className="text-sm font-semibold uppercase tracking-wide text-muted mb-2">Your note</h2>
              <ClaimNote claimId={claim.id} initialNote={note || ""} authed={!!email} />
            </div>

            <h2 className="text-sm font-semibold uppercase tracking-wide text-muted mb-3">
              Sources &amp; verbatim evidence
            </h2>
            <div className="space-y-4">
              {supporting.map((s, i) => (
                <div key={i} className="border-l-2 border-plum-200 pl-4">
                  <div className="flex flex-wrap items-center gap-2 text-sm">
                    {s.url ? (
                      <a href={s.url} target="_blank" rel="noreferrer" className="font-medium text-plum-700 hover:underline underline-offset-2">
                        {s.publisher}
                      </a>
                    ) : (
                      <span className="font-medium">{s.publisher}</span>
                    )}
                    {s.grounded && (
                      <span className="pill bg-strong-bg text-strong-fg" title="Quote found verbatim in the retrieved source.">
                        <span className="h-1.5 w-1.5 rounded-full bg-strong-dot" /> grounded
                      </span>
                    )}
                  </div>
                  {s.excerpt && (
                    <blockquote className="mt-2 text-[15px] italic leading-relaxed text-ink/90">“{s.excerpt}”</blockquote>
                  )}
                  <div className="mt-1.5 flex flex-wrap gap-x-4 text-[11px] text-muted">
                    {s.title && <span>{s.title}</span>}
                    {fmt(s.checked_on) && <span>checked {fmt(s.checked_on)}</span>}
                    {fmt(s.published_date) && <span>published {fmt(s.published_date)}</span>}
                  </div>
                </div>
              ))}
              {supporting.length === 0 && <p className="text-muted text-sm">No sources recorded.</p>}
            </div>

            {claim.confidence_note && (
              <div className="mt-6">
                <h2 className="text-sm font-semibold uppercase tracking-wide text-muted mb-2">Reviewer note</h2>
                <p className="text-sm text-muted leading-relaxed">{claim.confidence_note}</p>
              </div>
            )}

            {/* Related / cross-market */}
            {related.length > 0 && (
              <div className="mt-8">
                <h2 className="text-sm font-semibold uppercase tracking-wide text-muted mb-3">
                  Across markets ({related.length})
                </h2>
                <div className="space-y-2">
                  {related.map(({ claim: r, relation }) => (
                    <Link
                      key={r.id}
                      href={`/claim/${r.id}`}
                      className="flex items-start gap-3 rounded-xl border border-line bg-surface p-3 hover:border-plum-400 transition-colors"
                    >
                      <MarketTag code={r.market} />
                      <span className="min-w-0 flex-1 text-sm leading-snug">{r.statement}</span>
                      {relation === "conflicts" && (
                        <span className="pill bg-anec-bg text-anec-fg shrink-0">⚡ diverges</span>
                      )}
                    </Link>
                  ))}
                </div>
              </div>
            )}

            {/* History — the audit trail */}
            {versions.length > 0 && (
              <div className="mt-8">
                <h2 className="text-sm font-semibold uppercase tracking-wide text-muted mb-3">
                  History ({versions.length})
                </h2>
                <ol className="relative space-y-3 border-l border-line pl-4">
                  {versions.map((v) => (
                    <li key={v.version} className="relative">
                      <span className="absolute -left-[21px] top-1.5 h-2.5 w-2.5 rounded-full border-2 border-canvas bg-plum-500" />
                      <div className="rounded-xl border border-line bg-surface p-3">
                        <div className="flex flex-wrap items-center gap-x-2 gap-y-1 text-[12px]">
                          <span className="font-semibold">v{v.version}</span>
                          <span className={`rounded px-1.5 py-0.5 text-[10px] font-medium ${v.change_kind === "created" ? "bg-strong-bg text-strong-fg" : "bg-trad-bg text-trad-fg"}`}>{v.change_kind}</span>
                          <span className="text-muted">{fmt(v.changed_at)}</span>
                          {v.reviewer && <span className="text-muted">· {v.reviewer}</span>}
                          {typeof v.entailment_confidence === "number" && <span className="text-muted">· entailment {Math.round(v.entailment_confidence * 100)}%</span>}
                        </div>
                        <div className="mt-1 flex flex-wrap items-center gap-x-2 text-[11px] text-muted">
                          {v.status && <span>status: {v.status}</span>}
                          {v.evidence_level && <span>· {v.evidence_level.replace(/_/g, " ")}</span>}
                        </div>
                      </div>
                    </li>
                  ))}
                </ol>
                <p className="mt-2 text-[11px] text-muted">Every change to this claim is recorded — for clinicians, diligence, and a defensible audit trail.</p>
              </div>
            )}
          </div>

          {/* Sidebar: the machine verdict */}
          <aside className="card p-5 lg:sticky lg:top-24">
            <div className="text-xs font-semibold uppercase tracking-widest text-plum-600 mb-3">Verification verdict</div>
            <dl className="space-y-3 text-sm">
              <Row label="Grounded" value={claim.grounded ? "Yes — verbatim" : "No"} good={!!claim.grounded} />
              <Row label="Entailment" value={conf !== null ? `${conf}%` : "—"} good={conf !== null && conf >= 70} />
              <Row label="Corroboration" value={`${claim.corroboration_count ?? 0} source${(claim.corroboration_count ?? 0) === 1 ? "" : "s"}`} />
              <Row label="Evidence level" value={claim.evidence_level?.replace(/_/g, " ") || "—"} />
              <Row label="Market" value={marketLabel(claim.market)} />
              <Row label="Verifier" value={claim.verifier_model || "—"} />
              <Row label="Verified" value={fmt(claim.verified_at) || fmt(claim.review_date) || "—"} />
            </dl>
            <p className="mt-4 border-t border-line pt-3 text-[11px] text-muted leading-relaxed">
              Published only after every quote is verbatim-grounded and clears adversarial entailment (≥70%).
              The database rejects anything that doesn&apos;t.
            </p>
          </aside>
        </div>
      </main>
    </>
  );
}

function Row({ label, value, good }: { label: string; value: string; good?: boolean }) {
  return (
    <div className="flex items-center justify-between gap-3">
      <dt className="text-muted">{label}</dt>
      <dd className={`text-right font-medium ${good ? "text-strong-fg" : "text-ink"}`}>{value}</dd>
    </div>
  );
}
