import Link from "next/link";
import ContactForm from "@/components/ContactForm";
import { pageMetadata } from "@/lib/seo";

export const metadata = pageMetadata({
  title: "Contact Dhankund | Loan & DSA Support in Indore",
  description:
    "Talk to Dhankund Global about personal, home or business loans, loan against property, or joining the DSA partner network. Call +91 96690 84666.",
  path: "/contact",
  keywords: [
    "contact Dhankund",
    "loan enquiry Indore",
    "DSA partner support",
    "Dhankund customer care",
    "loan consultant contact",
  ],
});

export default function Contact() {
  return (
    <div className="py-20 bg-slate-50">
      <div className="container mx-auto px-6 max-w-6xl">
        <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3 text-center">
          Contact
        </p>
        <h1 className="text-4xl lg:text-5xl font-bold text-slate-900 mb-12 text-center">
          Contact Us
        </h1>

        <div className="grid grid-cols-1 lg:grid-cols-2 gap-12">
          {/* Contact Information */}
          <div className="space-y-8">
            <div className="glass-panel p-8">
              <h2 className="text-2xl font-bold text-slate-900 mb-6">
                Get In Touch
              </h2>
              <p className="text-slate-600 mb-8">
                Have questions about our loan services or interested in joining
                our DSA network? We&apos;d love to hear from you.
              </p>

              <div className="space-y-6">
                <div className="flex items-start gap-4">
                  <div
                    className="w-12 h-12 bg-blue-100 text-primary rounded-full flex items-center justify-center flex-shrink-0"
                    aria-hidden="true"
                  >
                    <svg className="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                      <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M17.657 16.657L13.414 20.9a1.998 1.998 0 01-2.827 0l-4.244-4.243a8 8 0 1111.314 0z" />
                      <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M15 11a3 3 0 11-6 0 3 3 0 016 0z" />
                    </svg>
                  </div>
                  <div>
                    <h3 className="font-semibold text-slate-900 text-lg">
                      Office Address
                    </h3>
                    <p className="text-slate-600 leading-relaxed">
                      LG Floor, Glass Cabin No. 2, Orbit Mall, Vijaynagar, AB
                      Road, Indore - 452010, Madhya Pradesh, India
                    </p>
                  </div>
                </div>

                <div className="flex items-start gap-4">
                  <div
                    className="w-12 h-12 bg-emerald-100 text-emerald-600 rounded-full flex items-center justify-center flex-shrink-0"
                    aria-hidden="true"
                  >
                    <svg className="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                      <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M3 5a2 2 0 012-2h3.28a1 1 0 01.948.684l1.498 4.493a1 1 0 01-.502 1.21l-2.257 1.13a11.042 11.042 0 005.516 5.516l1.13-2.257a1 1 0 011.21-.502l4.493 1.498a1 1 0 01.684.949V19a2 2 0 01-2 2h-1C9.716 21 3 14.284 3 6V5z" />
                    </svg>
                  </div>
                  <div>
                    <h3 className="font-semibold text-slate-900 text-lg">
                      Phone Numbers
                    </h3>
                    <div className="flex flex-col space-y-1">
                      <a href="tel:+919669084666" className="text-primary hover:underline font-medium">
                        +91 96690 84666
                      </a>
                      <a href="tel:+916268147177" className="text-primary hover:underline font-medium">
                        +91 62681 47177
                      </a>
                    </div>
                  </div>
                </div>

                <div className="flex items-start gap-4">
                  <div
                    className="w-12 h-12 bg-indigo-100 text-indigo-600 rounded-full flex items-center justify-center flex-shrink-0"
                    aria-hidden="true"
                  >
                    <svg className="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                      <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M3 8l7.89 5.26a2 2 0 002.22 0L21 8M5 19h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v10a2 2 0 002 2z" />
                    </svg>
                  </div>
                  <div>
                    <h3 className="font-semibold text-slate-900 text-lg">
                      Email Us
                    </h3>
                    <div className="flex flex-col space-y-1">
                      <a href="mailto:info@dhankund.com" className="text-primary hover:underline">
                        info@dhankund.com
                      </a>
                    </div>
                  </div>
                </div>
              </div>
            </div>

            <div className="bg-white p-6 rounded-2xl border border-slate-100 shadow-sm">
              <h2 className="text-lg font-bold text-slate-900 mb-2">
                Office hours
              </h2>
              <p className="text-sm text-slate-600">
                Monday to Saturday, 10:00 AM – 6:30 PM IST. You can also send an
                enquiry any time and we will respond on the next working day.
              </p>
            </div>

            <div className="bg-white p-6 rounded-2xl border border-slate-100 shadow-sm">
              <h2 className="text-lg font-bold text-slate-900 mb-2">
                Legal &amp; Policies
              </h2>
              <p className="text-sm text-slate-600 mb-4">
                Review our data protection practices and service terms before
                submitting your enquiry or partner application.
              </p>
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <Link
                  href="/privacy"
                  className="flex items-center justify-between px-4 py-3 rounded-xl border border-slate-200 hover:border-primary hover:bg-blue-50/50 transition-colors"
                >
                  <div>
                    <span className="block text-sm font-semibold text-slate-900">
                      Privacy Policy
                    </span>
                    <span className="block text-xs text-slate-500">
                      Data protection &amp; security
                    </span>
                  </div>
                  <span className="text-primary font-bold" aria-hidden="true">
                    &rarr;
                  </span>
                </Link>
                <Link
                  href="/terms"
                  className="flex items-center justify-between px-4 py-3 rounded-xl border border-slate-200 hover:border-primary hover:bg-blue-50/50 transition-colors"
                >
                  <div>
                    <span className="block text-sm font-semibold text-slate-900">
                      Terms &amp; Conditions
                    </span>
                    <span className="block text-xs text-slate-500">
                      Platform &amp; loan guidelines
                    </span>
                  </div>
                  <span className="text-primary font-bold" aria-hidden="true">
                    &rarr;
                  </span>
                </Link>
              </div>
            </div>
          </div>

          {/* Contact Form */}
          <ContactForm />
        </div>
      </div>
    </div>
  );
}
