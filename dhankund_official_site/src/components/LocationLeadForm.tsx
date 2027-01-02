"use client";

import { useState, FormEvent } from "react";

type Status = "idle" | "submitting" | "success" | "error";

type LocationLeadFormProps = {
  defaultCity?: string;
  defaultState?: string;
  heading?: string;
  subheading?: string;
};

const loanTypes = [
  "Home Loan",
  "Business / MSME Loan",
  "Loan Against Property (LAP)",
  "Personal Loan",
  "Builder Loan",
  "Large Project Loan (₹5 Cr – ₹500 Cr)",
  "DSA / Channel Partner Tie-up",
];

const inputClass =
  "w-full px-4 py-2.5 rounded-lg border border-slate-300 bg-white text-slate-900 text-sm focus:ring-2 focus:ring-primary focus:border-primary outline-none transition-all";

export default function LocationLeadForm({
  defaultCity = "",
  defaultState = "",
  heading,
  subheading,
}: LocationLeadFormProps) {
  const [name, setName] = useState("");
  const [mobile, setMobile] = useState("");
  const [email, setEmail] = useState("");
  const [city, setCity] = useState(defaultCity);
  const [stateName, setStateName] = useState(defaultState);
  const [loanType, setLoanType] = useState(loanTypes[0]);
  const [loanAmount, setLoanAmount] = useState("");
  const [notes, setNotes] = useState("");
  const [website, setWebsite] = useState("");
  const [status, setStatus] = useState<Status>("idle");
  const [errorText, setErrorText] = useState("");

  async function handleSubmit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setStatus("submitting");
    setErrorText("");

    const parts = name.trim().split(/\s+/);
    const firstName = parts[0] || name.trim();
    const lastName = parts.slice(1).join(" ");
    const locationLabel = [city.trim(), stateName.trim()]
      .filter(Boolean)
      .join(", ");

    const composedMessage = [
      `Location: ${locationLabel || "Pan-India"}`,
      `Loan Type: ${loanType}`,
      loanAmount.trim() ? `Required Amount: ₹${loanAmount.trim()}` : null,
      notes.trim() ? `Details: ${notes.trim()}` : null,
    ]
      .filter(Boolean)
      .join(" | ");

    try {
      const res = await fetch("/api/contact", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          firstName,
          lastName,
          mobile,
          email,
          city: city.trim(),
          state: stateName.trim(),
          loanType,
          loanAmount: loanAmount.trim(),
          message: composedMessage,
          website,
        }),
      });
      const data = await res.json();
      if (!res.ok || !data.success) {
        throw new Error(
          data.error || "Unable to submit your enquiry. Please try again."
        );
      }
      setStatus("success");
      setName("");
      setMobile("");
      setEmail("");
      setLoanAmount("");
      setNotes("");
    } catch (err) {
      setStatus("error");
      setErrorText(
        err instanceof Error ? err.message : "Something went wrong."
      );
    }
  }

  return (
    <div className="bg-white p-6 md:p-8 rounded-2xl shadow-lg border border-slate-200">
      <div className="mb-5">
        <span className="inline-block text-xs font-bold uppercase tracking-wider text-primary bg-blue-50 border border-blue-200 px-3 py-1 rounded-full mb-2">
          Fast Loan Callback
        </span>
        <h2 className="text-xl md:text-2xl font-bold text-slate-900">
          {heading ??
            (defaultCity
              ? `Apply for a Loan in ${defaultCity}`
              : "Apply for a Loan in Your City")}
        </h2>
        <p className="text-sm text-slate-600 mt-1">
          {subheading ??
            "Share your requirement and our corporate banking desk will match your profile with Government Banks, Private Banks & NBFCs."}
        </p>
      </div>

      <div aria-live="polite" role="status">
        {status === "success" && (
          <div className="mb-5 p-4 rounded-lg bg-emerald-50 border border-emerald-200 text-emerald-800 text-sm font-medium">
            Thank you! Your loan enquiry for{" "}
            {city || defaultCity || "your location"} has been received by our
            Dhankund team. Our specialist will call you shortly.
          </div>
        )}
        {status === "error" && (
          <div className="mb-5 p-4 rounded-lg bg-red-50 border border-red-200 text-red-700 text-sm">
            {errorText}
          </div>
        )}
      </div>

      <form onSubmit={handleSubmit} className="space-y-4">
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
          <div>
            <label
              htmlFor="loc-lead-name"
              className="block text-xs font-semibold text-slate-700 mb-1.5"
            >
              Full Name *
            </label>
            <input
              id="loc-lead-name"
              type="text"
              required
              value={name}
              onChange={(e) => setName(e.target.value)}
              className={inputClass}
              placeholder="Enter your full name"
            />
          </div>
          <div>
            <label
              htmlFor="loc-lead-mobile"
              className="block text-xs font-semibold text-slate-700 mb-1.5"
            >
              Mobile Number *
            </label>
            <input
              id="loc-lead-mobile"
              type="tel"
              required
              inputMode="numeric"
              pattern="[0-9]{10}"
              value={mobile}
              onChange={(e) =>
                setMobile(e.target.value.replace(/\D/g, "").slice(0, 10))
              }
              className={inputClass}
              placeholder="10-digit mobile number"
            />
          </div>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
          <div>
            <label
              htmlFor="loc-lead-email"
              className="block text-xs font-semibold text-slate-700 mb-1.5"
            >
              Email Address *
            </label>
            <input
              id="loc-lead-email"
              type="email"
              required
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              className={inputClass}
              placeholder="name@example.com"
            />
          </div>
          <div>
            <label
              htmlFor="loc-lead-type"
              className="block text-xs font-semibold text-slate-700 mb-1.5"
            >
              Loan Type *
            </label>
            <select
              id="loc-lead-type"
              value={loanType}
              onChange={(e) => setLoanType(e.target.value)}
              className={inputClass}
            >
              {loanTypes.map((lt) => (
                <option key={lt} value={lt}>
                  {lt}
                </option>
              ))}
            </select>
          </div>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
          <div>
            <label
              htmlFor="loc-lead-city"
              className="block text-xs font-semibold text-slate-700 mb-1.5"
            >
              City / District *
            </label>
            <input
              id="loc-lead-city"
              type="text"
              required
              value={city}
              onChange={(e) => setCity(e.target.value)}
              className={inputClass}
              placeholder="e.g. Indore, Jaipur, Pune"
            />
          </div>
          <div>
            <label
              htmlFor="loc-lead-state"
              className="block text-xs font-semibold text-slate-700 mb-1.5"
            >
              State *
            </label>
            <input
              id="loc-lead-state"
              type="text"
              required
              value={stateName}
              onChange={(e) => setStateName(e.target.value)}
              className={inputClass}
              placeholder="e.g. Madhya Pradesh"
            />
          </div>
          <div>
            <label
              htmlFor="loc-lead-amount"
              className="block text-xs font-semibold text-slate-700 mb-1.5"
            >
              Loan Amount (₹)
            </label>
            <input
              id="loc-lead-amount"
              type="text"
              value={loanAmount}
              onChange={(e) => setLoanAmount(e.target.value)}
              className={inputClass}
              placeholder="e.g. 25 Lakh / 10 Cr"
            />
          </div>
        </div>

        <div>
          <label
            htmlFor="loc-lead-notes"
            className="block text-xs font-semibold text-slate-700 mb-1.5"
          >
            Additional Requirement (Optional)
          </label>
          <textarea
            id="loc-lead-notes"
            rows={2}
            value={notes}
            onChange={(e) => setNotes(e.target.value)}
            className={inputClass}
            placeholder="Salaried / Self-Employed / Business turnover / Property details..."
          />
        </div>

        {/* Honeypot anti-spam field */}
        <div className="hidden" aria-hidden="true">
          <label htmlFor="loc-lead-website">Website</label>
          <input
            id="loc-lead-website"
            type="text"
            tabIndex={-1}
            autoComplete="off"
            value={website}
            onChange={(e) => setWebsite(e.target.value)}
          />
        </div>

        <button
          type="submit"
          disabled={status === "submitting"}
          className="btn-primary w-full py-3 text-sm md:text-base font-bold disabled:opacity-60 disabled:cursor-not-allowed"
        >
          {status === "submitting"
            ? "Submitting Enquiry..."
            : defaultCity
              ? `Request Loan Callback in ${defaultCity}`
              : "Submit Loan Enquiry"}
        </button>
      </form>
    </div>
  );
}
