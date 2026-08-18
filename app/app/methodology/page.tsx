import Nav from "@/components/Nav";
import Link from "next/link";

export const metadata = { title: "Methodology" };

const GATES = [
  ["Retrievable source", "Every claim must trace to a real, fetchable source page from a body we trust. If the page can't be retrieved, the claim can't be made."],
  ["Grounded — verbatim", "A supporting quote must be found word-for-word in that source. Paraphrases, summaries and anything the model 'remembered' are rejected at this gate. This is what stops hallucinated citations."],
  ["Entailed — adversarially", "A separate verifier is asked to disprove the claim from the quote alone. The claim only passes if the quote genuinely supports it, with a confidence of at least 0.70."],
  ["Corroborated", "The claim carries its source count and an evidence rating, so you can see how much backing sits behind it — not just that it passed."],
];

const TIERS = [
  ["Tier 1", "National guidance & public-health bodies", "ACOG, NHS, CDC, FDA, WHO, RANZCOG, NHMRC, Pregnancy Birth & Baby, national health commissions."],
  ["Tier 2", "Peer-reviewed research", "Systematic reviews and studies indexed on PubMed / PMC."],
  ["Tier 3", "Reputable secondary sources", "Established medical references, used only to corroborate — never as the sole basis for a claim."],
];

export default function MethodologyPage() {
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-3xl px-6 py-8">
        <section className="relative mb-8 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#EEF2FB] to-canvas px-6 py-7 md:px-9">
          <div className="pointer-events-none absolute -top-16 -right-8 h-52 w-52 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative">
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">Methodology</p>
            <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight leading-tight">How we decide what&apos;s true</h1>
            <p className="mt-2 text-muted text-sm max-w-2xl">
              Accuracy here is enforced by a pipeline, not a person&apos;s judgement. This is exactly how a claim
              earns its place — and how it&apos;s rated once it does.
            </p>
          </div>
        </section>

        <div className="space-y-9">
          <section>
            <h2 className="text-lg font-semibold tracking-tight mb-1">The four gates</h2>
            <p className="text-sm text-muted mb-4">A claim is published only if it clears all four. Anything that fails is logged, not hidden.</p>
            <ol className="space-y-3">
              {GATES.map(([t, d], i) => (
                <li key={t} className="flex gap-4 rounded-2xl border border-line bg-surface p-4">
                  <span className="grid h-7 w-7 shrink-0 place-items-center rounded-full bg-plum-600 text-sm font-semibold text-white">{i + 1}</span>
                  <div>
                    <div className="text-sm font-semibold">{t}</div>
                    <p className="mt-1 text-[13.5px] leading-relaxed text-ink/85">{d}</p>
                  </div>
                </li>
              ))}
            </ol>
            <p className="mt-3 text-sm text-muted">
              See every verdict — and the rejects — on the{" "}
              <Link href="/review" className="text-plum-700 underline underline-offset-2">verification audit</Link>.
            </p>
          </section>

          <section>
            <h2 className="text-lg font-semibold tracking-tight mb-1">Evidence levels</h2>
            <p className="text-sm text-muted mb-4">Passing the gates means a claim is faithfully sourced. This rating tells you how strong that source is.</p>
            <div className="space-y-2">
              <Level dot="bg-strong-dot" label="Strong evidence" desc="Backed by clinical guidelines or high-quality research (systematic reviews, major trials)." />
              <Level dot="bg-trad-dot" label="Traditional practice" desc="A long-established cultural practice — documented and real, but not the same as clinical proof. Flagged so it's never mistaken for one." />
              <Level dot="bg-anec-dot" label="Anecdotal" desc="Commonly reported but weakly evidenced. Included for completeness, marked to be treated with caution." />
            </div>
          </section>

          <section>
            <h2 className="text-lg font-semibold tracking-tight mb-1">Which sources we trust</h2>
            <p className="text-sm text-muted mb-4">Sources are tiered. Blogs, forums and marketing are excluded — the pipeline rejects them by design.</p>
            <div className="space-y-2">
              {TIERS.map(([tier, name, ex]) => (
                <div key={tier} className="rounded-xl border border-line bg-surface p-4">
                  <div className="flex items-baseline gap-2">
                    <span className="pill bg-plum-50 text-plum-700 text-[11px]">{tier}</span>
                    <span className="text-sm font-medium">{name}</span>
                  </div>
                  <p className="mt-1 text-[12.5px] text-muted">{ex}</p>
                </div>
              ))}
            </div>
          </section>

          <section>
            <h2 className="text-lg font-semibold tracking-tight mb-1">Community voice, kept separate</h2>
            <p className="text-[15px] leading-relaxed text-ink/90">
              Alongside the verified base we track what people actually say on forums and social platforms — a
              deliberately separate layer. Those themes are paraphrased and de-identified (never a real person&apos;s
              post), and each is graded against our verified sources: <strong>supported</strong>, <strong>mixed</strong>,{" "}
              <strong>contradicted</strong>, or <strong>not yet verified</strong>. Nothing from a forum is ever treated
              as fact — the verdict only ever comes from the evidence. The &ldquo;not yet verified&rdquo; pile is the
              queue that decides what we verify next. A pipeline clusters raw posts into themes, paraphrases and
              de-identifies them, tags them, and runs the evidence check automatically; results are held for review
              before they go public. See <Link href="/community" className="text-plum-700 underline underline-offset-2">Community voice</Link> and
              the <Link href="/intelligence" className="text-plum-700 underline underline-offset-2">intelligence dashboard</Link>.
            </p>
          </section>

          <section>
            <h2 className="text-lg font-semibold tracking-tight mb-1">One claim per market</h2>
            <p className="text-[15px] leading-relaxed text-ink/90">
              Guidance differs by country, so a fact that varies becomes a separate claim for each market rather
              than one blurred average. Where the four markets disagree, we surface it on the{" "}
              <Link href="/compare" className="text-plum-700 underline underline-offset-2">Compare</Link> view instead of hiding the disagreement.
            </p>
          </section>

          <section>
            <h2 className="text-lg font-semibold tracking-tight mb-1">Keeping it current</h2>
            <p className="text-[15px] leading-relaxed text-ink/90">
              The base grows by re-running the pipeline over a curated list of trusted sources; each claim can be
              re-verified against its live source at any time. Guidance changes — if you spot something out of
              date, tell us and we&apos;ll re-check it.
            </p>
          </section>

          <section>
            <h2 className="text-lg font-semibold tracking-tight mb-1">Honest limits</h2>
            <p className="text-[15px] leading-relaxed text-ink/90">
              This is curation of what the evidence says — <strong>not medical advice</strong>. Translations into
              other languages are machine-generated (English is the source of truth). Always confirm decisions with
              a qualified clinician. More in <Link href="/about" className="text-plum-700 underline underline-offset-2">About &amp; disclaimer</Link>.
            </p>
          </section>
        </div>
      </main>
    </>
  );
}

function Level({ dot, label, desc }: { dot: string; label: string; desc: string }) {
  return (
    <div className="rounded-xl border border-line bg-surface p-4">
      <div className="flex items-center gap-2 mb-1">
        <span className={`h-2.5 w-2.5 rounded-full ${dot}`} />
        <span className="text-sm font-medium">{label}</span>
      </div>
      <p className="text-[13px] leading-relaxed text-muted">{desc}</p>
    </div>
  );
}
