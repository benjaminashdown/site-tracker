import Link from "next/link";

export default function SiteNotFound() {
  return (
    <div className="mx-auto max-w-lg rounded-xl border border-slate-200 bg-white p-6 text-center shadow-sm sm:p-8">
      <h1 className="text-2xl font-bold">Site not found</h1>
      <p className="mt-2 text-slate-700">
        We could not find that site. The link may be wrong, or the site may no longer exist.
      </p>
      <Link
        href="/"
        className="mt-6 inline-block rounded-md bg-blue-700 px-5 py-2.5 font-semibold text-white hover:bg-blue-800"
      >
        Back to the board
      </Link>
    </div>
  );
}
