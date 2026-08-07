"use client";
import { MARKETS, isMarket } from "@/lib/types";
import { useRouter, useSearchParams, usePathname } from "next/navigation";

// Combined-first, single-select. Absence of a `market` param = the combined
// cross-market view (the default "ultimate" lens). Picking a flag drills in.
export default function MarketToggle() {
  const router = useRouter();
  const pathname = usePathname();
  const params = useSearchParams();
  const current = params.get("market");
  const active = isMarket(current) ? current : "combined";

  function select(view: string) {
    const next = new URLSearchParams(params.toString());
    if (view === "combined") next.delete("market");
    else next.set("market", view);
    const qs = next.toString();
    router.push(qs ? `${pathname}?${qs}` : pathname);
  }

  const base =
    "inline-flex items-center gap-1.5 rounded-full px-3.5 py-1.5 text-sm font-medium transition-colors border";

  return (
    <div className="flex flex-wrap items-center gap-2">
      <button
        onClick={() => select("combined")}
        className={
          active === "combined"
            ? `${base} bg-plum-600 text-white border-plum-600 shadow-sm`
            : `${base} bg-canvas border-line text-muted hover:border-plum-400`
        }
      >
        <span>◆</span> Combined
      </button>
      <span className="text-line select-none">·</span>
      {MARKETS.map((m) => (
        <button
          key={m.code}
          onClick={() => select(m.code)}
          className={
            active === m.code
              ? `${base} bg-plum-600 text-white border-plum-600 shadow-sm`
              : `${base} bg-canvas border-line text-muted hover:border-plum-400`
          }
        >
          <span>{m.flag}</span> {m.code}
        </button>
      ))}
    </div>
  );
}
