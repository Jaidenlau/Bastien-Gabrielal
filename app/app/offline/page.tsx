import Nav from "@/components/Nav";
import Link from "next/link";

export const metadata = { title: "Offline" };

export default function OfflinePage() {
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-lg px-6 py-20 text-center">
        <h1 className="font-serif text-2xl font-semibold tracking-tight">You&apos;re offline</h1>
        <p className="mt-2 text-muted">
          Pages you&apos;ve already opened are available offline. Reconnect to load new content and use the assistant.
        </p>
        <Link href="/database" className="btn-primary mt-6">Browse saved content</Link>
      </main>
    </>
  );
}
