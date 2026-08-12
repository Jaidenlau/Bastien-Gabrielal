import Nav from "@/components/Nav";
import GlossaryList from "@/components/GlossaryList";
import { GLOSSARY } from "@/lib/glossary";

export const metadata = { title: "Glossary" };

export default function GlossaryPage() {
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-2xl px-6 py-8">
        <section className="relative mb-6 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6 py-7 md:px-9">
          <div className="pointer-events-none absolute -top-16 -right-8 h-52 w-52 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative">
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">Glossary</p>
            <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight">Terms, in plain language</h1>
            <p className="mt-2 text-sm text-muted">{GLOSSARY.length} common pregnancy &amp; postpartum terms. General reference, not medical advice.</p>
          </div>
        </section>
        <GlossaryList />
      </main>
    </>
  );
}
