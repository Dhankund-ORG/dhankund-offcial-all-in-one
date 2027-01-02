"use client";

import Link from "next/link";
import { useMemo, useState } from "react";
import {
  LOCATION_STATES,
  TOTAL_CITIES_COUNT,
  TOTAL_STATES_COUNT,
} from "@/lib/locations";

export default function LocationsDirectory() {
  const [query, setQuery] = useState("");
  const [selectedState, setSelectedState] = useState<string>("all");

  const filteredStates = useMemo(() => {
    const q = query.trim().toLowerCase();
    return LOCATION_STATES.filter(
      (st) => selectedState === "all" || st.stateSlug === selectedState
    )
      .map((st) => {
        if (!q) return st;
        const stateMatch =
          st.state.toLowerCase().includes(q) ||
          st.region.toLowerCase().includes(q);
        if (stateMatch) return st;
        const matchedCities = st.cities.filter((c) => {
          if (c.name.toLowerCase().includes(q)) return true;
          if (c.slug.toLowerCase().includes(q)) return true;
          return (c.aliases ?? []).some((a) => a.toLowerCase().includes(q));
        });
        return { ...st, cities: matchedCities };
      })
      .filter((st) => st.cities.length > 0);
  }, [query, selectedState]);

  const visibleCitiesCount = useMemo(
    () => filteredStates.reduce((acc, st) => acc + st.cities.length, 0),
    [filteredStates]
  );

  return (
    <div className="space-y-8">
      {/* Search + State Filter Controls */}
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 md:p-6 space-y-5">
        <div className="flex flex-col md:flex-row gap-4 items-stretch md:items-center justify-between">
          <div className="relative flex-1">
            <svg
              className="w-5 h-5 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2 pointer-events-none"
              fill="none"
              stroke="currentColor"
              viewBox="0 0 24 24"
              aria-hidden="true"
            >
              <path
                strokeLinecap="round"
                strokeLinejoin="round"
                strokeWidth={2}
                d="M21 21l-4.35-4.35M17 11a6 6 0 11-12 0 6 6 0 0112 0z"
              />
            </svg>
            <input
              type="search"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder="Search your city, district, or state (e.g. Indore, Jaipur, Mumbai, Lucknow, Kochi)..."
              aria-label="Search loan service cities or states"
              className="w-full pl-11 pr-4 py-3 rounded-xl border border-slate-300 text-sm text-slate-900 focus:ring-2 focus:ring-primary focus:border-primary outline-none"
            />
          </div>
          <div className="flex items-center gap-2 text-xs sm:text-sm font-semibold text-slate-600 bg-slate-50 border border-slate-200 px-4 py-3 rounded-xl whitespace-nowrap">
            <span>
              Showing <strong className="text-primary">{visibleCitiesCount}</strong>{" "}
              of {TOTAL_CITIES_COUNT} Cities &bull;{" "}
              <strong className="text-primary">{filteredStates.length}</strong>{" "}
              States
            </span>
          </div>
        </div>

        {/* State Quick Filter Chips */}
        <div className="flex flex-wrap gap-2">
          <button
            type="button"
            onClick={() => setSelectedState("all")}
            className={`px-3.5 py-1.5 rounded-full text-xs font-semibold transition-colors border ${
              selectedState === "all"
                ? "bg-primary text-white border-primary"
                : "bg-slate-50 text-slate-700 border-slate-200 hover:border-primary hover:text-primary"
            }`}
          >
            All {TOTAL_STATES_COUNT} States / UTs
          </button>
          {LOCATION_STATES.map((st) => {
            const active = selectedState === st.stateSlug;
            return (
              <button
                key={st.stateSlug}
                type="button"
                onClick={() => setSelectedState(st.stateSlug)}
                className={`px-3 py-1.5 rounded-full text-xs font-semibold transition-colors border ${
                  active
                    ? "bg-primary text-white border-primary"
                    : "bg-white text-slate-700 border-slate-200 hover:border-primary hover:text-primary"
                }`}
              >
                {st.state} ({st.cities.length})
              </button>
            );
          })}
        </div>
      </div>

      {/* State-Wise Directory Cards */}
      {filteredStates.length === 0 ? (
        <div className="bg-white rounded-2xl border border-slate-200 p-10 text-center">
          <p className="text-slate-700 font-semibold text-base">
            No matching location found for &ldquo;{query}&rdquo;.
          </p>
          <p className="text-slate-500 text-sm mt-1">
            We still serve Pan-India cases through our corporate banking desk.
            Submit your requirement in the form below or clear the search filter.
          </p>
          <button
            type="button"
            onClick={() => {
              setQuery("");
              setSelectedState("all");
            }}
            className="mt-4 px-4 py-2 text-sm font-semibold rounded-lg bg-primary text-white hover:bg-blue-900"
          >
            Show All {TOTAL_CITIES_COUNT} Locations
          </button>
        </div>
      ) : (
        <div className="space-y-6">
          {filteredStates.map((st) => (
            <section
              key={st.stateSlug}
              id={st.stateSlug}
              className="bg-white rounded-2xl border border-slate-200 shadow-sm p-6 md:p-7"
            >
              <div className="flex flex-wrap items-center justify-between gap-3 pb-4 mb-5 border-b border-slate-100">
                <div>
                  <div className="flex flex-wrap items-center gap-2.5">
                    <h2 className="text-xl md:text-2xl font-extrabold text-slate-900">
                      {st.state}
                    </h2>
                    <span className="text-xs font-bold px-2.5 py-1 rounded-full bg-blue-50 text-primary border border-blue-200">
                      {st.cities.length}{" "}
                      {st.cities.length === 1 ? "Location" : "Cities / Districts"}
                    </span>
                    {st.badge && (
                      <span className="text-xs font-bold px-2.5 py-1 rounded-full bg-emerald-50 text-emerald-700 border border-emerald-200">
                        {st.badge}
                      </span>
                    )}
                  </div>
                  <p className="text-xs text-slate-500 mt-1">
                    {st.region} &bull; Home Loan, Business Loan, LAP, Personal
                    Loan, Builder Finance &amp; ₹5 Cr – ₹500 Cr Project Loans
                  </p>
                </div>
              </div>

              <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-5 gap-2.5">
                {st.cities.map((city) => (
                  <Link
                    key={city.slug}
                    href={`/locations/${city.slug}`}
                    className={`group flex items-center justify-between gap-2 px-3.5 py-2.5 rounded-xl border text-sm font-medium transition-all ${
                      city.isHQ
                        ? "bg-blue-50/80 border-primary/40 text-primary font-bold hover:bg-primary hover:text-white"
                        : "bg-slate-50/70 border-slate-200 text-slate-800 hover:border-primary hover:bg-blue-50/60 hover:text-primary"
                    }`}
                  >
                    <span className="truncate">
                      {city.name}
                      {city.isHQ ? " (HQ)" : ""}
                    </span>
                    <span
                      aria-hidden="true"
                      className="text-xs opacity-60 group-hover:translate-x-0.5 transition-transform flex-shrink-0"
                    >
                      &rarr;
                    </span>
                  </Link>
                ))}
              </div>
            </section>
          ))}
        </div>
      )}
    </div>
  );
}
