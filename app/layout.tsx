import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "Site tracker",
  description: "Demo app that tracks housing sites from land to build, using made up data.",
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en-GB">
      <body className="min-h-svh bg-slate-50 font-sans text-slate-900 antialiased">
        <div className="bg-amber-100 px-4 py-1 text-center text-xs font-semibold tracking-wide text-amber-900 uppercase">
          Demo data
        </div>
        {children}
      </body>
    </html>
  );
}
