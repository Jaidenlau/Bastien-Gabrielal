import Nav from "@/components/Nav";
import WeekJourney from "@/components/WeekJourney";
import { getStageClaimsLite, getCatalog, getConcerns } from "@/lib/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Week by week" };

export default async function WeekPage() {
  const [claimsByStage, catalog, concerns] = await Promise.all([
    getStageClaimsLite(), getCatalog(), getConcerns(),
  ]);
  return (
    <>
      <Nav />
      <main className="mx-auto max-w-3xl px-6 py-8">
        <section className="relative mb-6 overflow-hidden rounded-3xl border border-line bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6 py-7 md:px-9">
          <div className="pointer-events-none absolute -top-16 -right-8 h-52 w-52 rounded-full bg-plum-300/25 blur-3xl" aria-hidden />
          <div className="relative">
            <p className="text-xs font-medium uppercase tracking-widest text-plum-600 mb-2">Week by week</p>
            <h1 className="font-serif text-2xl md:text-3xl font-semibold tracking-tight leading-tight">Where you are, and what to know</h1>
            <p className="mt-2 text-sm text-muted max-w-2xl">
              Enter your due date or slide to your week. We show the verified guidance for that stage, with warning
              signs pulled to the top, and the plan matched to where you are.
            </p>
          </div>
        </section>

        <WeekJourney claimsByStage={claimsByStage} catalog={catalog} concerns={concerns} />
      </main>
    </>
  );
}
