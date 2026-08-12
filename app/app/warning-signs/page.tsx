import Nav from "@/components/Nav";
import Link from "next/link";
import { getRedFlagClaims } from "@/lib/data";
import { MARKETS, stageLabel, LIFE_STAGES } from "@/lib/types";

export const dynamic = "force-dynamic";
export const metadata = { title: "Warning signs" };

function flag(code: string) { return MARKETS.find((m) => m.code === code)?.flag ?? ""; }

export default async function WarningSignsPage() {
  const claims = await getRedFlagClaims();
  const byStage = new Map<string, typeof claims>();
  for (const c of claims) (byStage.get(c.life_stage) ?? byStage.set(c.life_stage, []).get(c.life_stage)!).push(c);
  const orderedStages = LIFE_STAGES.map((s) => s.code).filter((code) => byStage.has(code));

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-3xl px-6 py-8">
        {/* Emergency banner first, deliberately */}
        <section className="mb-8 rounded-3xl border border-anec-fg/30 bg-anec-bg/60 p-6">
          <p className="text-xs font-semibold uppercase tracking-widest text-anec-fg mb-2">If it&apos;s an emergency</p>
          <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight leading-tight text-ink">
            Trust your instincts and get help
          </h1>
          <p className="mt-3 text-[15px] leading-relaxed text-ink/85">
            For <strong>heavy bleeding</strong>, <strong>severe or sudden pain</strong>, a <strong>high fever</strong>,
            your <strong>baby moving less</strong> than usual, signs of <strong>pre-eclampsia</strong> (bad headache,
            vision changes, sudden swelling), or any <strong>thoughts of harming yourself or your baby</strong> —
            contact your doctor or midwife, or call your local emergency number, <strong>right away</strong>. It is
            always okay to seek care.
          </p>
        </section>

        <p className="text-sm text-muted mb-6">
          Below are verified warning-sign entries from the knowledge base, by stage. This is information, not a
          diagnosis — when in doubt, seek care. Guidance can vary by country (see the flags).
        </p>

        {claims.length === 0 ? (
          <div className="card p-8 text-center text-muted">No warning-sign entries loaded yet.</div>
        ) : (
          <div className="space-y-7">
            {orderedStages.map((stage) => (
              <section key={stage}>
                <h2 className="mb-2 text-sm font-semibold uppercase tracking-wide text-muted">{stageLabel(stage)}</h2>
                <div className="space-y-1.5">
                  {byStage.get(stage)!.map((c) => (
                    <Link key={c.id} href={`/claim/${c.id}`} className="flex items-start gap-3 rounded-xl border border-line bg-surface p-3.5 hover:border-anec-fg/40 transition-colors">
                      <span className="mt-0.5 text-anec-fg" aria-hidden>
                        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 9v4M12 17h.01M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/></svg>
                      </span>
                      <div className="min-w-0">
                        <p className="text-sm font-medium leading-snug text-ink">{c.title || c.statement}</p>
                        <p className="text-[11px] text-muted mt-0.5">{flag(c.market)} {c.market}</p>
                      </div>
                    </Link>
                  ))}
                </div>
              </section>
            ))}
          </div>
        )}
      </main>
    </>
  );
}
