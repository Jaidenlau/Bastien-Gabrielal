"use client";
import { useState } from "react";
import Link from "next/link";
import type { ReviewItem } from "@/lib/data";

export default function ReviewClient({ initial }: { initial: ReviewItem[] }) {
  const [items, setItems] = useState<ReviewItem[]>(initial);
  const [busy, setBusy] = useState<string | null>(null);
  const [err, setErr] = useState<string | null>(null);
  const [done, setDone] = useState<{ approved: number; rejected: number }>({ approved: 0, rejected: 0 });

  async function act(item: ReviewItem, action: "approve" | "reject") {
    if (busy) return;
    setBusy(item.id);
    setErr(null);
    try {
      const res = await fetch("/api/console/review", {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ kind: item.kind, id: item.id, action }),
      });
      const d = await res.json();
      if (!d.ok) throw new Error(d.error);
      setItems((xs) => xs.filter((x) => x.id !== item.id));
      setDone((s) => ({ approved: s.approved + (action === "approve" ? 1 : 0), rejected: s.rejected + (action === "reject" ? 1 : 0) }));
    } catch (e: any) {
      setErr(e?.message || "Action failed.");
    } finally {
      setBusy(null);
    }
  }

  if (items.length === 0) {
    return (
      <div className="card p-10 text-center">
        <p className="text-base font-semibold">All clear 🎉</p>
        <p className="mx-auto mt-1 max-w-md text-[13.5px] leading-relaxed text-muted">
          {(done.approved || done.rejected)
            ? `You just cleared ${done.approved + done.rejected} (${done.approved} approved, ${done.rejected} rejected). `
            : ""}
          Nothing is waiting — which means everything live has already had a human&apos;s OK. This page fills up
          on its own when you ingest sources or forum themes at volume; the borderline ones land here for your
          yes or no before they ever reach the public site.
        </p>
      </div>
    );
  }

  return (
    <div className="grid gap-3">
      {err && <div className="rounded-lg border border-anec-dot/40 bg-anec-bg/40 px-3 py-2 text-[13px] text-anec-fg">{err}</div>}
      {items.map((it) => (
        <div key={it.id} className="card p-4">
          <div className="flex items-start justify-between gap-4">
            <div className="min-w-0 flex-1">
              <div className="mb-1 flex flex-wrap items-center gap-2">
                <span className={`rounded-md px-1.5 py-0.5 text-[10px] font-semibold ${
                  it.kind === "community" ? "bg-plum-50 text-plum-700" : it.kind === "flagged" ? "bg-anec-bg text-anec-fg" : "bg-trad-bg text-trad-fg"
                }`}>
                  {it.kind === "community" ? "COMMUNITY THEME" : it.kind === "flagged" ? "NEEDS RE-CHECK" : "DRAFT CLAIM"}
                </span>
                {it.market && <span className="text-[11px] text-muted">{it.market}</span>}
                {it.topic && <span className="text-[11px] text-muted">· {it.topic.replace(/_/g, " ")}</span>}
                {it.extra && <span className="text-[11px] text-muted">· {it.extra}</span>}
              </div>
              <p className="text-[14px] leading-snug font-medium">{it.title}</p>
              {it.detail && <p className="mt-1 border-l-2 border-line pl-2.5 text-[12.5px] text-muted">{it.detail}</p>}
            </div>
            <div className="flex shrink-0 flex-col gap-1.5">
              <button onClick={() => act(it, "approve")} disabled={busy === it.id}
                className="rounded-lg bg-strong-bg px-3 py-1.5 text-[12px] font-semibold text-strong-fg hover:brightness-95 disabled:opacity-50">
                {busy === it.id ? "…" : it.kind === "flagged" ? "Re-confirm" : "Approve"}
              </button>
              <button onClick={() => act(it, "reject")} disabled={busy === it.id}
                className="rounded-lg border border-line px-3 py-1.5 text-[12px] font-medium text-muted hover:text-anec-fg hover:border-anec-dot/50 disabled:opacity-50">
                {it.kind === "flagged" ? "Unpublish" : "Reject"}
              </button>
            </div>
          </div>
        </div>
      ))}
      <p className="text-[12px] text-muted">
        Approving a community theme publishes it to <Link href="/community" className="text-plum-700 hover:underline">Community voice</Link>;
        rejecting hides it. Draft claims publish to the database once they pass the gates.
      </p>
    </div>
  );
}
