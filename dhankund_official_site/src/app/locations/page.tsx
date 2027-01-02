import Link from "next/link";
import LocationsDirectory from "@/components/LocationsDirectory";
import LocationLeadForm from "@/components/LocationLeadForm";
import {
  ALL_CITY_LOCATIONS,
  LOCATION_STATES,
  TOTAL_CITIES_COUNT,
  TOTAL_STATES_COUNT,
} from "@/lib/locations";
import { COMPANY_NAME, SITE_URL, pageMetadata } from "@/lib/seo";

export const metadata = pageMetadata({
  title: `Loan Service Locations Across India (${TOTAL_STATES_COUNT} States & ${TOTAL_CITIES_COUNT}+ Cities) | ${COMPANY_NAME}`,
  description: `Check all ${TOTAL_CITIES_COUNT}+ cities and districts across ${TOTAL_STATES_COUNT} Indian states (including all 55 districts of Madhya Pradesh, Rajasthan, UP, Maharashtra, Gujarat, Delhi NCR, South & North India) where ${COMPANY_NAME} provides Home Loans, Business Loans, LAP, Personal Loans & Project Finance.`,
  path: "/locations",
  keywords: [
    "Dhankund loan locations India",
    "loan services Madhya Pradesh all 55 districts",
    "home loan business loan Indore Bhopal Jaipur Mumbai Delhi",
    "pan India corporate DSA network locations",
    "loan against property India cities",
    "project loan 5 crore to 500 crore India",
  ],
});

const breadcrumbJsonLd = {
  "@context": "https://schema.org",
  "@type": "BreadcrumbList",
  itemListElement: [
    {
      "@type": "ListItem",
      position: 1,
      name: "Home",
      item: `${SITE_URL}/`,
    },
    {
      "@type": "ListItem",
      position: 2,
      name: "Loan Service Locations",
      item: `${SITE_URL}/locations`,
    },
  ],
};

const serviceAreaJsonLd = {
  "@context": "https://schema.org",
  "@type": "FinancialService",
  name: `${COMPANY_NAME} — Pan-India Loan Service Network`,
  url: `${SITE_URL}/locations`,
  telephone: "+91-96690-84666",
  email: "info@dhankund.com",
  areaServed: LOCATION_STATES.map((st) => ({
    "@type": "State",
    name: st.state,
    containedInPlace: { "@type": "Country", name: "India" },
  })),
};

const itemListJsonLd = {
  "@context": "https://schema.org",
  "@type": "ItemList",
  name: "Cities and Districts Served by Dhankund Global Private Limited",
  numberOfItems: ALL_CITY_LOCATIONS.length,
  itemListElement: ALL_CITY_LOCATIONS.slice(0, 60).map((city, idx) => ({
    "@type": "ListItem",
    position: idx + 1,
    name: `Loan Services in ${city.name}, ${city.state}`,
    url: `${SITE_URL}/locations/${city.slug}`,
  })),
};

export default function LocationsPage() {
  return (
    <div className="bg-slate-50 min-h-screen">
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: JSON.stringify([
            breadcrumbJsonLd,
            serviceAreaJsonLd,
            itemListJsonLd,
          ]).replace(/</g, "\\u003c"),
        }}
      />

      {/* Hero Section */}
      <section className="bg-gradient-to-br from-slate-900 via-blue-950 to-primary text-white py-14 md:py-20">
        <div className="container mx-auto px-6">
          <div className="max-w-4xl">
            <div className="inline-flex items-center gap-2 bg-white/10 border border-white/20 text-blue-100 text-xs font-bold uppercase tracking-wider px-3.5 py-1.5 rounded-full mb-4">
              Pan-India Loan Coverage &bull; {TOTAL_STATES_COUNT} States &amp; UTs
              &bull; {TOTAL_CITIES_COUNT} Cities &amp; Districts
            </div>
            <h1 className="text-3xl md:text-5xl font-extrabold leading-tight">
              Pan-India Loan Service Locations
            </h1>
            <p className="text-blue-100 text-base md:text-lg mt-4 leading-relaxed max-w-3xl">
              {COMPANY_NAME} (Dhankund Loan Service) delivers fast, multi-bank
              Home Loans, Business &amp; MSME Loans, Loan Against Property
              (LAP), Personal Loans, Builder Finance, and ₹5 Crore – ₹500 Crore
              Project Loans across all 55 districts of Madhya Pradesh and major
              commercial hubs across {TOTAL_STATES_COUNT} Indian states.
            </p>
            <div className="mt-7 flex flex-wrap gap-3">
              <a
                href="#apply-location-loan"
                className="px-6 py-3 rounded-xl bg-amber-400 hover:bg-amber-300 text-slate-950 font-bold text-sm transition-colors"
              >
                Apply for a Loan in Your City
              </a>
              <Link
                href="/partner"
                className="px-6 py-3 rounded-xl bg-white/10 hover:bg-white/20 border border-white/25 text-white font-semibold text-sm transition-colors"
              >
                Join as City DSA / Partner
              </Link>
            </div>
          </div>
        </div>
      </section>

      {/* Main Directory */}
      <section className="container mx-auto px-6 py-12">
        <LocationsDirectory />
      </section>

      {/* Direct Lead Capture Section */}
      <section
        id="apply-location-loan"
        className="container mx-auto px-6 pb-16"
      >
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-8 items-start">
          <div className="lg:col-span-5 space-y-5">
            <h2 className="text-2xl md:text-3xl font-extrabold text-slate-900">
              Need a Loan in Your City or District?
            </h2>
            <p className="text-slate-600 text-sm md:text-base leading-relaxed">
              Whether you are in Indore, Bhopal, Jaipur, Lucknow, Mumbai, Delhi
              NCR, Bengaluru, Chennai, Kolkata, or any of the 55 districts of
              Madhya Pradesh, our corporate banking desk connects your file
              directly with Government Banks, Private Banks, and leading NBFCs.
            </p>
            <div className="bg-white rounded-2xl border border-slate-200 p-5 space-y-3 text-sm text-slate-700">
              <div className="font-bold text-slate-900">
                Why Borrowers &amp; DSAs Choose Dhankund Nationwide:
              </div>
              <ul className="space-y-2 list-disc list-inside text-slate-600">
                <li>
                  Direct corporate tie-ups with PSU Banks, Private Banks &amp;
                  NBFCs
                </li>
                <li>
                  Dedicated retail desk (PL, BL, HL, LAP) &amp; ₹5 Cr – ₹500 Cr
                  Project Finance desk
                </li>
                <li>
                  Fast digital documentation &amp; transparent status tracking
                </li>
                <li>
                  Direct helpline:{" "}
                  <a
                    href="tel:+919669084666"
                    className="text-primary font-semibold hover:underline"
                  >
                    +91 96690 84666
                  </a>{" "}
                  /{" "}
                  <a
                    href="tel:+916268147177"
                    className="text-primary font-semibold hover:underline"
                  >
                    +91 62681 47177
                  </a>
                </li>
              </ul>
            </div>
          </div>

          <div className="lg:col-span-7">
            <LocationLeadForm />
          </div>
        </div>
      </section>
    </div>
  );
}
