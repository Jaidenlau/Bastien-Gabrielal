"use client";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useState } from "react";
import LanguageSwitcher from "./LanguageSwitcher";

// Two primary destinations; everything analytical lives under "More".
const TABS = [
  { href: "/", label: "Journey" },
  { href: "/database", label: "Database" },
];
const MORE = [
  { href: "/compare", label: "Compare markets", desc: "Coverage & where markets diverge" },
  { href: "/opportunities", label: "Opportunities", desc: "Unmet needs & market gaps" },
  { href: "/competitors", label: "Competitors", desc: "The landscape, fact-checked" },
];

export default function Nav() {
  const path = usePathname();
  const [moreOpen, setMoreOpen] = useState(false);
  const [authed, setAuthed] = useState<boolean | null>(null);

  // Close the dropdown whenever the route changes.
  useEffect(() => { setMoreOpen(false); }, [path]);

  // The site is public; this only picks Log in vs Sign out.
  useEffect(() => {
    let live = true;
    fetch("/api/auth/me").then((r) => r.json()).then((d) => { if (live) setAuthed(!!d.authed); }).catch(() => {});
    return () => { live = false; };
  }, [path]);

  const moreActive = MORE.some((m) => path.startsWith(m.href));

  function tabActive(href: string) {
    if (href === "/") return path === "/";
    return path.startsWith(href) || (href === "/database" && path.startsWith("/review"));
  }

  return (
    <header className="sticky top-0 z-20 border-b border-line bg-canvas/85 backdrop-blur">
      <div className="mx-auto max-w-6xl px-6 h-16 flex items-center justify-between">
        <Link href="/" className="flex items-center gap-2.5">
          <span className="grid h-8 w-8 place-items-center rounded-lg bg-plum-600 text-white font-serif text-lg">V</span>
          <div className="leading-tight">
            <div className="text-sm font-semibold tracking-tight">Verified Knowledge Base</div>
            <div className="text-[11px] text-muted -mt-0.5">Pregnancy &amp; Postpartum · 4 markets</div>
          </div>
        </Link>

        <nav className="flex items-center gap-1">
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

          {/* More dropdown */}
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
                {/* click-away catcher */}
                <button
                  aria-hidden
                  tabIndex={-1}
                  onClick={() => setMoreOpen(false)}
                  className="fixed inset-0 z-10 cursor-default"
                />
                <div className="absolute right-0 mt-2 z-20 w-64 overflow-hidden rounded-2xl border border-line bg-surface shadow-card">
                  {MORE.map((m) => {
                    const active = path.startsWith(m.href);
                    return (
                      <Link
                        key={m.href}
                        href={m.href}
                        className={`block px-4 py-3 transition-colors ${
                          active ? "bg-plum-50" : "hover:bg-line/40"
                        }`}
                      >
                        <span className="leading-tight">
                          <span className={`block text-sm font-medium ${active ? "text-plum-700" : "text-ink"}`}>{m.label}</span>
                          <span className="block text-[11px] text-muted">{m.desc}</span>
                        </span>
                      </Link>
                    );
                  })}
                </div>
              </>
            )}
          </div>

          <span className="mx-1 h-5 w-px bg-line" />
          <LanguageSwitcher />
          {authed ? (
            <button
              onClick={async () => { await fetch("/api/auth/logout", { method: "POST" }); window.location.href = "/"; }}
              className="px-2 py-2 rounded-lg text-xs font-medium text-muted hover:text-ink hover:bg-line/50 transition-colors"
              title="Sign out"
            >
              Sign out
            </button>
          ) : (
            <Link
              href="/login"
              className="rounded-lg bg-plum-600 px-3 py-2 text-xs font-medium text-white hover:bg-plum-700 transition-colors"
            >
              Log in / Sign up
            </Link>
          )}
        </nav>
      </div>
    </header>
  );
}
