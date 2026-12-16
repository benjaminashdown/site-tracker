import type { Database } from "@/types/database";

export type Stage = Database["public"]["Enums"]["site_stage"];
export type Role = Database["public"]["Enums"]["app_role"];

// The order of the board columns and of the stages a site moves through.
export const STAGES = ["land", "planning", "technical", "build"] as const satisfies readonly Stage[];

export const STAGE_LABELS: Record<Stage, string> = {
  land: "Land",
  planning: "Planning",
  technical: "Technical",
  build: "Build",
};

export const ROLE_LABELS: Record<Role, string> = {
  planner: "Planner",
  director: "Director",
};

const NEXT_STAGE: Record<Stage, Stage | null> = {
  land: "planning",
  planning: "technical",
  technical: "build",
  build: null,
};

export function nextStage(stage: Stage): Stage | null {
  return NEXT_STAGE[stage];
}
