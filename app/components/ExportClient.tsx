"use client";
import { useState } from "react";

const MARKETS = [
  { code: "", label: "All markets" },
  { code: "US", label: "United States" },
  { code: "CN", label: "China" },
  { code: "EU", label: "Europe" },
  { code: "AU", label: "Australia" },
];

const SETS = [
  { type: "claims", title: "Verified claims", desc: "Every published claim with its market, evidence level, entailment score, source and verbatim quote." },
  { type: "community", title: "Community voice", desc: "Evidence-checked community themes: belief, verdict, platforms and how common." },
  { type: "sources", title: "Source registry", desc: "Trusted publishers with tier, markets, claim count and last-checked date." },
];

export default function ExportClient() {
  const [market, setMarket] = useState("");
  const url = (type: string, format: string) =>
    `/api/console/export?type=${type}&format=${format}${market ? `&market=${market}` : ""}`;

  return (
    <div className="grid gap-4">
      <label className="flex items-center gap-2 text-[13px] text-muted">
        Filter by market
        <select value={market} onChange={(e) => setMarket(e.target.value)}
          className="rounded-md border border-line bg-canvas px-2.5 py-1.5 text-[13px]">
          {MARKETS.map((m) => <option key={m.code} value={m.code}>{m.label}</option>)}
        </select>
      </label>

      <div className="grid gap-3 sm:grid-cols-3">
        {SETS.map((s) => (
          <div key={s.type} className="card p-4 flex flex-col">
            <h3 className="text-sm font-semibold">{s.title}</h3>
            <p className="mt-1 flex-1 text-[12.5px] leading-relaxed text-muted">{s.desc}</p>
            <div className="mt-3 flex gap-2">
              <a href={url(s.type, "csv")} className="btn-primary px-3 py-1.5 text-[12px]">CSV</a>
              <a href={url(s.type, "json")} className="rounded-lg border border-line px-3 py-1.5 text-[12px] font-medium text-plum-700 hover:border-plum-400">JSON</a>
            </div>
          </div>
        ))}
      </div>
      <p className="text-[12px] text-muted">
        Downloads reflect what&apos;s currently published{market ? ` for ${MARKETS.find((m) => m.code === market)?.label}` : ""}. Use these for
        investor decks, partner pitches, or a backup of the asset.
      </p>
    </div>
  );
}
