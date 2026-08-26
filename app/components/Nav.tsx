"use client";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useState } from "react";
import LanguageSwitcher from "./LanguageSwitcher";

// Everything is visible in a left rail — nothing hidden behind a dropdown —
// grouped by audience. On small screens the rail collapses into a drawer.
const PRIMARY = [
  { href: "/", label: "Home" },
  { href: "/database", label: "Database" },
];
type NavLink = { href: string; label: string };
const GROUPS: { label: string; items: NavLink[]; more?: NavLink[] }[] = [
  {
    label: "Market intelligence",
    items: [
      { href: "/community", label: "Community voice" },
      { href: "/intelligence", label: "Trends" },
    ],
    more: [
      { href: "/compare", label: "Compare markets" },
      { href: "/opportunities", label: "Opportunities" },
      { href: "/competitors", label: "Competitors" },
    ],
  },
  {
    label: "For the business",
    items: [
      { href: "/opportunity-map", label: "Opportunity map" },
      { href: "/markets", label: "Markets" },
    ],
  },
  {
    label: "Products",
    items: [
      { href: "/products", label: "The range" },
      { href: "/ingredients", label: "Ingredient Library" },
    ],
  },
  {
    label: "Guidance",
    items: [
      { href: "/journey", label: "Journey map" },
      { href: "/week", label: "Week by week" },
      { href: "/warning-signs", label: "Warning signs" },
      { href: "/glossary", label: "Glossary" },
    ],
  },
];

export default function Nav() {
  const path = usePathname();
  const [menuOpen, setMenuOpen] = useState(false); // mobile drawer
  const [authed, setAuthed] = useState<boolean | null>(null);
  const [pending, setPending] = useState(0);
  const [moreOpen, setMoreOpen] = useState(false); // "More" sub-nav

  useEffect(() => { setMenuOpen(false); }, [path]);

  useEffect(() => {
    let live = true;
    fetch("/api/auth/me").then((r) => r.json()).then((d) => { if (live) setAuthed(!!d.authed); }).catch(() => {});
    return () => { live = false; };
  }, [path]);

  useEffect(() => {
    if (!authed) { setPending(0); return; }
    let live = true;
    fetch("/api/console/review").then((r) => r.json()).then((d) => { if (live) setPending(Number(d.count) || 0); }).catch(() => {});
    return () => { live = false; };
  }, [authed, path]);

  function active(href: string) {
    if (href === "/") return path === "/";
    return path.startsWith(href) || (href === "/database" && path.startsWith("/review"));
  }

  async function logout() {
    await fetch("/api/auth/logout", { method: "POST" });
    window.location.href = "/";
  }

  const linkCls = (href: string) =>
    `block rounded-lg px-3 py-2 text-sm font-medium transition-colors ${
      active(href) ? "bg-plum-50 text-plum-700" : "text-muted hover:text-ink hover:bg-line/50"
    }`;

  // The rail contents, reused by the fixed desktop sidebar and the mobile drawer.
  const RailBody = (
    <>
      <nav className="flex-1 space-y-5 overflow-y-auto px-3 py-4">
        <div className="space-y-0.5">
          {PRIMARY.map((l) => <Link key={l.href} href={l.href} className={linkCls(l.href)}>{l.label}</Link>)}
        </div>
        {GROUPS.map((g) => {
          const moreActive = (g.more || []).some((l) => active(l.href));
          const showMore = moreOpen || moreActive;
          return (
            <div key={g.label} className="space-y-0.5">
              <div className="px-3 pb-1 text-[10px] font-semibold uppercase tracking-wider text-faint">{g.label}</div>
              {g.items.map((l) => <Link key={l.href} href={l.href} className={linkCls(l.href)}>{l.label}</Link>)}
              {g.more && (
                <>
                  <button
                    type="button"
                    onClick={() => setMoreOpen((o) => !o)}
                    aria-expanded={showMore}
                    className="flex w-full items-center justify-between rounded-lg px-3 py-2 text-sm font-medium text-muted transition-colors hover:bg-line/50 hover:text-ink"
                  >
                    <span>More</span>
                    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"
                      className={`transition-transform ${showMore ? "rotate-180" : ""}`} aria-hidden><path d="m6 9 6 6 6-6" /></svg>
                  </button>
                  {showMore && (
                    <div className="ml-3 space-y-0.5 border-l border-line pl-2">
                      {g.more.map((l) => <Link key={l.href} href={l.href} className={linkCls(l.href)}>{l.label}</Link>)}
                    </div>
                  )}
                </>
              )}
            </div>
          );
        })}
        {authed && (
          <div className="space-y-0.5">
            <div className="px-3 pb-1 text-[10px] font-semibold uppercase tracking-wider text-faint">Team</div>
            <Link href="/console" className={`${linkCls("/console")} flex items-center justify-between`}>
              <span>Console</span>
              {pending > 0 && <span className="grid min-w-[18px] place-items-center rounded-full bg-plum-600 px-1 text-[10px] font-semibold leading-4 text-white">{pending}</span>}
            </Link>
            <Link href="/library" className={linkCls("/library")}>My Library</Link>
          </div>
        )}
      </nav>

      <div className="border-t border-line px-3 py-3 space-y-2">
        <LanguageSwitcher />
        {authed ? (
          <button onClick={logout} className="w-full rounded-lg px-3 py-2 text-left text-sm font-medium text-muted hover:text-ink hover:bg-line/50 transition-colors">Sign out</button>
        ) : (
          <Link href="/login" className="block rounded-lg bg-plum-600 px-3 py-2 text-center text-sm font-medium text-white hover:bg-plum-700 transition-colors">Log in / Sign up</Link>
        )}
      </div>
    </>
  );

  const Brand = (
    <Link href="/" className="flex items-center gap-2.5">
      <span className="grid h-8 w-8 shrink-0 place-items-center rounded-lg bg-plum-600 text-white font-serif text-lg">V</span>
      <div className="leading-tight">
        <div className="text-sm font-semibold tracking-tight">Verified Knowledge Base</div>
        <div className="text-[11px] text-muted -mt-0.5">Pregnancy &amp; Postpartum</div>
      </div>
    </Link>
  );

  return (
    <>
      {/* Desktop: fixed left rail */}
      <aside className="hidden lg:flex fixed inset-y-0 left-0 z-30 w-56 flex-col border-r border-line bg-canvas/95 backdrop-blur">
        <div className="border-b border-line px-4 py-4">{Brand}</div>
        {RailBody}
      </aside>

      {/* Mobile: sticky top bar + drawer */}
      <header className="lg:hidden sticky top-0 z-30 flex items-center justify-between border-b border-line bg-canvas/90 px-4 py-3 backdrop-blur">
        {Brand}
        <button onClick={() => setMenuOpen(true)} aria-label="Menu" className="rounded-lg p-2 text-ink hover:bg-line/50">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="M4 7h16M4 12h16M4 17h16" /></svg>
        </button>
      </header>
      {menuOpen && (
        <div className="lg:hidden fixed inset-0 z-40">
          <button aria-hidden onClick={() => setMenuOpen(false)} className="absolute inset-0 bg-ink/40 backdrop-blur-sm" />
          <div className="absolute inset-y-0 left-0 flex w-72 max-w-[85vw] flex-col bg-canvas shadow-card">
            <div className="flex items-center justify-between border-b border-line px-4 py-4">
              {Brand}
              <button onClick={() => setMenuOpen(false)} aria-label="Close" className="rounded-lg p-1.5 text-muted hover:bg-line/50">✕</button>
            </div>
            {RailBody}
          </div>
        </div>
      )}
    </>
  );
}
