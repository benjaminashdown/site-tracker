import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { signOut } from "./actions";

const roleLabels = { planner: "Planner", director: "Director" } as const;

export default async function HomePage() {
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

  return (
    <main className="mx-auto flex max-w-xl flex-col gap-6 p-6">
      <h1 className="text-2xl font-bold">Site tracker</h1>
      <section className="rounded-lg border border-slate-200 bg-white p-5">
        {profile ? (
          <dl className="grid grid-cols-[auto_1fr] gap-x-4 gap-y-2">
            <dt className="text-slate-500">Name</dt>
            <dd>{profile.full_name || "Not set"}</dd>
            <dt className="text-slate-500">Role</dt>
            <dd>{roleLabels[profile.role]}</dd>
          </dl>
        ) : (
          <p>Your profile could not be loaded.</p>
        )}
      </section>
      <form action={signOut}>
        <button
          type="submit"
          className="rounded-md bg-slate-900 px-4 py-2 text-white hover:bg-slate-700"
        >
          Sign out
        </button>
      </form>
    </main>
  );
}
