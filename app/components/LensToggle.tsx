"use client";
import { useRouter, useSearchParams, usePathname } from "next/navigation";

// Two lenses on the same needs data: strategic (opportunities) vs consumer (solutions).
export default function LensToggle() {
  const router = useRouter();
  const pathname = usePathname();
  const params = useSearchParams();
  const active = params.get("lens") === "solutions" ? "solutions" : "opportunity";

  function select(v: string) {
    const next = new URLSearchParams(params.toString());
    if (v === "opportunity") next.delete("lens");
    else next.set("lens", v);
    const qs = next.toString();
    router.push(qs ? `${pathname}?${qs}` : pathname);
  }

  const base = "inline-flex items-center gap-1.5 rounded-full px-4 py-1.5 text-sm font-medium transition-colors border";
  const on = "bg-plum-600 text-white border-plum-600 shadow-sm";
  const off = "bg-canvas border-line text-muted hover:border-plum-400";

  return (
    <div className="inline-flex flex-wrap gap-2">
      <button onClick={() => select("opportunity")} className={`${base} ${active === "opportunity" ? on : off}`}>
        📈 Opportunities
      </button>
      <button onClick={() => select("solutions")} className={`${base} ${active === "solutions" ? on : off}`}>
        🧭 Solutions
      </button>
    </div>
  );
}
