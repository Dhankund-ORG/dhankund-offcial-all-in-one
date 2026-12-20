"use client";

import { useState, FormEvent, ChangeEvent } from "react";

type Status = "idle" | "submitting" | "success" | "error";

const API_BASE = "https://api.dhankund.com";

const POSITIONS = [
  "Relationship Executive (Loans)",
  "Telecaller / Inside Sales Executive",
  "DSA Business Development Manager",
  "Home Loan & LAP Specialist",
  "Business & Project Finance Manager",
  "Credit & Loan Operations Executive",
  "Back Office / Documentation Coordinator",
  "Other Role at Dhankund",
];

const inputClass =
  "w-full px-4 py-3 rounded-lg border border-slate-300 bg-white text-slate-900 focus:ring-2 focus:ring-primary focus:border-primary outline-none transition-all";

export default function CareerForm({ defaultPosition = "" }: { defaultPosition?: string }) {
  const [name, setName] = useState("");
  const [mobile, setMobile] = useState("");
  const [email, setEmail] = useState("");
  const [city, setCity] = useState("");
  const [position, setPosition] = useState(defaultPosition || POSITIONS[0]);
  const [experience, setExperience] = useState("");
  const [currentCtc, setCurrentCtc] = useState("");
  const [expectedCtc, setExpectedCtc] = useState("");
  const [noticePeriod, setNoticePeriod] = useState("");
  const [coverNote, setCoverNote] = useState("");
  const [resumeFile, setResumeFile] = useState<File | null>(null);
  const [website, setWebsite] = useState("");
  const [status, setStatus] = useState<Status>("idle");
  const [errorText, setErrorText] = useState("");
  const [successMsg, setSuccessMsg] = useState("");

  function handleFileChange(e: ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0] ?? null;
    if (file && file.size > 5 * 1024 * 1024) {
      setErrorText("Resume file must be 5 MB or smaller (PDF, DOC, or DOCX).");
      setStatus("error");
      e.target.value = "";
      setResumeFile(null);
      return;
    }
    setResumeFile(file);
  }

  async function handleSubmit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setStatus("submitting");
    setErrorText("");
    setSuccessMsg("");

    try {
      const fd = new FormData();
      fd.append("name", name.trim());
      fd.append("mobile", mobile.trim());
      fd.append("email", email.trim());
      fd.append("city", city.trim());
      fd.append("position", position);
      fd.append("experience", experience.trim());
      fd.append("current_ctc", currentCtc.trim());
      fd.append("expected_ctc", expectedCtc.trim());
      fd.append("notice_period", noticePeriod.trim());
      fd.append("cover_note", coverNote.trim());
      fd.append("website", website);
      if (resumeFile) {
        fd.append("resume", resumeFile);
      }

      const res = await fetch(`${API_BASE}/api/v1/career-applications`, {
        method: "POST",
        body: fd,
      });
      const data = await res.json();
      if (!res.ok || !data.success) {
        throw new Error(data.error || "Could not submit your application. Please try again.");
      }

      setStatus("success");
      setSuccessMsg(
        data.message ||
          "Thank you! Your job application has been submitted successfully. Our HR team will reach out soon."
      );
      setName("");
      setMobile("");
      setEmail("");
      setCity("");
      setExperience("");
      setCurrentCtc("");
      setExpectedCtc("");
      setNoticePeriod("");
      setCoverNote("");
      setResumeFile(null);
    } catch (err) {
      setStatus("error");
      setErrorText(err instanceof Error ? err.message : "Something went wrong. Please try again.");
    }
  }

  return (
    <div id="apply-form" className="bg-white p-8 md:p-10 rounded-2xl shadow-lg border border-slate-100">
      <h2 className="text-2xl font-bold text-slate-900 mb-2">Apply for a Position at Dhankund</h2>
      <p className="text-slate-600 text-sm mb-6">
        Fill in your details and attach your latest resume (PDF, DOC, or DOCX — max 5 MB).
      </p>

      <div aria-live="polite" role="status">
        {status === "success" && (
          <div className="mb-6 p-4 rounded-lg bg-green-50 border border-green-200 text-green-800 font-medium">
            {successMsg}
          </div>
        )}
        {status === "error" && (
          <div className="mb-6 p-4 rounded-lg bg-red-50 border border-red-200 text-red-700 font-medium">
            {errorText}
          </div>
        )}
      </div>

      <form onSubmit={handleSubmit} className="space-y-5">
        <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
          <div>
            <label htmlFor="career-name" className="block text-sm font-medium text-slate-700 mb-1.5">
              Full Name *
            </label>
            <input
              id="career-name"
              type="text"
              required
              value={name}
              onChange={(e) => setName(e.target.value)}
              className={inputClass}
              placeholder="Rahul Sharma"
            />
          </div>
          <div>
            <label htmlFor="career-mobile" className="block text-sm font-medium text-slate-700 mb-1.5">
              Mobile Number *
            </label>
            <input
              id="career-mobile"
              type="tel"
              required
              inputMode="numeric"
              pattern="[0-9]{10}"
              value={mobile}
              onChange={(e) => setMobile(e.target.value.replace(/\D/g, "").slice(0, 10))}
              className={inputClass}
              placeholder="9876543210"
            />
          </div>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
          <div>
            <label htmlFor="career-email" className="block text-sm font-medium text-slate-700 mb-1.5">
              Email Address *
            </label>
            <input
              id="career-email"
              type="email"
              required
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              className={inputClass}
              placeholder="rahul@example.com"
            />
          </div>
          <div>
            <label htmlFor="career-city" className="block text-sm font-medium text-slate-700 mb-1.5">
              Current City / Location *
            </label>
            <input
              id="career-city"
              type="text"
              required
              value={city}
              onChange={(e) => setCity(e.target.value)}
              className={inputClass}
              placeholder="Indore, Madhya Pradesh"
            />
          </div>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
          <div>
            <label htmlFor="career-position" className="block text-sm font-medium text-slate-700 mb-1.5">
              Position Applied For *
            </label>
            <select
              id="career-position"
              value={position}
              onChange={(e) => setPosition(e.target.value)}
              className={inputClass}
            >
              {POSITIONS.map((p) => (
                <option key={p} value={p}>
                  {p}
                </option>
              ))}
            </select>
          </div>
          <div>
            <label htmlFor="career-exp" className="block text-sm font-medium text-slate-700 mb-1.5">
              Total Experience
            </label>
            <input
              id="career-exp"
              type="text"
              value={experience}
              onChange={(e) => setExperience(e.target.value)}
              className={inputClass}
              placeholder="e.g. Fresher / 2 Years in Banking & Loans"
            />
          </div>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-3 gap-5">
          <div>
            <label htmlFor="career-curr-ctc" className="block text-sm font-medium text-slate-700 mb-1.5">
              Current Salary / CTC
            </label>
            <input
              id="career-curr-ctc"
              type="text"
              value={currentCtc}
              onChange={(e) => setCurrentCtc(e.target.value)}
              className={inputClass}
              placeholder="e.g. ₹25,000 / month"
            />
          </div>
          <div>
            <label htmlFor="career-exp-ctc" className="block text-sm font-medium text-slate-700 mb-1.5">
              Expected Salary / CTC
            </label>
            <input
              id="career-exp-ctc"
              type="text"
              value={expectedCtc}
              onChange={(e) => setExpectedCtc(e.target.value)}
              className={inputClass}
              placeholder="e.g. ₹35,000 / month"
            />
          </div>
          <div>
            <label htmlFor="career-notice" className="block text-sm font-medium text-slate-700 mb-1.5">
              Notice Period
            </label>
            <input
              id="career-notice"
              type="text"
              value={noticePeriod}
              onChange={(e) => setNoticePeriod(e.target.value)}
              className={inputClass}
              placeholder="Immediate / 15 Days / 30 Days"
            />
          </div>
        </div>

        <div>
          <label htmlFor="career-resume" className="block text-sm font-medium text-slate-700 mb-1.5">
            Upload Resume (PDF, DOC, DOCX — Max 5 MB)
          </label>
          <input
            id="career-resume"
            type="file"
            accept=".pdf,.doc,.docx,application/pdf,application/msword,application/vnd.openxmlformats-officedocument.wordprocessingml.document"
            onChange={handleFileChange}
            className="w-full px-4 py-2.5 rounded-lg border border-dashed border-slate-300 bg-slate-50 text-sm text-slate-700 file:mr-4 file:py-2 file:px-4 file:rounded-lg file:border-0 file:text-sm file:font-semibold file:bg-blue-50 file:text-primary hover:file:bg-blue-100"
          />
          {resumeFile && (
            <p className="text-xs text-emerald-700 mt-1.5 font-medium">
              Attached: {resumeFile.name} ({(resumeFile.size / 1024).toFixed(1)} KB)
            </p>
          )}
        </div>

        <div>
          <label htmlFor="career-note" className="block text-sm font-medium text-slate-700 mb-1.5">
            Brief Introduction / Why Dhankund?
          </label>
          <textarea
            id="career-note"
            rows={4}
            value={coverNote}
            onChange={(e) => setCoverNote(e.target.value)}
            className={inputClass}
            placeholder="Share your banking, loan sales, or finance background..."
          />
        </div>

        {/* Honeypot */}
        <div className="hidden" aria-hidden="true">
          <label htmlFor="career-website">Website</label>
          <input
            id="career-website"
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
          className="btn-primary w-full py-3.5 text-base font-semibold disabled:opacity-60 disabled:cursor-not-allowed"
        >
          {status === "submitting" ? "Submitting Application..." : "Submit Job Application"}
        </button>
      </form>
    </div>
  );
}
