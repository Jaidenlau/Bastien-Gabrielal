"use client";
import Link from "next/link";
import { usePathname } from "next/navigation";

// One consistent safety + about footer across the whole site (except the login
// screen). Health content needs a clear, standing "this is not medical advice"
// and an emergency pointer — not a one-liner that only appears on some pages.
export default function SiteFooter() {
  const path = usePathname();
  if (path?.startsWith("/login")) return null;

  return (
    <footer className="mt-16 border-t border-line bg-canvas/60">
      <div className="mx-auto max-w-6xl px-6 py-9">
        <div className="grid gap-6 md:grid-cols-[1.4fr_1fr] md:gap-10">
          <div>
            <div className="flex items-center gap-2.5 mb-3">
              <span className="grid h-7 w-7 place-items-center rounded-lg bg-plum-600 text-white font-serif">V</span>
              <span className="text-sm font-semibold tracking-tight">Verified Knowledge Base</span>
            </div>
            <p className="text-[13px] leading-relaxed text-muted max-w-md">
              An evidence-rated, source-checked, market-aware reference for pregnancy and postpartum.
              It curates what published guidance and research actually say — it is <strong className="text-ink font-medium">not medical
              advice</strong>, not a diagnosis, and not a substitute for care from a qualified clinician.
              Always confirm decisions with your own doctor or midwife.
            </p>
          </div>

          <div className="md:justify-self-end">
            <div className="rounded-xl border border-anec-fg/25 bg-anec-bg/60 px-4 py-3 max-w-xs">
              <p className="text-[11px] font-semibold uppercase tracking-wide text-anec-fg mb-1">In an emergency</p>
              <p className="text-[12.5px] leading-relaxed text-ink/80">
                For heavy bleeding, severe pain, a baby moving less, or thoughts of harming yourself,
                contact your care provider or your local emergency number right away. Don&apos;t wait.
              </p>
            </div>
          </div>
        </div>

        <div className="mt-8 flex flex-col gap-3 border-t border-line pt-5 text-[12px] text-muted sm:flex-row sm:items-center sm:justify-between">
          <div className="flex flex-wrap items-center gap-x-4 gap-y-1">
            <Link href="/warning-signs" className="hover:text-ink">Warning signs</Link>
            <Link href="/glossary" className="hover:text-ink">Glossary</Link>
            <Link href="/about" className="hover:text-ink">About</Link>
            <Link href="/methodology" className="hover:text-ink">Methodology</Link>
            <Link href="/review" className="hover:text-ink">Verification</Link>
          </div>
          <span>Evidence-strength curation, not medical advice.</span>
        </div>
      </div>
    </footer>
  );
}
