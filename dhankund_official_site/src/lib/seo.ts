import type { Metadata } from "next";

export const SITE_URL = "https://www.dhankund.com";
export const COMPANY_NAME = "Dhankund Global Private Limited";
export const SHORT_NAME = "Dhankund";

export const DEFAULT_TITLE =
  "Dhankund Global | Loans, DSA Network & Business Consulting";

export const DEFAULT_DESCRIPTION =
  "Dhankund Global offers personal, home and business loans, loan-against-property support and a pan-India DSA partner network from Indore.";

export const OG_IMAGE = {
  url: "/og-image.png",
  width: 1200,
  height: 630,
  alt: "Dhankund Global — loan solutions, DSA network and business consulting",
};

export const SITE_KEYWORDS = [
  "Dhankund",
  "Dhankund Global",
  "personal loan Indore",
  "home loan India",
  "business loan Indore",
  "loan against property",
  "DSA partner network",
  "loan consultant Indore",
  "financial consulting India",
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
