"use client";
import { useState } from "react";
import { useRouter } from "next/navigation";
import { Claim } from "@/lib/types";
import type { RejectedCandidate } from "@/lib/data";
import EvidenceBadge from "./EvidenceBadge";
import MarketTag from "./MarketTag";

const REASON_META: Record<string, { label: string; blurb: string }> = {
  failed_entailment: { label: "Failed entailment", blurb: "Quote was grounded, but the adversarial verifier scored the claim below 0.70." },
  ungrounded_quote: { label: "Ungrounded quote", blurb: "The drafted quote was not found verbatim in the source — likely paraphrased or invented." },
  duplicate: { label: "Duplicate", blurb: "The same fact is already published in the base." },
  unretrievable_source: { label: "Unretrievable source", blurb: "The source page couldn't be fetched (paywall, 404, robots, timeout)." },
};
const REASON_ORDER = ["failed_entailment", "ungrounded_quote", "duplicate", "unretrievable_source"];

// Read-only audit of the automated verification pipeline. No human confirms
// anything — this shows the machine verdict and lets you re-run the pipeline.
export default function AuditView({ claims, rejected = [] }: { claims: Claim[]; rejected?: RejectedCandidate[] }) {
  const router = useRouter();
  const [busy, setBusy] = useState<string | null>(null);
  const [note, setNote] = useState<string>("");

  async function reverify(claimId: string) {
    setBusy(claimId);
    setNote("");
    const r = await fetch("/api/verify", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ claimId }),
    });
    const data = await r.json();
    setBusy(null);
    setNote(data.message || (data.ok ? "Re-verified." : data.error || "Failed"));
    if (data.ok) router.refresh();
  }

  const published = claims.filter((c) => c.status === "published");
  const drafts = claims.filter((c) => c.status !== "published");
  const grounded = published.filter((c) => c.grounded).length;

  return (
    <div className="mx-auto max-w-4xl px-6 py-8">
      <section className="relative overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6 py-6 md:px-8 mb-6">
        <div className="pointer-events-none absolute -top-16 -right-8 h-48 w-48 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
        <div className="relative">
          <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">The differentiator</p>
          <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Verification audit</h1>
          <p className="mt-2 text-muted max-w-2xl text-sm">
            Accuracy is enforced by an automated pipeline, not a person. A claim is published only when every
            supporting quote is verbatim-grounded in its source and an adversarial verifier confirms it. This is
            the audit trail — inspect it, or re-run the pipeline.
          </p>
        </div>
      </section>

      <div className="grid grid-cols-2 md:grid-cols-4 gap-3 my-6">
        <Stat n={grounded} label="Grounded & published" tone="strong" />
        <Stat n={published.length - grounded} label="Published, ungrounded" tone="trad" />
        <Stat n={drafts.length} label="Held for review" tone="anec" />
        <Stat n={rejected.length} label="Rejected (trash bin)" tone="anec" />
      </div>

      {note && <div className="mb-4 rounded-lg border border-line bg-plum-50 px-4 py-2.5 text-sm text-plum-700">{note}</div>}

      <Section title="Published — passed all gates" hint="Grounded + entailment ≥ 0.7. Visible to users.">
        {published.map((c) => <AuditRow key={c.id} claim={c} busy={busy} onReverify={reverify} />)}
        {published.length === 0 && <p className="text-sm text-muted">None.</p>}
      </Section>

      <Section title="Held for review — failed a gate, hidden from users" hint="Not grounded, or below the entailment threshold. Re-verify to retry.">
        {drafts.map((c) => <AuditRow key={c.id} claim={c} busy={busy} onReverify={reverify} />)}
        {drafts.length === 0 && <p className="text-sm text-muted">None.</p>}
      </Section>

      {/* The trash bin — everything the pipeline denied, and why. */}
      <section className="mb-8">
        <h2 className="text-base font-semibold tracking-tight">Rejected — the trash bin</h2>
        <p className="text-xs text-muted mb-3 max-w-2xl">
          Candidates the pipeline denied before they could ever reach the base. This is the discipline that keeps
          the {published.length} published entries clean — for every claim that gets in, others are turned away.
          The count grows on each ingestion run.
        </p>
        {rejected.length === 0 ? (
          <p className="text-sm text-muted">Nothing rejected yet — run the ingestion pipeline to populate this.</p>
        ) : (
          <div className="space-y-6">
            {REASON_ORDER.filter((r) => rejected.some((x) => x.reason === r)).map((reason) => {
              const items = rejected.filter((x) => x.reason === reason);
              const meta = REASON_META[reason] || { label: reason, blurb: "" };
              return (
                <div key={reason}>
                  <div className="flex items-center gap-2 mb-1">
                    <span className="pill bg-anec-bg text-anec-fg text-[11px]"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" /> {meta.label}</span>
                    <span className="text-xs text-muted">{items.length}</span>
                  </div>
                  <p className="text-[11px] text-muted mb-2">{meta.blurb}</p>
                  <div className="space-y-2">
                    {items.map((x) => <RejectRow key={x.id} item={x} />)}
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </section>
    </div>
  );
}

function RejectRow({ item }: { item: RejectedCandidate }) {
  const conf = typeof item.entailment_confidence === "number" ? Math.round(item.entailment_confidence * 100) : null;
  return (
    <div className="rounded-xl border border-line bg-surface/60 p-3.5">
      <div className="flex flex-wrap items-center gap-2 mb-1.5">
        {item.market && <MarketTag code={item.market as any} />}
        {item.topic_domain && <span className="text-[11px] uppercase tracking-wide text-muted">{item.topic_domain.replace(/_/g, " ")}</span>}
        {conf !== null && (
          <span className="ml-auto pill bg-anec-bg text-anec-fg text-[11px]">entailment {conf}%</span>
        )}
      </div>
      {item.statement ? (
        <p className="text-sm leading-relaxed text-ink/90 line-through decoration-anec-dot/60">{item.statement}</p>
      ) : (
        <p className="text-sm text-muted italic">Source never yielded a candidate.</p>
      )}
      {item.quote && <p className="mt-1 text-xs text-muted italic">drafted quote: “{item.quote}”</p>}
      {item.reason_detail && <p className="mt-1.5 text-xs text-ink/70">↳ {item.reason_detail}</p>}
      {(item.source_publisher || item.source_url) && (
        <div className="mt-1.5 text-[11px] text-muted">
          {item.source_url ? (
            <a href={item.source_url} target="_blank" rel="noreferrer" className="hover:underline">{item.source_publisher || item.source_url} ↗</a>
          ) : (
            item.source_publisher
          )}
        </div>
      )}
    </div>
  );
}

function AuditRow({ claim, busy, onReverify }: { claim: Claim; busy: string | null; onReverify: (id: string) => void }) {
  const supporting = (claim.sources || []).filter((s) => s.relation === "supports");
  const allGrounded = supporting.length > 0 && supporting.every((s) => s.grounded);
  const conf = typeof claim.entailment_confidence === "number" ? claim.entailment_confidence : null;
  return (
    <div className="card p-4">
      <div className="flex flex-wrap items-center gap-2 mb-2">
        <MarketTag code={claim.market} />
        {claim.evidence_level && <EvidenceBadge level={claim.evidence_level} />}
        <span className="ml-auto text-[11px] uppercase tracking-wide text-muted">{claim.status}</span>
      </div>
      <p className="text-[15px] leading-relaxed">{claim.statement}</p>

      {/* The four automated gates */}
      <div className="mt-3 flex flex-wrap gap-1.5">
        <Gate ok={supporting.length > 0} label="Retrievable source" />
        <Gate ok={allGrounded} label="Grounded (verbatim)" />
        <Gate ok={conf !== null && conf >= 0.7} label={`Entailed${conf !== null ? ` ${Math.round(conf * 100)}%` : ""}`} />
        <Gate ok={(claim.corroboration_count ?? 0) >= 1} label={`Corroborated ×${claim.corroboration_count ?? 0}`} />
      </div>

      {supporting.length > 0 && (
        <div className="mt-3 space-y-1.5">
          {supporting.map((s, i) => (
            <div key={i} className="text-xs">
              <span className={`inline-flex items-center gap-0.5 rounded px-1 py-0.5 mr-1 ${s.grounded ? "bg-strong-bg text-strong-fg" : "bg-anec-bg text-anec-fg"}`}>
                {s.grounded ? "✓" : "✕"}
              </span>
              {s.url ? <a href={s.url} target="_blank" rel="noreferrer" className="text-plum-700 hover:underline">{s.publisher} ↗</a> : s.publisher}
              {s.excerpt && <span className="text-muted italic"> — “{s.excerpt.slice(0, 90)}{s.excerpt.length > 90 ? "…" : ""}”</span>}
            </div>
          ))}
        </div>
      )}

      <div className="mt-3 flex items-center gap-3">
        <button
          onClick={() => onReverify(claim.id)}
          disabled={busy !== null}
          className="rounded-xl border border-line px-3 py-1.5 text-xs text-muted hover:text-ink hover:border-plum-400 transition-colors disabled:opacity-50"
        >
          {busy === claim.id ? "Re-verifying…" : "↻ Re-verify"}
        </button>
        {claim.verifier_model && <span className="text-[11px] text-muted">by {claim.verifier_model}</span>}
      </div>
    </div>
  );
}

function Gate({ ok, label }: { ok: boolean; label: string }) {
  return (
    <span className={`pill ${ok ? "bg-strong-bg text-strong-fg" : "bg-anec-bg text-anec-fg"}`}>
      {ok ? "✓" : "✕"} {label}
    </span>
  );
}
function Section({ title, hint, children }: { title: string; hint: string; children: React.ReactNode }) {
  return (
    <section className="mb-8">
      <h2 className="text-base font-semibold tracking-tight">{title}</h2>
      <p className="text-xs text-muted mb-3">{hint}</p>
      <div className="space-y-3">{children}</div>
    </section>
  );
}
function Stat({ n, label, tone }: { n: number; label: string; tone: string }) {
  const dot: Record<string, string> = { strong: "bg-strong-dot", trad: "bg-trad-dot", anec: "bg-anec-dot" };
  return (
    <div className="card p-4">
      <div className="flex items-center gap-1.5 mb-1"><span className={`h-2 w-2 rounded-full ${dot[tone]}`} /><span className="text-xs text-muted">{label}</span></div>
      <div className="text-2xl font-semibold">{n}</div>
    </div>
  );
}
