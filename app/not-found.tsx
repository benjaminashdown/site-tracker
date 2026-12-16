import Link from "next/link";

export default function NotFound() {
  return (
    <main className="mx-auto max-w-lg px-4 pt-16">
      <div className="rounded-xl border border-slate-200 bg-white p-6 text-center shadow-sm sm:p-8">
        <h1 className="text-2xl font-bold">Page not found</h1>
        <p className="mt-2 text-slate-700">We could not find that page.</p>
        <Link
          href="/"
          className="mt-6 inline-block rounded-md bg-blue-700 px-5 py-2.5 font-semibold text-white hover:bg-blue-800"
        >
          Go to the board
        </Link>
      </div>
    </main>
  );
}
