"use client";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useState } from "react";
import LanguageSwitcher from "./LanguageSwitcher";

// The database is the primary destination; the rest lives under "More",
// grouped by audience (market intelligence vs. parent guidance).
const TABS = [
  { href: "/database", label: "Database" },
];
const MORE_GROUPS = [
  {
    label: "Market intelligence",
    items: [
      { href: "/community", label: "Community voice", desc: "What people say, evidence-checked" },
      { href: "/intelligence", label: "Intelligence dashboard", desc: "Trends, gaps & what to verify next" },
      { href: "/compare", label: "Compare markets", desc: "Coverage & where markets diverge" },
      { href: "/opportunities", label: "Opportunities", desc: "Unmet needs & market gaps" },
      { href: "/competitors", label: "Competitors", desc: "The landscape, fact-checked" },
    ],
  },
  {
    label: "Guidance",
    items: [
      { href: "/journey", label: "Journey map", desc: "The whole journey, interactive" },
      { href: "/week", label: "Week by week", desc: "Guidance for your current stage" },
      { href: "/warning-signs", label: "Warning signs", desc: "Verified red-flags by stage" },
    ],
  },
];
const MORE = MORE_GROUPS.flatMap((g) => g.items);

export default function Nav() {
  const path = usePathname();
  const [moreOpen, setMoreOpen] = useState(false);
  const [menuOpen, setMenuOpen] = useState(false); // mobile
  const [authed, setAuthed] = useState<boolean | null>(null);
  const [pending, setPending] = useState(0); // review-queue count (team tool)

  // Close menus whenever the route changes.
  useEffect(() => { setMoreOpen(false); setMenuOpen(false); }, [path]);

  // The site is public; this only picks Log in vs Sign out.
  useEffect(() => {
    let live = true;
    fetch("/api/auth/me").then((r) => r.json()).then((d) => { if (live) setAuthed(!!d.authed); }).catch(() => {});
    return () => { live = false; };
  }, [path]);

  // Pending-review count for signed-in team members (drives the Console badge).
  useEffect(() => {
    if (!authed) { setPending(0); return; }
    let live = true;
    fetch("/api/console/review").then((r) => r.json()).then((d) => { if (live) setPending(Number(d.count) || 0); }).catch(() => {});
    return () => { live = false; };
  }, [authed, path]);

  const moreActive = MORE.some((m) => path.startsWith(m.href));

  function tabActive(href: string) {
    if (href === "/") return path === "/";
    return path.startsWith(href) || (href === "/database" && path.startsWith("/review"));
  }

  async function logout() {
    await fetch("/api/auth/logout", { method: "POST" });
    window.location.href = "/";
  }

  return (
    <header className="sticky top-0 z-20 border-b border-line bg-canvas/85 backdrop-blur">
      <div className="mx-auto max-w-6xl px-4 sm:px-6 h-16 flex items-center justify-between gap-2">
        <Link href="/" className="flex items-center gap-2.5 min-w-0">
          <span className="grid h-8 w-8 shrink-0 place-items-center rounded-lg bg-plum-600 text-white font-serif text-lg">V</span>
          <div className="hidden sm:block leading-tight min-w-0">
            <div className="text-sm font-semibold tracking-tight truncate">Verified Knowledge Base</div>
            <div className="text-[11px] text-muted -mt-0.5 truncate">Pregnancy &amp; Postpartum · 4 markets</div>
          </div>
        </Link>

        <nav className="flex items-center gap-0.5 sm:gap-1">
          {/* Desktop: inline tabs + More dropdown */}
          <div className="hidden sm:flex items-center gap-1">
            {TABS.map((l) => (
              <Link
                key={l.href}
                href={l.href}
                className={`px-3 py-2 rounded-lg text-sm font-medium transition-colors ${
                  tabActive(l.href) ? "bg-plum-50 text-plum-700" : "text-muted hover:text-ink hover:bg-line/50"
                }`}
              >
                {l.label}
              </Link>
            ))}
            <div className="relative">
              <button
                onClick={() => setMoreOpen((v) => !v)}
                aria-expanded={moreOpen}
                className={`flex items-center gap-1 px-3 py-2 rounded-lg text-sm font-medium transition-colors ${
                  moreActive || moreOpen ? "bg-plum-50 text-plum-700" : "text-muted hover:text-ink hover:bg-line/50"
                }`}
              >
                More
                <span className={`text-[10px] transition-transform ${moreOpen ? "rotate-180" : ""}`}>▾</span>
              </button>
              {moreOpen && (
                <>
                  <button aria-hidden tabIndex={-1} onClick={() => setMoreOpen(false)} className="fixed inset-0 z-10 cursor-default" />
                  <div className="absolute right-0 mt-2 z-20 w-72 overflow-hidden rounded-2xl border border-line bg-surface shadow-card">
                    {MORE_GROUPS.map((g) => (
                      <div key={g.label} className="border-b border-line last:border-0">
                        <div className="px-4 pt-3 pb-1 text-[10px] font-semibold uppercase tracking-wider text-muted">{g.label}</div>
                        {g.items.map((m) => {
                          const active = path.startsWith(m.href);
                          return (
                            <Link key={m.href} href={m.href} className={`block px-4 py-2.5 transition-colors ${active ? "bg-plum-50" : "hover:bg-line/40"}`}>
                              <span className="leading-tight">
                                <span className={`block text-sm font-medium ${active ? "text-plum-700" : "text-ink"}`}>{m.label}</span>
                                <span className="block text-[11px] text-muted">{m.desc}</span>
                              </span>
                            </Link>
                          );
                        })}
                      </div>
                    ))}
                  </div>
                </>
              )}
            </div>
          </div>

          {/* Mobile: a single Menu button with everything */}
          <div className="sm:hidden relative">
            <button
              onClick={() => setMenuOpen((v) => !v)}
              aria-expanded={menuOpen}
              aria-label="Menu"
              className="flex items-center gap-1 px-2.5 py-2 rounded-lg text-sm font-medium text-ink hover:bg-line/50 transition-colors"
            >
              Menu
              <span className={`text-[10px] transition-transform ${menuOpen ? "rotate-180" : ""}`}>▾</span>
            </button>
            {menuOpen && (
              <>
                <button aria-hidden tabIndex={-1} onClick={() => setMenuOpen(false)} className="fixed inset-0 z-10 cursor-default" />
                <div className="absolute right-0 mt-2 z-20 w-60 overflow-hidden rounded-2xl border border-line bg-surface shadow-card">
                  {[...TABS, ...MORE, ...(authed ? [{ href: "/console", label: "Ingest console" }, { href: "/library", label: "My Library" }] : [])].map((m) => {
                    const active = m.href === "/" ? path === "/" : path.startsWith(m.href);
                    return (
                      <Link key={m.href} href={m.href} className={`block px-4 py-2.5 text-sm font-medium transition-colors ${active ? "bg-plum-50 text-plum-700" : "text-ink hover:bg-line/40"}`}>
                        {m.label}
                      </Link>
                    );
                  })}
                </div>
              </>
            )}
          </div>

          <span className="mx-0.5 sm:mx-1 h-5 w-px bg-line" />
          <LanguageSwitcher />
          {authed ? (
            <>
              <Link
                href="/console"
                className={`hidden sm:inline-flex items-center gap-1.5 px-2.5 py-2 rounded-lg text-xs font-medium transition-colors ${
                  path.startsWith("/console") ? "bg-plum-50 text-plum-700" : "text-muted hover:text-ink hover:bg-line/50"
                }`}
                title="Ingest console — add verified knowledge"
              >
                Console
                {pending > 0 && (
                  <span className="grid min-w-[16px] place-items-center rounded-full bg-plum-600 px-1 text-[10px] font-semibold leading-4 text-white">{pending}</span>
                )}
              </Link>
              <Link
                href="/library"
                className={`hidden sm:inline-flex px-2.5 py-2 rounded-lg text-xs font-medium transition-colors ${
                  path.startsWith("/library") ? "bg-plum-50 text-plum-700" : "text-muted hover:text-ink hover:bg-line/50"
                }`}
                title="My library"
              >
                Library
              </Link>
              <button
                onClick={logout}
                className="px-2 py-2 rounded-lg text-xs font-medium text-muted hover:text-ink hover:bg-line/50 transition-colors"
                title="Sign out"
              >
                Sign out
              </button>
            </>
          ) : (
            <Link
              href="/login"
              className="shrink-0 rounded-lg bg-plum-600 px-3 py-2 text-xs font-medium text-white hover:bg-plum-700 transition-colors"
            >
              <span className="hidden sm:inline">Log in / Sign up</span>
              <span className="sm:hidden">Log in</span>
            </Link>
          )}
        </nav>
      </div>
    </header>
  );
}
