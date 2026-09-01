import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import { getReviewQueue, getContentHealth } from "@/lib/data";
import ReviewClient from "@/components/ReviewClient";
import ConsoleTabs from "@/components/ConsoleTabs";

export const dynamic = "force-dynamic";
export const metadata = { title: "Review queue" };

export default async function ReviewPage() {
  const email = readSession(cookies().get(SESSION_COOKIE)?.value);
  if (!(await isAdmin(email))) {
    return (
      <>
        <Nav />
        <main className="mx-auto max-w-4xl px-6 py-8">
          <div className="card p-8 max-w-md">
            <h2 className="text-base font-semibold">Log in to continue</h2>
            <p className="mt-1.5 text-[13.5px] text-muted">The review queue is a team tool.</p>
            <Link href="/login" className="btn-primary mt-4 inline-block px-4 py-2 text-sm">Log in</Link>
          </div>
        </main>
      </>
    );
  }
  const [items, health] = await Promise.all([getReviewQueue(), getContentHealth()]);

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-4xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Build</span>
          <span className="text-xs uppercase tracking-wide text-muted">Approvals</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Your safety gate</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          Anything the pipeline wasn&apos;t fully sure about (auto-ingested forum themes, draft claims, or entries
          that have gone stale) waits here for a human. Approve to publish, reject to hide. An empty page is a
          good sign: it means everything live has your team&apos;s OK.
        </p>

        <ConsoleTabs />

        {/* content health — the freshness picture */}
        <div className="mt-5 grid grid-cols-3 gap-3">
          <HealthStat n={health.fresh} label="Fresh (checked < 12 mo)" tone="good" />
          <HealthStat n={health.aging} label="Aging (due a re-check)" />
          <HealthStat n={health.flagged} label="Flagged: held from chatbot" tone="warn" />
        </div>

        <div className="mt-6"><ReviewClient initial={items} /></div>
      </main>
    </>
  );
}

function HealthStat({ n, label, tone }: { n: number; label: string; tone?: "good" | "warn" }) {
  const c = tone === "good" ? "text-strong-fg" : tone === "warn" ? "text-anec-fg" : "text-plum-700";
  return (
    <div className="rounded-xl border border-line bg-surface p-3.5">
      <div className={`text-xl font-semibold tabular-nums ${c}`}>{n}</div>
      <div className="mt-0.5 text-[11.5px] leading-snug text-muted">{label}</div>
    </div>
  );
}
