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
      <main className="mx-auto max-w-6xl px-6 py-8">
        {/* HERO — what this is + the primary action */}
        <section className="relative mb-8 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#EEF2FB] to-canvas px-6 py-9 md:px-10 md:py-12">
          <div className="pointer-events-none absolute -top-16 -right-8 h-56 w-56 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="pointer-events-none absolute -bottom-24 left-1/4 h-52 w-52 rounded-full bg-[#9CB0DF]/25 blur-3xl" aria-hidden />
          <div className="relative max-w-3xl">
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-3">Verified pregnancy &amp; postpartum knowledge system</p>
            <h1 className="font-serif text-3xl md:text-[2.7rem] font-semibold tracking-tight leading-[1.05]">
              Every claim verified.<br />Every market <span className="text-plum-700">compared.</span>
            </h1>
            <p className="mt-4 max-w-xl text-[15px] leading-relaxed text-muted">
              A source-checked, evidence-rated knowledge base for pregnancy and postpartum across the US, China,
              the EU and Australia — for market intelligence, and for guidance you can actually trust.
            </p>

            <div className="mt-6 max-w-xl">
              <SearchBar />
            </div>
            <div className="mt-3 flex flex-wrap items-center gap-3">
              <Link href="/database" className="btn-primary">Browse the verified database →</Link>
              <Link href="/methodology" className="text-sm font-medium text-plum-700 hover:underline">See how it&apos;s verified</Link>
            </div>

            <div className="mt-6 flex flex-wrap items-center gap-x-4 gap-y-1.5 text-sm text-muted">
              <span><strong className="text-ink font-semibold">{totalVerified}</strong> verified claims</span>
              <span className="text-line">·</span>
              <span><strong className="text-ink font-semibold">{marketsCovered}</strong> markets</span>
              <span className="text-line">·</span>
              <span><strong className="text-ink font-semibold">100%</strong> source-grounded</span>
            </div>
          </div>
        </section>

        {/* START HERE — the clear 3-step procedure */}
        <section className="mb-10">
          <h2 className="text-lg font-semibold tracking-tight mb-1">New here? Start with these.</h2>
          <p className="text-sm text-muted mb-4">Three ways in — pick whichever fits what you need.</p>
          <div className="grid gap-3 md:grid-cols-3">
            <StepCard n={1} href="/database" title="Browse the database" desc="Every claim, sourced, dated and rated. Filter by market and stage." cta="Open the database" />
            <StepCard n={2} href="/compare" title="Compare the four markets" desc="See where the US, China, EU and Australia agree — and where they diverge." cta="Compare markets" />
            <StepCard n={3} href="/warning-signs" title="Check warning signs" desc="The verified red-flags for each stage, with when to seek urgent care." cta="See warning signs" />
          </div>
        </section>

        {/* COMMUNITY VOICE — the headline new layer */}
        <section className="mb-10">
          <Link href="/community" className="group block overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#EEF2FB] to-canvas p-6 md:p-8 hover:border-plum-400 transition-colors">
            <div className="flex items-center gap-2 mb-2">
              <span className="pill bg-plum-100 text-plum-700 text-[11px]">New</span>
              <span className="text-[11px] uppercase tracking-widest text-muted">Community voice</span>
            </div>
            <h2 className="font-serif text-xl md:text-2xl font-semibold tracking-tight">What parents actually say — checked against the evidence</h2>
            <p className="mt-2 max-w-2xl text-[14px] leading-relaxed text-muted">
              We gather the beliefs and questions spreading on Reddit, Instagram, Facebook, TikTok and local
              forums across four markets, then grade each one against our verified sources.
            </p>
            <div className="mt-4 flex flex-wrap gap-2 text-[11px]">
              <span className="pill bg-strong-bg text-strong-fg"><span className="h-1.5 w-1.5 rounded-full bg-strong-dot" /> Supported</span>
              <span className="pill bg-trad-bg text-trad-fg"><span className="h-1.5 w-1.5 rounded-full bg-trad-dot" /> Mixed</span>
              <span className="pill bg-anec-bg text-anec-fg"><span className="h-1.5 w-1.5 rounded-full bg-anec-dot" /> Contradicted</span>
              <span className="pill bg-surface border border-line text-muted"><span className="h-1.5 w-1.5 rounded-full bg-line" /> Not yet verified</span>
            </div>
            <span className="mt-4 inline-flex items-center gap-1 text-sm font-medium text-plum-700">Explore community voice <span className="transition-transform group-hover:translate-x-0.5">→</span></span>
          </Link>
          <div className="mt-2 pl-1">
            <Link href="/intelligence" className="text-sm font-medium text-muted hover:text-plum-700">Or open the intelligence dashboard — trends, gaps &amp; what to verify next →</Link>
          </div>
        </section>

        {/* TWO DOORS — the two audiences, labelled */}
        <section className="mb-10">
          <div className="mb-3 flex items-center gap-2">
            <span className="h-4 w-1 rounded-full bg-plum-500" />
            <h2 className="text-base font-semibold tracking-tight">Market intelligence</h2>
          </div>
          <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
            <DoorCard href="/community" title="Community voice" desc="What forums & social say, graded against the evidence." />
            <DoorCard href="/compare" title="Compare markets" desc="Coverage heatmap and where guidance diverges across markets." />
            <DoorCard href="/opportunities" title="Opportunities" desc="Unmet needs and open whitespace in the market." />
            <DoorCard href="/competitors" title="Competitors" desc="20 companies, their claims fact-checked against the evidence." />
          </div>
        </section>

        <section className="mb-10">
          <div className="mb-3 flex items-center gap-2">
            <span className="h-4 w-1 rounded-full bg-[#9CB0DF]" />
            <h2 className="text-base font-semibold tracking-tight">Guidance for parents</h2>
          </div>
          <div className="grid gap-3 sm:grid-cols-3">
            <DoorCard href="/journey" title="The journey map" desc="An interactive map of the whole pregnancy & postpartum journey." />
            <DoorCard href="/week" title="Week by week" desc="Enter your due date and see the guidance for your current stage." />
            <DoorCard href="/glossary" title="Glossary" desc="Plain-language definitions of common terms." />
          </div>
        </section>

        {/* TRUST STRIP */}
        <section className="rounded-2xl border border-line bg-surface p-5 md:p-6">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div>
              <h2 className="text-sm font-semibold tracking-tight">Why you can trust what&apos;s here</h2>
              <p className="mt-1 text-[13px] text-muted max-w-2xl">
                Nothing is published on anyone&apos;s say-so. Every claim traces to a real source, its quote is found
                word-for-word, an adversarial check confirms it, and it carries an evidence rating.
              </p>
            </div>
            <Link href="/methodology" className="shrink-0 text-sm font-medium text-plum-700 hover:underline">Read the methodology →</Link>
          </div>
          <div className="mt-4 flex flex-wrap gap-2 text-[11px]">
            {["Retrievable source", "Grounded verbatim", "Adversarially entailed", "Evidence-rated"].map((g) => (
              <span key={g} className="pill bg-strong-bg text-strong-fg">✓ {g}</span>
            ))}
          </div>
          <p className="mt-4 border-t border-line pt-3 text-[11px] text-muted">
            Evidence-strength curation, not medical advice. In an emergency, contact your care provider or local emergency number.
          </p>
        </section>
      </main>
    </>
  );
}

function StepCard({ n, href, title, desc, cta }: { n: number; href: string; title: string; desc: string; cta: string }) {
  return (
    <Link href={href} className="group card p-5 hover:border-plum-400 transition-colors">
      <div className="flex items-center gap-2.5 mb-2">
        <span className="grid h-7 w-7 place-items-center rounded-full bg-plum-600 text-sm font-semibold text-white">{n}</span>
        <h3 className="text-[15px] font-semibold tracking-tight group-hover:text-plum-700">{title}</h3>
      </div>
      <p className="text-[13px] leading-relaxed text-muted">{desc}</p>
      <span className="mt-3 inline-flex items-center gap-1 text-sm font-medium text-plum-700">{cta} <span className="transition-transform group-hover:translate-x-0.5">→</span></span>
    </Link>
  );
}

function DoorCard({ href, title, desc }: { href: string; title: string; desc: string }) {
  return (
    <Link href={href} className="group rounded-xl border border-line bg-surface p-4 hover:border-plum-400 transition-colors">
      <div className="flex items-center justify-between">
        <h3 className="text-sm font-semibold group-hover:text-plum-700">{title}</h3>
        <span className="text-muted transition-transform group-hover:translate-x-0.5">→</span>
      </div>
      <p className="mt-1 text-[12.5px] leading-relaxed text-muted">{desc}</p>
    </Link>
  );
}
