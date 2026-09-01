import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import ConsoleClient from "@/components/ConsoleClient";
import ConsoleTabs from "@/components/ConsoleTabs";

export const dynamic = "force-dynamic";
export const metadata = { title: "Ingest" };

export default async function IngestPage() {
  const email = readSession(cookies().get(SESSION_COOKIE)?.value);
  const allowed = await isAdmin(email);

  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Build</span>
          <span className="text-xs uppercase tracking-wide text-muted">Ingest</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Add verified knowledge</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          Paste a source and the pipeline does the rest: the same rigour as the command line, with a button.
          It drafts candidate claims, confirms every quote word-for-word against the source, runs an adversarial
          check, and publishes <strong>only what passes</strong>. Nothing unverified reaches the knowledge base.
        </p>

        {allowed ? (
          <>
            <ConsoleTabs />
            <div className="mt-6"><ConsoleClient /></div>
          </>
        ) : (
          <div className="mt-6 card p-8 max-w-md">
            <h2 className="text-base font-semibold">Log in to continue</h2>
            <p className="mt-1.5 text-[13.5px] text-muted">The ingest console is a team tool. It publishes to the live knowledge base, so it needs an account.</p>
            <Link href="/login" className="btn-primary mt-4 inline-block px-4 py-2 text-sm">Log in</Link>
          </div>
        )}
      </main>
    </>
  );
}
