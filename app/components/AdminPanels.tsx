"use client";

import { useState } from "react";
import { MARKETS } from "@/lib/types";
import type { QueuedSource, AdminClaimRow } from "@/lib/data";
import type { RejectedCandidate } from "@/lib/data";

async function adminAction(payload: any): Promise<boolean> {
  try {
    const r = await fetch("/api/admin", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(payload) });
    const d = await r.json();
    return !!d.ok;
  } catch { return false; }
}

export default function AdminPanels({
  initialQueue, initialClaims, initialRejects,
}: {
  initialQueue: QueuedSource[];
  initialClaims: AdminClaimRow[];
  initialRejects: RejectedCandidate[];
}) {
  return (
    <div className="space-y-10">
      <SourceQueue initial={initialQueue} />
      <ClaimModeration initial={initialClaims} />
      <TrashBin initial={initialRejects} />
    </div>
  );
}

/* ---- Source queue ---- */
function SourceQueue({ initial }: { initial: QueuedSource[] }) {
  const [rows, setRows] = useState(initial);
  const [url, setUrl] = useState("");
  const [publisher, setPublisher] = useState("");
  const [market, setMarket] = useState("");
  const [note, setNote] = useState("");
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState("");

  async function add(e: React.FormEvent) {
    e.preventDefault();
    if (!url.trim() || busy) return;
    setBusy(true); setMsg("");
    const ok = await adminAction({ action: "queue-add", url, publisher, market, note });
    if (ok) {
      setRows((r) => [{ id: "tmp-" + Date.now(), url, publisher, market, note, status: "queued", created_at: new Date().toISOString() } as any, ...r]);
      setUrl(""); setPublisher(""); setNote(""); setMsg("Added to the queue.");
    } else setMsg("Couldn't add (duplicate URL?).");
    setBusy(false);
  }
  async function remove(id: string) {
    const ok = await adminAction({ action: "queue-remove", id });
    if (ok) setRows((r) => r.filter((x) => x.id !== id));
  }

  return (
    <Section title="Source queue" hint="Add authoritative source URLs. The ingestion pipeline picks these up — no code needed.">
      <form onSubmit={add} className="card p-4 mb-4 grid gap-2 sm:grid-cols-[1fr_auto]">
        <div className="grid gap-2">
          <input value={url} onChange={(e) => setUrl(e.target.value)} placeholder="https://www.nhs.uk/pregnancy/…" className="rounded-lg border border-line bg-surface px-3 py-2 text-sm outline-none focus:border-plum-400" />
          <div className="flex flex-wrap gap-2">
            <input value={publisher} onChange={(e) => setPublisher(e.target.value)} placeholder="Publisher (e.g. NHS)" className="min-w-0 flex-1 rounded-lg border border-line bg-surface px-3 py-2 text-sm outline-none focus:border-plum-400" />
            <select value={market} onChange={(e) => setMarket(e.target.value)} className="rounded-lg border border-line bg-surface px-3 py-2 text-sm outline-none focus:border-plum-400">
              <option value="">Market…</option>
              {MARKETS.map((m) => <option key={m.code} value={m.code}>{m.code}</option>)}
            </select>
          </div>
          <input value={note} onChange={(e) => setNote(e.target.value)} placeholder="Note (optional)" className="rounded-lg border border-line bg-surface px-3 py-2 text-sm outline-none focus:border-plum-400" />
        </div>
        <button type="submit" disabled={busy} className="btn-primary self-start px-4 py-2 text-sm disabled:opacity-50">{busy ? "Adding…" : "Add source"}</button>
      </form>
      {msg && <p className="mb-3 text-xs text-muted">{msg}</p>}
      {rows.length === 0 ? (
        <p className="text-sm text-muted">No queued sources yet.</p>
      ) : (
        <div className="space-y-1.5">
          {rows.map((s) => (
            <div key={s.id} className="flex items-center justify-between gap-3 rounded-xl border border-line bg-surface p-3">
              <div className="min-w-0">
                <a href={s.url} target="_blank" rel="noreferrer" className="block truncate text-sm text-plum-700 hover:underline">{s.url}</a>
                <p className="text-[11px] text-muted">{[s.publisher, s.market].filter(Boolean).join(" · ") || "—"}{s.note ? ` · ${s.note}` : ""}</p>
              </div>
              <button onClick={() => remove(s.id)} className="shrink-0 rounded-lg border border-line px-2.5 py-1 text-xs text-muted hover:text-anec-fg hover:border-anec-fg/40">Remove</button>
            </div>
          ))}
        </div>
      )}
    </Section>
  );
}

/* ---- Claim moderation ---- */
function ClaimModeration({ initial }: { initial: AdminClaimRow[] }) {
  const [rows, setRows] = useState(initial);
  const [query, setQuery] = useState("");
  const filtered = query.trim()
    ? rows.filter((c) => (c.title || c.statement).toLowerCase().includes(query.toLowerCase()))
    : rows;

  async function toggle(c: AdminClaimRow) {
    const next = c.status === "published" ? "in_review" : "published";
    const ok = await adminAction({ action: "claim-status", id: c.id, status: next });
    if (ok) setRows((r) => r.map((x) => (x.id === c.id ? { ...x, status: next } : x)));
  }

  return (
    <Section title="Content moderation" hint="Hide a published claim (it disappears from the site) or restore a hidden one. Held items show first.">
      <input value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Filter these claims…" className="mb-3 w-full max-w-sm rounded-lg border border-line bg-surface px-3 py-2 text-sm outline-none focus:border-plum-400" />
      <div className="space-y-1.5">
        {filtered.map((c) => (
          <div key={c.id} className="flex items-center justify-between gap-3 rounded-xl border border-line bg-surface p-3">
            <div className="min-w-0">
              <a href={`/claim/${c.id}`} className="block truncate text-sm font-medium text-ink hover:text-plum-700">{c.title || c.statement}</a>
              <p className="text-[11px] uppercase tracking-wide text-muted">{c.market} · {c.life_stage.replace(/_/g, " ")}</p>
            </div>
            <div className="flex shrink-0 items-center gap-2">
              <span className={`pill text-[10px] ${c.status === "published" ? "bg-strong-bg text-strong-fg" : "bg-anec-bg text-anec-fg"}`}>{c.status === "published" ? "live" : "hidden"}</span>
              <button onClick={() => toggle(c)} className="rounded-lg border border-line px-2.5 py-1 text-xs text-muted hover:text-ink hover:border-plum-300">
                {c.status === "published" ? "Hide" : "Restore"}
              </button>
            </div>
          </div>
        ))}
        {filtered.length === 0 && <p className="text-sm text-muted">No claims match.</p>}
      </div>
    </Section>
  );
}

/* ---- Trash bin cleanup ---- */
function TrashBin({ initial }: { initial: RejectedCandidate[] }) {
  const [rows, setRows] = useState(initial);
  async function del(id: string) {
    const ok = await adminAction({ action: "reject-delete", id });
    if (ok) setRows((r) => r.filter((x) => x.id !== id));
  }
  return (
    <Section title="Trash bin" hint="Rejected candidates from the pipeline. Clear ones you don't need to keep.">
      {rows.length === 0 ? (
        <p className="text-sm text-muted">Nothing in the trash bin.</p>
      ) : (
        <div className="space-y-1.5">
          {rows.map((x) => (
            <div key={x.id} className="flex items-start justify-between gap-3 rounded-xl border border-line bg-surface/60 p-3">
              <div className="min-w-0">
                <p className="truncate text-sm text-ink/80 line-through decoration-anec-dot/60">{x.statement || `(${x.source_publisher || "source"})`}</p>
                <p className="text-[11px] text-muted">{x.reason.replace(/_/g, " ")}{x.reason_detail ? ` · ${x.reason_detail}` : ""}</p>
              </div>
              <button onClick={() => del(x.id)} className="shrink-0 rounded-lg border border-line px-2.5 py-1 text-xs text-muted hover:text-anec-fg hover:border-anec-fg/40">Delete</button>
            </div>
          ))}
        </div>
      )}
    </Section>
  );
}

function Section({ title, hint, children }: { title: string; hint: string; children: React.ReactNode }) {
  return (
    <section>
      <h2 className="text-base font-semibold tracking-tight">{title}</h2>
      <p className="text-xs text-muted mb-3">{hint}</p>
      {children}
    </section>
  );
}
