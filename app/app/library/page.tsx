import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import MarketTag from "@/components/MarketTag";
import SaveButton from "@/components/SaveButton";
import { listSaved, listNotes } from "@/lib/data";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { stageLabel } from "@/lib/types";

export const dynamic = "force-dynamic";
export const metadata = { title: "My Library" };

const EV_DOT: Record<string, string> = {
  strong_evidence: "bg-strong-dot", traditional_practice: "bg-trad-dot", anecdotal: "bg-anec-dot",
};

export default async function LibraryPage() {
  const email = readSession(cookies().get(SESSION_COOKIE)?.value);

  if (!email) {
    return (
      <>
        <Nav />
        <main className="mx-auto max-w-2xl px-6 py-16 text-center">
          <h1 className="font-serif text-2xl font-semibold tracking-tight">Your library</h1>
          <p className="mt-2 text-muted">Save claims, competitors and opportunities to revisit them, and keep private notes.</p>
          <Link href="/login?next=/library" className="btn-primary mt-6">Log in or create an account</Link>
        </main>
      </>
    );
  }

  const [saved, notes] = await Promise.all([listSaved(email), listNotes(email)]);
  const total = saved.claims.length + saved.competitors.length + saved.needs.length;

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-4xl px-6 py-8">
        <section className="relative mb-8 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6 py-7 md:px-9">
          <div className="pointer-events-none absolute -top-16 -right-8 h-52 w-52 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative">
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">Your library</p>
            <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Saved &amp; noted</h1>
            <p className="mt-2 text-sm text-muted">
              <strong className="text-ink">{total}</strong> saved · <strong className="text-ink">{notes.length}</strong> note{notes.length === 1 ? "" : "s"}. Signed in as {email}.
            </p>
          </div>
        </section>

        {total === 0 && notes.length === 0 && (
          <div className="card p-8 text-center text-muted">
            Nothing saved yet. Tap <span className="font-medium text-ink">Save</span> on any claim, competitor or opportunity, or add a private note.
            <div className="mt-4"><Link href="/database" className="text-plum-700 underline underline-offset-2">Browse the database →</Link></div>
          </div>
        )}

        <div className="space-y-9">
          {saved.claims.length > 0 && (
            <Group title="Saved claims" count={saved.claims.length}>
              {saved.claims.map((c) => (
                <div key={c.id} className="flex items-start gap-3 rounded-xl border border-line bg-surface p-3.5">
                  <span className={`mt-1.5 h-2 w-2 shrink-0 rounded-full ${EV_DOT[c.evidence_level] || "bg-ink/30"}`} />
                  <Link href={`/claim/${c.id}`} className="min-w-0 flex-1 group">
                    <p className="text-sm font-medium leading-snug text-ink group-hover:text-plum-700">{c.title || c.statement}</p>
                    <p className="mt-1 text-[11px] uppercase tracking-wide text-muted">{c.market} · {stageLabel(c.life_stage)}</p>
                  </Link>
                  <SaveButton type="claim" id={c.id} initialSaved size="sm" />
                </div>
              ))}
            </Group>
          )}

          {saved.competitors.length > 0 && (
            <Group title="Saved competitors" count={saved.competitors.length}>
              <div className="grid gap-2 sm:grid-cols-2">
                {saved.competitors.map((c) => (
                  <div key={c.id} className="flex items-start justify-between gap-2 rounded-xl border border-line bg-surface p-3.5">
                    <Link href={`/competitors/${c.id}`} className="min-w-0 group">
                      <p className="text-sm font-semibold group-hover:text-plum-700">{c.company}</p>
                      {c.positioning && <p className="mt-0.5 text-xs text-muted line-clamp-2">{c.positioning}</p>}
                    </Link>
                    <SaveButton type="competitor" id={c.id} initialSaved size="sm" />
                  </div>
                ))}
              </div>
            </Group>
          )}

          {saved.needs.length > 0 && (
            <Group title="Saved opportunities" count={saved.needs.length}>
              {saved.needs.map((n) => (
                <div key={n.id} className="flex items-start justify-between gap-3 rounded-xl border border-line bg-surface p-3.5">
                  <Link href={`/opportunities?market=${n.market}`} className="min-w-0 group">
                    <p className="text-sm leading-snug group-hover:text-plum-700">{n.need_description}</p>
                    <p className="mt-1 text-[11px] uppercase tracking-wide text-muted">{n.market} · {stageLabel(n.life_stage)}</p>
                  </Link>
                  <SaveButton type="need" id={n.id} initialSaved size="sm" />
                </div>
              ))}
            </Group>
          )}

          {notes.length > 0 && (
            <Group title="Your notes" count={notes.length}>
              {notes.map((n) => (
                <Link key={n.claim_id} href={`/claim/${n.claim_id}`} className="block rounded-xl border border-line bg-surface p-3.5 hover:border-plum-300">
                  <p className="text-sm font-medium text-ink">{n.title || n.statement}</p>
                  <p className="mt-1.5 whitespace-pre-wrap text-[13px] leading-relaxed text-ink/80 border-l-2 border-plum-200 pl-3">{n.body}</p>
                </Link>
              ))}
            </Group>
          )}
        </div>
      </main>
    </>
  );
}

function Group({ title, count, children }: { title: string; count: number; children: React.ReactNode }) {
  return (
    <section>
      <div className="mb-3 flex items-center gap-2">
        <h2 className="text-sm font-semibold tracking-tight">{title}</h2>
        <span className="rounded-full bg-line/70 px-2 py-0.5 text-[11px] font-medium text-muted">{count}</span>
      </div>
      <div className="space-y-2">{children}</div>
    </section>
  );
}
