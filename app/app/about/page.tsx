import Nav from "@/components/Nav";
import Link from "next/link";

export const metadata = {
  title: "About & medical disclaimer · Verified Knowledge Base",
};

export default function AboutPage() {
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-3xl px-6 py-8">
        <section className="relative mb-8 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6 py-7 md:px-9">
          <div className="pointer-events-none absolute -top-16 -right-8 h-52 w-52 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative">
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">About this resource</p>
            <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight leading-tight">
              What this is — and what it isn&apos;t
            </h1>
            <p className="mt-2 text-muted text-sm max-w-2xl">
              An evidence-rated, source-checked, market-aware reference for pregnancy and postpartum across
              the United States, China, Europe and Australia.
            </p>
          </div>
        </section>

        {/* Emergency notice — first, deliberately */}
        <div className="mb-8 rounded-2xl border border-anec-fg/25 bg-anec-bg/60 p-5">
          <h2 className="text-sm font-semibold text-anec-fg mb-1.5">If something feels wrong, get help now</h2>
          <p className="text-[14px] leading-relaxed text-ink/85">
            This site is for information, not emergencies. For heavy bleeding, severe or sudden pain,
            a high fever, your baby moving less than usual, signs of pre-eclampsia (bad headache, vision
            changes, sudden swelling), or any thoughts of harming yourself or your baby — contact your
            doctor or midwife, or call your local emergency number, immediately. Trust your instincts;
            it is always okay to seek care.
          </p>
        </div>

        <div className="space-y-8">
          <Block title="It is not medical advice">
            <p>
              Everything here describes what published guidance and research say. It is <strong>not medical
              advice, not a diagnosis, and not a substitute</strong> for care from a qualified clinician who
              knows your history. Pregnancy is individual — always confirm decisions with your own doctor or
              midwife before acting on anything you read here.
            </p>
          </Block>

          <Block title="How claims get in">
            <p className="mb-3">
              Nothing is published on someone&apos;s say-so. Every claim passes an automated pipeline before it
              becomes visible, and anything that fails is turned away:
            </p>
            <ul className="space-y-2">
              {[
                ["Retrievable source", "the statement traces to a real, fetchable source page."],
                ["Grounded", "a supporting quote is found word-for-word in that source — no paraphrase."],
                ["Entailed", "an adversarial check confirms the quote actually supports the claim."],
                ["Rated", "it carries an evidence level, so you can see how strong the backing is."],
              ].map(([t, d]) => (
                <li key={t} className="flex gap-3">
                  <span className="mt-1.5 h-2 w-2 shrink-0 rounded-full bg-strong-dot" />
                  <span className="text-[14px] leading-relaxed"><strong className="font-medium">{t}</strong> — {d}</span>
                </li>
              ))}
            </ul>
            <p className="mt-3 text-sm text-muted">
              You can inspect the verdict on every claim, and the ones we rejected, on the{" "}
              <Link href="/review" className="text-plum-700 underline underline-offset-2">verification audit</Link>.
            </p>
          </Block>

          <Block title="What the evidence levels mean">
            <div className="grid gap-2 sm:grid-cols-3">
              <Level dot="bg-strong-dot" label="Strong evidence" desc="Backed by clinical guidelines or high-quality research." />
              <Level dot="bg-trad-dot" label="Traditional practice" desc="Long-established cultural practice; not the same as clinical proof." />
              <Level dot="bg-anec-dot" label="Anecdotal" desc="Commonly reported, but weakly evidenced. Treat with caution." />
            </div>
          </Block>

          <Block title="Why four markets">
            <p>
              Guidance genuinely differs by country — on screening, supplements, vaccines and postpartum
              care. We keep US, China, EU and Australia side by side so you can see where they agree and
              where they diverge, rather than assuming one country&apos;s advice applies everywhere. Where
              markets disagree, we show it plainly on the{" "}
              <Link href="/compare" className="text-plum-700 underline underline-offset-2">Compare</Link> view.
            </p>
          </Block>

          <Block title="Languages">
            <p>
              The site can display in around 100 languages. Those translations are machine-generated for
              accessibility — <strong>English is the source of truth</strong>, so for anything clinical, check
              the original English wording or confirm with your clinician.
            </p>
          </Block>

          <Block title="Privacy">
            <p>
              You can browse the whole site without an account. If you create one, we store only your email
              and a securely hashed password to keep you signed in — nothing about what you read.
            </p>
          </Block>
        </div>

        <p className="mt-10 border-t border-line pt-6 text-[12px] text-muted">
          If you believe any claim here is inaccurate or out of date, please tell us so we can re-check it
          against the source.
        </p>
      </main>
    </>
  );
}

function Block({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section>
      <h2 className="text-lg font-semibold tracking-tight mb-2">{title}</h2>
      <div className="text-[15px] leading-relaxed text-ink/90">{children}</div>
    </section>
  );
}

function Level({ dot, label, desc }: { dot: string; label: string; desc: string }) {
  return (
    <div className="rounded-xl border border-line bg-surface p-3.5">
      <div className="flex items-center gap-2 mb-1">
        <span className={`h-2 w-2 rounded-full ${dot}`} />
        <span className="text-sm font-medium">{label}</span>
      </div>
      <p className="text-[12.5px] leading-relaxed text-muted">{desc}</p>
    </div>
  );
}
