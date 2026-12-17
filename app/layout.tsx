import type { Metadata } from "next";
import packageJson from "@/package.json";
import "./globals.css";

export const metadata: Metadata = {
  title: "Site tracker",
  description: "Demo app that tracks housing sites from land to build, using made up data.",
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en-GB">
      <body className="flex min-h-svh flex-col bg-slate-50 font-sans text-slate-900 antialiased">
        <div className="bg-amber-100 px-4 py-1 text-center text-xs font-semibold tracking-wide text-amber-900 uppercase">
          Demo data
        </div>
        <div className="flex-1">{children}</div>
        <footer className="mt-8 border-t border-slate-200">
          <p className="mx-auto max-w-7xl px-4 py-4 text-sm text-slate-600 sm:px-6">
            Version {packageJson.version}
          </p>
        </footer>
      </body>
    </html>
  );
}
