import Link from "next/link";
import Image from "next/image";
import {
  FEATURED_CITY_SLUGS,
  LOCATION_STATES,
  TOTAL_CITIES_COUNT,
  TOTAL_STATES_COUNT,
  getCityLocationBySlug,
} from "@/lib/locations";
import {
  COMPANY_NAME,
  DEFAULT_DESCRIPTION,
  DEFAULT_TITLE,
  GROUP_COMPANY_NAME,
  pageMetadata,
} from "@/lib/seo";

export const metadata = pageMetadata({
  title: DEFAULT_TITLE,
  description: DEFAULT_DESCRIPTION,
  path: "/",
  keywords: [
    "Dhankund Global Private Limited",
    "Dhankund Loan Service",
    "Corporate DSA firm India",
    "All India DSA network",
    "Government Private Bank NBFC loan tie up",
    "Builder loan India",
    "Project loan 5 crore to 500 crore",
    "DSA high payout India",
    "Business loan Home loan LAP India",
  ],
});

const corporatePillars = [
  {
    badge: "PAN-INDIA REACH",
    title: "Corporate DSA Firm",
    detail:
      "Connecting DSAs & bankers across India for healthy loan services and structured, transparent loan payouts.",
  },
  {
    badge: "MULTI-LENDER NETWORK",
    title: "Govt, Private Banks & NBFCs",
    detail:
      "Corporate-level connectivity with Public Sector Banks, Private Banks, Housing Finance Companies & leading NBFCs.",
  },
  {
    badge: "LARGE-TICKET DESK",
    title: "₹5 Cr – ₹500 Cr Project Loans",
    detail:
      "Progressive pan-India execution for large business, industrial, commercial, and infrastructure project funding.",
  },
  {
    badge: "BUILDER GROWTH DESK",
    title: "Fast & Secure Builder Loans",
    detail:
      "Dedicated loan execution empowering established and new builders to accelerate sales and multiply income.",
  },
];

const services = [
  {
    title: "Large Business & Project Loans (₹5 Cr – ₹500 Cr)",
    description:
      "Tailored corporate project finance, industrial expansion, commercial real estate funding, and high-value CC/OD limits structured across India in minimal turnaround time.",
    href: "/contact",
    icon: "M19 21V5a2 2 0 00-2-2H7a2 2 0 00-2 2v16m14 0h2m-2 0h-5m-9 0H3m2 0h5M9 7h1m-1 4h1m4-4h1m-1 4h1m-5 10v-5a1 1 0 011-1h2a1 1 0 011 1v5m-4 0h4",
    tint: "bg-amber-100 text-amber-800",
    featured: true,
  },
  {
    title: "Builder & Project Home Loans",
    description:
      "Fast, secure home loan processing and project approvals for builders and new developers so buyers get smooth sanctions and builders grow their income rapidly.",
    href: "/contact",
    icon: "M3 21h18M5 21V7l8-4v18M19 21V11l-6-4M9 9v.01M9 12v.01M9 15v.01M9 18v.01",
    tint: "bg-emerald-100 text-emerald-700",
    featured: true,
  },
  {
    title: "Business & MSME Loans",
    description:
      "Working capital, machinery finance, overdraft limits, and expansion funding matched to your turnover across Government Banks, Private Banks, and NBFCs.",
    href: "/contact",
    icon: "M9 19v-6a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2a2 2 0 002-2zm0 0V9a2 2 0 012-2h2a2 2 0 012 2v10m-6 0a2 2 0 002 2h2a2 2 0 002-2m0 0V5a2 2 0 012-2h2a2 2 0 012 2v14a2 2 0 01-2 2h-2a2 2 0 01-2-2z",
    tint: "bg-indigo-100 text-indigo-700",
    featured: false,
  },
  {
    title: "Home Loans & Balance Transfer",
    description:
      "Home purchase, self-construction, plot + construction, top-up, and balance transfer solutions with competitive rates and clear documentation support.",
    href: "/contact",
    icon: "M3 12l2-2m0 0l7-7 7 7M5 10v10a1 1 0 001 1h3m10-11l2 2m-2-2v10a1 1 0 01-1 1h-3m-6 0a1 1 0 001-1v-4a1 1 0 011-1h2a1 1 0 011 1v4a1 1 0 001 1m-6 0h6",
    tint: "bg-blue-100 text-primary",
    featured: false,
  },
  {
    title: "Loan Against Property (LAP)",
    description:
      "Unlock high-value capital against residential, commercial, or industrial properties with flexible tenures and corporate lender comparisons.",
    href: "/contact",
    icon: "M12 8c-1.657 0-3 .895-3 2s1.343 2 3 2 3 .895 3 2-1.343 2-3 2m0-8c1.11 0 2.08.402 2.599 1M12 8V7m0 1v8m0 0v1m0-1c-1.11 0-2.08-.402-2.599-1M21 12a9 9 0 11-18 0 9 9 0 0118 0z",
    tint: "bg-purple-100 text-purple-700",
    featured: false,
  },
  {
    title: "Personal & Professional Loans",
    description:
      "Quick unsecured finance for salaried employees, doctors, CAs, and self-employed professionals with streamlined digital coordination.",
    href: "/contact",
    icon: "M17 20h5v-2a3 3 0 00-5.356-1.857M17 20H7m10 0v-2c0-.656-.126-1.283-.356-1.857M7 20H2v-2a3 3 0 015.356-1.857M7 20v-2c0-.656.126-1.283.356-1.857m0 0a5.002 5.002 0 019.288 0M15 7a3 3 0 11-6 0 3 3 0 016 0z",
    tint: "bg-sky-100 text-sky-700",
    featured: false,
  },
];

const lenderCategories = [
  {
    title: "Government / PSU Banks",
    description:
      "Corporate-level coordination with India's premier public sector banks for low-interest home loans, MSME finance, and large project funding.",
  },
  {
    title: "Leading Private Sector Banks",
    description:
      "Fast-track digital logins, higher eligibility structures, and priority corporate underwriting for retail, builder, and commercial cases.",
  },
  {
    title: "Top NBFCs & Housing Finance",
    description:
      "Flexible credit policies, surrogate income programs, LAP, and high-ticket structured funding when standard banking norms need agility.",
  },
];

const dsaHighlights = [
  "Connect directly with Government Banks, Private Banks & NBFCs under one corporate DSA umbrella.",
  "Structured, transparent, and timely loan payout system designed for serious income growth.",
  "Fast & smart digital ecosystem connecting DSAs and Bankers across India through one platform.",
  "Dedicated case support for retail loans, builder desks, and ₹5 Cr – ₹500 Cr corporate project files.",
];

const builderHighlights = [
  "Fast & secure home loan processing for every buyer in your residential or commercial project.",
  "Dedicated builder partnership model that unlocks a strong, recurring income stream for both established and new builders.",
  "Multi-bank project approvals & buyer matching so deals close faster with zero unnecessary delays.",
  "New builders receive hands-on banking desk support to scale bookings and multiply revenue right from their first project.",
];

const steps = [
  {
    title: "Share Your Requirement or Partner Profile",
    description:
      "Tell us your loan requirement (retail, builder, or ₹5 Cr – ₹500 Cr project finance) or register as a DSA / Builder partner.",
  },
  {
    title: "Corporate Multi-Bank Matching",
    description:
      "Our specialists match your profile across Government Banks, Private Banks, and NBFCs for the strongest sanction terms and fastest TAT.",
  },
  {
    title: "Fast Sanction, Disbursal & Payout",
    description:
      "End-to-end documentation, banker coordination, smooth disbursement, and transparent payout tracking through our unified CRM & app.",
  },
];

const faqs = [
  {
    question: "What is Dhankund Global Private Limited?",
    answer:
      "Dhankund Global Private Limited (along with its group division Dhankund Loan Service) is an all-India corporate DSA firm connecting DSAs, bankers, builders, and borrowers with Government Banks, Private Banks, and NBFCs for healthy loan services and structured loan payouts.",
  },
  {
    question: "Does Dhankund handle large business and project loans?",
    answer:
      "Yes. Dhankund Global Private Limited actively works across India on large business and project loans ranging from ₹5 Crore to ₹500 Crore, delivering tailored funding solutions in minimal time.",
  },
  {
    question: "Why should a DSA join Dhankund Global Private Limited?",
    answer:
      "Anyone aiming to build strong income in the loan DSA network benefits from our corporate-level tie-ups with Government Banks, Private Banks, and NBFCs, fast banker connectivity, transparent payout tracking, and the dedicated Dhankund Banker mobile app.",
  },
  {
    question: "How does Dhankund help builders and new builders grow their income?",
    answer:
      "Dhankund Global Private Limited handles buyer loans and builder finance quickly and securely, helping established and new builders close property sales faster while earning strong, reliable income from every financed unit.",
  },
  {
    question: "Which locations across India does Dhankund serve?",
    answer:
      "Headquartered in Indore, Madhya Pradesh, Dhankund Global Private Limited operates a fast-growing pan-India network connecting DSAs, bankers, builders, and loan applicants nationwide.",
  },
];

const faqJsonLd = {
  "@context": "https://schema.org",
  "@type": "FAQPage",
  mainEntity: faqs.map((faq) => ({
    "@type": "Question",
    name: faq.question,
    acceptedAnswer: { "@type": "Answer", text: faq.answer },
  })),
};

export default function Home() {
  return (
    <div className="flex flex-col">
      {/* Hero Section */}
      <section className="w-full relative overflow-hidden bg-gradient-to-b from-slate-900 via-slate-900 to-primary text-white py-20 lg:py-28">
        <div
          className="absolute top-[-15%] left-[-10%] w-[45%] h-[45%] bg-blue-500/20 blur-[130px] rounded-full"
          aria-hidden="true"
        ></div>
        <div
          className="absolute bottom-[-15%] right-[-10%] w-[45%] h-[45%] bg-amber-400/15 blur-[130px] rounded-full"
          aria-hidden="true"
        ></div>

        <div className="container mx-auto px-6 text-center relative z-10 animate-fade-up">
          <div className="flex justify-center mb-6">
            <Image
              src="/images/dhankund-logo.png"
              alt="Dhankund Global Private Limited official emblem"
              width={96}
              height={96}
              className="w-20 h-20 sm:w-24 sm:h-24 rounded-full shadow-2xl ring-2 ring-amber-300/40 bg-white/5"
              priority
              unoptimized
            />
          </div>
          <p className="inline-flex items-center gap-2 rounded-full border border-blue-300/30 bg-white/10 backdrop-blur-sm px-4 py-1.5 text-xs font-semibold uppercase tracking-widest text-blue-100 mb-5">
            <span className="h-2 w-2 rounded-full bg-amber-400" aria-hidden="true"></span>
            All-India Corporate DSA Firm &bull; {GROUP_COMPANY_NAME}
          </p>
          <h1 className="text-3xl sm:text-5xl lg:text-6xl font-extrabold tracking-tight mb-6 max-w-5xl mx-auto leading-tight">
            {COMPANY_NAME}
            <span className="block mt-2 text-transparent bg-clip-text bg-gradient-to-r from-amber-300 via-blue-200 to-emerald-300 text-2xl sm:text-4xl lg:text-5xl">
              Connecting India&apos;s DSAs, Bankers, Builders &amp; Borrowers
            </span>
          </h1>
          <p className="text-base sm:text-lg lg:text-xl text-slate-200 max-w-4xl mx-auto mb-10 leading-relaxed">
            Connected at the corporate level with{" "}
            <strong className="text-white">
              Government Banks, Private Banks, and leading NBFCs
            </strong>{" "}
            across India. From everyday retail &amp; builder home loans to{" "}
            <strong className="text-amber-300">
              ₹5 Crore – ₹500 Crore Business Project Loans
            </strong>
            , we power fast sanctions, healthy loan services, and high-growth DSA &amp; Builder
            payouts nationwide.
          </p>
          <div className="flex flex-col sm:flex-row items-center justify-center gap-4">
            <Link
              href="/contact"
              className="bg-amber-400 text-slate-950 hover:bg-amber-300 font-bold px-8 py-4 rounded-xl shadow-lg transition-all w-full sm:w-auto"
            >
              Apply for Loan / Project Finance
            </Link>
            <Link
              href="/about"
              className="bg-white/10 hover:bg-white/20 border border-white/30 text-white font-semibold px-8 py-4 rounded-xl transition-all w-full sm:w-auto"
            >
              About {COMPANY_NAME}
            </Link>
            <a
              href="https://play.google.com/store/apps/details?id=com.dhankund.banker"
              target="_blank"
              rel="noopener noreferrer"
              className="bg-emerald-500 hover:bg-emerald-400 text-slate-950 font-bold px-8 py-4 rounded-xl transition-all w-full sm:w-auto"
            >
              Join DSA &amp; Banker App
            </a>
          </div>

          {/* Corporate Scale Pillars */}
          <div className="mt-14 grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-5 text-left">
            {corporatePillars.map((pillar) => (
              <div
                key={pillar.title}
                className="rounded-2xl bg-white/10 backdrop-blur-md border border-white/15 p-5 hover:bg-white/15 transition-colors"
              >
                <span className="inline-block text-[11px] font-bold tracking-wider text-amber-300 uppercase mb-2">
                  {pillar.badge}
                </span>
                <h2 className="text-lg font-bold text-white mb-1.5">{pillar.title}</h2>
                <p className="text-xs sm:text-sm text-slate-200 leading-relaxed">
                  {pillar.detail}
                </p>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* Corporate Banking Ecosystem Section */}
      <section className="w-full py-18 bg-white border-b border-slate-100">
        <div className="container mx-auto px-6 py-16">
          <div className="text-center max-w-3xl mx-auto mb-12">
            <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3">
              Corporate-Level Banking Infrastructure
            </p>
            <h2 className="text-3xl lg:text-4xl font-bold text-slate-900 mb-4">
              Unifying the Entire Lending Sector — Fast &amp; Smart
            </h2>
            <p className="text-slate-600 leading-relaxed">
              Dhankund Global Private Limited is expanding rapidly across India by digitally and
              operationally connecting Government Banks, Private Banks, NBFCs, Bankers, Builders,
              and DSAs on a single trusted corporate platform.
            </p>
          </div>
          <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
            {lenderCategories.map((item) => (
              <div
                key={item.title}
                className="rounded-2xl border border-slate-200 bg-slate-50 p-7 hover:shadow-lg transition-shadow"
              >
                <div className="w-11 h-11 rounded-xl bg-primary/10 text-primary flex items-center justify-center mb-4 font-extrabold text-lg">
                  &#9733;
                </div>
                <h3 className="text-xl font-bold text-slate-900 mb-2">{item.title}</h3>
                <p className="text-sm text-slate-600 leading-relaxed">{item.description}</p>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* Services Section */}
      <section id="services" className="w-full py-20 bg-slate-50">
        <div className="container mx-auto px-6">
          <div className="text-center mb-14">
            <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3">
              Comprehensive Financial Solutions
            </p>
            <h2 className="text-3xl lg:text-4xl font-bold text-slate-900 mb-4">
              From Retail Loans to ₹500 Crore Corporate Project Finance
            </h2>
            <p className="text-slate-600 max-w-3xl mx-auto">
              Whether you need a home loan, MSME working capital, builder finance, or a large-scale
              business project loan from ₹5 Crore to ₹500 Crore, Dhankund Global Private Limited
              delivers the right lender match in minimal turnaround time.
            </p>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
            {services.map((service) => (
              <div
                key={service.title}
                className={`group rounded-2xl p-7 hover:shadow-xl hover:-translate-y-1 transition-all duration-300 flex flex-col border ${
                  service.featured
                    ? "bg-white border-primary/25 shadow-md"
                    : "bg-white border-slate-200 shadow-sm"
                }`}
              >
                <div
                  className={`w-12 h-12 ${service.tint} rounded-xl flex items-center justify-center mb-5`}
                  aria-hidden="true"
                >
                  <svg className="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                    <path
                      strokeLinecap="round"
                      strokeLinejoin="round"
                      strokeWidth={2}
                      d={service.icon}
                    />
                  </svg>
                </div>
                <h3 className="text-lg font-bold text-slate-900 mb-2">{service.title}</h3>
                <p className="text-slate-600 text-sm leading-relaxed flex-1">
                  {service.description}
                </p>
                <Link
                  href={service.href}
                  className="mt-5 inline-flex items-center gap-1 text-sm font-semibold text-primary hover:text-accent"
                >
                  Enquire now
                  <span aria-hidden="true">&rarr;</span>
                </Link>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* Builder Loan Growth Section */}
      <section className="w-full py-20 bg-white">
        <div className="container mx-auto px-6">
          <div className="grid grid-cols-1 lg:grid-cols-2 gap-12 items-center">
            <div>
              <p className="text-sm font-semibold uppercase tracking-wider text-emerald-700 mb-3">
                Fast &amp; Secure Builder Loan Desk
              </p>
              <h2 className="text-3xl lg:text-4xl font-bold text-slate-900 mb-5">
                Empowering Builders &amp; New Builders to Multiply Their Income
              </h2>
              <p className="text-slate-600 leading-relaxed mb-6">
                Today, Dhankund Global Private Limited executes builder and buyer home loans in a
                fast, secure, and corporate-managed workflow — enabling builders to earn strong
                additional income alongside faster inventory liquidation. If you are a{" "}
                <strong className="text-slate-900">new builder</strong>, starting your journey with
                Dhankund gives you immediate multi-bank firepower to scale your earnings several
                times over.
              </p>
              <ul className="space-y-3 mb-8">
                {builderHighlights.map((item) => (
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
              <Link href="/contact" className="btn-primary">
                Partner as a Builder Today
              </Link>
            </div>

            <div className="rounded-3xl bg-gradient-to-br from-slate-900 to-primary text-white p-8 md:p-10 shadow-xl">
              <p className="text-xs font-bold uppercase tracking-widest text-amber-300 mb-3">
                All-India DSA Growth Engine
              </p>
              <h3 className="text-2xl lg:text-3xl font-bold mb-4">
                Build High, Sustainable Income in the Loan DSA Sector
              </h3>
              <p className="text-blue-100 text-sm sm:text-base leading-relaxed mb-6">
                Anyone looking to build strong income in the loan DSA network today should partner
                with Dhankund Global Private Limited. We combine corporate-level bank tie-ups,
                direct banker connections, and transparent payout systems so your hard work turns
                into consistent earnings.
              </p>
              <ul className="space-y-3 mb-8">
                {dsaHighlights.map((item) => (
                  <li key={item} className="flex items-start gap-3 text-blue-50 text-sm">
                    <span
                      className="mt-0.5 flex h-5 w-5 flex-shrink-0 items-center justify-center rounded-full bg-amber-400 text-slate-950 text-xs font-bold"
                      aria-hidden="true"
                    >
                      &#10003;
                    </span>
                    {item}
                  </li>
                ))}
              </ul>
              <div className="flex flex-col sm:flex-row gap-3">
                <a
                  href="https://play.google.com/store/apps/details?id=com.dhankund.banker"
                  target="_blank"
                  rel="noopener noreferrer"
                  className="bg-white text-primary px-6 py-3 rounded-xl font-bold hover:bg-blue-50 transition-all text-center text-sm"
                >
                  Download Dhankund Banker App
                </a>
                <Link
                  href="/contact"
                  className="border border-white/40 text-white px-6 py-3 rounded-xl font-semibold hover:bg-white/10 transition-colors text-center text-sm"
                >
                  Register as Corporate DSA
                </Link>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* How it works */}
      <section className="w-full py-20 bg-slate-50">
        <div className="container mx-auto px-6">
          <div className="text-center mb-14">
            <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3">
              How Dhankund Works
            </p>
            <h2 className="text-3xl lg:text-4xl font-bold text-slate-900 mb-4">
              Fast, Transparent &amp; Corporate-Grade Execution
            </h2>
          </div>
          <ol className="grid grid-cols-1 md:grid-cols-3 gap-6">
            {steps.map((step, index) => (
              <li
                key={step.title}
                className="relative bg-white p-7 rounded-2xl border border-slate-200 shadow-sm"
              >
                <span className="inline-flex h-10 w-10 items-center justify-center rounded-full bg-primary text-white font-bold mb-4">
                  {index + 1}
                </span>
                <h3 className="text-lg font-bold text-slate-900 mb-2">{step.title}</h3>
                <p className="text-sm text-slate-600 leading-relaxed">{step.description}</p>
              </li>
            ))}
          </ol>
        </div>
      </section>

      {/* Pan-India Loan Service Locations */}
      <section className="w-full py-20 bg-white border-t border-slate-100">
        <div className="container mx-auto px-6">
          <div className="flex flex-col md:flex-row md:items-end justify-between gap-4 mb-10">
            <div className="max-w-3xl">
              <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-2">
                Pan-India Loan Network &bull; {TOTAL_STATES_COUNT} States &amp; UTs
              </p>
              <h2 className="text-3xl lg:text-4xl font-bold text-slate-900">
                Serving {TOTAL_CITIES_COUNT}+ Cities &amp; All 55 Districts of Madhya Pradesh
              </h2>
              <p className="text-slate-600 text-sm md:text-base mt-3">
                Select your city or state to explore local Home Loan, Business Loan, Loan Against Property (LAP), Personal Loan &amp; ₹5 Cr – ₹500 Cr Project Finance services.
              </p>
            </div>
            <Link
              href="/locations"
              className="btn-primary px-6 py-3 text-sm rounded-xl whitespace-nowrap self-start md:self-auto"
            >
              Explore All {TOTAL_CITIES_COUNT} Locations &rarr;
            </Link>
          </div>

          <div className="flex flex-wrap gap-2 mb-8">
            {LOCATION_STATES.map((st) => (
              <Link
                key={st.stateSlug}
                href={`/locations#${st.stateSlug}`}
                className="px-3.5 py-1.5 rounded-full text-xs font-semibold bg-slate-100 text-slate-700 hover:bg-primary hover:text-white transition-colors"
              >
                {st.state} ({st.cities.length})
              </Link>
            ))}
          </div>

          <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 gap-3">
            {FEATURED_CITY_SLUGS.map((slug) => {
              const city = getCityLocationBySlug(slug);
              if (!city) return null;
              return (
                <Link
                  key={city.slug}
                  href={`/locations/${city.slug}`}
                  className="rounded-xl border border-slate-200 bg-slate-50/70 px-4 py-3 hover:border-primary hover:bg-blue-50/60 transition-all"
                >
                  <div className="text-sm font-bold text-slate-900 truncate">
                    {city.name}
                  </div>
                  <div className="text-xs text-slate-500 truncate mt-0.5">
                    {city.state}
                  </div>
                </Link>
              );
            })}
          </div>
        </div>
      </section>

      {/* FAQ */}
      <section className="w-full py-20 bg-slate-50">
        <div className="container mx-auto px-6 max-w-3xl">
          <div className="text-center mb-12">
            <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3">
              FAQ
            </p>
            <h2 className="text-3xl lg:text-4xl font-bold text-slate-900 mb-4">
              Frequently Asked Questions
            </h2>
          </div>

          <div className="space-y-3">
            {faqs.map((faq) => (
              <details
                key={faq.question}
                className="group bg-slate-50 rounded-xl border border-slate-200 px-6 py-4 open:bg-white open:shadow-md transition-all"
              >
                <summary className="flex cursor-pointer list-none items-center justify-between gap-4 font-semibold text-slate-900 [&::-webkit-details-marker]:hidden">
                  {faq.question}
                  <span
                    className="text-accent text-xl leading-none transition-transform group-open:rotate-45"
                    aria-hidden="true"
                  >
                    +
                  </span>
                </summary>
                <p className="mt-3 text-sm leading-relaxed text-slate-600">{faq.answer}</p>
              </details>
            ))}
          </div>

          <p className="mt-10 text-center text-slate-600">
            Ready to discuss a retail loan, builder tie-up, or ₹5 Cr – ₹500 Cr project loan?{" "}
            <Link href="/contact" className="font-semibold text-primary hover:text-accent">
              Contact Dhankund Global Private Limited
            </Link>
            .
          </p>
        </div>
      </section>

      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: JSON.stringify(faqJsonLd).replace(/</g, "\\u003c"),
        }}
      />
    </div>
  );
}
