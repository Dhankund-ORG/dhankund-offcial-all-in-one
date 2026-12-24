import Link from "next/link";
import CareerForm from "@/components/CareerForm";
import { pageMetadata } from "@/lib/seo";

export const metadata = pageMetadata({
  title: "Careers at Dhankund | Finance, Loan Sales & Banking Jobs in India",
  description:
    "Join Dhankund Global Private Limited (Dhankund Loan Service). Apply online for Relationship Executive, Telecaller, DSA Manager, Credit Operations & Loan Specialist roles.",
  path: "/career",
  keywords: [
    "Dhankund careers",
    "loan sales jobs Indore",
    "DSA manager jobs India",
    "banking finance jobs Indore",
    "Dhankund Global hiring",
  ],
});

const openRoles = [
  {
    title: "Relationship Executive (Loans)",
    location: "Indore / Hybrid",
    type: "Full-Time",
    exp: "0 – 3 Years",
    summary:
      "Handle retail loan enquiries (Personal Loan, Home Loan, Business Loan, LAP), guide borrowers on eligibility, and coordinate bank logins.",
  },
  {
    title: "DSA Business Development Manager",
    location: "Indore & Pan-India",
    type: "Full-Time",
    exp: "2 – 6 Years",
    summary:
      "Onboard and grow our network of DSAs, Connectors, and Bankers across Government Banks, Private Banks, and NBFCs.",
  },
  {
    title: "Telecaller / Inside Sales Executive",
    location: "Indore (Orbit Mall Office)",
    type: "Full-Time",
    exp: "Fresher – 2 Years",
    summary:
      "Connect with incoming loan applicants and B2B partners, qualify leads, schedule follow-ups, and maintain daily CRM updates.",
  },
  {
    title: "Credit & Loan Operations Executive",
    location: "Indore (Orbit Mall Office)",
    type: "Full-Time",
    exp: "1 – 4 Years",
    summary:
      "Manage loan file documentation, KYC & banking verification, bank policy matching, and disbursement tracking with lending partners.",
  },
];

export default function CareerPage() {
  return (
    <div className="py-16 md:py-20 bg-slate-50">
      <div className="container mx-auto px-6 max-w-6xl">
        <div className="text-center max-w-3xl mx-auto mb-14">
          <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3">
            Careers at Dhankund Global Private Limited
          </p>
          <h1 className="text-4xl lg:text-5xl font-extrabold text-slate-900 mb-5">
            Build Your Career in India&apos;s Fastest-Growing Loan &amp; DSA Network
          </h1>
          <p className="text-lg text-slate-600 leading-relaxed">
            Work directly with top Government Banks, Private Banks, and NBFCs across retail loans,
            builder finance, and ₹5 Cr to ₹500 Cr project funding. We value integrity, ownership,
            and performance-driven growth.
          </p>
        </div>

        {/* Highlights */}
        <div className="mb-10 rounded-2xl bg-gradient-to-r from-emerald-600 to-teal-700 text-white p-6 md:p-8 flex flex-col md:flex-row items-start md:items-center justify-between gap-4 shadow-md">
          <div>
            <span className="inline-block px-3 py-1 rounded-full text-xs font-extrabold bg-white/15 text-amber-200 mb-2">
              NEW • ZERO INVESTMENT • FLEXIBLE TIMINGS
            </span>
            <h2 className="text-xl md:text-2xl font-extrabold">
              Looking for a Work From Home Job or Partner Role?
            </h2>
            <p className="text-sm text-emerald-50 mt-1 max-w-2xl">
              Join our Work From Home Job &amp; Partner Portal — earn up to 1.25% loan commission, Attendance Continuity Bonus, Monthly Target Salary, Daily CRM &amp; Official Employee ID Card from home.
            </p>
          </div>
          <Link
            href="/work-from-home"
            className="px-5 py-3 rounded-xl bg-white text-emerald-800 hover:bg-emerald-50 font-extrabold text-sm whitespace-nowrap shadow-sm"
          >
            Explore Work From Home Portal &rarr;
          </Link>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-3 gap-6 mb-14">
          <div className="bg-white p-6 rounded-2xl border border-slate-200 shadow-sm">
            <h2 className="text-lg font-bold text-primary mb-2">Fast Career Growth</h2>
            <p className="text-sm text-slate-600">
              Transparent performance incentives, structured training in credit &amp; bank policies,
              and rapid promotion tracks.
            </p>
          </div>
          <div className="bg-white p-6 rounded-2xl border border-slate-200 shadow-sm">
            <h2 className="text-lg font-bold text-primary mb-2">All-India Bank Exposure</h2>
            <p className="text-sm text-slate-600">
              Hands-on exposure to 50+ leading Government Banks, Private Banks, and NBFCs across
              retail &amp; corporate finance.
            </p>
          </div>
          <div className="bg-white p-6 rounded-2xl border border-slate-200 shadow-sm">
            <h2 className="text-lg font-bold text-primary mb-2">Supportive Work Culture</h2>
            <p className="text-sm text-slate-600">
              Modern Orbit Mall Vijaynagar (Indore) corporate office, fixed monthly salary +
              performance rewards, and collaborative leadership.
            </p>
          </div>
        </div>

        {/* Open Positions */}
        <div className="mb-14">
          <h2 className="text-2xl md:text-3xl font-bold text-slate-900 mb-6">Current Openings</h2>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
            {openRoles.map((role) => (
              <div
                key={role.title}
                className="bg-white p-6 rounded-2xl border border-slate-200 shadow-sm flex flex-col justify-between"
              >
                <div>
                  <div className="flex flex-wrap gap-2 mb-3">
                    <span className="px-3 py-1 rounded-full text-xs font-semibold bg-blue-50 text-primary">
                      {role.type}
                    </span>
                    <span className="px-3 py-1 rounded-full text-xs font-semibold bg-emerald-50 text-emerald-700">
                      Exp: {role.exp}
                    </span>
                    <span className="px-3 py-1 rounded-full text-xs font-semibold bg-slate-100 text-slate-700">
                      {role.location}
                    </span>
                  </div>
                  <h3 className="text-xl font-bold text-slate-900 mb-2">{role.title}</h3>
                  <p className="text-sm text-slate-600 leading-relaxed mb-5">{role.summary}</p>
                </div>
                <a
                  href="#apply-form"
                  className="inline-flex items-center justify-center px-4 py-2.5 rounded-lg bg-primary text-white text-sm font-semibold hover:bg-blue-900 transition-colors w-fit"
                >
                  Apply Now &rarr;
                </a>
              </div>
            ))}
          </div>
        </div>

        {/* Application Form */}
        <CareerForm />
      </div>
    </div>
  );
}
