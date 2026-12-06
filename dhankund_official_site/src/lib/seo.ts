import type { Metadata } from "next";

export const SITE_URL = "https://www.dhankund.com";
export const COMPANY_NAME = "Dhankund Global Private Limited";
export const GROUP_COMPANY_NAME = "Dhankund Loan Service";
export const SHORT_NAME = "Dhankund Global Private Limited";

export const DEFAULT_TITLE =
  "Dhankund Global Private Limited | Corporate DSA Firm, All-India Loans & Project Finance (₹5 Cr – ₹500 Cr)";

export const DEFAULT_DESCRIPTION =
  "Dhankund Global Private Limited (Dhankund Loan Service) is an all-India corporate DSA firm connecting DSAs, bankers, builders, and borrowers with Government Banks, Private Banks & NBFCs for retail loans, builder finance, and ₹5 Cr to ₹500 Cr business project loans.";

export const OG_IMAGE = {
  url: "/og-image.png",
  width: 1200,
  height: 630,
  alt: "Dhankund Global Private Limited — Corporate DSA Network, Builder Loans & Project Finance across India",
};

export const SITE_KEYWORDS = [
  "Dhankund Global Private Limited",
  "Dhankund Loan Service",
  "Corporate DSA firm India",
  "All India DSA network",
  "project loan 5 crore to 500 crore India",
  "large business project loan India",
  "builder loan India",
  "government private bank NBFC DSA tie up",
  "highest DSA loan payout India",
  "home loan business loan LAP Indore India",
  "loan consultant India",
];

type PageMetaInput = {
  title: string;
  description: string;
  path: string;
  keywords?: string[];
  type?: "website" | "article";
};

export function pageMetadata({
  title,
  description,
  path,
  keywords,
  type = "website",
}: PageMetaInput): Metadata {
  return {
    title,
    description,
    keywords: keywords ?? SITE_KEYWORDS,
    alternates: { canonical: path },
    openGraph: {
      type,
      locale: "en_IN",
      url: path,
      siteName: COMPANY_NAME,
      title,
      description,
      images: [OG_IMAGE],
    },
    twitter: {
      card: "summary_large_image",
      title,
      description,
      images: [{ url: OG_IMAGE.url, alt: OG_IMAGE.alt }],
    },
    robots: {
      index: true,
      follow: true,
      googleBot: {
        index: true,
        follow: true,
        "max-snippet": -1,
        "max-image-preview": "large",
        "max-video-preview": -1,
      },
    },
  };
}
