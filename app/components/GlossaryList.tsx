"use client";
import { useMemo, useState } from "react";
import { GLOSSARY } from "@/lib/glossary";

export default function GlossaryList() {
  const [q, setQ] = useState("");
  const filtered = useMemo(() => {
    const s = q.trim().toLowerCase();
    const list = s
      ? GLOSSARY.filter((t) => t.term.toLowerCase().includes(s) || t.def.toLowerCase().includes(s) || (t.also || "").toLowerCase().includes(s))
      : GLOSSARY;
    return [...list].sort((a, b) => a.term.localeCompare(b.term));
  }, [q]);

  return (
    <div>
      <input
        value={q}
        onChange={(e) => setQ(e.target.value)}
        placeholder="Search terms…"
        className="mb-5 w-full max-w-md rounded-xl border border-line bg-surface px-4 py-2.5 text-sm outline-none focus:border-plum-400"
      />
      {filtered.length === 0 ? (
        <p className="text-muted">No terms match “{q}”.</p>
      ) : (
        <dl className="space-y-3">
          {filtered.map((t) => (
            <div key={t.term} className="rounded-xl border border-line bg-surface p-4">
              <dt className="text-sm font-semibold text-ink">
                {t.term}
                {t.also && <span className="ml-2 text-[11px] font-normal text-muted">also: {t.also}</span>}
              </dt>
              <dd className="mt-1 text-[14px] leading-relaxed text-ink/85">{t.def}</dd>
            </div>
          ))}
        </dl>
      )}
    </div>
  );
}
