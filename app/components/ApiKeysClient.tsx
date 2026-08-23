"use client";
import { useEffect, useState } from "react";
import type { ApiKeyRow } from "@/lib/apikeys";

function fmtDate(s: string | null) {
  if (!s) return "—";
  try { return new Date(s).toLocaleDateString(undefined, { month: "short", day: "numeric" }); } catch { return "—"; }
}

export default function ApiKeysClient({ initial }: { initial: ApiKeyRow[] }) {
  const [keys, setKeys] = useState<ApiKeyRow[]>(initial);
  const [label, setLabel] = useState("");
  const [kind, setKind] = useState<"server" | "embed">("server");
  const [creating, setCreating] = useState(false);
  const [fresh, setFresh] = useState<string | null>(null); // the plaintext key, shown once
  const [err, setErr] = useState<string | null>(null);
  const [base, setBase] = useState("");

  useEffect(() => { setBase(window.location.origin); }, []);

  async function create() {
    if (creating) return;
    setCreating(true); setErr(null); setFresh(null);
    try {
      const res = await fetch("/api/console/apikeys", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ label, kind }) });
      const d = await res.json();
      if (!d.ok) throw new Error(d.error);
      setFresh(d.key);
      setKeys((k) => [d.row, ...k]);
      setLabel("");
    } catch (e: any) { setErr(e?.message || "Could not create key."); } finally { setCreating(false); }
  }

  async function revoke(id: string) {
    const prev = keys;
    setKeys((k) => k.map((x) => (x.id === id ? { ...x, revoked: true } : x)));
    try {
      const res = await fetch("/api/console/apikeys", { method: "DELETE", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ id }) });
      const d = await res.json();
      if (!d.ok) throw new Error(d.error);
    } catch (e: any) { setKeys(prev); setErr(e?.message || "Could not revoke."); }
  }

  const embedKey = keys.find((k) => k.kind === "embed" && !k.revoked);

  return (
    <div className="grid gap-6">
      {err && <div className="rounded-lg border border-anec-dot/40 bg-anec-bg/40 px-3 py-2 text-[13px] text-anec-fg">{err}</div>}

      {/* Create */}
      <div className="card p-4">
        <div className="flex flex-wrap items-end gap-3">
          <label className="block flex-1 min-w-[200px]">
            <span className="text-[12px] font-medium text-muted">Key name</span>
            <input value={label} onChange={(e) => setLabel(e.target.value)} placeholder="e.g. Mobile app, Partner clinic"
              className="mt-1 w-full rounded-lg border border-line bg-canvas px-3 py-2 text-sm outline-none focus:border-plum-400" />
          </label>
          <label className="block">
            <span className="text-[12px] font-medium text-muted">Type</span>
            <select value={kind} onChange={(e) => setKind(e.target.value as any)} className="mt-1 block rounded-lg border border-line bg-canvas px-2.5 py-2 text-sm">
              <option value="server">Server (secret)</option>
              <option value="embed">Embed (widget)</option>
            </select>
          </label>
          <button onClick={create} disabled={creating} className="btn-primary px-4 py-2 text-sm disabled:opacity-60">{creating ? "Creating…" : "Create key"}</button>
        </div>
        {fresh && (
          <div className="mt-3 rounded-xl border border-strong-dot/40 bg-strong-bg/40 p-3">
            <p className="text-[12px] font-medium text-strong-fg">Copy this key now — it won&apos;t be shown again.</p>
            <div className="mt-1.5 flex items-center gap-2">
              <code className="flex-1 overflow-x-auto rounded-lg bg-surface border border-line px-2.5 py-1.5 text-[12px]">{fresh}</code>
              <button onClick={() => navigator.clipboard?.writeText(fresh)} className="rounded-lg border border-line px-2.5 py-1.5 text-[12px] font-medium hover:border-plum-400">Copy</button>
            </div>
          </div>
        )}
      </div>

      {/* Keys table */}
      <div className="card overflow-x-auto">
        <table className="w-full text-[13px]">
          <thead>
            <tr className="border-b border-line text-left text-[11px] uppercase tracking-wide text-muted">
              <th className="px-4 py-2.5 font-medium">Name</th>
              <th className="px-3 py-2.5 font-medium">Key</th>
              <th className="px-3 py-2.5 font-medium">Type</th>
              <th className="px-3 py-2.5 font-medium text-right">Calls</th>
              <th className="px-3 py-2.5 font-medium">Last used</th>
              <th className="px-3 py-2.5 font-medium text-right"></th>
            </tr>
          </thead>
          <tbody>
            {keys.map((k) => (
              <tr key={k.id} className={`border-b border-line/70 last:border-0 ${k.revoked ? "opacity-50" : ""}`}>
                <td className="px-4 py-2.5 font-medium">{k.label}</td>
                <td className="px-3 py-2.5"><code className="text-[12px] text-muted">{k.key_prefix}…</code></td>
                <td className="px-3 py-2.5 text-muted">{k.kind}</td>
                <td className="px-3 py-2.5 text-right tabular-nums">{k.call_count}</td>
                <td className="px-3 py-2.5 text-muted">{fmtDate(k.last_used_at)}</td>
                <td className="px-3 py-2.5 text-right">
                  {k.revoked ? <span className="text-[11px] text-muted">revoked</span>
                    : <button onClick={() => revoke(k.id)} className="text-[12px] font-medium text-muted hover:text-anec-fg">Revoke</button>}
                </td>
              </tr>
            ))}
            {keys.length === 0 && <tr><td colSpan={6} className="px-4 py-8 text-center text-muted">No keys yet.</td></tr>}
          </tbody>
        </table>
      </div>

      {/* Docs */}
      <div className="card p-5">
        <h3 className="text-sm font-semibold mb-2">Using the API</h3>
        <p className="text-[13px] text-muted mb-3">Send your key as a header. Three endpoints:</p>
        <pre className="overflow-x-auto rounded-xl bg-surface border border-line p-3 text-[12px] leading-relaxed"><code>{`# Verified claims (filter by market / stage / topic / evidence)
curl -H "Authorization: Bearer YOUR_KEY" \\
  "${base}/api/v1/claims?market=US&topic=nutritional&limit=20"

# Semantic search
curl -H "Authorization: Bearer YOUR_KEY" \\
  "${base}/api/v1/search?q=folic%20acid&markets=US,EU"

# Ask (market-aware answer + citations)
curl -X POST -H "Authorization: Bearer YOUR_KEY" -H "Content-Type: application/json" \\
  -d '{"query":"How much caffeine is safe?","markets":["EU"]}' \\
  "${base}/api/v1/ask"`}</code></pre>
      </div>

      {/* Embed snippet */}
      <div className="card p-5">
        <h3 className="text-sm font-semibold mb-1">Embed the Ask widget</h3>
        {embedKey ? (
          <>
            <p className="text-[13px] text-muted mb-3">Paste this one line onto any site — it drops in a floating &ldquo;Ask&rdquo; box.</p>
            <pre className="overflow-x-auto rounded-xl bg-surface border border-line p-3 text-[12px]"><code>{`<script src="${base}/api/embed/widget.js" data-key="YOUR_EMBED_KEY" defer></script>`}</code></pre>
            <p className="mt-2 text-[11px] text-muted">Use your <strong>embed</strong> key (the one starting <code>vk_embed_</code>). Embed keys are safe to expose in a page.</p>
          </>
        ) : (
          <p className="text-[13px] text-muted">Create an <strong>Embed</strong>-type key above to get the one-line widget snippet.</p>
        )}
      </div>
    </div>
  );
}
