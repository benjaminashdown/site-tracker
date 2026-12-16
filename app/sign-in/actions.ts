"use server";

import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

// The email is sent back so the form can keep it after a failed attempt.
export type SignInState = { error: string | null; email: string };

export async function signIn(_previous: SignInState, formData: FormData): Promise<SignInState> {
  const email = formData.get("email");
  const password = formData.get("password");

  if (typeof email !== "string" || typeof password !== "string" || !email || !password) {
    return { error: "Enter your email and password.", email: typeof email === "string" ? email : "" };
  }

  const supabase = await createClient();
  const { error } = await supabase.auth.signInWithPassword({ email, password });

  if (error) {
    return { error: "Email or password is incorrect.", email };
  }

  redirect("/");
}
