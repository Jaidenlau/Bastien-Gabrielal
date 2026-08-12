import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import AdminPanels from "@/components/AdminPanels";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/admin";
import { getAdminStats, listSourceQueue, getAdminClaims, getRejectedCandidates } from "@/lib/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Admin" };

export default async function AdminPage() {
  const email = readSession(cookies().get(SESSION_COOKIE)?.value);

  if (!isAdmin(email)) {
    return (
      <>
        <Nav />
        <main className="mx-auto max-w-lg px-6 py-20 text-center">
          <h1 className="font-serif text-2xl font-semibold tracking-tight">Admin</h1>
          <p className="mt-2 text-muted">
            {email ? "This account isn't an admin." : "Please log in with an admin account."}
          </p>
          {!email && <Link href="/login?next=/admin" className="btn-primary mt-6">Log in</Link>}
        </main>
      </>
    );
  }

  const [stats, queue, claims, rejects] = await Promise.all([
    getAdminStats(), listSourceQueue(), getAdminClaims(""), getRejectedCandidates(),
  ]);

  const STAT = [
    { n: stats.published, label: "Published claims" },
    { n: stats.held, label: "Held / hidden" },
    { n: stats.rejected, label: "In trash bin" },
    { n: stats.queued, label: "Queued sources" },
    { n: stats.sources, label: "Sources" },
    { n: stats.competitors, label: "Competitors" },
    { n: stats.users, label: "Accounts" },
    { n: stats.chats, label: "Saved chats" },
  ];

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-4xl px-6 py-8">
        <section className="relative mb-6 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#EEF2FB] to-canvas px-6 py-7 md:px-9">
          <div className="pointer-events-none absolute -top-16 -right-8 h-52 w-52 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative">
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">Admin</p>
            <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Curation dashboard</h1>
            <p className="mt-2 text-sm text-muted">Queue sources, hide or restore claims, and clear the trash bin. Signed in as {email}.</p>
          </div>
        </section>

        <div className="grid grid-cols-2 md:grid-cols-4 gap-3 mb-8">
          {STAT.map((s) => (
            <div key={s.label} className="card p-4">
              <div className="text-2xl font-semibold tabular-nums">{s.n}</div>
              <div className="text-[11px] text-muted mt-1">{s.label}</div>
            </div>
          ))}
        </div>

        <AdminPanels initialQueue={queue} initialClaims={claims} initialRejects={rejects.slice(0, 60)} />
      </main>
    </>
  );
}
