"use client";
import { useMemo, useState, useEffect } from "react";
import Link from "next/link";
import { stageLabel } from "@/lib/types";
import type { ProductRow } from "@/lib/data";

interface ConcernOpt { slug: string; name: string }

// The "what should I take?" advisor. Deliberately not bespoke: it maps a stage
// and a few chosen concerns to ONE stage kit (the System) plus a couple of
// targeted add-ons. Personalisation is light; the kit is the answer.
export default function Advisor({
  stageCode, catalog, concerns,
}: { stageCode: string; catalog: ProductRow[]; concerns: ConcernOpt[] }) {
  const isPostpartum = stageCode.startsWith("postpartum");
  const [nursing, setNursing] = useState(isPostpartum);
  useEffect(() => { setNursing(isPostpartum); }, [isPostpartum]);

  const stageProducts = useMemo(() => catalog.filter((p) => p.stages.includes(stageCode)), [catalog, stageCode]);
  const kit = useMemo(() => stageProducts.find((p) => p.is_kit) || null, [stageProducts]);
  const addonPool = useMemo(() => stageProducts.filter((p) => !p.is_kit), [stageProducts]);

  // Selectable concerns = those any product at this stage can address.
  const availConcerns = useMemo(() => {
    const set = new Set<string>();
    stageProducts.forEach((p) => p.concerns.forEach((c) => set.add(c)));
    return concerns.filter((c) => set.has(c.slug));
  }, [stageProducts, concerns]);

  const [selected, setSelected] = useState<string[]>([]);
  useEffect(() => { setSelected(kit?.concerns || []); }, [kit]);
  const toggle = (slug: string) => setSelected((s) => (s.includes(slug) ? s.filter((x) => x !== slug) : [...s, slug]));

  const addons = useMemo(() => {
    const chosen = selected.length ? selected : (kit?.concerns || []);
    const scored = addonPool
      .map((p) => ({ p, hits: p.concerns.filter((c) => chosen.includes(c)).length }))
      .filter((x) => x.hits > 0)
      .sort((a, b) => b.hits - a.hits);
    return scored.slice(0, 3).map((x) => x.p);
  }, [addonPool, selected, kit]);

  const nursingWarn = (p: ProductRow) =>
    nursing ? p.ingredients.filter((i) => i.lact === "avoid" || i.lact === "caution").map((i) => i.name) : [];

  if (!kit && addons.length === 0) {
    return (
      <div className="card p-5 text-[13.5px] text-muted">
        We don&apos;t have a kit mapped to this exact stage yet. Explore the{" "}
        <Link href="/products" className="text-plum-700 hover:underline">full range</Link>.
      </div>
    );
  }

  return (
    <div>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="font-serif text-xl font-semibold tracking-tight">Your plan for {stageLabel(stageCode)}</h2>
          <p className="mt-0.5 text-[13.5px] text-muted">One kit matched to your stage. Add a targeted product only if you want to.</p>
        </div>
        {isPostpartum && (
          <label className="flex items-center gap-2 text-[12.5px] text-muted">
            <span>Breastfeeding</span>
            <button
              type="button" role="switch" aria-checked={nursing} onClick={() => setNursing((v) => !v)}
              className={`relative h-5 w-9 rounded-full transition-colors ${nursing ? "bg-plum-600" : "bg-line"}`}
            >
              <span className={`absolute top-0.5 h-4 w-4 rounded-full bg-white transition-transform ${nursing ? "translate-x-4" : "translate-x-0.5"}`} />
            </button>
          </label>
        )}
      </div>

      {/* the kit — the primary answer */}
      {kit && (
        <div className="mt-3 card border-plum-300 bg-plum-50/40 p-5">
          <div className="flex flex-wrap items-start justify-between gap-3">
            <div className="min-w-0">
              <span className="pill bg-plum-600 text-white text-[10px]">Your kit · the System</span>
              <h3 className="mt-2 font-serif text-xl font-semibold">{kit.name}</h3>
              <p className="mt-1 text-[14px] text-muted">{kit.tagline}</p>
              <div className="mt-2 flex flex-wrap items-center gap-x-3 gap-y-1 text-[12px] text-muted">
                {kit.format && <span>{kit.format}</span>}
                {kit.price != null && <span className="font-medium text-ink">${kit.price}{kit.subscription ? "/mo" : ""}</span>}
              </div>
            </div>
            <Link href={`/products/${kit.slug}`} className="btn-primary shrink-0 px-4 py-2 text-sm">See what&apos;s inside</Link>
          </div>
          <div className="mt-3 flex flex-wrap gap-1.5">
            {kit.ingredients.slice(0, 8).map((i) => <span key={i.name} className="chip py-0.5 text-[11px]">{i.name}</span>)}
          </div>
          {nursingWarn(kit).length > 0 && (
            <p className="mt-2.5 text-[12px] text-trad-fg">While breastfeeding, check with your clinician on: {nursingWarn(kit).join(", ")}.</p>
          )}
        </div>
      )}

      {/* refine */}
      {availConcerns.length > 0 && (
        <div className="mt-4">
          <div className="mb-1.5 text-[11px] font-semibold uppercase tracking-wide text-faint">Focused on anything in particular?</div>
          <div className="flex flex-wrap gap-1.5">
            {availConcerns.map((c) => (
              <button key={c.slug} type="button" onClick={() => toggle(c.slug)}
                className={`chip py-1 text-[12px] ${selected.includes(c.slug) ? "chip-active" : ""}`}>{c.name}</button>
            ))}
          </div>
        </div>
      )}

      {/* add-ons */}
      {addons.length > 0 && (
        <div className="mt-4">
          <div className="mb-2 text-[11px] font-semibold uppercase tracking-wide text-faint">Optional add-ons for your focus</div>
          <div className="grid gap-2.5 sm:grid-cols-3">
            {addons.map((p) => {
              const warn = nursingWarn(p);
              return (
                <Link key={p.slug} href={`/products/${p.slug}`} className="card group p-4 transition-shadow hover:shadow-card">
                  <div className="text-[14px] font-semibold group-hover:text-plum-700">{p.name}</div>
                  <p className="mt-0.5 text-[12.5px] text-muted">{p.tagline}</p>
                  <div className="mt-2 flex items-center justify-between text-[12px]">
                    <span className="text-muted">{p.format}</span>
                    {p.price != null && <span className="font-medium text-ink">${p.price}{p.subscription ? "/mo" : ""}</span>}
                  </div>
                  {warn.length > 0 && <p className="mt-1.5 text-[11px] text-trad-fg">Nursing: check {warn.join(", ")}</p>}
                </Link>
              );
            })}
          </div>
        </div>
      )}

      <p className="mt-4 text-[11.5px] leading-relaxed text-muted">
        Suggestions are matched to your stage and safety-checked, not a prescription. &ldquo;Insufficient data&rdquo; and
        nursing cautions are shown honestly. Always confirm with your own clinician.
      </p>
    </div>
  );
}
