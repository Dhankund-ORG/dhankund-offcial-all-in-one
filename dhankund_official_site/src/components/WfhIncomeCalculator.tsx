"use client";

import { useState } from "react";

export type WfhLoanProduct = {
  name: string;
  rate: number;
  rateLabel: string;
  defaultAmount: number;
  badge: string;
};

export const WFH_COMMISSION_PRODUCTS: WfhLoanProduct[] = [
  { name: "Personal Loan", rate: 0.0125, rateLabel: "1.25%", defaultAmount: 500000, badge: "Highest Rate" },
  { name: "Business Loan", rate: 0.0125, rateLabel: "1.25%", defaultAmount: 1000000, badge: "Highest Rate" },
  { name: "Mortgage Loan", rate: 0.006, rateLabel: "0.60%", defaultAmount: 2500000, badge: "High Ticket" },
  { name: "Home Loan", rate: 0.004, rateLabel: "0.40%", defaultAmount: 3500000, badge: "High Ticket" },
  { name: "Car Loan", rate: 0.004, rateLabel: "0.40%", defaultAmount: 800000, badge: "Fast Disbursal" },
];

export const WFH_JOB_SALARY_SLABS = [
  { minVolume: 10000000, bonus: 30000, label: "₹1 Cr+ Monthly Disbursal" },
  { minVolume: 5000000, bonus: 18000, label: "₹50L – ₹99.99L Monthly Disbursal" },
  { minVolume: 2500000, bonus: 10000, label: "₹25L – ₹49.99L Monthly Disbursal" },
  { minVolume: 1000000, bonus: 5000, label: "₹10L – ₹24.99L Monthly Disbursal" },
];

export function formatInr(amount: number): string {
  return "₹" + Math.round(amount).toLocaleString("en-IN");
}

export function computeWfhIncomeEstimate({
  loanType,
  avgLoanAmount,
  casesPerMonth,
  attendanceDays,
}: {
  loanType: string;
  avgLoanAmount: number;
  casesPerMonth: number;
  attendanceDays: number;
}) {
  const product =
    WFH_COMMISSION_PRODUCTS.find((p) => p.name === loanType) ||
    WFH_COMMISSION_PRODUCTS[0];
  const totalVolume = Math.max(0, avgLoanAmount) * Math.max(0, casesPerMonth);
  const baseCommission = Math.round(totalVolume * product.rate);

  let continuityBonus = 0;
  if (casesPerMonth >= 1) {
    if (attendanceDays >= 22) continuityBonus = 2000;
    else if (attendanceDays >= 15) continuityBonus = 1000;
  }

  let salaryBonus = 0;
  let salarySlabLabel = "Disburse ₹10L+ in a month to unlock Target Salary Bonus";
  for (const slab of WFH_JOB_SALARY_SLABS) {
    if (totalVolume >= slab.minVolume) {
      salaryBonus = slab.bonus;
      salarySlabLabel = slab.label;
      break;
    }
  }

  const partnerIncome = baseCommission;
  const jobIncome = baseCommission + continuityBonus + salaryBonus;

  return {
    product,
    totalVolume,
    baseCommission,
    continuityBonus,
    salaryBonus,
    salarySlabLabel,
    partnerIncome,
    jobIncome,
    extraJobBenefit: jobIncome - partnerIncome,
  };
}

export default function WfhIncomeCalculator({
  onSelectMode,
  compact = false,
}: {
  onSelectMode?: (mode: "job" | "partner") => void;
  compact?: boolean;
}) {
  const [loanType, setLoanType] = useState<string>("Personal Loan");
  const [avgLoanAmount, setAvgLoanAmount] = useState<number>(500000);
  const [casesPerMonth, setCasesPerMonth] = useState<number>(4);
  const [attendanceDays, setAttendanceDays] = useState<number>(24);

  const calc = computeWfhIncomeEstimate({
    loanType,
    avgLoanAmount,
    casesPerMonth,
    attendanceDays,
  });

  const amountPresets = [
    { label: "₹3L", value: 300000 },
    { label: "₹5L", value: 500000 },
    { label: "₹10L", value: 1000000 },
    { label: "₹25L", value: 2500000 },
    { label: "₹50L", value: 5000000 },
    { label: "₹1 Cr", value: 10000000 },
  ];

  return (
    <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
      <div className="bg-gradient-to-r from-primary via-blue-900 to-slate-900 text-white px-6 py-5">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <p className="text-xs font-bold uppercase tracking-wider text-amber-300">
              Live Income &amp; Salary Estimator
            </p>
            <h3 className={compact ? "text-xl font-extrabold mt-0.5" : "text-2xl font-extrabold mt-0.5"}>
              Work From Home Income &amp; Salary Calculator
            </h3>
            <p className="text-xs sm:text-sm text-blue-100 mt-1">
              Calculate your exact monthly commission, attendance continuity bonus &amp; target salary before you start.
            </p>
          </div>
          <span className="px-3 py-1.5 rounded-full text-xs font-bold bg-emerald-500/20 border border-emerald-400/40 text-emerald-200">
            ₹0 Investment • Direct Bank Payout
          </span>
        </div>

        {/* Official Commission Rate Strip */}
        <div className="grid grid-cols-2 sm:grid-cols-5 gap-2.5 mt-5">
          {WFH_COMMISSION_PRODUCTS.map((p) => {
            const active = p.name === loanType;
            return (
              <button
                key={p.name}
                type="button"
                onClick={() => {
                  setLoanType(p.name);
                  setAvgLoanAmount(p.defaultAmount);
                }}
                className={`text-left px-3 py-2.5 rounded-xl border transition-all ${
                  active
                    ? "bg-white text-slate-900 border-amber-400 shadow-md ring-2 ring-amber-300/60"
                    : "bg-white/10 text-white border-white/15 hover:bg-white/20"
                }`}
              >
                <span className={`block text-[11px] font-semibold ${active ? "text-slate-600" : "text-blue-100"}`}>
                  {p.name}
                </span>
                <span className={`block text-lg font-extrabold mt-0.5 ${active ? "text-primary" : "text-amber-300"}`}>
                  {p.rateLabel}
                </span>
                <span className={`block text-[10px] ${active ? "text-emerald-700 font-semibold" : "text-blue-200"}`}>
                  of loan amount
                </span>
              </button>
            );
          })}
        </div>
      </div>

      <div className="p-6 grid grid-cols-1 lg:grid-cols-12 gap-6">
        {/* Controls */}
        <div className="lg:col-span-6 space-y-5">
          <div>
            <div className="flex justify-between items-center mb-1.5">
              <label className="text-sm font-bold text-slate-800">
                1. Loan Category ({calc.product.rateLabel} Commission)
              </label>
              <span className="text-xs font-bold text-primary bg-blue-50 px-2.5 py-0.5 rounded-full">
                {loanType}
              </span>
            </div>
            <select
              value={loanType}
              onChange={(e) => {
                const next = e.target.value;
                setLoanType(next);
                const found = WFH_COMMISSION_PRODUCTS.find((p) => p.name === next);
                if (found) setAvgLoanAmount(found.defaultAmount);
              }}
              className="w-full px-3.5 py-2.5 rounded-xl border border-slate-300 bg-white text-slate-900 font-medium focus:ring-2 focus:ring-primary outline-none"
            >
              {WFH_COMMISSION_PRODUCTS.map((p) => (
                <option key={p.name} value={p.name}>
                  {p.name} — {p.rateLabel} of Loan Amount
                </option>
              ))}
            </select>
          </div>

          <div>
            <div className="flex justify-between items-center mb-1.5">
              <label className="text-sm font-bold text-slate-800">
                2. Average Loan Ticket Size
              </label>
              <span className="text-base font-extrabold text-primary">
                {formatInr(avgLoanAmount)}
              </span>
            </div>
            <input
              type="range"
              min={100000}
              max={10000000}
              step={100000}
              value={avgLoanAmount}
              onChange={(e) => setAvgLoanAmount(Number(e.target.value))}
              className="w-full accent-primary cursor-pointer"
            />
            <div className="flex flex-wrap gap-1.5 mt-2">
              {amountPresets.map((preset) => (
                <button
                  key={preset.label}
                  type="button"
                  onClick={() => setAvgLoanAmount(preset.value)}
                  className={`px-2.5 py-1 rounded-lg text-xs font-semibold border transition-colors ${
                    avgLoanAmount === preset.value
                      ? "bg-primary text-white border-primary"
                      : "bg-slate-50 text-slate-700 border-slate-200 hover:border-primary"
                  }`}
                >
                  {preset.label}
                </button>
              ))}
            </div>
          </div>

          <div>
            <div className="flex justify-between items-center mb-1.5">
              <label className="text-sm font-bold text-slate-800">
                3. Disbursed Loan Cases / Month
              </label>
              <span className="text-base font-extrabold text-primary">
                {casesPerMonth} {casesPerMonth === 1 ? "Case" : "Cases"} (Volume: {formatInr(calc.totalVolume)})
              </span>
            </div>
            <input
              type="range"
              min={1}
              max={20}
              step={1}
              value={casesPerMonth}
              onChange={(e) => setCasesPerMonth(Number(e.target.value))}
              className="w-full accent-primary cursor-pointer"
            />
          </div>

          <div>
            <div className="flex justify-between items-center mb-1.5">
              <label className="text-sm font-bold text-slate-800">
                4. Active Attendance Days / Month (WFH Job Mode)
              </label>
              <span className="text-base font-extrabold text-emerald-700">
                {attendanceDays} Days
              </span>
            </div>
            <input
              type="range"
              min={0}
              max={30}
              step={1}
              value={attendanceDays}
              onChange={(e) => setAttendanceDays(Number(e.target.value))}
              className="w-full accent-emerald-600 cursor-pointer"
            />
            <p className="text-xs text-slate-500 mt-1">
              15+ days = ₹1,000 Continuity Bonus • 22+ days = ₹2,000 Continuity Bonus (with min. 1 disbursal).
            </p>
          </div>
        </div>

        {/* Comparison Results */}
        <div className="lg:col-span-6 grid grid-cols-1 sm:grid-cols-2 gap-4">
          {/* WFH Job Card (Highlighted) */}
          <div className="rounded-2xl border-2 border-emerald-500 bg-gradient-to-b from-emerald-50/90 to-white p-5 flex flex-col justify-between shadow-sm relative">
            <div>
              <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-[11px] font-extrabold bg-emerald-600 text-white">
                ★ RECOMMENDED • MORE INCOME
              </span>
              <h4 className="text-lg font-extrabold text-slate-900 mt-2.5">
                Work From Home Job
              </h4>
              <p className="text-xs text-slate-600 mt-0.5">
                Offline / Remote Executive + Official ID Card + Daily CRM
              </p>

              <div className="mt-4 pt-4 border-t border-emerald-200">
                <span className="text-xs font-semibold uppercase tracking-wide text-emerald-800">
                  Estimated Monthly Earning
                </span>
                <div className="text-3xl font-extrabold text-emerald-700 mt-1">
                  {formatInr(calc.jobIncome)}
                  <span className="text-xs font-semibold text-slate-500"> /month</span>
                </div>
              </div>

              <ul className="mt-4 space-y-2 text-xs text-slate-700">
                <li className="flex justify-between">
                  <span>Base Commission ({calc.product.rateLabel})</span>
                  <strong className="text-slate-900">{formatInr(calc.baseCommission)}</strong>
                </li>
                <li className="flex justify-between">
                  <span>Attendance Continuity Bonus</span>
                  <strong className="text-emerald-700">+{formatInr(calc.continuityBonus)}</strong>
                </li>
                <li className="flex justify-between">
                  <span>Target Performance Salary</span>
                  <strong className="text-emerald-700">+{formatInr(calc.salaryBonus)}</strong>
                </li>
              </ul>

              {calc.extraJobBenefit > 0 && (
                <div className="mt-3 px-3 py-2 rounded-xl bg-emerald-100/80 border border-emerald-300 text-xs font-bold text-emerald-900">
                  +{formatInr(calc.extraJobBenefit)}/month EXTRA over Partner Mode!
                </div>
              )}
            </div>

            {onSelectMode && (
              <button
                type="button"
                onClick={() => onSelectMode("job")}
                className="mt-5 w-full py-2.5 px-4 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-sm font-bold transition-colors"
              >
                Choose WFH Job Mode &rarr;
              </button>
            )}
          </div>

          {/* WFH Partner Card */}
          <div className="rounded-2xl border border-slate-200 bg-slate-50/70 p-5 flex flex-col justify-between">
            <div>
              <span className="inline-flex items-center px-2.5 py-1 rounded-full text-[11px] font-bold bg-blue-100 text-primary">
                FLEXIBLE • NO ATTENDANCE
              </span>
              <h4 className="text-lg font-extrabold text-slate-900 mt-2.5">
                Work From Home Partner
              </h4>
              <p className="text-xs text-slate-600 mt-0.5">
                Refer clients anytime at your own convenience
              </p>

              <div className="mt-4 pt-4 border-t border-slate-200">
                <span className="text-xs font-semibold uppercase tracking-wide text-slate-600">
                  Estimated Monthly Commission
                </span>
                <div className="text-3xl font-extrabold text-primary mt-1">
                  {formatInr(calc.partnerIncome)}
                  <span className="text-xs font-semibold text-slate-500"> /month</span>
                </div>
              </div>

              <ul className="mt-4 space-y-2 text-xs text-slate-700">
                <li className="flex justify-between">
                  <span>Base Commission ({calc.product.rateLabel})</span>
                  <strong className="text-slate-900">{formatInr(calc.baseCommission)}</strong>
                </li>
                <li className="flex justify-between text-slate-400">
                  <span>Attendance Continuity Bonus</span>
                  <span>Job Mode Only</span>
                </li>
                <li className="flex justify-between text-slate-400">
                  <span>Target Performance Salary</span>
                  <span>Job Mode Only</span>
                </li>
              </ul>

              <p className="mt-3 text-[11px] text-slate-500 leading-relaxed">
                Zero daily attendance needed. Upgrade to WFH Job mode anytime inside your portal for extra salary &amp; official ID card.
              </p>
            </div>

            {onSelectMode && (
              <button
                type="button"
                onClick={() => onSelectMode("partner")}
                className="mt-5 w-full py-2.5 px-4 rounded-xl border-2 border-primary text-primary hover:bg-primary hover:text-white text-sm font-bold transition-colors"
              >
                Choose Partner Mode &rarr;
              </button>
            )}
          </div>
        </div>
      </div>

      {/* Performance Salary Slabs Footer */}
      <div className="bg-slate-50 border-t border-slate-200 px-6 py-4">
        <p className="text-xs font-bold text-slate-700 mb-2">
          WFH Job Monthly Performance Salary Slabs (Over &amp; Above Commission + ₹2,000 Continuity Bonus):
        </p>
        <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
          {[...WFH_JOB_SALARY_SLABS].reverse().map((s) => (
            <div
              key={s.label}
              className="px-3 py-2 rounded-lg bg-white border border-slate-200 text-xs flex flex-col"
            >
              <span className="text-slate-500 font-medium">{s.label}</span>
              <span className="text-emerald-700 font-extrabold text-sm mt-0.5">
                +{formatInr(s.bonus)} / month
              </span>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}
