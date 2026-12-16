import type { Metadata } from "next";
import Link from "next/link";
import { cache } from "react";
import { notFound } from "next/navigation";
import { isUuid } from "@/lib/ids";
import { formatUkDateTime } from "@/lib/format";
import { ROLE_LABELS, STAGE_LABELS } from "@/lib/stages";
import { createClient } from "@/lib/supabase/server";
import { GatePanel } from "./gate-panel";

const AUDIT_LIMIT = 20;

const ACTION_LABELS: Record<string, string> = {
  set_gate_check: "Check updated",
  set_gate_check_refused: "Check change refused",
  approve_gate: "Gate approved",
  approve_gate_refused: "Gate approval refused",
};

function isRefused(action: string): boolean {
  return action.endsWith("_refused");
}

type Props = { params: Promise<{ id: string }> };

// Shared by the page and its title, so the site is read once per request.
const getSite = cache(async (id: string) => {
  const supabase = await createClient();
  return supabase.from("sites").select("id, name, area, homes, stage").eq("id", id).maybeSingle();
});

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const { id } = await params;
  const site = isUuid(id) ? (await getSite(id)).data : null;
  return { title: site ? `${site.name} · Site tracker` : "Site not found · Site tracker" };
}

export default async function SitePage({ params }: Props) {
  const { id } = await params;

  if (!isUuid(id)) {
    notFound();
  }

  const { data: site, error: siteError } = await getSite(id);

  if (siteError) {
    return <LoadError />;
  }
  if (!site) {
    notFound();
  }

  const supabase = await createClient();
  const [checksResult, auditResult] = await Promise.all([
    site.stage === "build"
      ? Promise.resolve({ data: [], error: null })
      : supabase
          .from("gate_checks")
          .select("id, label, done")
          .eq("site_id", site.id)
          .eq("stage", site.stage)
          .order("label"),
    supabase
      .from("audit_log")
      .select("id, action, detail, user_name, user_role, created_at")
      .eq("site_id", site.id)
      .order("created_at", { ascending: false })
      .order("id", { ascending: false })
      .limit(AUDIT_LIMIT),
  ]);

  if (checksResult.error || auditResult.error) {
    return <LoadError />;
  }

  return (
    <>
      <BackLink />

      <div className="mt-4">
        <h1 className="text-2xl font-bold sm:text-3xl">{site.name}</h1>
        <dl className="mt-3 flex flex-wrap gap-x-8 gap-y-2 text-slate-800">
          <div className="flex gap-2">
            <dt className="text-slate-700">Area</dt>
            <dd className="font-medium">{site.area}</dd>
          </div>
          <div className="flex gap-2">
            <dt className="text-slate-700">Homes</dt>
            <dd className="font-medium">{site.homes}</dd>
          </div>
          <div className="flex gap-2">
            <dt className="text-slate-700">Stage</dt>
            <dd className="font-medium">{STAGE_LABELS[site.stage]}</dd>
          </div>
        </dl>
      </div>

      <div className="mt-6 grid items-start gap-6 lg:grid-cols-2">
        <GatePanel siteId={site.id} stage={site.stage} checks={checksResult.data} />

        <section
          aria-labelledby="audit-heading"
          className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6"
        >
          <h2 id="audit-heading" className="text-lg font-semibold">
            Audit log
          </h2>
          <p className="mt-1 text-sm text-slate-700">
            Newest first. Shows the latest {AUDIT_LIMIT} entries for this site.
          </p>
          {auditResult.data.length === 0 ? (
            <p className="mt-4 text-slate-800">Nothing has happened on this site yet.</p>
          ) : (
            <ol className="mt-4 flex flex-col gap-3">
              {auditResult.data.map((entry) => {
                const refused = isRefused(entry.action);
                return (
                  <li
                    key={entry.id}
                    className={
                      refused
                        ? "rounded-md border border-red-200 border-l-4 border-l-red-700 bg-red-50 px-4 py-3"
                        : "rounded-md border border-slate-200 border-l-4 border-l-slate-400 px-4 py-3"
                    }
                  >
                    <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
                      {refused ? (
                        <span className="rounded-sm bg-red-700 px-2 py-0.5 text-xs font-bold tracking-wide text-white uppercase">
                          Refused
                        </span>
                      ) : null}
                      <span className="font-semibold text-slate-900">
                        {ACTION_LABELS[entry.action] ?? entry.action}
                      </span>
                    </div>
                    <p className="mt-1 text-slate-800">{entry.detail}</p>
                    <p className="mt-1 text-sm text-slate-700">
                      {entry.user_name || "Name not set"} ({ROLE_LABELS[entry.user_role]})
                      <span aria-hidden="true"> · </span>
                      <span className="sr-only">, </span>
                      <time dateTime={entry.created_at}>{formatUkDateTime(entry.created_at)}</time>
                    </p>
                  </li>
                );
              })}
            </ol>
          )}
        </section>
      </div>
    </>
  );
}

function BackLink() {
  return (
    <Link href="/" className="rounded-sm text-sm font-medium text-blue-700 underline-offset-4 hover:underline">
      <span aria-hidden="true">← </span>Back to the board
    </Link>
  );
}

function LoadError() {
  return (
    <>
      <BackLink />
      <p role="alert" className="mt-4 rounded-lg border border-red-200 bg-white p-4 text-red-800">
        This site could not be loaded. Please refresh the page to try again.
      </p>
    </>
  );
}
