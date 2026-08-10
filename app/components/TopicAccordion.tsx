"use client";

import { useState } from "react";
import Link from "next/link";
import EvidenceBadge from "./EvidenceBadge";
import MarketTag from "./MarketTag";
import { TOPIC_LABELS, topicLabel, LIFE_STAGES, stageLabel, Market, EvidenceLevel } from "@/lib/types";

export interface TopicClaim {
  id: string;
  market: Market;
  evidence_level: string;
  title: string;
  statement: string;
  source: string | null;
}
export interface Topic {
  key: string;
  life_stage: string;
  topic_domain: string;
  markets: Market[];
  divergent: boolean;
  consensus: boolean;
  claims: TopicClaim[];
}

export default function TopicAccordion({ topics, combined }: { topics: Topic[]; combined: boolean }) {
  // group by band → stage
  const bands: { group: string; stages: { life_stage: string; topics: Topic[] }[] }[] = [];
  for (const grp of ["Pregnancy", "Postpartum"]) {
    const codes = LIFE_STAGES.filter((s) => s.group === grp).map((s) => s.code);
    const inBand = topics.filter((t) => codes.includes(t.life_stage));
    if (!inBand.length) continue;
    const stages: { life_stage: string; topics: Topic[] }[] = [];
    for (const code of codes) {
      const ts = inBand.filter((t) => t.life_stage === code);
      if (ts.length) stages.push({ life_stage: code, topics: ts });
    }
    bands.push({ group: grp, stages });
  }

  return (
    <>
      {bands.map((band) => (
        <section key={band.group} className="mb-8">
          <h2 className="text-lg font-semibold tracking-tight mb-3">{band.group}</h2>
          {band.stages.map((st) => (
            <div key={st.life_stage} className="mb-5">
              <div className="text-xs font-medium uppercase tracking-wide text-muted mb-2">{stageLabel(st.life_stage)}</div>
              <div className="rounded-2xl border border-line bg-surface divide-y divide-line overflow-hidden">
                {st.topics.map((t) => (
                  <TopicRow key={t.key} topic={t} combined={combined} />
                ))}
              </div>
            </div>
          ))}
        </section>
      ))}
    </>
  );
}

function TopicRow({ topic, combined }: { topic: Topic; combined: boolean }) {
  const [open, setOpen] = useState(false);
  const icon = TOPIC_LABELS[topic.topic_domain]?.icon ?? "•";
  return (
    <div>
      <button
        onClick={() => setOpen(!open)}
        className="flex w-full items-center gap-3 px-4 py-3 text-left hover:bg-plum-50/50 transition-colors"
      >
        <span className="text-lg leading-none">{icon}</span>
        <span className="font-medium">{topicLabel(topic.topic_domain)}</span>
        {topic.divergent && (
          <span className="pill bg-anec-bg text-anec-fg text-[11px]"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" /> Divergent</span>
        )}
        {topic.consensus && (
          <span className="pill bg-strong-bg text-strong-fg text-[11px]"><span className="h-1.5 w-1.5 rounded-full bg-strong-dot" /> Consensus</span>
        )}
        <span className="ml-auto flex items-center gap-3">
          {combined && (
            <span className="hidden sm:flex gap-1">
              {topic.markets.map((m) => (
                <MarketTag key={m} code={m} />
              ))}
            </span>
          )}
          <span className="text-xs text-muted">{topic.claims.length}</span>
          <span className={`text-muted transition-transform ${open ? "rotate-90" : ""}`}>›</span>
        </span>
      </button>

      {open && (
        <div className="bg-canvas px-4 py-2 space-y-1">
          {topic.claims.map((c) => (
            <Link
              key={c.id}
              href={`/claim/${c.id}`}
              className="group block rounded-lg px-3 py-2.5 border-l-2 border-line hover:border-plum-400 hover:bg-surface transition-colors"
            >
              <div className="flex items-center gap-2 mb-1">
                {combined && <MarketTag code={c.market} />}
                <EvidenceBadge level={c.evidence_level as EvidenceLevel} />
                <span className="ml-auto text-[11px] text-muted opacity-0 group-hover:opacity-100 transition-opacity">details →</span>
              </div>
              <p className="text-sm font-medium leading-snug">{c.title}</p>
              {c.source && <p className="mt-0.5 text-[11px] text-muted">{c.source}</p>}
            </Link>
          ))}
        </div>
      )}
    </div>
  );
}
