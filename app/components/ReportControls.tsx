"use client";
import { useRouter, useSearchParams, usePathname } from "next/navigation";

const MARKETS = [
  { code: "", label: "All markets" },
  { code: "US", label: "United States" },
  { code: "CN", label: "China" },
  { code: "EU", label: "Europe" },
  { code: "AU", label: "Australia" },
];

export default function ReportControls() {
  const router = useRouter();
  const path = usePathname();
  const params = useSearchParams();
  const market = params.get("market") || "";

  function pick(v: string) {
    const p = new URLSearchParams(params.toString());
    if (v) p.set("market", v); else p.delete("market");
    router.push(p.toString() ? `${path}?${p}` : path);
  }

  return (
    <div data-no-print className="mb-6 flex flex-wrap items-center gap-3">
      <label className="flex items-center gap-2 text-[13px] text-muted">
        Market
        <select value={market} onChange={(e) => pick(e.target.value)} className="rounded-md border border-line bg-canvas px-2.5 py-1.5 text-[13px]">
          {MARKETS.map((m) => <option key={m.code} value={m.code}>{m.label}</option>)}
        </select>
      </label>
      <button onClick={() => window.print()} className="btn-primary px-4 py-2 text-sm">Save as PDF</button>
      <span className="text-[12px] text-muted">Opens your browser&apos;s print dialog — choose &ldquo;Save as PDF&rdquo;.</span>
    </div>
  );
}
