import Link from "next/link";
import { pageMetadata } from "@/lib/seo";

export const metadata = pageMetadata({
  title: "About Dhankund Global | Financial Consultancy in Indore",
  description:
    "Learn about Dhankund Global Private Limited, an Indore-based financial consultancy connecting people and businesses with trusted loan solutions and a DSA partner network.",
  path: "/about",
  keywords: [
    "about Dhankund",
    "Dhankund Global Private Limited",
    "financial consultancy Indore",
    "loan consultant Indore",
    "DSA partner network",
  ],
});

const focusAreas = [
  "Personal, home and business loan guidance",
  "Loan-against-property and balance-transfer support",
  "DSA onboarding, tools and partner growth",
  "Transparent documentation and end-to-end follow-up",
];

export default function About() {
  return (
    <div className="py-20 bg-slate-50">
      <div className="container mx-auto px-6">
        <div className="max-w-4xl mx-auto">
          <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3 text-center">
            About us
          </p>
          <h1 className="text-4xl lg:text-5xl font-bold text-slate-900 mb-8 text-center">
            About Dhankund Global
          </h1>

          <div className="glass-panel p-8 md:p-12 mb-12">
            <h2 className="text-2xl font-bold text-primary mb-4">Who We Are</h2>
            <p className="text-slate-700 text-lg mb-6 leading-relaxed">
              Dhankund Global Private Limited is a financial consultancy and loan
              service provider based in Indore, Madhya Pradesh, India. We
              specialise in connecting individuals and businesses with the
              financial solutions that fit their needs.
            </p>
            <p className="text-slate-700 text-lg leading-relaxed">
              Our network of partner banks, NBFCs and financial institutions
              allows us to offer competitive rates and a smoother application
              process for a wide range of financial products.
            </p>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-8 mb-12">
            <div className="bg-white p-8 rounded-2xl shadow-sm border border-slate-100">
              <h2 className="text-xl font-bold text-slate-900 mb-3">
                Our Mission
              </h2>
              <p className="text-slate-600">
                To simplify the financial journey for our clients by providing
                transparent, accessible and efficient loan and consulting
                services. We aim to be the bridge between financial aspirations
                and reality.
              </p>
            </div>
            <div className="bg-white p-8 rounded-2xl shadow-sm border border-slate-100">
              <h2 className="text-xl font-bold text-slate-900 mb-3">
                Our Vision
              </h2>
              <p className="text-slate-600">
                To become a trusted financial partner for individuals and
                businesses across India, while building a strong network of
                successful Direct Selling Agents.
              </p>
            </div>
          </div>

          <div className="bg-white p-8 md:p-10 rounded-2xl shadow-sm border border-slate-100 mb-12">
            <h2 className="text-2xl font-bold text-slate-900 mb-5">
              What we focus on
            </h2>
            <ul className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              {focusAreas.map((item) => (
                <li key={item} className="flex items-start gap-3 text-slate-600">
                  <span
                    className="mt-1 flex h-5 w-5 flex-shrink-0 items-center justify-center rounded-full bg-emerald-100 text-emerald-700 text-xs font-bold"
                    aria-hidden="true"
                  >
                    &#10003;
                  </span>
                  {item}
                </li>
              ))}
            </ul>
          </div>

          <div className="bg-primary text-white p-10 rounded-3xl text-center shadow-lg">
            <h2 className="text-2xl font-bold mb-4">Join Our Journey</h2>
            <p className="text-blue-100 mb-8 max-w-2xl mx-auto">
              Whether you are looking for financial assistance or a partnership
              opportunity as a financial consultant, Dhankund is here for you.
            </p>
            <Link
              href="/contact"
              className="inline-block bg-white text-primary px-8 py-3 rounded-xl font-bold hover:bg-slate-100 transition-colors"
            >
              Get in Touch
            </Link>
          </div>
        </div>
      </div>
    </div>
  );
}
