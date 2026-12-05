import type { Metadata } from "next";
import Link from "next/link";

export const metadata: Metadata = {
  title: "Page not found | Dhankund",
  robots: { index: false, follow: false },
};

export default function NotFound() {
  return (
    <div className="flex-grow flex items-center justify-center bg-slate-50 px-6 py-24">
      <div className="max-w-xl text-center">
        <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3">
          404
        </p>
        <h1 className="text-4xl font-bold text-slate-900 mb-4">
          We couldn&apos;t find that page
        </h1>
        <p className="text-slate-600 mb-8">
          The link may be broken or the page may have moved. Try the homepage,
          browse the blog, or contact our team for help.
        </p>
        <div className="flex flex-col sm:flex-row items-center justify-center gap-3">
          <Link href="/" className="btn-primary w-full sm:w-auto">
            Back to home
          </Link>
          <Link href="/contact" className="btn-outline w-full sm:w-auto">
            Contact us
          </Link>
        </div>
      </div>
    </div>
  );
}
