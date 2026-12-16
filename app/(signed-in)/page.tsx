import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { plural } from "@/lib/format";
import { STAGES, STAGE_LABELS, type Stage } from "@/lib/stages";

type SiteCard = {
  id: string;
  name: string;
  area: string;
  homes: number;
  stage: Stage;
  checksDone: number;
  checksTotal: number;
};

export default async function BoardPage() {
  const supabase = await createClient();

  const [sitesResult, checksResult] = await Promise.all([
    supabase.from("sites").select("id, name, area, homes, stage").order("name"),
    supabase.from("gate_checks").select("site_id, stage, done"),
  ]);

  if (sitesResult.error || checksResult.error) {
    return (
      <>
        <h1 className="text-2xl font-bold">Board</h1>
        <p role="alert" className="mt-4 rounded-lg border border-red-200 bg-white p-4 text-red-800">
          The sites could not be loaded. Please refresh the page to try again.
        </p>
      </>
    );
  }

  // Count only the checks for each site's current stage.
  const cards: SiteCard[] = sitesResult.data.map((site) => {
    const current = checksResult.data.filter(
      (check) => check.site_id === site.id && check.stage === site.stage,
    );
    return {
      ...site,
      checksDone: current.filter((check) => check.done).length,
      checksTotal: current.length,
    };
  });

  return (
    <>
      <h1 className="text-2xl font-bold">Board</h1>
      <p className="mt-1 text-slate-700">Every site, by the stage it is in. Open a site to work on its gate.</p>

      <div className="mt-6 grid gap-6 md:grid-cols-2 xl:grid-cols-4">
        {STAGES.map((stage) => {
          const sites = cards.filter((card) => card.stage === stage);
          const headingId = `column-${stage}`;
          return (
            <section
              key={stage}
              aria-labelledby={headingId}
              className="flex flex-col rounded-xl bg-slate-200/60 p-3"
            >
              <h2 id={headingId} className="flex items-center justify-between px-1 pb-3 font-semibold">
                <span>{STAGE_LABELS[stage]}</span>
                <span className="rounded-full bg-white px-2.5 py-0.5 text-sm font-semibold text-slate-800">
                  {sites.length}
                  <span className="sr-only"> {sites.length === 1 ? "site" : "sites"}</span>
                </span>
              </h2>
              {sites.length === 0 ? (
                <p className="rounded-lg border border-dashed border-slate-400 px-3 py-6 text-center text-sm text-slate-700">
                  No sites
                </p>
              ) : (
                <ul className="flex flex-col gap-3">
                  {sites.map((site) => (
                    <li key={site.id}>
                      <Card site={site} />
                    </li>
                  ))}
                </ul>
              )}
            </section>
          );
        })}
      </div>
    </>
  );
}

function Card({ site }: { site: SiteCard }) {
  return (
    <Link
      href={`/sites/${site.id}`}
      className="block rounded-lg border border-slate-200 bg-white p-4 shadow-sm transition-colors hover:border-blue-700"
    >
      <span className="block font-semibold text-slate-900">{site.name}</span>
      <span className="mt-1 block text-sm text-slate-700">
        {site.area}
        <span aria-hidden="true"> · </span>
        <span className="sr-only">, </span>
        {plural(site.homes, "home", "homes")}
      </span>
      {site.stage === "build" ? null : (
        <span className="mt-3 block text-sm font-medium text-slate-800">
          {site.checksTotal === 0
            ? "No checks for this stage"
            : `${site.checksDone} of ${plural(site.checksTotal, "check", "checks")} done`}
        </span>
      )}
    </Link>
  );
}
