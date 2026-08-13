"use client";
import { useEffect, useState } from "react";
import { usePathname, useRouter } from "next/navigation";

const KEY = "whkb_welcomed_v1";

// A one-time orientation shown on a first visit, so newcomers know what this is
// and where to start. Dismissed choice is remembered on the device.
export default function Welcome() {
  const pathname = usePathname();
  const router = useRouter();
  const [show, setShow] = useState(false);

  useEffect(() => {
    if (pathname?.startsWith("/login")) return;
    try { if (!localStorage.getItem(KEY)) setShow(true); } catch {}
  }, [pathname]);

  function dismiss() {
    try { localStorage.setItem(KEY, "1"); } catch {}
    setShow(false);
  }
  function start() {
    dismiss();
    router.push("/database");
  }

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === "Escape" && dismiss();
    if (show) window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [show]);

  if (!show) return null;

  return (
    <div data-no-translate className="fixed inset-0 z-[80] grid place-items-center p-4" role="dialog" aria-modal="true" aria-label="Welcome">
      <button aria-hidden tabIndex={-1} onClick={dismiss} className="absolute inset-0 bg-ink/40 backdrop-blur-sm" />
      <div className="relative w-full max-w-md overflow-hidden rounded-3xl border border-line bg-surface shadow-card">
        <div className="bg-gradient-to-br from-plum-600 to-plum-700 px-6 py-5 text-white">
          <div className="flex items-center gap-2.5">
            <span className="grid h-8 w-8 place-items-center rounded-lg bg-white/20 font-serif text-lg">V</span>
            <div className="leading-tight">
              <div className="text-sm font-semibold">Verified Knowledge Base</div>
              <div className="text-[11px] text-white/80">Pregnancy &amp; Postpartum · 4 markets</div>
            </div>
          </div>
        </div>
        <div className="px-6 py-5">
          <h2 className="font-serif text-xl font-semibold tracking-tight">Welcome — here&apos;s how to use it</h2>
          <p className="mt-1.5 text-[13.5px] leading-relaxed text-muted">
            A source-checked, evidence-rated knowledge base for pregnancy and postpartum across four markets.
            Nothing is published unless it&apos;s verified.
          </p>
          <ol className="mt-4 space-y-2.5">
            {[
              ["Browse the database", "Every claim, sourced, dated and rated."],
              ["Compare the four markets", "See where US, China, EU and Australia diverge."],
              ["Ask the assistant", "Type a question, get a plain answer with citations."],
            ].map(([t, d], i) => (
              <li key={t} className="flex gap-3">
                <span className="grid h-6 w-6 shrink-0 place-items-center rounded-full bg-plum-100 text-xs font-semibold text-plum-700">{i + 1}</span>
                <span className="text-[13.5px] leading-snug"><strong className="font-medium">{t}</strong> — <span className="text-muted">{d}</span></span>
              </li>
            ))}
          </ol>
          <div className="mt-5 flex items-center gap-2">
            <button onClick={start} className="btn-primary px-4 py-2 text-sm">Start browsing</button>
            <button onClick={dismiss} className="rounded-xl px-3 py-2 text-sm font-medium text-muted hover:text-ink">Look around first</button>
          </div>
          <p className="mt-3 text-[11px] text-muted">Evidence-strength curation, not medical advice.</p>
        </div>
      </div>
    </div>
  );
}
