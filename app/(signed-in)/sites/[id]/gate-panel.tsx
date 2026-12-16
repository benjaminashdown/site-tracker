"use client";

import { useOptimistic, useState, useTransition } from "react";
import { nextStage, STAGE_LABELS, type Stage } from "@/lib/stages";
import { approveGate, setGateCheck, type ActionResult } from "./actions";

export type GateCheck = { id: string; label: string; done: boolean };

const NETWORK_FAILED: ActionResult = {
  kind: "error",
  message: "The request could not be sent. Check your connection and try again.",
};

// Tick boxes and the approve button for a site's current stage.
// Neither role is checked here: the database decides and the page shows its answer.
export function GatePanel({ siteId, stage, checks }: { siteId: string; stage: Stage; checks: GateCheck[] }) {
  const [pending, startTransition] = useTransition();
  const [result, setResult] = useState<ActionResult | null>(null);
  const [shownChecks, setShownCheck] = useOptimistic(
    checks,
    (current, change: { id: string; done: boolean }) =>
      current.map((check) => (check.id === change.id ? { ...check, done: change.done } : check)),
  );

  function run(action: () => Promise<ActionResult>, optimistic?: { id: string; done: boolean }) {
    // Ignore new requests while 1 is running, rather than disabling controls,
    // so keyboard focus stays where it is.
    if (pending) return;
    setResult(null);
    startTransition(async () => {
      if (optimistic) setShownCheck(optimistic);
      let outcome: ActionResult;
      try {
        outcome = await action();
      } catch {
        outcome = NETWORK_FAILED;
      }
      startTransition(() => setResult(outcome));
    });
  }

  const next = nextStage(stage);
  const doneCount = shownChecks.filter((check) => check.done).length;

  return (
    <section
      aria-labelledby="gate-heading"
      aria-busy={pending}
      className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6"
    >
      <h2 id="gate-heading" className="text-lg font-semibold">
        {next ? `Gate: ${STAGE_LABELS[stage]} to ${STAGE_LABELS[next]}` : "Gate"}
      </h2>

      {next ? (
        <>
          <p className="mt-1 text-sm text-slate-700">
            {shownChecks.length === 0
              ? "This stage has no checks."
              : `${doneCount} of ${shownChecks.length} checks done.`}
          </p>

          {shownChecks.length > 0 ? (
            <fieldset className="mt-4">
              <legend className="sr-only">Checks for the {STAGE_LABELS[stage]} stage</legend>
              <ul className="divide-y divide-slate-200 rounded-lg border border-slate-200">
                {shownChecks.map((check) => (
                  <li key={check.id}>
                    <label className="flex cursor-pointer items-center gap-3 px-4 py-3 hover:bg-slate-50">
                      <input
                        type="checkbox"
                        checked={check.done}
                        aria-disabled={pending}
                        onChange={(event) => {
                          const done = event.target.checked;
                          run(() => setGateCheck(siteId, check.id, done), { id: check.id, done });
                        }}
                        className="size-5 shrink-0 accent-blue-700"
                      />
                      <span className={check.done ? "text-slate-900" : "text-slate-800"}>{check.label}</span>
                    </label>
                  </li>
                ))}
              </ul>
            </fieldset>
          ) : null}

          <button
            type="button"
            aria-disabled={pending}
            onClick={() => run(() => approveGate(siteId))}
            className="mt-5 w-full rounded-md bg-blue-700 px-5 py-2.5 font-semibold text-white hover:bg-blue-800 aria-disabled:cursor-wait aria-disabled:opacity-70 sm:w-auto"
          >
            {pending ? "Working…" : "Approve gate"}
          </button>
        </>
      ) : (
        <p className="mt-2 text-slate-800">This site is in Build. There are no more gates to approve.</p>
      )}

      {/* Both live regions are always on the page so screen readers announce
          new messages. Each message stays until the next action starts. */}
      <div role="status" className="empty:hidden">
        {result?.kind === "success" ? (
          <p className="mt-4 rounded-md border-l-4 border-green-700 bg-green-50 px-4 py-3 text-green-900">
            <strong className="font-semibold">Done. </strong>
            {result.message}
          </p>
        ) : null}
      </div>
      <div role="alert" className="empty:hidden">
        {result && result.kind !== "success" ? (
          <p className="mt-4 rounded-md border-l-4 border-red-700 bg-red-50 px-4 py-3 text-red-900">
            <RefusalText result={result} />
          </p>
        ) : null}
      </div>
    </section>
  );
}

// The database's refusals already start with "Refused:", so that word is made
// bold rather than adding another label. Errors get a "Not saved." label.
function RefusalText({ result }: { result: ActionResult }) {
  const prefix = "Refused:";
  if (result.kind === "refused" && result.message.startsWith(prefix)) {
    return (
      <>
        <strong className="font-semibold">{prefix}</strong>
        {result.message.slice(prefix.length)}
      </>
    );
  }
  if (result.kind === "refused") {
    return <>{result.message}</>;
  }
  return (
    <>
      <strong className="font-semibold">Not saved. </strong>
      {result.message}
    </>
  );
}
