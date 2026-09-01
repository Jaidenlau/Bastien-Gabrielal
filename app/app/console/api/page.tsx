import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import { listApiKeys } from "@/lib/apikeys";
import ApiKeysClient from "@/components/ApiKeysClient";
import ConsoleTabs from "@/components/ConsoleTabs";
import EmbedBackfill from "@/components/EmbedBackfill";

export const dynamic = "force-dynamic";
export const metadata = { title: "API & embed" };

export default async function ApiPage() {
  const email = readSession(cookies().get(SESSION_COOKIE)?.value);
  if (!(await isAdmin(email))) {
    return (
      <>
        <Nav />
        <main className="mx-auto max-w-4xl px-6 py-8">
          <div className="card p-8 max-w-md">
            <h2 className="text-base font-semibold">Log in to continue</h2>
            <p className="mt-1.5 text-[13.5px] text-muted">API keys are a team tool.</p>
            <Link href="/login" className="btn-primary mt-4 inline-block px-4 py-2 text-sm">Log in</Link>
          </div>
        </main>
      </>
    );
  }
  const keys = await listApiKeys();
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-5xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Developer</span>
          <span className="text-xs uppercase tracking-wide text-muted">API &amp; embed</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Let other software use the knowledge base</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          Issue keys for the public API (verified claims, semantic search, and the market-aware Ask endpoint) and
          drop the Ask widget onto any site. The data and the pipeline are the moat; this makes them accessible.
        </p>

        <ConsoleTabs />

        <div className="mt-6"><EmbedBackfill /></div>
        <div className="mt-6"><ApiKeysClient initial={keys} /></div>
      </main>
    </>
  );
}
