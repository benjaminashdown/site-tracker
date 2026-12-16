import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { SignInForm } from "./sign-in-form";

export default async function SignInPage() {
  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();

  if (data?.claims) {
    redirect("/");
  }

  return (
    <main className="mx-auto flex max-w-sm flex-col gap-6 p-6 pt-16">
      <div>
        <h1 className="text-2xl font-bold">Sign in</h1>
        <p className="text-sm text-slate-600">Accounts are set up by an admin.</p>
      </div>
      <SignInForm />
    </main>
  );
}
