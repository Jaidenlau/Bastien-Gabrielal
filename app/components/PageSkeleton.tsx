import Nav from "@/components/Nav";

// Shown by loading.tsx while a page's data is being fetched, so navigation feels
// instant instead of blank. Purely presentational.
export default function PageSkeleton({ rows = 5 }: { rows?: number }) {
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-6xl px-6 py-8" aria-hidden>
        <div className="skeleton mb-6 h-40 w-full rounded-3xl" />
        <div className="skeleton mb-6 h-12 w-full max-w-2xl" />
        <div className="space-y-3">
          {Array.from({ length: rows }).map((_, i) => (
            <div key={i} className="skeleton h-16 w-full" />
          ))}
        </div>
        <span className="sr-only">Loading…</span>
      </main>
    </>
  );
}
