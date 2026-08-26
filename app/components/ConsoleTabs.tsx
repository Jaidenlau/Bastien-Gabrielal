"use client";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useState } from "react";

// The console's six tools, grouped by the JOB they do so the nav reads as three
// clear purposes instead of one flat row of six. "Approvals" only draws attention
// when something is actually waiting.
const GROUPS: { label: string; items: { href: string; label: string; badge?: boolean }[] }[] = [
  {
    label: "Build",
    items: [
      { href: "/console/ingest", label: "Ingest" },
      { href: "/console/registry", label: "Sources" },
      { href: "/console/review", label: "Approvals", badge: true },
    ],
  },
  {
    label: "Share",
    items: [
      { href: "/console/report", label: "Report" },
      { href: "/console/export", label: "Export" },
    ],
  },
  {
    label: "Insights",
    items: [{ href: "/console/spend", label: "Spend map" }],
  },
  {
    label: "Developer",
    items: [{ href: "/console/api", label: "API & embed" }],
  },
];

export default function ConsoleTabs() {
  const path = usePathname();
  const [pending, setPending] = useState<number | null>(null);

  useEffect(() => {
    let live = true;
    fetch("/api/console/review").then((r) => r.json()).then((d) => { if (live) setPending(Number(d.count) || 0); }).catch(() => {});
    return () => { live = false; };
  }, [path]);

  const isActive = (href: string) => (href === "/console" ? path === "/console" : path.startsWith(href));

  return (
    <div className="mt-5 flex flex-wrap items-center gap-x-2 gap-y-2 border-b border-line pb-2">
      <Link href="/console" className="mr-1 flex items-center gap-1 rounded-lg px-2 py-1 text-[13px] font-medium text-muted hover:text-plum-700 hover:bg-plum-50 transition-colors">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="m3 9 9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z" /><path d="M9 22V12h6v10" /></svg>
        Console
      </Link>
      {GROUPS.map((g, gi) => (
        <div key={g.label} className="flex items-center gap-1.5">
          <span className="ml-1 mr-0.5 hidden text-[9.5px] font-semibold uppercase tracking-wider text-faint sm:inline">{g.label}</span>
          {g.items.map((t) => {
            const active = isActive(t.href);
            return (
              <Link key={t.href} href={t.href}
                className={`flex items-center gap-1.5 rounded-lg px-3 py-1.5 text-sm font-medium transition-colors ${
                  active ? "bg-plum-600 text-white shadow-sm" : "text-muted hover:text-ink hover:bg-line/40"
                }`}>
                {t.label}
                {t.badge && pending ? (
                  <span className={`grid min-w-[18px] place-items-center rounded-full px-1 text-[10px] font-semibold leading-4 ${active ? "bg-white/25 text-white" : "bg-plum-600 text-white"}`}>{pending}</span>
                ) : null}
              </Link>
            );
          })}
          {gi < GROUPS.length - 1 && <span className="mx-0.5 hidden h-4 w-px bg-line sm:inline-block" />}
        </div>
      ))}
    </div>
  );
}
