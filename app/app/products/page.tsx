import Nav from "@/components/Nav";
import Link from "next/link";
import { getCatalog } from "@/lib/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "The range" };

export default async function ProductsPage() {
  const catalog = await getCatalog();
  const kits = catalog.filter((p) => p.is_kit);
  const addons = catalog.filter((p) => !p.is_kit);

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-5xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">The range</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">One system, for each stage</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          Not two hundred products to decode. A small set of well-designed kits, matched to where you are, with a
          handful of targeted add-ons. Every ingredient is evidence-rated and safety-checked.
        </p>
        <div className="mt-4">
          <Link href="/week" className="btn-primary inline-block px-4 py-2 text-sm">Find my plan</Link>
          <span className="ml-3 text-[13px] text-muted">Answer one thing, your due date, and we match your kit.</span>
        </div>

        {/* The System — the kits as a journey */}
        <section className="mt-9">
          <h2 className="font-serif text-xl font-semibold tracking-tight">The System</h2>
          <p className="mt-1 text-[13.5px] text-muted">One kit per stage. It ships on your stage clock, so you never have to reassemble it.</p>
          <div className="mt-4 grid gap-3 sm:grid-cols-2">
            {kits.map((p, i) => (
              <Link key={p.slug} href={`/products/${p.slug}`} className="card group flex flex-col p-5 transition-shadow hover:shadow-card">
                <div className="flex items-center gap-2">
                  <span className="grid h-6 w-6 shrink-0 place-items-center rounded-full bg-plum-100 text-[11px] font-semibold text-plum-700">{i + 1}</span>
                  <h3 className="font-serif text-lg font-semibold group-hover:text-plum-700">{p.name}</h3>
                </div>
                <p className="mt-1.5 flex-1 text-[13.5px] text-muted">{p.tagline}</p>
                <div className="mt-3 flex items-center justify-between text-[12.5px]">
                  <span className="text-muted">{p.format}</span>
                  {p.price != null && <span className="font-semibold text-ink">${p.price}{p.subscription ? "/mo" : ""}</span>}
                </div>
              </Link>
            ))}
          </div>
        </section>

        {/* Targeted add-ons */}
        <section className="mt-10">
          <h2 className="font-serif text-xl font-semibold tracking-tight">Targeted add-ons</h2>
          <p className="mt-1 text-[13.5px] text-muted">Optional, for a specific focus, layered on top of your kit.</p>
          <div className="mt-4 grid gap-3 sm:grid-cols-3">
            {addons.map((p) => (
              <Link key={p.slug} href={`/products/${p.slug}`} className="card group flex flex-col p-4 transition-shadow hover:shadow-card">
                <h3 className="text-[15px] font-semibold group-hover:text-plum-700">{p.name}</h3>
                <p className="mt-1 flex-1 text-[12.5px] text-muted">{p.tagline}</p>
                <div className="mt-2.5 flex items-center justify-between text-[12px]">
                  <span className="text-muted">{p.format}</span>
                  {p.price != null && <span className="font-semibold text-ink">${p.price}{p.subscription ? "/mo" : ""}</span>}
                </div>
              </Link>
            ))}
          </div>
        </section>

        <p className="mt-9 border-t border-line pt-4 text-[12px] leading-relaxed text-muted">
          Illustrative range for the platform. Evidence-strength curation, not medical advice. Formulas are shown with
          the evidence and pregnancy or breastfeeding safety behind every ingredient.
        </p>
      </main>
    </>
  );
}
