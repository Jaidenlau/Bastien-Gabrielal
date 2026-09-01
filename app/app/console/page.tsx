import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import { getContentHealth, getRegistryStats, getPendingCount } from "@/lib/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Console" };

interface Tool {
  href: string;
  title: string;
  blurb: string;
  hint?: string;
  icon: JSX.Element;
}

function svg(d: string) {
  return <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round">{d.split("|").map((p, i) => <path key={i} d={p} />)}</svg>;
}

export default async function ConsoleHub() {
  const email = readSession(cookies().get(SESSION_COOKIE)?.value);
  if (!(await isAdmin(email))) {
    return (
      <>
        <Nav />
        <main className="mx-auto max-w-6xl px-6 py-8">
          <div className="card p-8 max-w-md">
            <h2 className="text-base font-semibold">Log in to continue</h2>
            <p className="mt-1.5 text-[13.5px] text-muted">The console is a team tool. It publishes to the live knowledge base, so it needs an account.</p>
            <Link href="/login" className="btn-primary mt-4 inline-block px-4 py-2 text-sm">Log in</Link>
          </div>
        </main>
      </>
    );
  }

  const [health, reg, pending] = await Promise.all([getContentHealth(), getRegistryStats(), getPendingCount()]);

  const build: Tool[] = [
    {
      href: "/console/ingest",
      title: "Ingest",
      blurb: "Paste a source, and the pipeline drafts claims, checks every quote, and publishes only what passes.",
      hint: "Add new knowledge",
      icon: svg("M12 5v14|M5 12h14"),
    },
    {
      href: "/console/registry",
      title: "Sources",
      blurb: "The publishers you trust, ranked by credibility. Turn any on or off, or add a new one.",
      hint: `${reg.enabled} of ${reg.total} active`,
      icon: svg("M4 19.5A2.5 2.5 0 0 1 6.5 17H20|M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"),
    },
    {
      href: "/console/review",
      title: "Approvals",
      blurb: "Anything the pipeline wasn't fully sure about waits here for your yes or no before it goes public.",
      hint: pending > 0 ? `${pending} waiting for you` : "All clear, nothing waiting",
      icon: svg("M9 11l3 3L22 4|M21 12v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11"),
    },
  ];
  const share: Tool[] = [
    {
      href: "/console/report",
      title: "Report",
      blurb: "A clean, printable guidance document: open it, hit print, save as PDF. Ready to hand to anyone.",
      hint: "Print / PDF",
      icon: svg("M6 9V2h12v7|M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2|M6 14h12v8H6z"),
    },
    {
      href: "/console/export",
      title: "Export",
      blurb: "Download the whole knowledge base as a spreadsheet (CSV) or data file (JSON): claims, sources, or community.",
      hint: "CSV / JSON",
      icon: svg("M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4|M7 10l5 5 5-5|M12 15V3"),
    },
  ];
  const insights: Tool[] = [
    {
      href: "/console/spend",
      title: "Spend map",
      blurb: "Where money goes by stage and category, and what recurs. An internal reference that feeds the advisor.",
      hint: "Business reference",
      icon: svg("M3 3v18h18|M7 15l4-4 3 3 5-6"),
    },
  ];
  const dev: Tool[] = [
    {
      href: "/console/api",
      title: "API & embed",
      blurb: "Let other software use the knowledge base, drop the chat widget onto any site, and switch on semantic search.",
      hint: "Advanced",
      icon: svg("M16 18l6-6-6-6|M8 6l-6 6 6 6"),
    },
  ];

  const Card = ({ t }: { t: Tool }) => (
    <Link href={t.href} className="card group flex flex-col p-5 transition-shadow hover:shadow-card">
      <div className="flex items-center gap-2.5">
        <span className="grid h-9 w-9 shrink-0 place-items-center rounded-xl bg-plum-50 text-plum-700 group-hover:bg-plum-100">{t.icon}</span>
        <h3 className="text-[15px] font-semibold">{t.title}</h3>
        {t.title === "Approvals" && pending > 0 && (
          <span className="ml-auto grid min-w-[20px] place-items-center rounded-full bg-plum-600 px-1.5 text-[11px] font-semibold leading-5 text-white">{pending}</span>
        )}
      </div>
      <p className="mt-2.5 flex-1 text-[13px] leading-relaxed text-muted">{t.blurb}</p>
      <div className="mt-3 flex items-center justify-between">
        <span className="text-[11.5px] font-medium text-faint">{t.hint}</span>
        <span className="text-plum-600 transition-transform group-hover:translate-x-0.5">→</span>
      </div>
    </Link>
  );

  const Section = ({ label, sub, tools }: { label: string; sub: string; tools: Tool[] }) => (
    <section className="mt-8">
      <div className="mb-3">
        <h2 className="text-[11px] font-semibold uppercase tracking-wider text-plum-700">{label}</h2>
        <p className="mt-0.5 text-[13px] text-muted">{sub}</p>
      </div>
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
        {tools.map((t) => <Card key={t.href} t={t} />)}
      </div>
    </section>
  );

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Team console</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Your control room</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          Everything the team uses to build, check, and share the knowledge base, grouped by what it&apos;s for.
          Pick a tool below, or jump straight in.
        </p>

        {/* live stats */}
        <div className="mt-5 grid grid-cols-3 gap-3 sm:max-w-xl">
          <div className="card px-4 py-3">
            <div className="text-xl font-semibold text-ink">{health.total}</div>
            <div className="text-[11.5px] text-muted">verified claims</div>
          </div>
          <div className="card px-4 py-3">
            <div className="text-xl font-semibold text-ink">{reg.total}</div>
            <div className="text-[11.5px] text-muted">trusted sources</div>
          </div>
          <Link href="/console/review" className="card px-4 py-3 transition-colors hover:border-plum-300">
            <div className={`text-xl font-semibold ${pending > 0 ? "text-plum-700" : "text-ink"}`}>{pending}</div>
            <div className="text-[11.5px] text-muted">waiting for approval</div>
          </Link>
        </div>

        <Section label="Build the knowledge" sub="Grow the base and keep it trustworthy." tools={build} />
        <Section label="Share it" sub="Get the knowledge out to people and partners." tools={share} />
        <Section label="Insights" sub="Internal business references, not customer-facing." tools={insights} />
        <Section label="For developers" sub="Plug the knowledge base into other software." tools={dev} />
      </main>
    </>
  );
}
