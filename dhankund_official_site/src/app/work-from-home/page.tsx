import Link from "next/link";
import WfhIncomeCalculator from "@/components/WfhIncomeCalculator";
import WfhPortal from "@/components/WfhPortal";
import { COMPANY_NAME, SITE_URL, pageMetadata } from "@/lib/seo";

export const metadata = pageMetadata({
  title:
    "Work From Home Job & Partner Program (Zero Investment) | Dhankund Global Private Limited",
  description:
    "Start a flexible Work From Home Job or Loan Partner career with Dhankund Global Private Limited at ₹0 investment. Ideal for women, homemakers, students & remote earners. Earn 1.25% on Personal & Business Loans, 0.60% on Mortgage Loans, 0.40% on Home & Car Loans + Attendance Continuity Bonus, Monthly Target Salary, Daily CRM & Official Employee ID Card.",
  path: "/work-from-home",
  keywords: [
    "work from home job without investment India",
    "work from home jobs for ladies India",
    "work from home job for housewives",
    "ghar baithe job Dhankund",
    "flexible online loan job India",
    "zero investment work from home job",
    "loan DSA work from home partner",
    "Dhankund Global work from home",
    "part time work from home income India",
    "remote loan executive job India",
  ],
});

const wfhJsonLd = {
  "@context": "https://schema.org",
  "@graph": [
    {
      "@type": "JobPosting",
      title: "Work From Home Loan Executive / Remote Loan Associate (Zero Investment)",
      description:
        "Join Dhankund Global Private Limited as a Work From Home Loan Executive (Offline/Remote Job) or Flexible Loan Partner with ₹0 investment and flexible working hours. Ideal for women, homemakers, students, and self-motivated individuals across India. Search for loan clients in your local area, via calling or offline/online channels, log daily leads in your personal CRM, and refer them to Dhankund. Earn 1.25% commission on Personal & Business Loans, 0.60% on Mortgage Loans, and 0.40% on Home & Car Loans, plus ₹2,000 Monthly Attendance Continuity Bonus, ₹5,000–₹30,000 Monthly Target Performance Salary Slabs, and an Official Downloadable Work From Home Employee ID Card.",
      datePosted: "2026-12-25",
      validThrough: "2027-12-31",
      employmentType: ["PART_TIME", "FULL_TIME", "CONTRACTOR"],
      jobLocationType: "TELECOMMUTE",
      applicantLocationRequirements: {
        "@type": "Country",
        name: "India",
      },
      directApply: true,
      hiringOrganization: {
        "@type": "Organization",
        name: COMPANY_NAME,
        sameAs: SITE_URL,
        logo: `${SITE_URL}/images/dhankund-logo.png`,
      },
      baseSalary: {
        "@type": "MonetaryAmount",
        currency: "INR",
        value: {
          "@type": "QuantitativeValue",
          minValue: 15000,
          maxValue: 150000,
          unitText: "MONTH",
        },
      },
      industry: "Financial Services & Banking Loans",
    },
    {
      "@type": "FAQPage",
      mainEntity: [
        {
          "@type": "Question",
          name: "Is there any joining fee or investment required for Dhankund Work From Home Job?",
          acceptedAnswer: {
            "@type": "Answer",
            text: "No. Registration and joining Dhankund Global Private Limited's Work From Home Job or Partner program is 100% free (₹0 investment). You never have to pay any deposit or registration fee.",
          },
        },
        {
          "@type": "Question",
          name: "Can women and homemakers work flexibly from home without fixed office hours?",
          acceptedAnswer: {
            "@type": "Answer",
            text: "Yes. This model is specially designed for women, homemakers, students, and flexible earners across India. There are no rigid shift timings and no requirement to travel outside — you can source loan enquiries from your local network, phone calling, or WhatsApp at your convenience.",
          },
        },
        {
          "@type": "Question",
          name: "What is the exact commission structure and salary bonus in Dhankund Work From Home?",
          acceptedAnswer: {
            "@type": "Answer",
            text: "You earn 1.25% of loan amount on Personal Loan, 1.25% on Business Loan, 0.60% on Mortgage Loan (LAP), 0.40% on Home Loan, and 0.40% on Car Loan upon disbursement. In Work From Home Job Mode, you also unlock ₹1,000–₹2,000 Monthly Attendance Continuity Bonus plus ₹5,000 to ₹30,000 Monthly Target Performance Salary Bonus.",
          },
        },
        {
          "@type": "Question",
          name: "What extra benefits do Work From Home Job members get over Partner mode?",
          acceptedAnswer: {
            "@type": "Answer",
            text: "Work From Home Job members receive Daily Attendance tracking, Continuity Bonus, Monthly Performance Salary Slabs, a built-in Personal Daily Leads CRM for follow-ups, and an Official Downloadable Work From Home Employee ID Card issued by Dhankund Global Private Limited.",
          },
        },
      ],
    },
  ],
};

const faqs = [
  {
    q: "क्या इस Work From Home जॉब के लिए कोई निवेश या रजिस्ट्रेशन फीस लगती है?",
    a: "बिल्कुल नहीं। Dhankund Global Private Limited में Work From Home Job या Partner के रूप में जुड़ना १००% निःशुल्क (₹0 निवेश) है। किसी भी प्रकार का शुल्क या डिपॉज़िट नहीं लिया जाता।",
  },
  {
    q: "क्या गृहिणियाँ (Homemakers) और महिलाएँ बिना निश्चित समय के घर बैठे यह कार्य कर सकती हैं?",
    a: "जी हाँ! यह मॉडल विशेष रूप से महिलाओं, गृहिणियों, विद्यार्थियों और घर से सम्मानजनक आय कमाने के इच्छुक लोगों के लिए बनाया गया है। इसमें कोई फिक्स ऑफिस टाइम नहीं है — आप अपने खाली समय में अपने आस-पास के क्षेत्र, कॉलिंग या ऑफ़लाइन/ऑनलाइन माध्यम से लोन ग्राहकों को जोड़ सकती हैं।",
  },
  {
    q: "कमीशन संरचना (Commission Structure) और जॉब सैलरी बोनस क्या है?",
    a: "लोन डिस्बर्समेंट पर Personal Loan: 1.25%, Business Loan: 1.25%, Mortgage Loan: 0.60%, Home Loan: 0.40%, और Car Loan: 0.40% कमीशन मिलता है। इसके अतिरिक्त Work From Home Job मोड चुनने पर ₹1,000–₹2,000 मासिक उपस्थिति निरंतरता बोनस (Continuity Bonus) तथा ₹5,000 से ₹30,000 तक का मासिक टारगेट सैलरी बोनस भी मिलता है।",
  },
  {
    q: "क्या मुझे आधिकारिक कर्मचारी आईडी कार्ड (Employee ID Card) और डेली लीड्स CRM मिलेगा?",
    a: "जी हाँ। पंजीकरण व लॉगिन करते ही आपके पोर्टल में दैनिक उपस्थिति (Daily Attendance), व्यक्तिगत Daily Leads CRM, और Dhankund Global Private Limited का आधिकारिक Work From Home Offline Employee ID Card डाउनलोड करने की सुविधा तुरंत उपलब्ध हो जाती है।",
  },
];

export default function WorkFromHomePage() {
  return (
    <div className="bg-slate-50">
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: JSON.stringify(wfhJsonLd).replace(/</g, "\\u003c"),
        }}
      />

      {/* Hero Section */}
      <section className="bg-gradient-to-br from-primary via-blue-900 to-slate-900 text-white py-16 md:py-20">
        <div className="container mx-auto px-6 max-w-6xl">
          <div className="max-w-3xl">
            <div className="flex flex-wrap gap-2 mb-4">
              <span className="px-3 py-1 rounded-full text-xs font-extrabold bg-emerald-500/20 border border-emerald-400/40 text-emerald-200">
                ₹0 Investment • 100% Free Joining
              </span>
              <span className="px-3 py-1 rounded-full text-xs font-extrabold bg-amber-400/20 border border-amber-300/40 text-amber-200">
                Women &amp; Homemaker Friendly • Flexible Hours
              </span>
            </div>
            <h1 className="text-3xl sm:text-4xl lg:text-5xl font-extrabold leading-tight">
              Work From Home Job &amp; Loan Partner Program — घर बैठे सम्मानजनक कमाई
            </h1>
            <p className="text-base sm:text-lg text-blue-100 mt-5 leading-relaxed">
              Join <strong className="text-white">Dhankund Global Private Limited</strong> from the comfort of your home — without any investment or fixed shift hours. Find loan clients in your local area, via phone calling, or offline contacts, log your daily leads in your personal CRM, and earn{" "}
              <strong className="text-amber-300">up to 1.25% commission + Monthly Salary &amp; Continuity Bonus</strong>.
            </p>
            <div className="mt-7 flex flex-wrap gap-3">
              <a
                href="#wfh-portal"
                className="px-6 py-3.5 rounded-xl bg-emerald-500 hover:bg-emerald-600 text-white font-extrabold text-sm shadow-lg transition-colors"
              >
                Register Free &amp; Get Official WFH ID Card &rarr;
              </a>
              <a
                href="#income-calculator"
                className="px-6 py-3.5 rounded-xl bg-white/10 hover:bg-white/20 border border-white/25 text-white font-bold text-sm transition-colors"
              >
                Calculate Your Monthly Income
              </a>
            </div>
          </div>

          {/* 4 Trust Pillars */}
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4 mt-12">
            {[
              {
                title: "Zero Investment (₹0)",
                desc: "No registration fee, no hidden charge, no target pressure to start.",
              },
              {
                title: "Work Anytime From Home",
                desc: "Ideal for women, homemakers & students — no office commute or rigid timings.",
              },
              {
                title: "Official Employee ID Card",
                desc: "Download your verified Dhankund Work From Home Offline Employee ID Card instantly.",
              },
              {
                title: "Daily CRM + Attendance Bonus",
                desc: "Track daily leads & follow-ups in your portal and unlock extra monthly salary slabs.",
              },
            ].map((item) => (
              <div
                key={item.title}
                className="bg-white/10 backdrop-blur-sm border border-white/15 rounded-2xl p-5"
              >
                <h2 className="font-extrabold text-amber-300 text-base">{item.title}</h2>
                <p className="text-xs text-blue-100 mt-1.5 leading-relaxed">{item.desc}</p>
              </div>
            ))}
          </div>
        </div>
      </section>

      <div className="container mx-auto px-6 max-w-6xl py-14 space-y-14">
        {/* How It Works */}
        <section>
          <div className="text-center max-w-2xl mx-auto mb-8">
            <p className="text-xs font-extrabold uppercase tracking-wider text-accent">
              Simple 3-Step Process
            </p>
            <h2 className="text-2xl sm:text-3xl font-extrabold text-slate-900 mt-1">
              घर बैठे काम कैसे शुरू करें? (How It Works)
            </h2>
          </div>
          <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
            {[
              {
                step: "Step 01",
                title: "Register & Choose Job or Partner",
                desc: "Sign up free below, choose Work From Home Job (for Salary + Continuity Bonus + Official ID Card) or Flexible Partner, and log in immediately.",
              },
              {
                step: "Step 02",
                title: "Find Loan Clients & Manage Daily Leads",
                desc: "Connect with people needing Personal, Business, Home, Mortgage, or Car Loans in your area via calling or offline meetings. Add them to your Daily Leads CRM.",
              },
              {
                step: "Step 03",
                title: "Refer in 1 Click & Receive Direct Payout",
                desc: "Refer leads to Dhankund via this website portal or the Dhankund Mobile App. Our banking team handles documentation & approval — you get paid on disbursement!",
              },
            ].map((s) => (
              <div key={s.step} className="bg-white rounded-2xl border border-slate-200 p-6 shadow-sm">
                <span className="inline-block px-3 py-1 rounded-full bg-blue-50 text-primary text-xs font-extrabold">
                  {s.step}
                </span>
                <h3 className="text-lg font-extrabold text-slate-900 mt-3">{s.title}</h3>
                <p className="text-sm text-slate-600 mt-2 leading-relaxed">{s.desc}</p>
              </div>
            ))}
          </div>
        </section>

        {/* Interactive Income & Salary Calculator */}
        <section id="income-calculator">
          <WfhIncomeCalculator />
        </section>

        {/* Job vs Partner Comparison Table */}
        <section className="bg-white rounded-2xl border border-slate-200 p-6 md:p-8 shadow-sm">
          <div className="mb-6">
            <h2 className="text-2xl font-extrabold text-slate-900">
              Work From Home Job vs Work From Home Partner — Benefits Comparison
            </h2>
            <p className="text-sm text-slate-600 mt-1">
              Both models are ₹0 investment. Choose <strong>Work From Home Job</strong> if you want maximum monthly income, continuity bonus, daily CRM tools, and an official Offline Employee ID Card.
            </p>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-sm text-left border-collapse">
              <thead>
                <tr className="border-b-2 border-slate-200 text-xs uppercase text-slate-600">
                  <th className="py-3 pr-4">Benefit / Feature</th>
                  <th className="py-3 px-4 bg-emerald-50 text-emerald-900 rounded-tl-xl">
                    ★ Work From Home Job (Recommended)
                  </th>
                  <th className="py-3 px-4 bg-slate-50 text-slate-700 rounded-tr-xl">
                    Work From Home Partner
                  </th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 text-xs sm:text-sm">
                {[
                  ["Joining Investment", "₹0 (100% Free)", "₹0 (100% Free)"],
                  [
                    "Loan Commission (PL 1.25%, BL 1.25%, LAP 0.60%, HL 0.40%, Car 0.40%)",
                    "Full Commission Included",
                    "Full Commission Included",
                  ],
                  ["Monthly Attendance Continuity Bonus", "Up to ₹2,000 / month Extra", "Not Applicable"],
                  ["Monthly Target Performance Salary Slab", "₹5,000 – ₹30,000 / month Extra", "Not Applicable"],
                  ["Daily Attendance Tracker in Portal", "Included", "Not Required"],
                  ["Personal Daily Leads & Follow-up CRM", "Included (1-Click Refer)", "Included (1-Click Refer)"],
                  [
                    "Official Downloadable Employee ID Card",
                    "Work From Home Offline Employee ID",
                    "Authorized Loan Partner ID",
                  ],
                  ["Dhankund Mobile App Login Access", "Included (Same Credentials)", "Included (Same Credentials)"],
                ].map(([feature, jobVal, partnerVal]) => (
                  <tr key={feature}>
                    <td className="py-3 pr-4 font-semibold text-slate-800">{feature}</td>
                    <td className="py-3 px-4 bg-emerald-50/40 font-bold text-emerald-800">{jobVal}</td>
                    <td className="py-3 px-4 text-slate-600">{partnerVal}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>

        {/* Live Registration / Login / Workspace Portal */}
        <section>
          <WfhPortal />
        </section>

        {/* Bilingual FAQs */}
        <section className="bg-white rounded-2xl border border-slate-200 p-6 md:p-8 shadow-sm">
          <h2 className="text-2xl font-extrabold text-slate-900 mb-6">
            अक्सर पूछे जाने वाले प्रश्न (Work From Home FAQs)
          </h2>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
            {faqs.map((f) => (
              <div key={f.q} className="p-4 rounded-xl bg-slate-50 border border-slate-200">
                <h3 className="font-bold text-slate-900 text-sm">{f.q}</h3>
                <p className="text-xs sm:text-sm text-slate-600 mt-2 leading-relaxed">{f.a}</p>
              </div>
            ))}
          </div>
          <div className="mt-6 pt-5 border-t border-slate-200 flex flex-wrap items-center justify-between gap-3 text-sm">
            <p className="text-slate-600">
              Looking for full-time office roles in Indore?{" "}
              <Link href="/career" className="text-primary font-bold hover:underline">
                View Office Careers &rarr;
              </Link>
            </p>
            <p className="text-slate-600">
              Need help? Call{" "}
              <a href="tel:+919669084666" className="text-primary font-bold hover:underline">
                +91 96690 84666
              </a>{" "}
              or email{" "}
              <a href="mailto:info@dhankund.com" className="text-primary font-bold hover:underline">
                info@dhankund.com
              </a>
            </p>
          </div>
        </section>
      </div>
    </div>
  );
}
