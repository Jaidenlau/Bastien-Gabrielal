import Nav from "@/components/Nav";
import Link from "next/link";
import SearchBar from "@/components/SearchBar";
import { getJourneyData } from "@/lib/data";

export const dynamic = "force-dynamic";

export default async function HomePage() {
  const data = await getJourneyData();
  const vals = Object.values(data);
  const totalVerified = vals.reduce((n, r) => n + r.count, 0);
  const marketsCovered = new Set(vals.flatMap((r) => r.markets)).size || 4;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-3xl px-6 py-16 md:py-28">
        {/* Hero — calm and centred */}
        <section className="text-center">
          <p className="text-xs font-medium uppercase tracking-widest text-plum-600">
            Verified pregnancy &amp; postpartum knowledge
          </p>
          <h1 className="mt-4 font-serif text-4xl md:text-6xl font-semibold leading-[1.05] tracking-tight text-balance">
            Every claim verified.
            <br />
            Every market <span className="text-plum-700">compared.</span>
          </h1>
          <p className="mx-auto mt-5 max-w-xl text-[15px] leading-relaxed text-muted">
            A source-checked, evidence-rated reference for pregnancy and postpartum across the US, China, the EU and
            Australia — for market intelligence, and for guidance you can actually trust.
          </p>

          <div className="mx-auto mt-8 max-w-xl">
            <SearchBar />
          </div>
          <div className="mt-4 flex flex-wrap items-center justify-center gap-x-5 gap-y-2">
            <Link href="/database" className="btn-primary">Browse the verified database</Link>
            <Link href="/methodology" className="text-sm font-medium text-plum-700 hover:underline">See how it&apos;s verified</Link>
          </div>

          <div className="mt-9 flex flex-wrap items-center justify-center gap-x-4 gap-y-1.5 text-sm text-muted">
            <span><strong className="font-semibold text-ink">{totalVerified}</strong> verified claims</span>
            <span className="text-line">·</span>
            <span><strong className="font-semibold text-ink">{marketsCovered}</strong> markets</span>
            <span className="text-line">·</span>
            <span><strong className="font-semibold text-ink">100%</strong> source-grounded</span>
          </div>
        </section>

        {/* Trust — one quiet line + the four gates */}
        <section className="mt-24 border-t border-line pt-10 text-center">
          <p className="mx-auto max-w-2xl text-[14px] leading-relaxed text-muted">
            Nothing is published on anyone&apos;s say-so. Every claim traces to a real source, its quote is found
            word-for-word, an adversarial check confirms it, and it carries an evidence rating.
          </p>
          <div className="mt-5 flex flex-wrap items-center justify-center gap-2">
            {["Retrievable source", "Grounded verbatim", "Adversarially entailed", "Evidence-rated"].map((g) => (
              <span key={g} className="pill bg-strong-bg text-strong-fg text-[11px]">✓ {g}</span>
            ))}
          </div>
          <p className="mt-6 text-[12px] text-muted">
            Evidence-strength curation, not medical advice ·{" "}
            <Link href="/methodology" className="text-plum-700 hover:underline">Read the methodology</Link>
          </p>
        </section>
      </main>
    </>
  );
}
