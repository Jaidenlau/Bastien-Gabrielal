import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";
import ExportClient from "@/components/ExportClient";
import ConsoleTabs from "@/components/ConsoleTabs";

export const dynamic = "force-dynamic";
export const metadata = { title: "Export" };

export default async function ExportPage() {
  const email = readSession(cookies().get(SESSION_COOKIE)?.value);
  if (!(await isAdmin(email))) {
    return (
      <>
        <Nav />
        <main className="mx-auto max-w-4xl px-6 py-8">
          <div className="card p-8 max-w-md">
            <h2 className="text-base font-semibold">Log in to continue</h2>
            <p className="mt-1.5 text-[13.5px] text-muted">Export is a team tool.</p>
            <Link href="/login" className="btn-primary mt-4 inline-block px-4 py-2 text-sm">Log in</Link>
          </div>
        </main>
      </>
    );
  }
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-4xl px-6 py-8">
        <div className="flex items-center gap-2 mb-1">
          <span className="pill bg-plum-100 text-plum-700 text-[11px]">Share</span>
          <span className="text-xs uppercase tracking-wide text-muted">Export</span>
        </div>
        <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Take the asset with you</h1>
        <p className="mt-2 max-w-2xl text-[15px] leading-relaxed text-muted">
          Download the verified knowledge base (or a market slice) as CSV or JSON. The intangible thing, made
          tangible.
        </p>

        <ConsoleTabs />

        <div className="mt-6"><ExportClient /></div>
      </main>
    </>
  );
}
