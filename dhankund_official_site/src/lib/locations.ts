import rawStates from "./locations-data.json";

export type RawLocationCity = {
  name: string;
  slug: string;
  aliases?: string[];
  isHQ?: boolean;
};

export type LocationState = {
  state: string;
  stateSlug: string;
  region: string;
  badge?: string;
  cities: RawLocationCity[];
};

export type CityLocation = {
  name: string;
  slug: string;
  aliases: string[];
  isHQ: boolean;
  state: string;
  stateSlug: string;
  region: string;
};

export const LOCATION_STATES: LocationState[] = rawStates as LocationState[];

export const ALL_CITY_LOCATIONS: CityLocation[] = LOCATION_STATES.flatMap(
  (group) =>
    group.cities.map((city) => ({
      name: city.name,
      slug: city.slug,
      aliases: city.aliases ?? [],
      isHQ: Boolean(city.isHQ),
      state: group.state,
      stateSlug: group.stateSlug,
      region: group.region,
    }))
);

export const TOTAL_STATES_COUNT = LOCATION_STATES.length;
export const TOTAL_CITIES_COUNT = ALL_CITY_LOCATIONS.length;

const CITY_BY_SLUG = new Map<string, CityLocation>(
  ALL_CITY_LOCATIONS.map((c) => [c.slug, c])
);

export function getCityLocationBySlug(slug: string): CityLocation | undefined {
  return CITY_BY_SLUG.get(slug.trim().toLowerCase());
}

export function getStateLocations(stateSlug: string): LocationState | undefined {
  return LOCATION_STATES.find((s) => s.stateSlug === stateSlug);
}

export const FEATURED_CITY_SLUGS = [
  "indore",
  "bhopal",
  "ujjain",
  "gwalior",
  "jabalpur",
  "jaipur",
  "mumbai",
  "pune",
  "new-delhi",
  "gurugram",
  "noida",
  "lucknow",
  "ahmedabad",
  "surat",
  "raipur",
  "hyderabad",
  "bengaluru",
  "chennai",
  "kolkata",
  "kochi",
  "ludhiana",
  "dehradun",
  "shimla",
  "srinagar",
].filter((slug) => CITY_BY_SLUG.has(slug));

export const LOAN_PRODUCTS_OFFERED = [
  {
    name: "Home Loan & Balance Transfer",
    rateHint: "Lowest Bank & HFC Rates",
    summary:
      "Home purchase, self-construction, plot + construction, top-up, and balance transfer across Government Banks, Private Banks & Housing Finance Companies.",
  },
  {
    name: "Business & MSME Loans",
    rateHint: "Unsecured & Working Capital",
    summary:
      "Business expansion, CC/OD limits, machinery finance, and CGTMSE/MSME funding tailored to your turnover and banking profile.",
  },
  {
    name: "Loan Against Property (LAP)",
    rateHint: "High LTV • Long Tenure",
    summary:
      "Unlock capital against residential, commercial, or industrial properties with flexible income programs and competitive corporate rates.",
  },
  {
    name: "Personal & Professional Loans",
    rateHint: "Fast Digital Approval",
    summary:
      "Quick unsecured finance for salaried employees, doctors, CAs, and self-employed professionals with minimal documentation.",
  },
  {
    name: "Builder & Project Finance (₹5 Cr – ₹500 Cr)",
    rateHint: "Corporate Desk Execution",
    summary:
      "Large business, commercial, industrial, and builder project loans structured directly with senior PSU Bank, Private Bank & NBFC desks.",
  },
  {
    name: "DSA & Banker Partnership",
    rateHint: "Pan-India Corporate Payouts",
    summary:
      "Join Dhankund Global Private Limited as a DSA, Connector, or Builder Partner with multi-lender login access and transparent payouts.",
  },
];
