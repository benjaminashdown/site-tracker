import { cache } from "react";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import type { Role } from "@/lib/stages";

export type CurrentUser = { id: string; name: string; role: Role | null };

// Returns the signed in user with their name and role, or sends them to the
// sign in page. Cached so the layout and page share 1 lookup per request.
export const getCurrentUser = cache(async (): Promise<CurrentUser> => {
  const supabase = await createClient();
  const { data: auth } = await supabase.auth.getClaims();
  const userId = auth?.claims.sub;

  if (!userId) {
    redirect("/sign-in");
  }

  const { data: profile } = await supabase
    .from("profiles")
    .select("full_name, role")
    .eq("id", userId)
    .maybeSingle();

  return {
    id: userId,
    name: profile?.full_name || "Name not set",
    role: profile?.role ?? null,
  };
});
