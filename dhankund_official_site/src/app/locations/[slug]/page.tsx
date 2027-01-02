import Link from "next/link";
import { notFound } from "next/navigation";
import type { Metadata } from "next";
import LocationLeadForm from "@/components/LocationLeadForm";
import {
  ALL_CITY_LOCATIONS,
  LOAN_PRODUCTS_OFFERED,
  getCityLocationBySlug,
  getStateLocations,
} from "@/lib/locations";
import { COMPANY_NAME, SITE_URL, pageMetadata } from "@/lib/seo";

type PageProps = {
  params: Promise<{ slug: string }>;
};

export function generateStaticParams() {
  return ALL_CITY_LOCATIONS.map((city) => ({ slug: city.slug }));
}

export async function generateMetadata({
  params,
}: PageProps): Promise<Metadata> {
  const { slug } = await params;
  const city = getCityLocationBySlug(slug);
  if (!city) {
    return pageMetadata({
      title: `Location Not Found | ${COMPANY_NAME}`,
      description: `Explore all loan service locations across India with ${COMPANY_NAME}.`,
      path: "/locations",
    });
  }

  const aliasKeywords = city.aliases.flatMap((alias) => [
    `loan in ${alias}`,
    `home loan ${alias}`,
    `business loan ${alias}`,
  ]);

  return pageMetadata({
    title: `Home Loan, Business Loan, LAP & Personal Loan in ${city.name}, ${city.state} | ${COMPANY_NAME}`,
    description: `Apply for Home Loan, Business Loan, Loan Against Property (LAP), Personal Loan, Builder Loan & ₹5 Cr–₹500 Cr Project Finance in ${city.name}, ${city.state} through ${COMPANY_NAME} — connected with Government Banks, Private Banks & NBFCs.`,
    path: `/locations/${city.slug}`,
    keywords: [
      `loan in ${city.name}`,
      `home loan in ${city.name}`,
      `business loan in ${city.name}`,
      `personal loan in ${city.name}`,
      `loan against property in ${city.name}`,
      `DSA in ${city.name}`,
      `loan consultant ${city.name} ${city.state}`,
      `project loan ${city.name}`,
      ...aliasKeywords,
    ],
  });
}

export default async function CityLocationPage({ params }: PageProps) {
  const { slug } = await params;
  const city = getCityLocationBySlug(slug);
  if (!city) {
    notFound();
  }

  const stateGroup = getStateLocations(city.stateSlug);
  const siblingCities = (stateGroup?.cities ?? []).filter(
    (c) => c.slug !== city.slug
  );

  const faqs = [
    {
      question: `Which loans are available in ${city.name}, ${city.state} through Dhankund?`,
      answer: `In ${city.name}, ${city.state}, Dhankund Global Private Limited arranges Home Loans, Balance Transfers, Business & MSME Loans, Loan Against Property (LAP), Personal Loans, Builder Loans, and large ₹5 Crore to ₹500 Crore Project Loans across Government Banks, Private Banks, and NBFCs.`,
    },
    {
      question: `How fast can I get loan sanction in ${city.name}?`,
      answer: `Once you submit your enquiry for ${city.name}, our corporate banking team evaluates your eligibility and CIBIL profile to match you with the best bank or NBFC policy, minimizing turnaround time from login to sanction.`,
    },
    {
      question: `Can DSAs, Connectors, or Builders in ${city.name} partner with Dhankund?`,
      answer: `Yes! Local DSAs, Connectors, Bankers, and Builders in ${city.name} (${city.state}) can register on our Partner Portal or Dhankund Banker mobile app to login files across multiple lenders and earn structured corporate payouts.`,
    },
  ];

  const jsonLd = [
    {
      "@context": "https://schema.org",
      "@type": "BreadcrumbList",
      itemListElement: [
        { "@type": "ListItem", position: 1, name: "Home", item: `${SITE_URL}/` },
        {
          "@type": "ListItem",
          position: 2,
          name: "Locations",
          item: `${SITE_URL}/locations`,
        },
        {
          "@type": "ListItem",
          position: 3,
          name: `${city.name}, ${city.state}`,
          item: `${SITE_URL}/locations/${city.slug}`,
        },
      ],
    },
    {
      "@context": "https://schema.org",
      "@type": "FinancialService",
      name: `${COMPANY_NAME} — Loan Services in ${city.name}`,
      description: `Home Loan, Business Loan, LAP, Personal Loan & Project Finance in ${city.name}, ${city.state}.`,
      url: `${SITE_URL}/locations/${city.slug}`,
      telephone: "+91-96690-84666",
      email: "info@dhankund.com",
      areaServed: {
        "@type": "City",
        name: city.name,
        containedInPlace: {
          "@type": "State",
          name: city.state,
          containedInPlace: { "@type": "Country", name: "India" },
        },
      },
    },
    {
      "@context": "https://schema.org",
      "@type": "FAQPage",
      mainEntity: faqs.map((f) => ({
        "@type": "Question",
        name: f.question,
        acceptedAnswer: { "@type": "Answer", text: f.answer },
      })),
    },
  ];

  return (
    <div className="bg-slate-50 min-h-screen">
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: JSON.stringify(jsonLd).replace(/</g, "\\u003c"),
        }}
      />

      {/* Breadcrumb + City Hero */}
      <section className="bg-gradient-to-br from-slate-900 via-blue-950 to-primary text-white py-12 md:py-16">
        <div className="container mx-auto px-6">
          <nav
            aria-label="Breadcrumb"
            className="text-xs text-blue-200 flex flex-wrap items-center gap-2 mb-5"
          >
            <Link href="/" className="hover:text-white">
              Home
            </Link>
            <span>/</span>
            <Link href="/locations" className="hover:text-white">
              Locations
            </Link>
            <span>/</span>
            <Link
              href={`/locations#${city.stateSlug}`}
              className="hover:text-white"
            >
              {city.state}
            </Link>
            <span>/</span>
            <span className="text-white font-semibold">{city.name}</span>
          </nav>

          <div className="grid grid-cols-1 lg:grid-cols-12 gap-8 items-center">
            <div className="lg:col-span-7 space-y-4">
              <div className="inline-flex items-center gap-2 bg-white/10 border border-white/20 text-amber-300 text-xs font-bold uppercase tracking-wider px-3.5 py-1.5 rounded-full">
                {city.state} &bull; {city.region}
                {city.isHQ ? " • Corporate Headquarters" : " • Active Loan Desk"}
              </div>
              <h1 className="text-3xl md:text-5xl font-extrabold leading-tight">
                Loan Services in {city.name}, {city.state}
              </h1>
              <p className="text-blue-100 text-base md:text-lg leading-relaxed">
                Get fast, transparent{" "}
                <strong>
                  Home Loans, Business &amp; MSME Loans, Loan Against Property
                  (LAP), Personal Loans, Builder Loans &amp; ₹5 Cr – ₹500 Cr
                  Project Finance
                </strong>{" "}
                in {city.name} with {COMPANY_NAME} — connected directly with
                Government Banks, Private Banks, and top NBFCs.
              </p>
              <div className="flex flex-wrap gap-3 pt-2">
                <a
                  href="tel:+919669084666"
                  className="px-5 py-2.5 rounded-xl bg-amber-400 hover:bg-amber-300 text-slate-950 font-bold text-sm transition-colors"
                >
                  Call Loan Desk: +91 96690 84666
                </a>
                <Link
                  href="/partner"
                  className="px-5 py-2.5 rounded-xl bg-white/10 hover:bg-white/20 border border-white/25 text-white font-semibold text-sm transition-colors"
                >
                  Partner / DSA in {city.name}
                </Link>
              </div>
            </div>

            <div className="lg:col-span-5">
              <LocationLeadForm
                defaultCity={city.name}
                defaultState={city.state}
                heading={`Apply for a Loan in ${city.name}`}
                subheading={`Direct corporate bank & NBFC matching for ${city.name}, ${city.state}.`}
              />
            </div>
          </div>
        </div>
      </section>

      {/* Loan Products Grid */}
      <section className="container mx-auto px-6 py-14">
        <div className="max-w-3xl mb-8">
          <h2 className="text-2xl md:text-3xl font-extrabold text-slate-900">
            Loans We Arrange in {city.name} ({city.state})
          </h2>
          <p className="text-slate-600 text-sm md:text-base mt-2">
            Whether you are a salaried professional, business owner, property
            buyer, builder, or DSA partner in {city.name}, we match your profile
            with the most suitable lender policy.
          </p>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
          {LOAN_PRODUCTS_OFFERED.map((prod) => (
            <div
              key={prod.name}
              className="bg-white rounded-2xl border border-slate-200 p-6 shadow-sm hover:shadow-md transition-shadow"
            >
              <span className="inline-block text-xs font-bold text-primary bg-blue-50 border border-blue-100 px-2.5 py-1 rounded-full mb-3">
                {prod.rateHint}
              </span>
              <h3 className="text-lg font-bold text-slate-900">
                {prod.name} in {city.name}
              </h3>
              <p className="text-sm text-slate-600 mt-2 leading-relaxed">
                {prod.summary}
              </p>
            </div>
          ))}
        </div>
      </section>

      {/* City FAQs */}
      <section className="bg-white border-y border-slate-200 py-14">
        <div className="container mx-auto px-6 max-w-4xl">
          <h2 className="text-2xl md:text-3xl font-extrabold text-slate-900 mb-6">
            Frequently Asked Questions — Loans in {city.name}
          </h2>
          <div className="space-y-4">
            {faqs.map((faq) => (
              <div
                key={faq.question}
                className="rounded-xl border border-slate-200 bg-slate-50/70 p-5"
              >
                <h3 className="font-bold text-slate-900 text-base">
                  {faq.question}
                </h3>
                <p className="text-slate-600 text-sm mt-2 leading-relaxed">
                  {faq.answer}
                </p>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* Nearby / Same-State Locations for Strong Internal SEO Linking */}
      {siblingCities.length > 0 && (
        <section className="container mx-auto px-6 py-14">
          <div className="flex flex-wrap items-center justify-between gap-3 mb-6">
            <h2 className="text-xl md:text-2xl font-extrabold text-slate-900">
              Other Loan Service Locations in {city.state}
            </h2>
            <Link
              href="/locations"
              className="text-sm font-semibold text-primary hover:underline"
            >
              View All Pan-India Locations &rarr;
            </Link>
          </div>
          <div className="flex flex-wrap gap-2.5">
            {siblingCities.map((sib) => (
              <Link
                key={sib.slug}
                href={`/locations/${sib.slug}`}
                className="px-3.5 py-2 rounded-xl bg-white border border-slate-200 text-sm font-medium text-slate-700 hover:border-primary hover:text-primary transition-colors"
              >
                Loan in {sib.name}
              </Link>
            ))}
          </div>
        </section>
      )}
    </div>
  );
}
