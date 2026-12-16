"use server";

import { revalidatePath } from "next/cache";
import { isUuid } from "@/lib/ids";
import { createClient } from "@/lib/supabase/server";
import type { Json } from "@/types/database";

// What the page shows after an action. "refused" is the database saying no;
// "error" is anything that went wrong on the way.
export type ActionResult =
  | { kind: "success"; message: string }
  | { kind: "refused"; message: string }
  | { kind: "error"; message: string };

const FAILED: ActionResult = {
  kind: "error",
  message: "Something went wrong and nothing was changed. Please try again.",
};

// Both database functions return {"ok": boolean, "message": string}.
function readResult(data: Json): ActionResult {
  if (typeof data === "object" && data !== null && !Array.isArray(data)) {
    const { ok, message } = data;
    if (typeof ok === "boolean" && typeof message === "string") {
      return { kind: ok ? "success" : "refused", message };
    }
  }
  return FAILED;
}

// Show the latest checks, stage and audit log on the site page and the board.
function refreshPages(siteId: string): void {
  revalidatePath(`/sites/${siteId}`);
  revalidatePath("/");
}

export async function setGateCheck(siteId: unknown, checkId: unknown, done: unknown): Promise<ActionResult> {
  if (!isUuid(siteId) || !isUuid(checkId) || typeof done !== "boolean") {
    return FAILED;
  }

  try {
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("set_gate_check", { p_check_id: checkId, p_done: done });
    refreshPages(siteId);
    return error ? FAILED : readResult(data);
  } catch {
    return FAILED;
  }
}

export async function approveGate(siteId: unknown): Promise<ActionResult> {
  if (!isUuid(siteId)) {
    return FAILED;
  }

  try {
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("approve_gate", { p_site_id: siteId });
    refreshPages(siteId);
    return error ? FAILED : readResult(data);
  } catch {
    return FAILED;
  }
}
