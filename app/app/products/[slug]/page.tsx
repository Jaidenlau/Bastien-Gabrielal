import Nav from "@/components/Nav";
import Link from "next/link";
import { notFound } from "next/navigation";
import { getProduct } from "@/lib/data";
import { safety } from "@/lib/safety";
import { stageLabel } from "@/lib/types";

export const dynamic = "force-dynamic";

export async function generateMetadata({ params }: { params: { slug: string } }) {
  const p = await getProduct(params.slug);
  return { title: p ? p.name : "Product" };
}

export default async function ProductDetail({ params }: { params: { slug: string } }) {
  const p = await getProduct(params.slug);
  if (!p) notFound();
  const ings: any[] = p.ingredients || [];

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-3xl px-6 py-8">
        <Link href="/products" className="text-[13px] text-plum-700 hover:underline">&larr; The range</Link>

        <div className="mt-3 flex flex-wrap items-center gap-2">
          <span className={`pill text-[10px] ${p.is_kit ? "bg-plum-600 text-white" : "bg-plum-50 text-plum-700"}`}>{p.is_kit ? "Stage kit · the System" : "Targeted add-on"}</span>
        </div>
        <h1 className="mt-2 font-serif text-3xl font-semibold tracking-tight">{p.name}</h1>
        <p className="mt-2 text-[15.5px] leading-relaxed text-muted">{p.tagline}</p>

        <div className="mt-4 flex flex-wrap items-center gap-x-4 gap-y-1 text-[13.5px]">
          {p.format && <span className="text-muted">{p.format}</span>}
          {p.price != null && <span className="font-semibold text-ink">${p.price}{p.subscription ? " / month" : ""}</span>}
        </div>

        {/* fits */}
        {p.stages?.length > 0 && (
          <div className="mt-5">
            <div className="text-[11px] font-semibold uppercase tracking-wide text-faint">Fits</div>
            <div className="mt-1.5 flex flex-wrap gap-1.5">
              {p.stages.map((s) => <span key={s} className="pill bg-canvas border border-line text-muted text-[11.5px]">{stageLabel(s)}</span>)}
            </div>
          </div>
        )}

        {/* what's inside — ingredients with safety */}
        <section className="mt-6">
          <h2 className="text-sm font-semibold tracking-tight">What&apos;s inside</h2>
          <p className="mt-0.5 text-[12.5px] text-muted">Every ingredient, with its pregnancy and breastfeeding safety shown openly.</p>
          <div className="mt-3 overflow-x-auto rounded-2xl border border-line">
            <table className="w-full min-w-[440px] border-collapse text-sm bg-surface">
              <thead>
                <tr className="border-b border-line bg-canvas/60 text-[10.5px] font-semibold uppercase tracking-wide text-faint">
                  <th className="px-4 py-2.5 text-left">Ingredient</th>
                  <th className="px-3 py-2.5 text-left">Pregnancy</th>
                  <th className="px-3 py-2.5 text-left">Breastfeeding</th>
                </tr>
              </thead>
              <tbody>
                {ings.map((i) => {
                  const pr = safety(i.preg), la = safety(i.lact);
                  return (
                    <tr key={i.name} className="border-b border-line last:border-0">
                      <td className="px-4 py-2.5 font-medium">
                        {i.slug ? <Link href={`/ingredients/${i.slug}`} className="hover:text-plum-700">{i.name}</Link> : i.name}
                      </td>
                      <td className="px-3 py-2.5"><span className={`pill text-[10.5px] ${pr.cls}`}><span className={`h-1.5 w-1.5 rounded-full ${pr.dot}`} />{pr.label}</span></td>
                      <td className="px-3 py-2.5"><span className={`pill text-[10.5px] ${la.cls}`}><span className={`h-1.5 w-1.5 rounded-full ${la.dot}`} />{la.label}</span></td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </section>

        {/* concerns */}
        {p.concerns?.length > 0 && (
          <section className="mt-6">
            <h2 className="text-sm font-semibold tracking-tight">What it helps with</h2>
            <div className="mt-2 flex flex-wrap gap-1.5">
              {p.concerns.map((c) => (
                <Link key={c} href={`/ingredients?concern=${c}`} className="chip py-1 text-[12.5px]">{c.replace(/-/g, " ")}</Link>
              ))}
            </div>
          </section>
        )}

        <div className="mt-7">
          <Link href="/week" className="btn-primary inline-block px-4 py-2 text-sm">See if this fits my stage</Link>
        </div>

        <p className="mt-6 border-t border-line pt-4 text-[12px] leading-relaxed text-muted">
          Illustrative product for the platform. Evidence-strength curation, not medical advice. Confirm any supplement
          with your own clinician, especially while pregnant or breastfeeding.
        </p>
      </main>
    </>
  );
}
