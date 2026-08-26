import Nav from "@/components/Nav";
import Link from "next/link";
import { getIngredients, getConcerns } from "@/lib/data";
import { safety, EVIDENCE_LABEL } from "@/lib/safety";

export const dynamic = "force-dynamic";
export const metadata = { title: "Ingredient Library" };

export default async function IngredientsPage({ searchParams }: { searchParams: { concern?: string } }) {
  const concern = typeof searchParams?.concern === "string" ? searchParams.concern : null;
  const [ingredients, concerns] = await Promise.all([getIngredients(concern), getConcerns()]);
  const active = concerns.find((c) => c.slug === concern);

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Product foundation</span>
          <span className="text-xs uppercase tracking-wide text-muted">Ingredient Library</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Every ingredient, rated for safety</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          The building blocks we formulate and recommend with. Each one carries its evidence strength and,
          critically, a <strong>pregnancy and breastfeeding safety rating</strong>. This is the foundation the
          product advisor and the concern shortlist read from.
        </p>

        {/* safety legend */}
        <div className="mt-5 flex flex-wrap gap-x-4 gap-y-2 rounded-xl border border-line bg-surface px-4 py-3 text-[12px]">
          <span className="font-medium text-muted">Safety key:</span>
          {(["safe", "caution", "avoid", "insufficient"] as const).map((k) => (
            <span key={k} className="inline-flex items-center gap-1.5">
              <span className={`h-2 w-2 rounded-full ${safety(k).dot}`} />
              <span className="text-ink">{safety(k).label}</span>
            </span>
          ))}
        </div>

        {/* concern filter */}
        <div className="mt-5">
          <div className="mb-1.5 text-[11px] font-semibold uppercase tracking-wide text-faint">Filter by what it helps</div>
          <div className="flex flex-wrap gap-1.5">
            <Link href="/ingredients" className={`chip py-1 text-[12px] ${!concern ? "chip-active" : ""}`}>All ingredients</Link>
            {concerns.map((c) => (
              <Link key={c.slug} href={`/ingredients?concern=${c.slug}`} className={`chip py-1 text-[12px] ${concern === c.slug ? "chip-active" : ""}`}>{c.name}</Link>
            ))}
          </div>
        </div>

        {active && (
          <p className="mt-4 text-[13.5px] text-muted">
            Showing ingredients for <strong className="text-ink">{active.name}</strong>. {active.blurb}
          </p>
        )}

        {/* table */}
        <div className="mt-5 overflow-x-auto rounded-2xl border border-line">
          <table className="w-full min-w-[720px] border-collapse text-sm bg-surface">
            <thead>
              <tr className="border-b border-line bg-canvas/60">
                <th className="px-4 py-2.5 text-left text-[10.5px] font-semibold uppercase tracking-wide text-faint">Ingredient</th>
                <th className="px-4 py-2.5 text-left text-[10.5px] font-semibold uppercase tracking-wide text-faint">What it does</th>
                <th className="px-3 py-2.5 text-left text-[10.5px] font-semibold uppercase tracking-wide text-faint">Evidence</th>
                <th className="px-3 py-2.5 text-left text-[10.5px] font-semibold uppercase tracking-wide text-faint">Pregnancy</th>
                <th className="px-3 py-2.5 text-left text-[10.5px] font-semibold uppercase tracking-wide text-faint">Breastfeeding</th>
              </tr>
            </thead>
            <tbody>
              {ingredients.map((ing) => {
                const p = safety(ing.preg_safety), l = safety(ing.lactation_safety);
                return (
                  <tr key={ing.slug} className="group border-b border-line last:border-0 hover:bg-plum-50/40">
                    <td className="px-4 py-3 align-top">
                      <Link href={`/ingredients/${ing.slug}`} className="font-medium text-ink group-hover:text-plum-700">{ing.name}</Link>
                      <div className="mt-0.5 flex items-center gap-1.5">
                        {ing.category && <span className="text-[11px] text-muted">{ing.category}</span>}
                        {ing.is_tcm && <span className="pill bg-plum-50 text-plum-700 text-[9px]">traditional</span>}
                      </div>
                    </td>
                    <td className="px-4 py-3 align-top text-[13px] text-muted max-w-[320px]">{ing.what_it_does}</td>
                    <td className="px-3 py-3 align-top text-[12px] text-muted whitespace-nowrap">{EVIDENCE_LABEL[ing.evidence_level || ""] || "—"}</td>
                    <td className="px-3 py-3 align-top"><span className={`pill text-[11px] ${p.cls}`}><span className={`h-1.5 w-1.5 rounded-full ${p.dot}`} />{p.label}</span></td>
                    <td className="px-3 py-3 align-top"><span className={`pill text-[11px] ${l.cls}`}><span className={`h-1.5 w-1.5 rounded-full ${l.dot}`} />{l.label}</span></td>
                  </tr>
                );
              })}
              {ingredients.length === 0 && (
                <tr><td colSpan={5} className="px-4 py-10 text-center text-muted">No ingredients for this filter yet.</td></tr>
              )}
            </tbody>
          </table>
        </div>

        <p className="mt-4 text-[12px] leading-relaxed text-muted">
          Safety ratings are conservative and evidence-led; &ldquo;insufficient data&rdquo; is shown honestly where the
          research on pregnancy or breastfeeding is thin. This is evidence-strength curation, not medical advice.
          Always confirm with a qualified clinician.
        </p>
      </main>
    </>
  );
}
