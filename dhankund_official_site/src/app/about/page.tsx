import Link from "next/link";
import Image from "next/image";
import {
  COMPANY_NAME,
  GROUP_COMPANY_NAME,
  SITE_URL,
  pageMetadata,
} from "@/lib/seo";

export const metadata = pageMetadata({
  title:
    "About Dhankund Global Private Limited | Corporate DSA Firm & ₹5 Cr–₹500 Cr Project Loans Across India",
  description:
    "Dhankund Global Private Limited (Dhankund Loan Service) is an all-India corporate DSA firm connected with Government Banks, Private Banks & NBFCs — specializing in retail loans, builder loans, DSA payouts, and ₹5 Crore to ₹500 Crore business project loans.",
  path: "/about",
  keywords: [
    "About Dhankund Global Private Limited",
    "Dhankund Loan Service",
    "Corporate DSA firm India",
    "All India DSA and banker network",
    "Project loan 5 crore to 500 crore India",
    "Corporate business project loan India",
    "Builder loan partner India",
    "Government Private Bank NBFC loan consultant",
    "Best loan company India Indore",
  ],
});

const directBorrowerReasons = [
  {
    title: "All Major Lenders Under One Corporate Roof",
    description:
      "Compare the best policies, interest rates, and eligibility across Government Banks, Private Banks, and NBFCs without running from branch to branch.",
  },
  {
    title: "Minimum Turnaround Time & Transparent Process",
    description:
      "Clear documentation checklists, corporate-level file login, and direct banker coordination ensure your loan moves smoothly from enquiry to disbursement.",
  },
  {
    title: "Dedicated Desk for ₹5 Cr – ₹500 Cr Project Loans",
    description:
      "Whether it is factory setup, commercial expansion, real estate construction, or large working capital, our all-India project finance specialists structure custom funding solutions quickly.",
  },
  {
    title: "Zero Confusion, Full Handholding Till Disbursal",
    description:
      "One experienced advisory team guides every applicant — salaried, business owner, builder, or corporate group — from initial assessment to final credit in the bank.",
  },
];

const coreCapabilities = [
  "Pan-India Corporate DSA Network connecting DSAs & Bankers for healthy loan services and reliable loan payouts",
  "Corporate-level tie-ups with Government Banks (PSUs), Leading Private Banks, and Top NBFCs",
  "Large Business & Project Loans from ₹5 Crore to ₹500 Crore across India with progressive, fast-track execution",
  "Fast & Secure Builder Loan Desk helping established and new builders close sales and multiply income",
  "Home Loans, Business Loans, Loan Against Property (LAP), CC/OD Limits, Commercial Vehicle & Personal Loans",
  "Dedicated Dhankund Banker Mobile App & CRM ecosystem for real-time lead tracking and payout transparency",
];

const aboutJsonLd = {
  "@context": "https://schema.org",
  "@graph": [
    {
      "@type": "AboutPage",
      "@id": `${SITE_URL}/about#webpage`,
      url: `${SITE_URL}/about`,
      name: `About ${COMPANY_NAME} (${GROUP_COMPANY_NAME})`,
      description:
        "Corporate DSA firm connecting DSAs, bankers, builders, and borrowers across India with Government Banks, Private Banks & NBFCs for retail loans, builder finance, and ₹5 Crore to ₹500 Crore project loans.",
      isPartOf: { "@id": `${SITE_URL}/#website` },
      about: { "@id": `${SITE_URL}/#organization` },
      inLanguage: "en-IN",
    },
    {
      "@type": "BreadcrumbList",
      itemListElement: [
        { "@type": "ListItem", position: 1, name: "Home", item: `${SITE_URL}/` },
        { "@type": "ListItem", position: 2, name: "About Us", item: `${SITE_URL}/about` },
      ],
    },
    {
      "@type": "FinancialService",
      name: COMPANY_NAME,
      alternateName: [GROUP_COMPANY_NAME, "Dhankund Global"],
      url: `${SITE_URL}/about`,
      logo: `${SITE_URL}/images/dhankund-logo.png`,
      areaServed: { "@type": "Country", name: "India" },
      hasOfferCatalog: {
        "@type": "OfferCatalog",
        name: "Dhankund All-India Loan & Corporate DSA Services",
        itemListElement: [
          {
            "@type": "Offer",
            itemOffered: {
              "@type": "Service",
              name: "Large Business & Project Loans (₹5 Crore to ₹500 Crore)",
              description:
                "All-India corporate and project finance from ₹5 Cr to ₹500 Cr delivered in minimal turnaround time across Government Banks, Private Banks, and NBFCs.",
            },
          },
          {
            "@type": "Offer",
            itemOffered: {
              "@type": "Service",
              name: "All-India Corporate DSA & Banker Network",
              description:
                "Connecting DSAs and bankers across India for healthy loan processing and structured, high-reliability loan payouts.",
            },
          },
          {
            "@type": "Offer",
            itemOffered: {
              "@type": "Service",
              name: "Builder Loan & Project Finance Desk",
              description:
                "Fast and secure builder home loan processing helping established and new builders multiply sales and income.",
            },
          },
          {
            "@type": "Offer",
            itemOffered: {
              "@type": "Service",
              name: "Retail & MSME Loans (Home, Business, LAP, Personal)",
              description:
                "Direct loan advisory for individuals, professionals, and MSMEs with multi-bank comparisons.",
            },
          },
        ],
      },
    },
  ],
};

export default function About() {
  return (
    <div className="bg-slate-50">
      {/* Corporate Hero Banner */}
      <section className="bg-gradient-to-br from-slate-900 via-slate-900 to-primary text-white py-20">
        <div className="container mx-auto px-6">
          <div className="max-w-4xl mx-auto text-center">
            <div className="flex justify-center mb-5">
              <Image
                src="/images/dhankund-logo.png"
                alt="Dhankund Global Private Limited logo"
                width={88}
                height={88}
                className="w-20 h-20 rounded-full shadow-xl ring-2 ring-amber-300/40"
                priority
                unoptimized
              />
            </div>
            <p className="text-xs font-bold uppercase tracking-widest text-amber-300 mb-3">
              About Us &bull; {GROUP_COMPANY_NAME}
            </p>
            <h1 className="text-3xl sm:text-5xl font-extrabold mb-5 leading-tight">
              {COMPANY_NAME}
            </h1>
            <p className="text-lg sm:text-xl text-blue-100 leading-relaxed max-w-3xl mx-auto">
              India&apos;s progressive{" "}
              <strong className="text-white">Corporate DSA Firm</strong> uniting DSAs, Bankers,
              Builders, and Borrowers across all states with{" "}
              <strong className="text-amber-300">
                Government Banks, Private Banks, and NBFCs
              </strong>{" "}
              for healthy loan services, structured payouts, and high-value project funding up to{" "}
              <strong className="text-white">₹500 Crore</strong>.
            </p>
          </div>
        </div>
      </section>

      <div className="py-16">
        <div className="container mx-auto px-6">
          <div className="max-w-5xl mx-auto space-y-12">
            {/* Who We Are — Corporate DSA Firm */}
            <section className="bg-white p-8 md:p-12 rounded-3xl shadow-sm border border-slate-200">
              <p className="text-xs font-bold uppercase tracking-wider text-accent mb-2">
                Corporate Profile
              </p>
              <h2 className="text-2xl md:text-3xl font-bold text-primary mb-5">
                Who We Are — Pan-India Corporate DSA &amp; Loan Powerhouse
              </h2>
              <p className="text-slate-700 text-base md:text-lg mb-5 leading-relaxed">
                <strong>{COMPANY_NAME}</strong> (representing both{" "}
                <strong>{COMPANY_NAME}</strong> and <strong>{GROUP_COMPANY_NAME}</strong>) is a
                large-scale corporate Direct Selling Agent (DSA) and financial advisory firm
                operating across India from our corporate headquarters in Indore, Madhya Pradesh.
                We specialize in connecting DSAs and bankers nationwide to deliver{" "}
                <strong>healthy, ethical loan services</strong> along with a reliable, transparent{" "}
                <strong>loan payout system</strong>.
              </p>
              <p className="text-slate-700 text-base md:text-lg mb-5 leading-relaxed">
                Connected at the corporate level with{" "}
                <strong>
                  all major Government Banks (Public Sector Banks), leading Private Sector Banks,
                  and premier NBFCs
                </strong>
                , Dhankund is expanding its pan-India network in a fast and smart way — unifying the
                entire lending sector so borrowers get faster sanctions and partners unlock higher
                growth.
              </p>
              <p className="text-slate-700 text-base md:text-lg leading-relaxed">
                Whether you are an individual seeking a home or personal loan, an MSME scaling
                operations, a builder looking for fast buyer loan execution, an ambitious DSA aiming
                for top payouts, or a corporate promoter requiring large-scale project finance,
                Dhankund is your single trusted destination.
              </p>
            </section>

            {/* Flagship Highlight: ₹5 Cr to ₹500 Cr Project Loans */}
            <section className="rounded-3xl bg-gradient-to-r from-slate-900 to-primary text-white p-8 md:p-12 shadow-xl">
              <div className="grid grid-cols-1 lg:grid-cols-3 gap-8 items-center">
                <div className="lg:col-span-2">
                  <span className="inline-block rounded-full bg-amber-400/20 border border-amber-300/40 px-3.5 py-1 text-xs font-bold uppercase tracking-wider text-amber-300 mb-4">
                    All-India Corporate &amp; Project Finance Desk
                  </span>
                  <h2 className="text-2xl md:text-3xl font-extrabold mb-4">
                    Large Business &amp; Project Loans: ₹5 Crore to ₹500 Crore Across India
                  </h2>
                  <p className="text-blue-100 leading-relaxed mb-4">
                    In today&apos;s competitive growth economy,{" "}
                    <strong className="text-white">{COMPANY_NAME}</strong> works progressively
                    across India on high-ticket business and project loans ranging from{" "}
                    <strong className="text-amber-300">₹5 Crore to ₹500 Crore</strong>.
                  </p>
                  <p className="text-blue-100 leading-relaxed">
                    From manufacturing plants, hospitals, educational campuses, warehousing,
                    commercial complexes, real estate project funding, and corporate working capital
                    limits — our senior banking desk structures the ideal proposal with the right
                    lender consortium to deliver the best loan in the shortest possible time.
                  </p>
                </div>
                <div className="bg-white/10 backdrop-blur-md border border-white/20 rounded-2xl p-6 text-center">
                  <p className="text-xs font-semibold uppercase tracking-wider text-blue-200 mb-1">
                    Project Funding Range
                  </p>
                  <p className="text-3xl font-extrabold text-amber-300 mb-3">
                    ₹5 Cr – ₹500 Cr
                  </p>
                  <p className="text-xs text-blue-100 mb-5 leading-relaxed">
                    Progressive pan-India structuring with Government Banks, Private Banks &amp;
                    leading NBFCs.
                  </p>
                  <Link
                    href="/contact"
                    className="inline-block w-full bg-amber-400 text-slate-950 font-bold py-3 px-5 rounded-xl hover:bg-amber-300 transition-colors text-sm"
                  >
                    Discuss Your Project Loan
                  </Link>
                </div>
              </div>
            </section>

            {/* DSA & Builder Growth Cards */}
            <section className="grid grid-cols-1 md:grid-cols-2 gap-8">
              <div className="bg-white p-8 rounded-3xl shadow-sm border border-slate-200">
                <span className="text-xs font-bold uppercase tracking-wider text-primary">
                  For Loan DSAs &amp; Connectors
                </span>
                <h2 className="text-2xl font-bold text-slate-900 mt-2 mb-4">
                  Grow Your Income with India&apos;s Smart DSA Network
                </h2>
                <p className="text-slate-600 leading-relaxed mb-4">
                  Anyone aiming to build strong, consistent income in today&apos;s loan DSA industry
                  should partner with <strong>{COMPANY_NAME}</strong>. With direct corporate lender
                  access, banker connectivity, policy transparency, and timely payout tracking, DSAs
                  close more files with far less friction.
                </p>
                <a
                  href="https://play.google.com/store/apps/details?id=com.dhankund.banker"
                  target="_blank"
                  rel="noopener noreferrer"
                  className="inline-flex items-center gap-1.5 text-sm font-bold text-primary hover:text-accent"
                >
                  Join via Dhankund Banker App <span aria-hidden="true">&rarr;</span>
                </a>
              </div>

              <div className="bg-white p-8 rounded-3xl shadow-sm border border-slate-200">
                <span className="text-xs font-bold uppercase tracking-wider text-emerald-700">
                  For Builders &amp; New Builders
                </span>
                <h2 className="text-2xl font-bold text-slate-900 mt-2 mb-4">
                  Fast &amp; Secure Builder Loans That Multiply Revenue
                </h2>
                <p className="text-slate-600 leading-relaxed mb-4">
                  <strong>{COMPANY_NAME}</strong> handles builder home loans and project finance
                  rapidly and securely — opening a strong new income stream for builders.{" "}
                  <strong>New builders</strong> partnering with Dhankund gain immediate multi-bank
                  credibility, faster buyer disbursements, and multiplied earnings from day one.
                </p>
                <Link
                  href="/contact"
                  className="inline-flex items-center gap-1.5 text-sm font-bold text-emerald-700 hover:text-emerald-600"
                >
                  Connect with Our Builder Desk <span aria-hidden="true">&rarr;</span>
                </Link>
              </div>
            </section>

            {/* Why Every Loan Seeker Comes Directly to Dhankund */}
            <section className="bg-white p-8 md:p-12 rounded-3xl shadow-sm border border-slate-200">
              <div className="text-center max-w-3xl mx-auto mb-10">
                <p className="text-xs font-bold uppercase tracking-wider text-accent mb-2">
                  Why Choose Us Directly
                </p>
                <h2 className="text-2xl md:text-3xl font-bold text-slate-900 mb-3">
                  Why Borrowers Across India Choose {COMPANY_NAME} First
                </h2>
                <p className="text-slate-600 text-sm md:text-base">
                  Whether your requirement is ₹5 Lakh or ₹500 Crore, we make borrowing simple,
                  transparent, and fast — so you never waste time navigating confusing bank rules
                  alone.
                </p>
              </div>
              <div className="grid grid-cols-1 md:grid-cols-2 gap-6 mb-10">
                {directBorrowerReasons.map((item) => (
                  <div
                    key={item.title}
                    className="p-6 rounded-2xl bg-slate-50 border border-slate-200"
                  >
                    <h3 className="text-lg font-bold text-slate-900 mb-2">{item.title}</h3>
                    <p className="text-sm text-slate-600 leading-relaxed">{item.description}</p>
                  </div>
                ))}
              </div>

              <h3 className="text-xl font-bold text-slate-900 mb-4">
                Core Capabilities &amp; Group Offerings
              </h3>
              <ul className="grid grid-cols-1 md:grid-cols-2 gap-3.5">
                {coreCapabilities.map((item) => (
                  <li key={item} className="flex items-start gap-3 text-slate-700 text-sm">
                    <span
                      className="mt-0.5 flex h-5 w-5 flex-shrink-0 items-center justify-center rounded-full bg-emerald-100 text-emerald-700 text-xs font-bold"
                      aria-hidden="true"
                    >
                      &#10003;
                    </span>
                    {item}
                  </li>
                ))}
              </ul>
            </section>

            {/* Mission, Vision & Group Identity */}
            <section className="grid grid-cols-1 md:grid-cols-2 gap-8">
              <div className="bg-white p-8 rounded-2xl shadow-sm border border-slate-200">
                <h2 className="text-xl font-bold text-slate-900 mb-3">Our Mission</h2>
                <p className="text-slate-600 leading-relaxed">
                  To empower individuals, businesses, builders, and DSAs across India with fast,
                  transparent, and corporate-backed loan solutions — connecting every genuine credit
                  requirement with the right bank or NBFC in minimal time.
                </p>
              </div>
              <div className="bg-white p-8 rounded-2xl shadow-sm border border-slate-200">
                <h2 className="text-xl font-bold text-slate-900 mb-3">Our Vision</h2>
                <p className="text-slate-600 leading-relaxed">
                  To become India&apos;s most trusted corporate DSA and financial distribution
                  network — represented by <strong>{COMPANY_NAME}</strong> and{" "}
                  <strong>{GROUP_COMPANY_NAME}</strong> — driving financial growth across every city
                  and business sector.
                </p>
              </div>
            </section>

            {/* High-Conversion Direct Contact CTA */}
            <section className="bg-primary text-white p-10 md:p-12 rounded-3xl text-center shadow-lg">
              <h2 className="text-2xl md:text-3xl font-extrabold mb-4">
                Have a Loan Requirement? Connect Directly with {COMPANY_NAME}
              </h2>
              <p className="text-blue-100 mb-8 max-w-2xl mx-auto leading-relaxed">
                Get expert evaluation for Home Loans, Business Loans, LAP, Builder Finance, DSA
                Partnerships, or ₹5 Crore – ₹500 Crore Project Loans directly from our corporate
                desk.
              </p>
              <div className="flex flex-col sm:flex-row items-center justify-center gap-4">
                <Link
                  href="/contact"
                  className="bg-amber-400 text-slate-950 px-8 py-3.5 rounded-xl font-bold hover:bg-amber-300 transition-colors w-full sm:w-auto"
                >
                  Apply / Enquire Now
                </Link>
                <a
                  href="tel:+919669084666"
                  className="bg-white text-primary px-7 py-3.5 rounded-xl font-bold hover:bg-blue-50 transition-colors w-full sm:w-auto"
                >
                  Call +91 96690 84666
                </a>
                <a
                  href="tel:+916268147177"
                  className="border border-white/40 text-white px-7 py-3.5 rounded-xl font-semibold hover:bg-white/10 transition-colors w-full sm:w-auto"
                >
                  Call +91 62681 47177
                </a>
              </div>
            </section>
          </div>
        </div>
      </div>

      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: JSON.stringify(aboutJsonLd).replace(/</g, "\\u003c"),
        }}
      />
    </div>
  );
}
