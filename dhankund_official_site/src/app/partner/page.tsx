import PartnerPortal from "@/components/PartnerPortal";
import { pageMetadata } from "@/lib/seo";

export const metadata = pageMetadata({
  title: "Partner Login (DSA, Banker & Connector) | Refer Loan Files — Dhankund",
  description:
    "Sign in to the Dhankund Partner Portal for DSAs, Bankers, and Connectors. Refer customer loan files online, upload documents, and track live approval & payout status.",
  path: "/partner",
  keywords: [
    "Dhankund partner login",
    "DSA login Dhankund",
    "banker connector login",
    "refer loan file India",
    "corporate DSA portal",
  ],
});

export default function PartnerPage() {
  return (
    <div className="py-16 md:py-20 bg-slate-50 min-h-[75vh]">
      <div className="container mx-auto px-6 max-w-5xl">
        <div className="text-center max-w-3xl mx-auto mb-12">
          <p className="text-sm font-semibold uppercase tracking-wider text-accent mb-3">
            DSA • Banker • Connector Portal
          </p>
          <h1 className="text-4xl lg:text-5xl font-extrabold text-slate-900 mb-4">
            Partner Login &amp; Loan File Referral
          </h1>
          <p className="text-base md:text-lg text-slate-600">
            Registered DSAs, Bankers, and Connectors can log in here to refer retail, builder,
            and ₹5 Cr – ₹500 Cr project loan files directly to Dhankund Global Private Limited.
          </p>
        </div>

        <PartnerPortal />
      </div>
    </div>
  );
}
