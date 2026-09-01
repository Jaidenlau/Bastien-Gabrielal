import Nav from "@/components/Nav";
import Link from "next/link";
import { cookies } from "next/headers";
import { readSession, SESSION_COOKIE } from "@/lib/auth";
import { isAdmin } from "@/lib/roles";

// Server-side guard for the business/intelligence pages. Viewers (and logged-out
// visitors) get a locked card instead of the page. Usage:
//   const gate = await adminGate();
//   if (gate) return gate;
export async function adminGate() {
  const email = readSession(cookies().get(SESSION_COOKIE)?.value);
  if (await isAdmin(email)) return null;
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8 lg:pl-8">
        <div className="card p-8 max-w-md">
          <div className="grid h-10 w-10 place-items-center rounded-xl bg-plum-50 text-plum-700 mb-3">
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round"><rect x="3" y="11" width="18" height="11" rx="2" /><path d="M7 11V7a5 5 0 0 1 10 0v4" /></svg>
          </div>
          <h2 className="text-base font-semibold">Team access only</h2>
          <p className="mt-1.5 text-[13.5px] leading-relaxed text-muted">
            This is a business tool for the team. It isn&apos;t part of the public knowledge base.
            {" "}If you&apos;re on the team, sign in with your account.
          </p>
          <div className="mt-4 flex gap-2">
            <Link href="/login" className="btn-primary inline-block px-4 py-2 text-sm">Log in</Link>
            <Link href="/" className="inline-block rounded-lg px-4 py-2 text-sm font-medium text-muted hover:text-ink hover:bg-line/50">Back to home</Link>
          </div>
        </div>
      </main>
    </>
  );
}
