import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import ConsoleTabs from "@/components/ConsoleTabs";
import { getSpendMap, SPEND_STAGES } from "@/lib/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Spend map" };

function spendClass(n: number): string {
  if (!n) return "text-faint";
  if (n >= 5) return "bg-plum-600 text-white";
  if (n >= 4) return "bg-plum-500 text-white";
  if (n >= 3) return "bg-plum-400 text-white";
  if (n >= 2) return "bg-plum-200 text-plum-800";
  return "bg-plum-100 text-plum-700";
}
const REC: Record<string, { label: string; cls: string }> = {
  recurring: { label: "Recurring", cls: "bg-strong-bg text-strong-fg" },
  mixed: { label: "Mixed", cls: "bg-trad-bg text-trad-fg" },
  oneoff: { label: "One-off", cls: "bg-canvas border border-line text-muted" },
};

export default async function ConsoleSpendPage() {
  const email = readSession(cookies().get(SESSION_COOKIE)?.value);
  if (!(await isAdmin(email))) {
    return (
      <>
        <Nav />
        <main className="mx-auto max-w-4xl px-6 py-8">
          <div className="card p-8 max-w-md">
            <h2 className="text-base font-semibold">Log in to continue</h2>
            <p className="mt-1.5 text-[13.5px] text-muted">The spend map is an internal reference for the team.</p>
            <Link href="/login" className="btn-primary mt-4 inline-block px-4 py-2 text-sm">Log in</Link>
          </div>
        </main>
      </>
    );
  }
  const cats = await getSpendMap();

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Insights</span>
          <span className="text-xs uppercase tracking-wide text-muted">Spend map</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Where the money goes</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          An internal reference: relative spend by stage and category. The categories tagged
          <span className="mx-1 pill bg-strong-bg text-strong-fg text-[10px]">Recurring</span>
          are where lifetime value lives. This feeds the advisor behind the scenes; it is not a customer-facing page.
        </p>

        <ConsoleTabs />

        <div className="mt-5 flex flex-wrap items-center gap-x-4 gap-y-2 text-[11px] text-muted">
          <span className="font-medium">Spend:</span>
          <span className="inline-flex items-center gap-1">less
            <span className="h-3 w-4 rounded bg-plum-100" /><span className="h-3 w-4 rounded bg-plum-300" />
            <span className="h-3 w-4 rounded bg-plum-500" /><span className="h-3 w-4 rounded bg-plum-600" />more</span>
        </div>

        <div className="mt-4 overflow-x-auto rounded-2xl border border-line">
          <table className="w-full min-w-[760px] border-collapse text-sm bg-surface">
            <thead>
              <tr className="border-b border-line bg-canvas/60">
                <th className="px-4 py-2.5 text-left text-[10.5px] font-semibold uppercase tracking-wide text-faint">Category</th>
                <th className="px-2 py-2.5 text-left text-[10.5px] font-semibold uppercase tracking-wide text-faint">Type</th>
                {SPEND_STAGES.map((s) => (
                  <th key={s.key} className="px-1 py-2.5 text-center text-[10.5px] font-medium text-muted whitespace-nowrap">{s.label}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {cats.map((c) => {
                const rec = REC[c.recurrence || "mixed"] || REC.mixed;
                return (
                  <tr key={c.slug} className="border-b border-line last:border-0">
                    <td className="px-4 py-2.5 text-[13px] font-medium text-ink">{c.name}</td>
                    <td className="px-2 py-2.5"><span className={`pill text-[10px] ${rec.cls}`}>{rec.label}</span></td>
                    {SPEND_STAGES.map((s) => {
                      const n = c.cells[s.key] || 0;
                      return (
                        <td key={s.key} className="p-1">
                          <div className={`grid h-9 place-items-center rounded-md text-[12px] font-semibold ${spendClass(n)}`} title={`${c.name} · ${s.label}: ${n}/5`}>{n || "·"}</div>
                        </td>
                      );
                    })}
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>

        <p className="mt-4 text-[12px] leading-relaxed text-muted">A first-pass model from market research. Figures are relative (0 to 5), not currency.</p>
      </main>
    </>
  );
}
