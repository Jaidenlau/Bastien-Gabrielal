"use client";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useState } from "react";

const TABS = [
  { href: "/console", label: "Ingest" },
  { href: "/console/registry", label: "Sources" },
  { href: "/console/review", label: "Review queue", badge: true },
  { href: "/console/export", label: "Export" },
  { href: "/console/report", label: "Report" },
  { href: "/console/api", label: "API & embed" },
];

// Shared sub-nav for the team tools, with a live "pending review" count so the
// queue becomes a daily habit rather than a page you forget to open.
export default function ConsoleTabs() {
  const path = usePathname();
  const [pending, setPending] = useState<number | null>(null);

  useEffect(() => {
    let live = true;
    fetch("/api/console/review").then((r) => r.json()).then((d) => { if (live) setPending(Number(d.count) || 0); }).catch(() => {});
    return () => { live = false; };
  }, [path]);

  return (
    <div className="mt-5 flex items-center gap-1 border-b border-line">
      {TABS.map((t) => {
        const active = t.href === "/console" ? path === "/console" : path.startsWith(t.href);
        return (
          <Link key={t.href} href={t.href}
            className={`relative -mb-px flex items-center gap-1.5 border-b-2 px-3.5 py-2 text-sm font-medium transition-colors ${
              active ? "border-plum-600 text-plum-700" : "border-transparent text-muted hover:text-ink"
            }`}>
            {t.label}
            {t.badge && pending ? (
              <span className="grid min-w-[18px] place-items-center rounded-full bg-plum-600 px-1 text-[10px] font-semibold leading-4 text-white">{pending}</span>
            ) : null}
          </Link>
        );
      })}
    </div>
  );
}
