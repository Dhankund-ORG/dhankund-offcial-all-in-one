import Link from "next/link";
import { DEFAULT_DESCRIPTION, DEFAULT_TITLE, pageMetadata } from "@/lib/seo";

export const metadata = pageMetadata({
  title: DEFAULT_TITLE,
  description: DEFAULT_DESCRIPTION,
  path: "/",
  keywords: [
    "Dhankund Global",
    "personal loan Indore",
    "home loan India",
    "business loan Indore",
    "loan against property",
    "DSA partner network India",
    "loan consultant Indore",
  ],
});

const services = [
  {
    title: "Personal Loans",
    description:
      "Quick finance for medical, travel, education or any planned expense, matched to your income and repayment comfort.",
    href: "/contact",
    icon: "M12 8c-1.657 0-3 .895-3 2s1.343 2 3 2 3 .895 3 2-1.343 2-3 2m0-8c1.11 0 2.08.402 2.599 1M12 8V7m0 1v8m0 0v1m0-1c-1.11 0-2.08-.402-2.599-1M21 12a9 9 0 11-18 0 9 9 0 0118 0z",
    tint: "bg-blue-100 text-primary",
  },
  {
    title: "Home Loans",
    description:
      "Home purchase, construction, balance transfer and top-up support with competitive rates from partner banks and NBFCs.",
    href: "/contact",
    icon: "M3 12l2-2m0 0l7-7 7 7M5 10v10a1 1 0 001 1h3m10-11l2 2m-2-2v10a1 1 0 01-1 1h-3m-6 0a1 1 0 001-1v-4a1 1 0 011-1h2a1 1 0 011 1v4a1 1 0 001 1m-6 0h6",
    tint: "bg-emerald-100 text-emerald-700",
  },
  {
    title: "Business Loans",
    description:
      "Working-capital and expansion funding for proprietors, MSMEs and growing businesses, with clear documentation guidance.",
    href: "/contact",
    icon: "M9 19v-6a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2a2 2 0 002-2zm0 0V9a2 2 0 012-2h2a2 2 0 012 2v10m-6 0a2 2 0 002 2h2a2 2 0 002-2m0 0V5a2 2 0 012-2h2a2 2 0 012 2v14a2 2 0 01-2 2h-2a2 2 0 01-2-2z",
    tint: "bg-indigo-100 text-indigo-700",
  },
  {
    title: "Loan Against Property",
    description:
      "Unlock the value of residential or commercial property without selling it, with flexible tenure options.",
    href: "/contact",
    icon: "M19 21V5a2 2 0 00-2-2H7a2 2 0 00-2 2v16m14 0h2m-2 0h-5m-9 0H3m2 0h5M9 7h1m-1 4h1m4-4h1m-1 4h1m-5 10v-5a1 1 0 011-1h2a1 1 0 011 1v5m-4 0h4",
    tint: "bg-purple-100 text-purple-700",
  },
];

const reasons = [
  {
    title: "Wide lender network",
    description:
      "Compare suitable offers from partner banks and NBFCs instead of visiting each one yourself.",
  },
  {
    title: "Transparent process",
    description:
      "Clear documentation, straightforward communication and guidance at every stage of the application.",
  },
  {
    title: "DSA-first platform",
    description:
      "A dedicated app for Direct Selling Agents to manage leads, payouts and client relationships.",
  },
  {
    title: "End-to-end support",
    description:
      "From the first eligibility check to final disbursal, one team stays with you.",
  },
];

const steps = [
  {
    title: "Share your requirement",
    description:
      "Tell us the loan type, amount and city. Our team understands your profile and priorities.",
  },
  {
    title: "Compare the right options",
    description:
      "We match your requirement with suitable lenders and explain the rates, tenure and documents.",
  },
  {
    title: "Disburse with confidence",
    description:
      "Complete the documentation and track the application through to disbursal.",
  },
];

const faqs = [
  {
    question: "What loan services does Dhankund provide?",
    answer:
      "Dhankund helps with personal, home, business and loan-against-property applications, and connects customers with partner banks and NBFCs across India.",
  },
  {
    question: "Which locations does Dhankund serve?",
    answer:
      "Our office is in Indore, Madhya Pradesh. Our partner network supports customers and DSA partners across India.",
  },
  {
    question: "How can I join the Dhankund DSA network?",
    answer:
      "Download the Dhankund Banker app from Google Play, register as a DSA partner, and our team will guide you through onboarding.",
  },
  {
    question: "How do I start a loan enquiry?",
    answer:
      "Use the contact form or call our team. Share your loan type, amount and city, and we will explain the next steps.",
  },
  {
    question: "Is my information safe?",
    answer:
      "We use your details only to respond to your enquiry and process the requested service. See our Privacy Policy for details.",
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
      <section className="w-full relative overflow-hidden bg-slate-50 py-20 lg:py-28">
        <div className="absolute top-[-10%] left-[-10%] w-[40%] h-[40%] bg-blue-400/20 blur-[120px] rounded-full" aria-hidden="true"></div>
        <div className="absolute bottom-[-10%] right-[-10%] w-[40%] h-[40%] bg-indigo-400/20 blur-[120px] rounded-full" aria-hidden="true"></div>

        <div className="container mx-auto px-6 text-center relative z-10 animate-fade-up">
          <p className="inline-flex items-center gap-2 rounded-full border border-blue-200 bg-white/80 px-4 py-1.5 text-xs font-semibold uppercase tracking-wider text-primary mb-6">
            <span className="h-2 w-2 rounded-full bg-accent" aria-hidden="true"></span>
            Loans &bull; DSA Network &bull; Business Consulting
          </p>
          <h1 className="text-4xl sm:text-5xl lg:text-7xl font-extrabold text-slate-900 tracking-tight mb-6">
            Empower Your{" "}
            <span className="text-transparent bg-clip-text bg-gradient-to-r from-primary to-accent">
              Financial Journey
            </span>
          </h1>
          <p className="text-lg lg:text-xl text-slate-600 max-w-3xl mx-auto mb-10">
            Dhankund Global Private Limited provides personal, home and business
            loan support, loan-against-property guidance, and a powerful platform
            for Direct Selling Agents (DSA) across India.
          </p>
          <div className="flex flex-col sm:flex-row items-center justify-center gap-4">
            <Link href="/contact" className="btn-primary w-full sm:w-auto">
              Talk to an expert
            </Link>
            <a href="#services" className="btn-outline w-full sm:w-auto">
              Explore services
            </a>
          </div>
          <ul className="mt-10 flex flex-wrap items-center justify-center gap-x-6 gap-y-3 text-sm font-medium text-slate-500">
            <li>Indore-based team</li>
            <li aria-hidden="true">&bull;</li>
            <li>Pan-India partner network</li>
            <li aria-hidden="true">&bull;</li>
            <li>Transparent processing</li>
          </ul>
        </div>
      </section>

      {/* Services Section */}
      <section id="services" className="w-full py-20 bg-white">
        <div className="container mx-auto px-6">
          <div className="text-center mb-14">
            <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3">
              What we do
            </p>
            <h2 className="text-3xl lg:text-4xl font-bold text-slate-900 mb-4">
              Loan solutions built around your goals
            </h2>
            <p className="text-slate-600 max-w-2xl mx-auto">
              Whether you are buying a home, funding a business or managing a
              planned expense, we help you compare the right options and move
              forward with clarity.
            </p>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-6">
            {services.map((service) => (
              <div
                key={service.title}
                className="group glass-panel p-7 hover:shadow-xl hover:-translate-y-1 transition-all duration-300 flex flex-col"
              >
                <div
                  className={`w-12 h-12 ${service.tint} rounded-xl flex items-center justify-center mb-5`}
                  aria-hidden="true"
                >
                  <svg className="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                    <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d={service.icon} />
                  </svg>
                </div>
                <h3 className="text-lg font-bold text-slate-900 mb-2">
                  {service.title}
                </h3>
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

      {/* Why Dhankund */}
      <section className="w-full py-20 bg-slate-50">
        <div className="container mx-auto px-6">
          <div className="grid grid-cols-1 lg:grid-cols-2 gap-12 items-start">
            <div>
              <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3">
                Why Dhankund
              </p>
              <h2 className="text-3xl lg:text-4xl font-bold text-slate-900 mb-4">
                A clearer way to approach finance
              </h2>
              <p className="text-slate-600 leading-relaxed mb-6">
                Loan applications can feel complicated. We simplify the process
                by combining a wide lender network with practical, one-to-one
                guidance from our Indore team.
              </p>
              <Link href="/about" className="btn-primary">
                Learn about us
              </Link>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-5">
              {reasons.map((reason) => (
                <div
                  key={reason.title}
                  className="bg-white p-6 rounded-2xl border border-slate-100 shadow-sm"
                >
                  <h3 className="text-base font-bold text-slate-900 mb-2">
                    {reason.title}
                  </h3>
                  <p className="text-sm text-slate-600 leading-relaxed">
                    {reason.description}
                  </p>
                </div>
              ))}
            </div>
          </div>
        </div>
      </section>

      {/* How it works */}
      <section className="w-full py-20 bg-white">
        <div className="container mx-auto px-6">
          <div className="text-center mb-14">
            <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3">
              How it works
            </p>
            <h2 className="text-3xl lg:text-4xl font-bold text-slate-900 mb-4">
              Three simple steps
            </h2>
          </div>
          <ol className="grid grid-cols-1 md:grid-cols-3 gap-6">
            {steps.map((step, index) => (
              <li
                key={step.title}
                className="relative bg-slate-50 p-7 rounded-2xl border border-slate-100"
              >
                <span className="inline-flex h-10 w-10 items-center justify-center rounded-full bg-primary text-white font-bold mb-4">
                  {index + 1}
                </span>
                <h3 className="text-lg font-bold text-slate-900 mb-2">
                  {step.title}
                </h3>
                <p className="text-sm text-slate-600 leading-relaxed">
                  {step.description}
                </p>
              </li>
            ))}
          </ol>
        </div>
      </section>

      {/* DSA / App CTA */}
      <section id="download" className="w-full py-20 bg-primary text-white">
        <div className="container mx-auto px-6">
          <div className="grid grid-cols-1 lg:grid-cols-2 gap-12 items-center">
            <div>
              <p className="text-sm font-semibold uppercase tracking-wider text-blue-200 mb-3">
                For DSA partners
              </p>
              <h2 className="text-3xl lg:text-4xl font-bold mb-6">
                Grow your business with the Dhankund Banker app
              </h2>
              <p className="text-lg text-blue-100 mb-8 max-w-2xl">
                Manage leads, track payouts and stay connected with your clients
                from one place. The app is built for Direct Selling Agents and
                financial partners.
              </p>
              <div className="flex flex-col sm:flex-row gap-4">
                <a
                  href="https://play.google.com/store/apps/details?id=com.dhankund.banker"
                  target="_blank"
                  rel="noopener noreferrer"
                  className="bg-white text-primary px-7 py-3.5 rounded-xl font-bold hover:bg-blue-50 transition-all shadow-lg inline-flex items-center justify-center gap-3"
                >
                  <svg className="w-5 h-5 flex-shrink-0" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true">
                    <path d="M3.609 1.814L13.792 12l-10.183 10.186c-.166-.112-.314-.265-.432-.452L.15 13.351C-.05 13.003-.05 10.997.15 10.65L3.177 2.266c.118-.187.266-.34.432-.452zM15.419 13.627l4.088 2.378c1.332.775 1.332 2.035 0 2.81l-2.022 1.177-7.986-7.985 5.92-5.92zM15.419 10.373L9.5 4.453l7.986-7.985 2.022 1.177c1.332.775 1.332 2.035 0 2.81l-4.088 2.378zM14.61 12l2.366-2.366L21.5 12l-4.524 2.366L14.61 12z" />
                  </svg>
                  Get it on Google Play
                </a>
                <Link
                  href="/contact"
                  className="border border-white/40 text-white px-7 py-3.5 rounded-xl font-semibold hover:bg-white/10 transition-colors inline-flex items-center justify-center"
                >
                  Join the DSA network
                </Link>
              </div>
            </div>

            <div className="bg-white/10 backdrop-blur-md border border-white/20 rounded-3xl p-8">
              <h3 className="text-xl font-bold mb-4">What you can do</h3>
              <ul className="space-y-3 text-blue-100">
                <li>Track every lead and application in one place.</li>
                <li>Follow payout status without chasing spreadsheets.</li>
                <li>Keep client documents and conversations organised.</li>
                <li>Access support from the Dhankund team when you need it.</li>
              </ul>
            </div>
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
              Questions, answered
            </h2>
          </div>

          <div className="space-y-3">
            {faqs.map((faq) => (
              <details
                key={faq.question}
                className="group bg-white rounded-xl border border-slate-200 px-6 py-4 open:shadow-md transition-shadow"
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
                <p className="mt-3 text-sm leading-relaxed text-slate-600">
                  {faq.answer}
                </p>
              </details>
            ))}
          </div>

          <p className="mt-10 text-center text-slate-600">
            Still have a question?{" "}
            <Link href="/contact" className="font-semibold text-primary hover:text-accent">
              Contact our team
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
