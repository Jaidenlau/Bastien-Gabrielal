import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import { getSourceRegistry, getRegistryStats } from "@/lib/data";
import RegistryClient from "@/components/RegistryClient";
import ConsoleTabs from "@/components/ConsoleTabs";

export const dynamic = "force-dynamic";
export const metadata = { title: "Source registry" };

export default async function RegistryPage() {
  const email = readSession(cookies().get(SESSION_COOKIE)?.value);
  if (!(await isAdmin(email))) {
    return (
      <>
        <Nav />
        <main className="mx-auto max-w-6xl px-6 py-8">
          <div className="card p-8 max-w-md">
            <h2 className="text-base font-semibold">Log in to continue</h2>
            <p className="mt-1.5 text-[13.5px] text-muted">The source registry is a team tool.</p>
            <Link href="/login" className="btn-primary mt-4 inline-block px-4 py-2 text-sm">Log in</Link>
          </div>
        </main>
      </>
    );
  }
  const [rows, stats] = await Promise.all([getSourceRegistry(), getRegistryStats()]);

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Build</span>
          <span className="text-xs uppercase tracking-wide text-muted">Source registry</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Which sources we trust</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          This is the editorial policy of the whole knowledge base: the publishers we&apos;ll draw verified
          claims from, and how much we trust each. You own it.
        </p>

        <ConsoleTabs />

        <div className="mt-5 grid grid-cols-2 md:grid-cols-4 gap-3">
          <Stat n={stats.total} label="Sources" />
          <Stat n={stats.tier1} label="Tier 1 (highest)" tone="good" />
          <Stat n={stats.markets} label="Markets covered" />
          <Stat n={stats.claims} label="Source-backed claims" />
        </div>

        <div className="mt-6"><RegistryClient initial={rows} /></div>
      </main>
    </>
  );
}

function Stat({ n, label, tone }: { n: number; label: string; tone?: "good" }) {
  return (
    <div className="rounded-xl border border-line bg-surface p-4">
      <div className={`text-2xl font-semibold tracking-tight tabular-nums ${tone === "good" ? "text-strong-fg" : "text-plum-700"}`}>{n}</div>
      <div className="mt-1 text-[12px] leading-snug text-muted">{label}</div>
    </div>
  );
}
