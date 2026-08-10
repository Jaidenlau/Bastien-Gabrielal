"use client";

import { useState } from "react";
import Link from "next/link";
import MarketTag from "./MarketTag";
import type { OpportunityNeed } from "@/lib/data";

const STAGE_ORDER = [
  "preconception", "pregnancy_t1", "pregnancy_t2", "pregnancy_t3",
  "postpartum_early", "postpartum_months_1_3", "postpartum_months_4_12",
];
const STAGE_LABEL: Record<string, string> = {
  preconception: "Preconception", pregnancy_t1: "First trimester", pregnancy_t2: "Second trimester",
  pregnancy_t3: "Third trimester", postpartum_early: "Early recovery (0–6 wks)",
  postpartum_months_1_3: "Months 1–3", postpartum_months_4_12: "Months 4–12",
};
const SEV: Record<string, { cls: string; dot: string }> = {
  high: { cls: "bg-anec-bg text-anec-fg", dot: "bg-anec-dot" },
  medium: { cls: "bg-trad-bg text-trad-fg", dot: "bg-trad-dot" },
  low: { cls: "bg-canvas border border-line text-muted", dot: "bg-line" },
};

export default function NeedsAccordion({ needs, lens }: { needs: OpportunityNeed[]; lens: "opportunity" | "solutions" }) {
  const byStage = new Map<string, OpportunityNeed[]>();
  for (const n of needs) (byStage.get(n.life_stage) ?? byStage.set(n.life_stage, []).get(n.life_stage)!).push(n);
  const stages = Array.from(byStage.entries()).sort((a, b) => STAGE_ORDER.indexOf(a[0]) - STAGE_ORDER.indexOf(b[0]));

  return (
    <>
      {stages.map(([stage, items]) => (
        <div key={stage} className="mb-5">
          <div className="text-xs font-medium uppercase tracking-wide text-muted mb-2">{STAGE_LABEL[stage] || stage}</div>
          <div className="rounded-2xl border border-line bg-surface divide-y divide-line overflow-hidden">
            {items.map((n) => (
              <NeedRow key={n.id} need={n} lens={lens} />
            ))}
          </div>
        </div>
      ))}
    </>
  );
}

function NeedRow({ need, lens }: { need: OpportunityNeed; lens: "opportunity" | "solutions" }) {
  const [open, setOpen] = useState(false);
  const sev = SEV[need.gap_severity || "low"] || SEV.low;
  const whitespace = need.competitors.length === 0;
  return (
    <div>
      <button onClick={() => setOpen(!open)} className="flex w-full items-center gap-3 px-4 py-3 text-left hover:bg-plum-50/50 transition-colors">
        <MarketTag code={need.market} />
        {lens === "opportunity" && need.gap_severity && (
          <span className={`pill ${sev.cls} text-[11px]`}><span className={`h-1.5 w-1.5 rounded-full ${sev.dot}`} /> {need.gap_severity}</span>
        )}
        <span className="min-w-0 flex-1 text-sm font-medium truncate">{need.need_description}</span>
        {lens === "opportunity" && whitespace && (
          <span className="pill bg-plum-50 text-plum-700 text-[11px] shrink-0">✦ whitespace</span>
        )}
        <span className="hidden sm:block text-xs text-muted shrink-0">
          {need.competitors.length ? `${need.competitors.length} solving` : "0 solving"}
        </span>
        <span className={`text-muted transition-transform ${open ? "rotate-90" : ""}`}>›</span>
      </button>

      {open && (
        <div className="bg-canvas px-4 py-3 text-sm space-y-3">
          {need.gap_analysis && (
            <p className="text-muted"><span className="text-ink font-medium">Gap:</span> {need.gap_analysis}</p>
          )}
          {lens === "opportunity" && need.opportunity_note && (
            <div className="rounded-lg bg-plum-50 border border-plum-100 p-3">
              <div className="text-[11px] font-medium uppercase tracking-wide text-plum-700 mb-1">Opportunity</div>
              <p className="text-plum-700">{need.opportunity_note}</p>
            </div>
          )}
          {lens === "solutions" && need.existing_solutions && (
            <div>
              <div className="text-[11px] font-medium uppercase tracking-wide text-muted mb-1">What exists</div>
              <p>{need.existing_solutions}</p>
            </div>
          )}
          <div className="flex flex-wrap items-center gap-1.5">
            <span className="text-[11px] uppercase tracking-wide text-muted mr-1">{lens === "opportunity" ? "Addressed by" : "Players"}</span>
            {need.competitors.length ? (
              need.competitors.map((c) => (
                <Link key={c.id} href={`/competitors/${c.id}`} className="chip py-1 text-xs">{c.company}</Link>
              ))
            ) : (
              <span className="pill bg-plum-50 text-plum-700 text-[11px]">No established solution yet</span>
            )}
          </div>
          {need.demand_note && <p className="text-[11px] text-muted">Demand: {need.demand_note}</p>}
        </div>
      )}
    </div>
  );
}
