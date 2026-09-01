import Nav from "@/components/Nav";
import Link from "next/link";
import { adminGate } from "@/components/AdminGate";
import { getOpportunityMap, getMoments, getComplaints, OppRow } from "@/lib/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Opportunity map" };

const FACTORS: { key: keyof OppRow; label: string }[] = [
  { key: "desire", label: "Desire" },
  { key: "willingness", label: "Pay" },
  { key: "repeatability", label: "Repeat" },
  { key: "whitespace", label: "Space" },
  { key: "provability", label: "Proof" },
];

function tier(score: number): { label: string; cls: string } {
  if (score >= 900) return { label: "Build first", cls: "bg-strong-bg text-strong-fg" };
  if (score >= 500) return { label: "Strong", cls: "bg-trad-bg text-trad-fg" };
  if (score >= 300) return { label: "Watch", cls: "bg-canvas border border-line text-muted" };
  return { label: "Later", cls: "bg-canvas border border-line text-faint" };
}

export default async function OpportunityMapPage() {
  const gate = await adminGate();
  if (gate) return gate;
  const [rows, moments, complaints] = await Promise.all([getOpportunityMap(), getMoments(), getComplaints()]);
  const maxScore = Math.max(1, ...rows.map((r) => r.score));

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-5xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Business view</span>
          <span className="text-xs uppercase tracking-wide text-muted">Opportunity map</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Where to build next</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          Every concern scored on the five things that turn a need into a business. A high score means desire,
          willingness to pay, repeat purchase, open competitive space, and provable safety all point the same way.
          This is the screen that decides the next product.
        </p>

        {/* the model */}
        <div className="mt-4 rounded-xl border border-line bg-surface px-4 py-3 text-[12.5px] text-muted">
          <span className="font-medium text-ink">Opportunity</span> = Desire &times; Willingness to pay &times; Repeatability &times; Whitespace &times; Provability. Each factor is scored 1 to 5; the score is their product.
        </div>

        {/* ranked concerns */}
        <div className="mt-5 space-y-2.5">
          {rows.map((r, i) => {
            const t = tier(r.score);
            return (
              <div key={r.slug} className="card p-4">
                <div className="flex items-start gap-4">
                  <div className="w-7 shrink-0 pt-0.5 text-center font-serif text-lg font-semibold text-plum-700">{i + 1}</div>
                  <div className="min-w-0 flex-1">
                    <div className="flex flex-wrap items-center gap-2">
                      <Link href={`/ingredients?concern=${r.slug}`} className="text-[15px] font-semibold hover:text-plum-700">{r.name}</Link>
                      <span className={`pill text-[10px] ${t.cls}`}>{t.label}</span>
                      {r.category && <span className="text-[11px] text-muted">{r.category}</span>}
                    </div>
                    {/* factor bars */}
                    <div className="mt-2 grid grid-cols-2 gap-x-6 gap-y-1 sm:grid-cols-5 sm:gap-x-4">
                      {FACTORS.map((f) => {
                        const v = Number(r[f.key]);
                        return (
                          <div key={f.key} className="flex items-center gap-1.5">
                            <span className="w-10 shrink-0 text-[10px] uppercase tracking-wide text-faint">{f.label}</span>
                            <span className="h-1.5 flex-1 overflow-hidden rounded-full bg-canvas">
                              <span className="block h-full rounded-full bg-plum-400" style={{ width: `${(v / 5) * 100}%` }} />
                            </span>
                            <span className="w-3 text-right text-[10px] tabular-nums text-muted">{v}</span>
                          </div>
                        );
                      })}
                    </div>
                    {/* ingredients */}
                    <div className="mt-2.5 flex flex-wrap items-center gap-1.5">
                      <span className="text-[11px] text-muted">Ready to formulate with:</span>
                      {r.top_ingredients.slice(0, 5).map((ing) => (
                        <span key={ing} className="chip py-0.5 text-[11px]">{ing}</span>
                      ))}
                      <span className="text-[11px] text-faint">{r.safe_count} of {r.ingredient_count} pregnancy-usable</span>
                    </div>
                  </div>
                  {/* score */}
                  <div className="shrink-0 text-right">
                    <div className="font-serif text-2xl font-semibold tabular-nums text-ink">{r.score}</div>
                    <div className="h-1 w-16 overflow-hidden rounded-full bg-canvas">
                      <div className="h-full rounded-full bg-plum-500" style={{ width: `${(r.score / maxScore) * 100}%` }} />
                    </div>
                  </div>
                </div>
              </div>
            );
          })}
        </div>

        {/* Moments of need */}
        <section className="mt-10">
          <h2 className="font-serif text-xl font-semibold tracking-tight">The moments she becomes a buyer</h2>
          <p className="mt-1 max-w-2xl text-[13.5px] text-muted">Specific triggers that decide product, message and timing.</p>
          <div className="mt-3 grid gap-2.5 sm:grid-cols-2">
            {moments.map((m) => (
              <div key={m.name} className="flex items-start gap-3 rounded-xl border border-line bg-surface p-3.5">
                <span className="mt-0.5 h-2 w-2 shrink-0 rounded-full bg-plum-500" />
                <div>
                  <div className="text-[13.5px] font-semibold">{m.name}</div>
                  <div className="text-[12.5px] text-muted">{m.note}</div>
                  <div className="mt-1 flex flex-wrap gap-1.5 text-[10.5px] text-faint">
                    {m.concern_slug && <Link href={`/ingredients?concern=${m.concern_slug}`} className="pill bg-plum-50 text-plum-700">{m.concern_slug.replace(/-/g, " ")}</Link>}
                    {m.channel && <span className="pill bg-canvas border border-line text-muted">{m.channel}</span>}
                  </div>
                </div>
              </div>
            ))}
          </div>
        </section>

        {/* Dissatisfaction -> design principles */}
        <section className="mt-10">
          <h2 className="font-serif text-xl font-semibold tracking-tight">What women hate today</h2>
          <p className="mt-1 max-w-2xl text-[13.5px] text-muted">Mined complaints, each turned into a design principle. Every gripe is a product brief.</p>
          <div className="mt-3 card divide-y divide-line p-0">
            {complaints.map((c) => (
              <div key={c.gripe} className="grid grid-cols-1 gap-2 px-4 py-3 sm:grid-cols-[1fr_auto_1.1fr] sm:items-center sm:gap-4">
                <span className="text-[13px] italic text-muted">&ldquo;{c.gripe}&rdquo;</span>
                <span className="hidden text-plum-400 sm:block">&rarr;</span>
                <span className="text-[13px] font-medium">{c.design_principle}</span>
              </div>
            ))}
          </div>
        </section>

        <p className="mt-8 border-t border-line pt-4 text-[12px] leading-relaxed text-muted">
          Scores are a first pass, refined continuously as community demand, competitor coverage and evidence
          update. Evidence-strength curation for a business decision, not medical or investment advice.
        </p>
      </main>
    </>
  );
}
