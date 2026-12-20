"use client";

import { useState, useEffect, FormEvent, ChangeEvent } from "react";

const API_BASE = "https://api.dhankund.com";
const TOKEN_KEY = "dhankund_partner_token";
const USER_KEY = "dhankund_partner_user";

const ALLOWED_PARTNER_ROLES = new Set([
  "dsa",
  "banker",
  "connector",
  "partner",
  "builder",
  "broker",
]);

const LOAN_TYPES = [
  "Home Loan",
  "Personal Loan",
  "Business Loan",
  "Loan Against Property (LAP)",
  "Builder / Project Loan (₹5 Cr – ₹500 Cr)",
  "Working Capital / CC / OD",
  "Car / Commercial Vehicle Loan",
  "Balance Transfer + Top-Up",
  "Machinery / Equipment Loan",
  "Education Loan",
];

type PartnerUser = {
  id: string;
  name: string;
  email: string;
  role: string;
  mobile?: string;
  partnerId?: string;
  customId?: string;
  company?: string;
};

type ReferralItem = {
  id: string;
  lead_id?: string;
  friend_name?: string;
  friend_mobile?: string;
  friend_email?: string;
  loan_type?: string;
  estimated_amount?: string;
  relationship?: string;
  status?: string;
  created_at?: string;
  document_url?: string;
};

const inputClass =
  "w-full px-4 py-3 rounded-lg border border-slate-300 bg-white text-slate-900 focus:ring-2 focus:ring-primary focus:border-primary outline-none transition-all";

function isAllowedPartnerRole(role: string | undefined): boolean {
  const r = String(role || "").trim().toLowerCase();
  if (ALLOWED_PARTNER_ROLES.has(r)) return true;
  return (
    r.includes("dsa") ||
    r.includes("bank") ||
    r.includes("connector") ||
    r.includes("partner") ||
    r.includes("builder") ||
    r.includes("broker")
  );
}

export default function PartnerPortal() {
  const [token, setToken] = useState<string | null>(null);
  const [user, setUser] = useState<PartnerUser | null>(null);
  const [initializing, setInitializing] = useState(true);

  // Login form state
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [authMode, setAuthMode] = useState<"login" | "forgot">("login");
  const [authLoading, setAuthLoading] = useState(false);
  const [authError, setAuthError] = useState("");
  const [authSuccess, setAuthSuccess] = useState("");

  // Forgot Password OTP flow
  const [forgotStep, setForgotStep] = useState<1 | 2>(1);
  const [otp, setOtp] = useState("");
  const [newPassword, setNewPassword] = useState("");

  // Portal tabs
  const [activeTab, setActiveTab] = useState<"refer" | "history">("refer");

  // Refer a File form state
  const [customerName, setCustomerName] = useState("");
  const [customerMobile, setCustomerMobile] = useState("");
  const [customerEmail, setCustomerEmail] = useState("");
  const [loanType, setLoanType] = useState(LOAN_TYPES[0]);
  const [estimatedAmount, setEstimatedAmount] = useState("");
  const [remarks, setRemarks] = useState("");
  const [consentGiven, setConsentGiven] = useState(true);
  const [docFile, setDocFile] = useState<File | null>(null);
  const [submittingRef, setSubmittingRef] = useState(false);
  const [refError, setRefError] = useState("");
  const [refSuccess, setRefSuccess] = useState("");

  // Referred files history
  const [referrals, setReferrals] = useState<ReferralItem[]>([]);
  const [loadingRefs, setLoadingRefs] = useState(false);

  async function loadReferrals(authToken: string) {
    setLoadingRefs(true);
    try {
      const res = await fetch(`${API_BASE}/api/v1/me/referrals`, {
        headers: { Authorization: `Bearer ${authToken}` },
      });
      if (res.ok) {
        const list = await res.json();
        setReferrals(Array.isArray(list) ? list : []);
      }
    } catch {
      // Ignore transient network errors
    } finally {
      setLoadingRefs(false);
    }
  }

  useEffect(() => {
    async function restoreSession() {
      try {
        const storedToken = window.localStorage.getItem(TOKEN_KEY);
        const storedUser = window.localStorage.getItem(USER_KEY);
        if (storedToken && storedUser) {
          const parsed = JSON.parse(storedUser) as PartnerUser;
          const res = await fetch(`${API_BASE}/api/v1/me/profile`, {
            headers: { Authorization: `Bearer ${storedToken}` },
          });
          if (res.ok) {
            const prof = await res.json();
            if (isAllowedPartnerRole(prof.role || parsed.role)) {
              const mergedUser: PartnerUser = {
                id: prof.id || parsed.id,
                name: prof.name || parsed.name,
                email: prof.email || parsed.email,
                role: prof.role || parsed.role,
                mobile: prof.mobile || parsed.mobile,
                partnerId: prof.partnerId || prof.customId || parsed.partnerId,
                company: prof.company || prof.companyName || parsed.company,
              };
              setToken(storedToken);
              setUser(mergedUser);
              window.localStorage.setItem(USER_KEY, JSON.stringify(mergedUser));
              await loadReferrals(storedToken);
            } else {
              window.localStorage.removeItem(TOKEN_KEY);
              window.localStorage.removeItem(USER_KEY);
            }
          } else {
            window.localStorage.removeItem(TOKEN_KEY);
            window.localStorage.removeItem(USER_KEY);
          }
        }
      } catch {
        // Fresh visit
      } finally {
        setInitializing(false);
      }
    }
    restoreSession();
  }, []);

  async function handleLogin(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setAuthLoading(true);
    setAuthError("");
    setAuthSuccess("");

    try {
      const res = await fetch(`${API_BASE}/api/v1/auth/login`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: email.trim().toLowerCase(), password }),
      });
      const data = await res.json();
      if (!res.ok || !data.token || !data.user) {
        throw new Error(data.error || "Invalid email or password.");
      }
      if (!isAllowedPartnerRole(data.user.role)) {
        throw new Error(
          "This portal is exclusively for registered DSA, Banker, and Connector accounts. Please use the Dhankund App or CRM console for other roles."
        );
      }

      let fullUser: PartnerUser = {
        id: data.user.id,
        name: data.user.name || data.user.email,
        email: data.user.email,
        role: data.user.role,
        mobile: data.user.mobile || "",
      };

      try {
        const profRes = await fetch(`${API_BASE}/api/v1/me/profile`, {
          headers: { Authorization: `Bearer ${data.token}` },
        });
        if (profRes.ok) {
          const prof = await profRes.json();
          fullUser = {
            ...fullUser,
            partnerId: prof.partnerId || prof.customId,
            company: prof.company || prof.companyName,
          };
        }
      } catch {
        // Basic user object is enough
      }

      window.localStorage.setItem(TOKEN_KEY, data.token);
      window.localStorage.setItem(USER_KEY, JSON.stringify(fullUser));
      setToken(data.token);
      setUser(fullUser);
      setPassword("");
      await loadReferrals(data.token);
    } catch (err) {
      setAuthError(err instanceof Error ? err.message : "Login failed. Please try again.");
    } finally {
      setAuthLoading(false);
    }
  }

  async function handleRequestOtp(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setAuthLoading(true);
    setAuthError("");
    setAuthSuccess("");
    try {
      const res = await fetch(`${API_BASE}/api/v1/auth/forgot-password`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: email.trim().toLowerCase() }),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.error || "Could not send OTP.");
      setForgotStep(2);
      setAuthSuccess("OTP has been sent to your registered email address.");
    } catch (err) {
      setAuthError(err instanceof Error ? err.message : "Failed to send OTP.");
    } finally {
      setAuthLoading(false);
    }
  }

  async function handleResetPassword(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setAuthLoading(true);
    setAuthError("");
    setAuthSuccess("");
    try {
      const verifyRes = await fetch(`${API_BASE}/api/v1/auth/verify-otp`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: email.trim().toLowerCase(), otp: otp.trim() }),
      });
      const verifyData = await verifyRes.json();
      if (!verifyRes.ok || !verifyData.resetToken) {
        throw new Error(verifyData.error || "Invalid or expired OTP.");
      }

      const resetRes = await fetch(`${API_BASE}/api/v1/auth/reset-password`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          resetToken: verifyData.resetToken,
          newPassword: newPassword.trim(),
        }),
      });
      const resetData = await resetRes.json();
      if (!resetRes.ok) {
        throw new Error(resetData.error || "Could not update password.");
      }

      setAuthMode("login");
      setForgotStep(1);
      setOtp("");
      setNewPassword("");
      setAuthSuccess("Password updated successfully! Please sign in with your new password.");
    } catch (err) {
      setAuthError(err instanceof Error ? err.message : "Password reset failed.");
    } finally {
      setAuthLoading(false);
    }
  }

  function handleLogout() {
    window.localStorage.removeItem(TOKEN_KEY);
    window.localStorage.removeItem(USER_KEY);
    setToken(null);
    setUser(null);
    setReferrals([]);
    setRefSuccess("");
    setRefError("");
  }

  function handleDocChange(e: ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0] ?? null;
    if (file && file.size > 15 * 1024 * 1024) {
      setRefError("Document must be 15 MB or smaller.");
      e.target.value = "";
      setDocFile(null);
      return;
    }
    setDocFile(file);
  }

  async function handleReferFile(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    if (!token) return;
    setSubmittingRef(true);
    setRefError("");
    setRefSuccess("");

    try {
      let uploadedDocUrl: string | null = null;
      if (docFile) {
        const cleanName = docFile.name.replace(/[^a-zA-Z0-9._-]/g, "_").slice(0, 80);
        const key = `referrals/documents/${Date.now()}_${cleanName}`;
        const buf = await docFile.arrayBuffer();
        const upRes = await fetch(
          `${API_BASE}/api/v1/upload?filename=${encodeURIComponent(key)}`,
          {
            method: "POST",
            headers: {
              Authorization: `Bearer ${token}`,
              "Content-Type": docFile.type || "application/octet-stream",
            },
            body: buf,
          }
        );
        const upData = await upRes.json();
        if (!upRes.ok || !upData.url) {
          throw new Error(upData.error || "Document upload failed. Please try again.");
        }
        uploadedDocUrl = upData.url;
      }

      const res = await fetch(`${API_BASE}/api/v1/referrals`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({
          friend_name: customerName.trim(),
          friend_mobile: customerMobile.trim(),
          friend_email: customerEmail.trim() || null,
          loan_type: loanType,
          estimated_amount: estimatedAmount.trim(),
          relationship: remarks.trim() || `Referred via Website (${(user?.role || "Partner").toUpperCase()})`,
          document_url: uploadedDocUrl,
          consent_given: consentGiven,
        }),
      });
      const data = await res.json();
      if (!res.ok || !data.success) {
        throw new Error(data.error || "Could not submit referred file.");
      }

      setRefSuccess(
        `File referred successfully! Lead ID: ${data.lead_id || data.id}. Our Dhankund CRM team has received this case.`
      );
      setCustomerName("");
      setCustomerMobile("");
      setCustomerEmail("");
      setEstimatedAmount("");
      setRemarks("");
      setDocFile(null);
      await loadReferrals(token);
    } catch (err) {
      setRefError(err instanceof Error ? err.message : "Failed to refer file.");
    } finally {
      setSubmittingRef(false);
    }
  }

  if (initializing) {
    return (
      <div className="bg-white p-10 rounded-2xl shadow-lg border border-slate-100 text-center text-slate-600">
        Checking partner session...
      </div>
    );
  }

  // ==================== LOGIN VIEW ====================
  if (!token || !user) {
    return (
      <div className="max-w-xl mx-auto bg-white p-8 md:p-10 rounded-2xl shadow-xl border border-slate-100">
        <div className="flex flex-wrap gap-2 mb-5">
          <span className="px-3 py-1 rounded-full text-xs font-bold bg-blue-50 text-primary">DSA</span>
          <span className="px-3 py-1 rounded-full text-xs font-bold bg-emerald-50 text-emerald-700">Banker</span>
          <span className="px-3 py-1 rounded-full text-xs font-bold bg-amber-50 text-amber-800">Connector</span>
        </div>

        <h2 className="text-2xl font-bold text-slate-900 mb-2">
          {authMode === "login" ? "Partner Portal Sign In" : "Set / Reset Partner Password"}
        </h2>
        <p className="text-sm text-slate-600 mb-6">
          {authMode === "login"
            ? "Sign in with your registered Dhankund DSA, Banker, or Connector account to refer loan files and track live case status."
            : "Enter your registered email address to receive an OTP and set a new password."}
        </p>

        {authError && (
          <div className="mb-5 p-4 rounded-lg bg-red-50 border border-red-200 text-red-700 text-sm font-medium">
            {authError}
          </div>
        )}
        {authSuccess && (
          <div className="mb-5 p-4 rounded-lg bg-green-50 border border-green-200 text-green-800 text-sm font-medium">
            {authSuccess}
          </div>
        )}

        {authMode === "login" ? (
          <form onSubmit={handleLogin} className="space-y-5">
            <div>
              <label htmlFor="partner-email" className="block text-sm font-medium text-slate-700 mb-1.5">
                Registered Email Address *
              </label>
              <input
                id="partner-email"
                type="email"
                required
                autoComplete="email"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                className={inputClass}
                placeholder="partner@example.com"
              />
            </div>

            <div>
              <label htmlFor="partner-password" className="block text-sm font-medium text-slate-700 mb-1.5">
                Password *
              </label>
              <input
                id="partner-password"
                type="password"
                required
                autoComplete="current-password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                className={inputClass}
                placeholder="Enter your password"
              />
            </div>

            <button
              type="submit"
              disabled={authLoading}
              className="btn-primary w-full py-3.5 font-semibold disabled:opacity-60"
            >
              {authLoading ? "Signing In..." : "Sign In to Partner Portal"}
            </button>

            <div className="flex justify-between items-center pt-2 text-sm">
              <button
                type="button"
                onClick={() => {
                  setAuthMode("forgot");
                  setAuthError("");
                  setAuthSuccess("");
                }}
                className="text-primary font-semibold hover:underline"
              >
                Forgot / First-Time Password?
              </button>
              <a
                href="https://play.google.com/store/apps/details?id=com.dhankund.banker"
                target="_blank"
                rel="noopener noreferrer"
                className="text-slate-600 hover:text-primary font-medium"
              >
                New Partner? Get App &rarr;
              </a>
            </div>
          </form>
        ) : forgotStep === 1 ? (
          <form onSubmit={handleRequestOtp} className="space-y-5">
            <div>
              <label htmlFor="forgot-email" className="block text-sm font-medium text-slate-700 mb-1.5">
                Registered Email Address *
              </label>
              <input
                id="forgot-email"
                type="email"
                required
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                className={inputClass}
                placeholder="partner@example.com"
              />
            </div>
            <button type="submit" disabled={authLoading} className="btn-primary w-full py-3.5 font-semibold">
              {authLoading ? "Sending OTP..." : "Send OTP"}
            </button>
            <button
              type="button"
              onClick={() => {
                setAuthMode("login");
                setAuthError("");
              }}
              className="w-full text-sm text-slate-600 hover:text-primary font-medium"
            >
              &larr; Back to Login
            </button>
          </form>
        ) : (
          <form onSubmit={handleResetPassword} className="space-y-5">
            <div>
              <label htmlFor="forgot-otp" className="block text-sm font-medium text-slate-700 mb-1.5">
                6-Digit OTP *
              </label>
              <input
                id="forgot-otp"
                type="text"
                required
                value={otp}
                onChange={(e) => setOtp(e.target.value)}
                className={inputClass}
                placeholder="Enter OTP from email"
              />
            </div>
            <div>
              <label htmlFor="forgot-new-pwd" className="block text-sm font-medium text-slate-700 mb-1.5">
                New Password (min 6 characters) *
              </label>
              <input
                id="forgot-new-pwd"
                type="password"
                required
                minLength={6}
                value={newPassword}
                onChange={(e) => setNewPassword(e.target.value)}
                className={inputClass}
                placeholder="Choose a strong password"
              />
            </div>
            <button type="submit" disabled={authLoading} className="btn-primary w-full py-3.5 font-semibold">
              {authLoading ? "Updating Password..." : "Verify OTP & Set Password"}
            </button>
            <button
              type="button"
              onClick={() => {
                setForgotStep(1);
                setAuthError("");
              }}
              className="w-full text-sm text-slate-600 hover:text-primary font-medium"
            >
              &larr; Change Email
            </button>
          </form>
        )}
      </div>
    );
  }

  // ==================== LOGGED-IN PARTNER DASHBOARD ====================
  return (
    <div className="space-y-8">
      {/* Partner Header Banner */}
      <div className="bg-gradient-to-r from-[#093a7a] to-[#1e40af] text-white p-6 md:p-8 rounded-2xl shadow-lg flex flex-col md:flex-row md:items-center justify-between gap-4">
        <div>
          <div className="flex flex-wrap items-center gap-2 mb-2">
            <span className="px-3 py-1 rounded-full text-xs font-bold bg-white/20 uppercase tracking-wide">
              {user.role}
            </span>
            {user.partnerId && (
              <span className="px-3 py-1 rounded-full text-xs font-bold bg-emerald-400/20 text-emerald-100">
                ID: {user.partnerId}
              </span>
            )}
          </div>
          <h2 className="text-2xl font-extrabold">{user.name}</h2>
          <p className="text-blue-100 text-sm">
            {user.email}
            {user.company ? ` • ${user.company}` : ""}
          </p>
        </div>

        <div className="flex items-center gap-3">
          <div className="bg-white/15 px-4 py-2 rounded-xl text-center">
            <div className="text-xl font-extrabold">{referrals.length}</div>
            <div className="text-xs text-blue-100">Referred Files</div>
          </div>
          <button
            type="button"
            onClick={handleLogout}
            className="px-4 py-2.5 rounded-xl bg-white text-primary font-semibold text-sm hover:bg-blue-50 transition-colors"
          >
            Sign Out
          </button>
        </div>
      </div>

      {/* Portal Tabs */}
      <div className="flex gap-3 border-b border-slate-200 pb-3">
        <button
          type="button"
          onClick={() => setActiveTab("refer")}
          className={`px-5 py-2.5 rounded-lg text-sm font-bold transition-colors ${
            activeTab === "refer"
              ? "bg-primary text-white shadow-sm"
              : "bg-white text-slate-700 border border-slate-200 hover:border-primary"
          }`}
        >
          + Refer a Loan File
        </button>
        <button
          type="button"
          onClick={() => {
            setActiveTab("history");
            if (token) loadReferrals(token);
          }}
          className={`px-5 py-2.5 rounded-lg text-sm font-bold transition-colors ${
            activeTab === "history"
              ? "bg-primary text-white shadow-sm"
              : "bg-white text-slate-700 border border-slate-200 hover:border-primary"
          }`}
        >
          My Referred Files ({referrals.length})
        </button>
      </div>

      {/* Tab 1: Refer a File */}
      {activeTab === "refer" && (
        <div className="bg-white p-8 md:p-10 rounded-2xl shadow-lg border border-slate-100">
          <h3 className="text-2xl font-bold text-slate-900 mb-2">Refer Customer File to Dhankund</h3>
          <p className="text-sm text-slate-600 mb-6">
            Submit customer details and optional loan documents (KYC, Banking, ITR, Property Papers).
            Your case will be logged directly into Dhankund CRM with an instant Lead ID.
          </p>

          {refSuccess && (
            <div className="mb-6 p-4 rounded-lg bg-green-50 border border-green-200 text-green-800 font-medium">
              {refSuccess}
            </div>
          )}
          {refError && (
            <div className="mb-6 p-4 rounded-lg bg-red-50 border border-red-200 text-red-700 font-medium">
              {refError}
            </div>
          )}

          <form onSubmit={handleReferFile} className="space-y-5">
            <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
              <div>
                <label htmlFor="ref-cust-name" className="block text-sm font-medium text-slate-700 mb-1.5">
                  Customer Full Name *
                </label>
                <input
                  id="ref-cust-name"
                  type="text"
                  required
                  value={customerName}
                  onChange={(e) => setCustomerName(e.target.value)}
                  className={inputClass}
                  placeholder="Amit Verma"
                />
              </div>
              <div>
                <label htmlFor="ref-cust-mobile" className="block text-sm font-medium text-slate-700 mb-1.5">
                  Customer Mobile Number *
                </label>
                <input
                  id="ref-cust-mobile"
                  type="tel"
                  required
                  inputMode="numeric"
                  pattern="[0-9]{10}"
                  value={customerMobile}
                  onChange={(e) => setCustomerMobile(e.target.value.replace(/\D/g, "").slice(0, 10))}
                  className={inputClass}
                  placeholder="9876543210"
                />
              </div>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
              <div>
                <label htmlFor="ref-cust-email" className="block text-sm font-medium text-slate-700 mb-1.5">
                  Customer Email (Optional)
                </label>
                <input
                  id="ref-cust-email"
                  type="email"
                  value={customerEmail}
                  onChange={(e) => setCustomerEmail(e.target.value)}
                  className={inputClass}
                  placeholder="customer@example.com"
                />
              </div>
              <div>
                <label htmlFor="ref-loan-type" className="block text-sm font-medium text-slate-700 mb-1.5">
                  Loan Product / Category *
                </label>
                <select
                  id="ref-loan-type"
                  value={loanType}
                  onChange={(e) => setLoanType(e.target.value)}
                  className={inputClass}
                >
                  {LOAN_TYPES.map((lt) => (
                    <option key={lt} value={lt}>
                      {lt}
                    </option>
                  ))}
                </select>
              </div>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
              <div>
                <label htmlFor="ref-amount" className="block text-sm font-medium text-slate-700 mb-1.5">
                  Estimated Loan Amount (₹) *
                </label>
                <input
                  id="ref-amount"
                  type="text"
                  required
                  value={estimatedAmount}
                  onChange={(e) => setEstimatedAmount(e.target.value)}
                  className={inputClass}
                  placeholder="e.g. ₹25,00,000 or 2.5 Cr"
                />
              </div>
              <div>
                <label htmlFor="ref-doc" className="block text-sm font-medium text-slate-700 mb-1.5">
                  Attach File / Documents (PDF, JPG, PNG — Optional)
                </label>
                <input
                  id="ref-doc"
                  type="file"
                  accept=".pdf,.jpg,.jpeg,.png,.doc,.docx"
                  onChange={handleDocChange}
                  className="w-full px-4 py-2.5 rounded-lg border border-dashed border-slate-300 bg-slate-50 text-sm text-slate-700 file:mr-4 file:py-1.5 file:px-3 file:rounded-lg file:border-0 file:text-xs file:font-semibold file:bg-blue-50 file:text-primary"
                />
                {docFile && (
                  <p className="text-xs text-emerald-700 mt-1 font-medium">
                    Attached: {docFile.name}
                  </p>
                )}
              </div>
            </div>

            <div>
              <label htmlFor="ref-remarks" className="block text-sm font-medium text-slate-700 mb-1.5">
                Case Remarks / Customer Profile Notes
              </label>
              <textarea
                id="ref-remarks"
                rows={3}
                value={remarks}
                onChange={(e) => setRemarks(e.target.value)}
                className={inputClass}
                placeholder="City, CIBIL score, salary/business turnover, preferred bank, or special notes..."
              />
            </div>

            <label className="flex items-start gap-2.5 text-sm text-slate-700 cursor-pointer">
              <input
                type="checkbox"
                required
                checked={consentGiven}
                onChange={(e) => setConsentGiven(e.target.checked)}
                className="mt-1 h-4 w-4 accent-primary"
              />
              <span>
                I confirm that the customer has consented to share their loan enquiry details with
                Dhankund Global Private Limited for processing.
              </span>
            </label>

            <button
              type="submit"
              disabled={submittingRef}
              className="btn-primary w-full py-3.5 text-base font-semibold disabled:opacity-60"
            >
              {submittingRef ? "Submitting Referred File..." : "Refer File to Dhankund"}
            </button>
          </form>
        </div>
      )}

      {/* Tab 2: My Referred Files */}
      {activeTab === "history" && (
        <div className="bg-white p-6 md:p-8 rounded-2xl shadow-lg border border-slate-100">
          <div className="flex justify-between items-center mb-5">
            <h3 className="text-xl font-bold text-slate-900">Your Referred Loan Files</h3>
            <button
              type="button"
              onClick={() => token && loadReferrals(token)}
              className="text-sm font-semibold text-primary hover:underline"
            >
              Refresh Status
            </button>
          </div>

          {loadingRefs ? (
            <p className="text-slate-500 text-sm py-8 text-center">Loading your referred files...</p>
          ) : referrals.length === 0 ? (
            <div className="text-center py-10 text-slate-500">
              <p className="mb-4">You have not referred any files yet.</p>
              <button
                type="button"
                onClick={() => setActiveTab("refer")}
                className="btn-primary px-5 py-2.5 text-sm"
              >
                Refer Your First File
              </button>
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left border-collapse text-sm">
                <thead>
                  <tr className="border-b border-slate-200 text-slate-600 bg-slate-50">
                    <th className="py-3 px-4 font-semibold">Lead ID</th>
                    <th className="py-3 px-4 font-semibold">Customer</th>
                    <th className="py-3 px-4 font-semibold">Loan Type</th>
                    <th className="py-3 px-4 font-semibold">Amount</th>
                    <th className="py-3 px-4 font-semibold">Status</th>
                    <th className="py-3 px-4 font-semibold">Date</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {referrals.map((r) => (
                    <tr key={r.id} className="hover:bg-slate-50">
                      <td className="py-3 px-4 font-mono font-semibold text-primary">
                        {r.lead_id || r.id.slice(0, 8)}
                      </td>
                      <td className="py-3 px-4">
                        <div className="font-semibold text-slate-900">{r.friend_name || "-"}</div>
                        <div className="text-xs text-slate-500">{r.friend_mobile || ""}</div>
                      </td>
                      <td className="py-3 px-4 text-slate-700">{r.loan_type || "-"}</td>
                      <td className="py-3 px-4 font-semibold text-slate-900">
                        {r.estimated_amount || "-"}
                      </td>
                      <td className="py-3 px-4">
                        <span className="px-2.5 py-1 rounded-full text-xs font-bold bg-blue-50 text-primary">
                          {r.status || "Invited"}
                        </span>
                      </td>
                      <td className="py-3 px-4 text-slate-500">
                        {(r.created_at || "").slice(0, 10) || "-"}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      )}
    </div>
  );
}
