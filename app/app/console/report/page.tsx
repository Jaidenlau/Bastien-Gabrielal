import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import { getReportClaims, ReportClaim } from "@/lib/data";
import { stageLabel, topicLabel, marketLabel, LIFE_STAGES, Market, isMarket } from "@/lib/types";
import ReportControls from "@/components/ReportControls";
import ConsoleTabs from "@/components/ConsoleTabs";

export const dynamic = "force-dynamic";
export const metadata = { title: "Report" };

const STAGE_ORDER = LIFE_STAGES.map((s) => s.code);

export default async function ReportPage({ searchParams }: { searchParams: { market?: string } }) {
  const email = readSession(cookies().get(SESSION_COOKIE)?.value);
  if (!(await isAdmin(email))) {
    return (
      <>
        <Nav />
        <main className="mx-auto max-w-4xl px-6 py-8">
          <div className="card p-8 max-w-md">
            <h2 className="text-base font-semibold">Log in to continue</h2>
            <p className="mt-1.5 text-[13.5px] text-muted">The report is a team tool.</p>
            <Link href="/login" className="btn-primary mt-4 inline-block px-4 py-2 text-sm">Log in</Link>
          </div>
        </main>
      </>
    );
  }
  const market = isMarket(searchParams?.market) ? searchParams!.market! : null;
  const claims = await getReportClaims(market);

  // Group by stage → topic.
  const byStage: Record<string, Record<string, ReportClaim[]>> = {};
  for (const c of claims) {
    (byStage[c.life_stage] ||= {});
    (byStage[c.life_stage][c.topic] ||= []).push(c);
  }
  const today = new Date().toISOString().slice(0, 10);
  const scopeLabel = market ? marketLabel(market as Market) : "US · China · EU · Australia";

  return (
    <>
      <Nav />
      <main className="report-page mx-auto max-w-3xl px-6 py-8">
        <div data-no-print><ConsoleTabs /></div>
        <div className="mt-4"><ReportControls /></div>

        {/* The document itself */}
        <article>
          <header className="border-b-2 border-plum-600 pb-4 mb-6">
            <div className="text-[11px] font-semibold uppercase tracking-widest text-plum-600">Verified Knowledge Base</div>
            <h1 className="mt-1 font-serif text-3xl font-semibold tracking-tight">Verified Pregnancy &amp; Postpartum Guidance</h1>
            <p className="mt-1.5 text-[13px] text-muted">{scopeLabel} · {claims.length} source-checked claims · generated {today}</p>
          </header>

          {STAGE_ORDER.filter((st) => byStage[st]).map((st) => (
            <section key={st} className="mb-6 break-inside-avoid">
              <h2 className="font-serif text-lg font-semibold text-plum-700 border-b border-line pb-1 mb-2">{stageLabel(st)}</h2>
              {Object.keys(byStage[st]).map((tp) => (
                <div key={tp} className="mb-3">
                  <h3 className="text-[12px] font-semibold uppercase tracking-wide text-muted mb-1">{topicLabel(tp)}</h3>
                  <ul className="space-y-1.5">
                    {byStage[st][tp].map((c, i) => (
                      <li key={i} className="text-[13.5px] leading-snug">
                        <span className="mr-1.5 inline-block rounded bg-canvas border border-line px-1 py-0.5 text-[10px] font-medium text-muted align-middle">{c.market}</span>
                        {c.statement}
                        {c.publisher && <span className="text-muted">, {c.publisher}</span>}
                      </li>
                    ))}
                  </ul>
                </div>
              ))}
            </section>
          ))}

          {claims.length === 0 && <p className="text-muted">No published claims for this market yet.</p>}

          <footer className="mt-8 border-t border-line pt-3 text-[11px] leading-relaxed text-muted">
            Every claim is traceable to a named source and verified word-for-word against it. Evidence-strength
            curation, not medical advice. In an emergency, contact your care provider or local emergency number.
            © Verified Knowledge Base, {today.slice(0, 4)}.
          </footer>
        </article>
      </main>
    </>
  );
}
