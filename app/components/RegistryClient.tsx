"use client";
import { useState } from "react";
import type { RegistrySource } from "@/lib/data";

const MARKET_OPTS = [
  { code: "US", label: "US" }, { code: "CN", label: "CN" }, { code: "EU", label: "EU" }, { code: "AU", label: "AU" },
];
const SOURCE_TYPES = [
  { v: "public_health_body", label: "Public health body" },
  { v: "clinical_guideline", label: "Clinical guideline" },
  { v: "professional_org", label: "Professional org" },
  { v: "peer_reviewed", label: "Peer-reviewed" },
  { v: "textbook", label: "Textbook" },
  { v: "news", label: "News / other" },
];
const TYPE_LABEL: Record<string, string> = Object.fromEntries(SOURCE_TYPES.map((s) => [s.v, s.label]));
const TIER_LABEL: Record<number, string> = { 1: "Tier 1 · highest", 2: "Tier 2 · strong", 3: "Tier 3 · limited", 4: "Tier 4 · anecdotal" };

export default function RegistryClient({ initial }: { initial: RegistrySource[] }) {
  const [rows, setRows] = useState<RegistrySource[]>(initial);
  const [adding, setAdding] = useState(false);
  const [err, setErr] = useState<string | null>(null);

  // add-form state
  const [publisher, setPublisher] = useState("");
  const [url, setUrl] = useState("");
  const [sourceType, setSourceType] = useState("public_health_body");
  const [markets, setMarkets] = useState<string[]>([]);
  const [tier, setTier] = useState(1);

  async function patch(id: string, body: Record<string, any>) {
    const prev = rows;
    setRows((rs) => rs.map((r) => (r.id === id ? { ...r, ...body } : r)));
    try {
      const res = await fetch("/api/console/sources", { method: "PATCH", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ id, ...body }) });
      const d = await res.json();
      if (!d.ok) throw new Error(d.error);
    } catch (e: any) {
      setRows(prev); // revert
      setErr(e?.message || "Update failed.");
    }
  }

  async function addSource() {
    setErr(null);
    if (!publisher.trim()) { setErr("Publisher is required."); return; }
    if (!markets.length) { setErr("Pick at least one market."); return; }
    setAdding(true);
    try {
      const res = await fetch("/api/console/sources", {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ publisher, url, source_type: sourceType, markets, credibility_tier: tier }),
      });
      const d = await res.json();
      if (!d.ok) throw new Error(d.error);
      // prepend a fresh row (0 claims to start)
      setRows((rs) => [{
        id: d.id, publisher, title: publisher, url: url || null, source_type: sourceType,
        markets, credibility_tier: tier, enabled: true, retrieved_date: null, claim_count: 0,
      }, ...rs.filter((r) => r.id !== d.id)]);
      setPublisher(""); setUrl(""); setMarkets([]); setTier(1);
    } catch (e: any) {
      setErr(e?.message || "Could not add source.");
    } finally {
      setAdding(false);
    }
  }

  return (
    <div className="grid gap-5">
      {err && <div className="rounded-lg border border-anec-dot/40 bg-anec-bg/40 px-3 py-2 text-[13px] text-anec-fg">{err}</div>}

      {/* Add source */}
      <div className="card p-4">
        <div className="grid gap-3 md:grid-cols-[1fr_1fr_auto] md:items-end">
          <label className="block">
            <span className="text-[12px] font-medium text-muted">Publisher</span>
            <input value={publisher} onChange={(e) => setPublisher(e.target.value)} placeholder="e.g. RCOG"
              className="mt-1 w-full rounded-lg border border-line bg-canvas px-3 py-2 text-sm outline-none focus:border-plum-400" />
          </label>
          <label className="block">
            <span className="text-[12px] font-medium text-muted">URL <span className="text-faint">(optional)</span></span>
            <input value={url} onChange={(e) => setUrl(e.target.value)} placeholder="https://…"
              className="mt-1 w-full rounded-lg border border-line bg-canvas px-3 py-2 text-sm outline-none focus:border-plum-400" />
          </label>
          <button onClick={addSource} disabled={adding} className="btn-primary px-4 py-2 text-sm disabled:opacity-60 h-fit">{adding ? "Adding…" : "Add source"}</button>
        </div>
        <div className="mt-3 flex flex-wrap items-center gap-x-5 gap-y-2">
          <label className="flex items-center gap-2 text-[12px] text-muted">
            Type
            <select value={sourceType} onChange={(e) => setSourceType(e.target.value)} className="rounded-md border border-line bg-canvas px-2 py-1 text-[13px]">
              {SOURCE_TYPES.map((s) => <option key={s.v} value={s.v}>{s.label}</option>)}
            </select>
          </label>
          <label className="flex items-center gap-2 text-[12px] text-muted">
            Tier
            <select value={tier} onChange={(e) => setTier(Number(e.target.value))} className="rounded-md border border-line bg-canvas px-2 py-1 text-[13px]">
              {[1, 2, 3, 4].map((t) => <option key={t} value={t}>{TIER_LABEL[t]}</option>)}
            </select>
          </label>
          <div className="flex items-center gap-1.5 text-[12px] text-muted">
            Markets
            {MARKET_OPTS.map((m) => (
              <button key={m.code} type="button"
                onClick={() => setMarkets((s) => s.includes(m.code) ? s.filter((x) => x !== m.code) : [...s, m.code])}
                className={`rounded-md px-2 py-1 text-[12px] font-medium border ${markets.includes(m.code) ? "bg-plum-600 text-white border-plum-600" : "border-line text-muted hover:border-plum-400"}`}>
                {m.label}
              </button>
            ))}
          </div>
        </div>
      </div>

      {/* Table */}
      <div className="card overflow-x-auto">
        <table className="w-full text-[13px]">
          <thead>
            <tr className="border-b border-line text-left text-[11px] uppercase tracking-wide text-muted">
              <th className="px-4 py-2.5 font-medium">Publisher</th>
              <th className="px-3 py-2.5 font-medium">Markets</th>
              <th className="px-3 py-2.5 font-medium">Type</th>
              <th className="px-3 py-2.5 font-medium">Tier</th>
              <th className="px-3 py-2.5 font-medium text-right">Claims</th>
              <th className="px-3 py-2.5 font-medium">Last checked</th>
              <th className="px-3 py-2.5 font-medium text-right">Trusted</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.id} className={`border-b border-line/70 last:border-0 ${r.enabled ? "" : "opacity-55"}`}>
                <td className="px-4 py-2.5">
                  <span className="font-medium">{r.publisher}</span>
                  {r.url && <a href={r.url} target="_blank" rel="noreferrer" className="ml-1.5 text-[11px] text-plum-700 hover:underline">↗</a>}
                </td>
                <td className="px-3 py-2.5 text-muted">{(r.markets || []).join(", ") || "—"}</td>
                <td className="px-3 py-2.5 text-muted">{TYPE_LABEL[r.source_type] || r.source_type?.replace(/_/g, " ")}</td>
                <td className="px-3 py-2.5">
                  <select value={r.credibility_tier ?? 2} onChange={(e) => patch(r.id, { credibility_tier: Number(e.target.value) })}
                    className={`rounded-md border px-1.5 py-0.5 text-[12px] ${r.credibility_tier === 1 ? "border-strong-dot/50 bg-strong-bg text-strong-fg" : "border-line bg-canvas"}`}>
                    {[1, 2, 3, 4].map((t) => <option key={t} value={t}>Tier {t}</option>)}
                  </select>
                </td>
                <td className="px-3 py-2.5 text-right tabular-nums font-medium">{r.claim_count}</td>
                <td className="px-3 py-2.5 text-muted">{r.retrieved_date || "—"}</td>
                <td className="px-3 py-2.5 text-right">
                  <button onClick={() => patch(r.id, { enabled: !r.enabled })}
                    className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-[11px] font-medium transition-colors ${r.enabled ? "bg-strong-bg text-strong-fg" : "bg-canvas border border-line text-muted"}`}>
                    <span className={`h-1.5 w-1.5 rounded-full ${r.enabled ? "bg-strong-dot" : "bg-line"}`} />
                    {r.enabled ? "Trusted" : "Disabled"}
                  </button>
                </td>
              </tr>
            ))}
            {rows.length === 0 && <tr><td colSpan={7} className="px-4 py-8 text-center text-muted">No sources yet.</td></tr>}
          </tbody>
        </table>
      </div>
      <p className="text-[12px] text-muted">
        Tier and trust are your editorial policy. Disabling a publisher warns the ingest console before any new
        claims are drawn from it; existing claims stay until reviewed.
      </p>
    </div>
  );
}
