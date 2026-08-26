import Nav from "@/components/Nav";
import Link from "next/link";
import { notFound } from "next/navigation";
import { getIngredient } from "@/lib/data";
import { safety, EVIDENCE_LABEL } from "@/lib/safety";

export const dynamic = "force-dynamic";

export async function generateMetadata({ params }: { params: { slug: string } }) {
  const ing = await getIngredient(params.slug);
  return { title: ing ? `${ing.name} · Ingredient` : "Ingredient" };
}

const STRENGTH: Record<number, string> = { 3: "Primary", 2: "Helpful", 1: "Supporting" };
const COST: Record<number, string> = { 1: "Low cost", 2: "Mid cost", 3: "Premium" };

export default async function IngredientDetail({ params }: { params: { slug: string } }) {
  const ing = await getIngredient(params.slug);
  if (!ing) notFound();

  const p = safety(ing.preg_safety), l = safety(ing.lactation_safety);
  const dose = ing.dose_low
    ? `${ing.dose_low}${ing.dose_high && ing.dose_high !== ing.dose_low ? ` to ${ing.dose_high}` : ""} ${ing.dose_unit || ""}`.trim()
    : null;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-3xl px-6 py-8">
        <Link href="/ingredients" className="text-[13px] text-plum-700 hover:underline">&larr; Ingredient Library</Link>

        <div className="mt-3 flex flex-wrap items-center gap-2">
          {ing.category && <span className="text-xs uppercase tracking-wide text-muted">{ing.category}</span>}
          {ing.is_tcm && <span className="pill bg-plum-50 text-plum-700 text-[10px]">traditional</span>}
        </div>
        <h1 className="mt-1 font-serif text-3xl font-semibold tracking-tight">{ing.name}</h1>
        {ing.aliases?.length > 0 && (
          <p className="mt-1 text-[13px] text-muted">Also known as {ing.aliases.join(", ")}</p>
        )}
        {ing.what_it_does && <p className="mt-3 text-[15.5px] leading-relaxed">{ing.what_it_does}</p>}

        {/* SAFETY — the headline */}
        <div className="mt-6 grid gap-3 sm:grid-cols-2">
          <div className="card p-5">
            <div className="text-[11px] font-semibold uppercase tracking-wide text-faint">In pregnancy</div>
            <div className="mt-2"><span className={`pill text-sm ${p.cls}`}><span className={`h-2 w-2 rounded-full ${p.dot}`} />{p.label}</span></div>
          </div>
          <div className="card p-5">
            <div className="text-[11px] font-semibold uppercase tracking-wide text-faint">While breastfeeding</div>
            <div className="mt-2"><span className={`pill text-sm ${l.cls}`}><span className={`h-2 w-2 rounded-full ${l.dot}`} />{l.label}</span></div>
          </div>
        </div>

        {/* facts */}
        <div className="mt-4 card divide-y divide-line p-0">
          <Row label="Evidence strength" value={EVIDENCE_LABEL[ing.evidence_level || ""] || "Not rated"} />
          {dose && <Row label="Typical daily amount" value={dose} />}
          {ing.food_sources && <Row label="Food sources" value={ing.food_sources} />}
          {ing.interactions && <Row label="Interactions & notes" value={ing.interactions} />}
          {ing.cost_tier && <Row label="Cost" value={COST[ing.cost_tier] || "—"} />}
          {ing.notes && <Row label="Note" value={ing.notes} />}
        </div>

        {/* concerns it serves */}
        {ing.concerns.length > 0 && (
          <section className="mt-6">
            <h2 className="text-sm font-semibold tracking-tight">What it helps with</h2>
            <div className="mt-2 flex flex-wrap gap-1.5">
              {ing.concerns.map((c) => (
                <Link key={c.slug} href={`/ingredients?concern=${c.slug}`} className="chip py-1 text-[12.5px]">
                  {c.name}
                  <span className="ml-1 text-[10px] text-muted">{STRENGTH[c.strength] || ""}</span>
                </Link>
              ))}
            </div>
          </section>
        )}

        {/* market regulatory notes */}
        {ing.markets.length > 0 && (
          <section className="mt-6">
            <h2 className="text-sm font-semibold tracking-tight">Market notes</h2>
            <div className="mt-2 card divide-y divide-line p-0">
              {ing.markets.map((m) => (
                <div key={m.market} className="flex items-start gap-3 px-4 py-2.5 text-[13px]">
                  <span className="mono w-8 shrink-0 font-semibold text-plum-700">{m.market}</span>
                  <span><span className="font-medium">{m.status}</span>{m.claim_rules ? `: ${m.claim_rules}` : ""}</span>
                </div>
              ))}
            </div>
          </section>
        )}

        <p className="mt-6 border-t border-line pt-4 text-[12px] leading-relaxed text-muted">
          Evidence-strength curation, not medical advice. Safety ratings are conservative and shown honestly,
          including where the pregnancy or breastfeeding research is limited. Always confirm with a qualified
          clinician before starting a supplement.
        </p>
      </main>
    </>
  );
}

function Row({ label, value }: { label: string; value: string }) {
  return (
    <div className="flex flex-col gap-0.5 px-4 py-3 sm:flex-row sm:gap-4">
      <span className="w-40 shrink-0 text-[12px] font-medium uppercase tracking-wide text-faint">{label}</span>
      <span className="text-[14px]">{value}</span>
    </div>
  );
}
