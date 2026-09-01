import Nav from "@/components/Nav";
import Link from "next/link";
import { adminGate } from "@/components/AdminGate";
import { getMarkets } from "@/lib/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Markets" };

const STATUS: Record<string, { label: string; cls: string }> = {
  live: { label: "Live", cls: "bg-strong-bg text-strong-fg" },
  launching: { label: "Launching", cls: "bg-trad-bg text-trad-fg" },
  parked: { label: "Parked", cls: "bg-canvas border border-line text-muted" },
};

export default async function MarketsPage() {
  const gate = await adminGate();
  if (gate) return gate;
  const markets = await getMarkets();
  const live = markets.filter((m) => m.status === "live").length;
  const launching = markets.filter((m) => m.status === "launching").length;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Business view</span>
          <span className="text-xs uppercase tracking-wide text-muted">Markets</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Where we operate</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          {live} live markets and {launching} launching, each with its own regulator, language and rules. Halal
          certification is flagged where it matters. China is parked: supplements are heavily regulated there, so we
          keep the knowledge but hold on selling.
        </p>

        <div className="mt-5 overflow-x-auto rounded-2xl border border-line">
          <table className="w-full min-w-[820px] border-collapse text-sm bg-surface">
            <thead>
              <tr className="border-b border-line bg-canvas/60 text-[10.5px] font-semibold uppercase tracking-wide text-faint">
                <th className="px-4 py-2.5 text-left">Market</th>
                <th className="px-3 py-2.5 text-left">Status</th>
                <th className="px-3 py-2.5 text-left">Region</th>
                <th className="px-3 py-2.5 text-left">Regulator</th>
                <th className="px-3 py-2.5 text-left">Languages</th>
                <th className="px-3 py-2.5 text-center">Halal</th>
                <th className="px-3 py-2.5 text-left">Currency</th>
                <th className="px-3 py-2.5 text-right">Coverage</th>
              </tr>
            </thead>
            <tbody>
              {markets.map((m) => {
                const st = STATUS[m.status || "launching"] || STATUS.launching;
                return (
                  <tr key={m.code} className="border-b border-line last:border-0 hover:bg-plum-50/30">
                    <td className="px-4 py-3 align-top">
                      <span className="mr-2 text-base">{m.flag}</span>
                      <span className="font-medium text-ink">{m.label}</span>
                      <span className="ml-1.5 text-[11px] text-faint">{m.code}</span>
                    </td>
                    <td className="px-3 py-3 align-top"><span className={`pill text-[10px] ${st.cls}`}>{st.label}</span></td>
                    <td className="px-3 py-3 align-top text-[12.5px] text-muted">{m.region}</td>
                    <td className="px-3 py-3 align-top text-[12.5px]">{m.regulator}</td>
                    <td className="px-3 py-3 align-top text-[12.5px] text-muted">{m.languages}</td>
                    <td className="px-3 py-3 align-top text-center">{m.halal ? <span className="pill bg-plum-50 text-plum-700 text-[10px]">Required</span> : <span className="text-faint text-[11px]">—</span>}</td>
                    <td className="px-3 py-3 align-top text-[12.5px] text-muted">{m.currency}</td>
                    <td className="px-3 py-3 align-top text-right text-[12px] tabular-nums text-muted">
                      {m.status === "parked" ? <span className="text-faint">held</span> : <>{m.claims} claims · {m.sources} src</>}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>

        <p className="mt-4 text-[12px] leading-relaxed text-muted">
          Launching markets have their regulator and local sources in place, with verified content deepening over time.
          Compare their guidance in the <Link href="/compare" className="text-plum-700 hover:underline">Compare</Link> view.
        </p>
      </main>
    </>
  );
}
