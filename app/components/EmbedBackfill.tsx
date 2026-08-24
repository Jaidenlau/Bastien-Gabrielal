"use client";
import { useEffect, useState } from "react";

interface Status { total: number; embedded: number; remaining: number; hasKey: boolean }

export default function EmbedBackfill() {
  const [st, setSt] = useState<Status | null>(null);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState<string | null>(null);

  async function refresh() {
    try { setSt(await (await fetch("/api/console/embed")).json()); } catch {}
  }
  useEffect(() => { refresh(); }, []);

  async function run() {
    if (busy) return;
    setBusy(true); setMsg(null);
    try {
      const d = await (await fetch("/api/console/embed", { method: "POST" })).json();
      if (!d.ok) setMsg(d.error || "Could not run.");
      else setMsg(`Embedded ${d.embedded}${d.failed ? `, ${d.failed} failed` : ""}. ${d.remaining ? d.remaining + " left — click again to continue." : "All done — semantic search is on."}`);
      await refresh();
    } catch { setMsg("Something went wrong."); } finally { setBusy(false); }
  }

  const pct = st && st.total ? Math.round((st.embedded / st.total) * 100) : 0;
  const done = st && st.total > 0 && st.remaining === 0;

  return (
    <div className="card p-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h3 className="text-sm font-semibold">Semantic search</h3>
          <p className="mt-0.5 text-[13px] text-muted">
            {st ? <>Embeddings: <strong>{st.embedded}</strong> / {st.total} claims{done ? " · on ✓" : ""}</> : "Checking…"}
          </p>
        </div>
        <button onClick={run} disabled={busy || (st ? !st.hasKey : false)} className="btn-primary px-4 py-2 text-sm disabled:opacity-60">
          {busy ? "Working…" : done ? "Re-run" : "Turn on semantic search"}
        </button>
      </div>
      {st && st.total > 0 && (
        <div className="mt-3 h-2 w-full overflow-hidden rounded-full bg-canvas">
          <div className="h-full rounded-full bg-plum-500" style={{ width: `${pct}%` }} />
        </div>
      )}
      {st && !st.hasKey && (
        <p className="mt-2 text-[12px] text-trad-fg">Set <code>OPENAI_API_KEY</code> and <code>EMBEDDING_PROVIDER=openai</code> in your environment, redeploy, then click the button.</p>
      )}
      {msg && <p className="mt-2 text-[12.5px] text-muted">{msg}</p>}
    </div>
  );
}
