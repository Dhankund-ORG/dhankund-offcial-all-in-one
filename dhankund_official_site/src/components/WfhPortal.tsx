"use client";

import { ChangeEvent, FormEvent, useEffect, useState } from "react";
import WfhIncomeCalculator, {
  WFH_COMMISSION_PRODUCTS,
  formatInr,
} from "./WfhIncomeCalculator";
import WfhIdCard from "./WfhIdCard";

const API_BASE = "https://api.dhankund.com";
const WFH_TOKEN_KEY = "dhankund_wfh_token";
const PLAY_STORE_URL =
  "https://play.google.com/store/apps/details?id=com.dhankund.banker";

const LEAD_SOURCES = [
  "Local Area",
  "Calling",
  "WhatsApp",
  "Offline Visit",
  "Reference",
  "Social Media",
];

const LEAD_STATUSES = [
  "New",
  "Follow-up",
  "Interested",
  "Referred",
  "Not Interested",
];

type WfhUser = {
  id: string;
  name: string;
  email: string;
  mobile: string;
  role: string;
  custom_id?: string;
  designation?: string;
  profile_picture_url?: string | null;
};

type WfhProfile = {
  user_id: string;
  work_mode: "job" | "partner";
  wfh_code: string;
  city?: string | null;
  state?: string | null;
  pincode?: string | null;
  qualification?: string | null;
  photo_url?: string | null;
  designation?: string | null;
  joined_at?: string;
};

type WfhAttendanceRow = {
  id: string;
  attendance_date: string;
  check_in_at?: string | null;
  check_out_at?: string | null;
  status: string;
  work_summary?: string | null;
};

type WfhLeadRow = {
  id: string;
  lead_name: string;
  mobile_no: string;
  city?: string | null;
  loan_type: string;
  loan_amount?: string | null;
  source?: string | null;
  status: string;
  next_followup_at?: string | null;
  notes?: string | null;
  referred_referral_id?: string | null;
  referred_lead_id?: string | null;
  created_at?: string;
};

type ReferralRow = {
  id: string;
  lead_id?: string;
  friend_name?: string;
  friend_mobile?: string;
  loan_type?: string;
  estimated_amount?: string;
  status?: string;
  created_at?: string;
};

type WfhStats = {
  month_attendance_days: number;
  total_leads: number;
  total_referrals: number;
  disbursed_cases: number;
  disbursed_volume: number;
  estimated_commission: number;
};

const inputCls =
  "w-full px-3.5 py-2.5 rounded-xl border border-slate-300 bg-white text-slate-900 text-sm focus:ring-2 focus:ring-primary focus:border-primary outline-none";

function resolveApiMediaUrl(raw?: string | null): string | null {
  if (!raw) return null;
  const s = raw.trim();
  if (!s) return null;
  if (s.startsWith("http://") || s.startsWith("https://")) return s;
  if (s.startsWith("/")) return `${API_BASE}${s}`;
  return `${API_BASE}/api/v1/download/${encodeURIComponent(s)}`;
}

function formatTimeIst(iso?: string | null): string {
  if (!iso) return "—";
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return iso;
  return d.toLocaleTimeString("en-IN", { hour: "2-digit", minute: "2-digit", hour12: true });
}

function expectedCommissionFor(loanType?: string, amountStr?: string): number {
  const amt = Number(String(amountStr || 0).replace(/[^0-9.]/g, "")) || 0;
  const lt = String(loanType || "").toLowerCase();
  let rate = 0.0125;
  if (lt.includes("business") || lt.includes("personal")) rate = 0.0125;
  else if (lt.includes("mortgage") || lt.includes("lap")) rate = 0.006;
  else if (lt.includes("home") || lt.includes("car")) rate = 0.004;
  return Math.round(amt * rate);
}

export default function WfhPortal() {
  const [token, setToken] = useState<string | null>(null);
  const [user, setUser] = useState<WfhUser | null>(null);
  const [profile, setProfile] = useState<WfhProfile | null>(null);
  const [todayIst, setTodayIst] = useState<string>("");
  const [todayAtt, setTodayAtt] = useState<WfhAttendanceRow | null>(null);
  const [attendanceList, setAttendanceList] = useState<WfhAttendanceRow[]>([]);
  const [leads, setLeads] = useState<WfhLeadRow[]>([]);
  const [referrals, setReferrals] = useState<ReferralRow[]>([]);
  const [stats, setStats] = useState<WfhStats>({
    month_attendance_days: 0,
    total_leads: 0,
    total_referrals: 0,
    disbursed_cases: 0,
    disbursed_volume: 0,
    estimated_commission: 0,
  });

  const [booting, setBooting] = useState(true);
  const [authTab, setAuthTab] = useState<"register" | "login">("register");
  const [authLoading, setAuthLoading] = useState(false);
  const [authError, setAuthError] = useState("");
  const [bannerMsg, setBannerMsg] = useState("");

  // Registration form
  const [regMode, setRegMode] = useState<"job" | "partner">("job");
  const [regName, setRegName] = useState("");
  const [regMobile, setRegMobile] = useState("");
  const [regEmail, setRegEmail] = useState("");
  const [regCity, setRegCity] = useState("");
  const [regState, setRegState] = useState("");
  const [regPincode, setRegPincode] = useState("");
  const [regQualification, setRegQualification] = useState("");
  const [regPassword, setRegPassword] = useState("");

  // Login form
  const [loginEmail, setLoginEmail] = useState("");
  const [loginPassword, setLoginPassword] = useState("");

  // Portal workspace tabs
  const [portalTab, setPortalTab] = useState<
    "attendance" | "leads" | "referrals" | "calculator" | "idcard"
  >("attendance");

  // Attendance summary
  const [workSummary, setWorkSummary] = useState("");
  const [attBusy, setAttBusy] = useState(false);

  // Add Daily Lead form
  const [leadName, setLeadName] = useState("");
  const [leadMobile, setLeadMobile] = useState("");
  const [leadCity, setLeadCity] = useState("");
  const [leadLoanType, setLeadLoanType] = useState(WFH_COMMISSION_PRODUCTS[0].name);
  const [leadAmount, setLeadAmount] = useState("");
  const [leadSource, setLeadSource] = useState(LEAD_SOURCES[0]);
  const [leadFollowup, setLeadFollowup] = useState("");
  const [leadNotes, setLeadNotes] = useState("");
  const [leadBusy, setLeadBusy] = useState(false);
  const [leadFilter, setLeadFilter] = useState("All");
  const [referringId, setReferringId] = useState<string | null>(null);

  // Profile / Photo upload
  const [profCity, setProfCity] = useState("");
  const [profState, setProfState] = useState("");
  const [profMobile, setProfMobile] = useState("");
  const [profBusy, setProfBusy] = useState(false);
  const [uploadingPhoto, setUploadingPhoto] = useState(false);

  async function fetchPortalData(authToken: string) {
    const res = await fetch(`${API_BASE}/api/v1/wfh/me`, {
      headers: { Authorization: `Bearer ${authToken}` },
    });
    if (!res.ok) {
      throw new Error("Session expired");
    }
    const data = await res.json();
    setUser(data.user);
    setProfile(data.profile);
    setTodayIst(data.today_ist || "");
    setTodayAtt(data.today_attendance || null);
    setAttendanceList(Array.isArray(data.attendance) ? data.attendance : []);
    setLeads(Array.isArray(data.leads) ? data.leads : []);
    setReferrals(Array.isArray(data.referrals) ? data.referrals : []);
    if (data.stats) setStats(data.stats);
    setProfCity(data.profile?.city || "");
    setProfState(data.profile?.state || "");
    setProfMobile(data.user?.mobile || "");
    setWorkSummary(data.today_attendance?.work_summary || "");
  }

  useEffect(() => {
    async function restore() {
      try {
        const saved = window.localStorage.getItem(WFH_TOKEN_KEY);
        if (saved) {
          await fetchPortalData(saved);
          setToken(saved);
        }
      } catch {
        window.localStorage.removeItem(WFH_TOKEN_KEY);
      } finally {
        setBooting(false);
      }
    }
    restore();
  }, []);

  async function handleRegister(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setAuthLoading(true);
    setAuthError("");
    setBannerMsg("");
    try {
      const res = await fetch(`${API_BASE}/api/v1/wfh/register`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          name: regName.trim(),
          mobile: regMobile.trim(),
          email: regEmail.trim().toLowerCase(),
          password: regPassword,
          work_mode: regMode,
          city: regCity.trim(),
          state: regState.trim(),
          pincode: regPincode.trim(),
          qualification: regQualification.trim(),
        }),
      });
      const data = await res.json();
      if (!res.ok || !data.token) {
        throw new Error(data.error || "Registration failed. Please check details.");
      }
      window.localStorage.setItem(WFH_TOKEN_KEY, data.token);
      setToken(data.token);
      await fetchPortalData(data.token);
      setPortalTab(regMode === "job" ? "attendance" : "leads");
      setBannerMsg(
        `Welcome to Dhankund Global! Your Official WFH ID ${data.profile?.wfh_code || ""} is now active.`
      );
    } catch (err) {
      setAuthError(err instanceof Error ? err.message : "Could not complete registration.");
    } finally {
      setAuthLoading(false);
    }
  }

  async function handleLogin(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setAuthLoading(true);
    setAuthError("");
    setBannerMsg("");
    try {
      const res = await fetch(`${API_BASE}/api/v1/wfh/login`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          email: loginEmail.trim().toLowerCase(),
          password: loginPassword,
        }),
      });
      const data = await res.json();
      if (!res.ok || !data.token) {
        throw new Error(data.error || "Invalid email or password.");
      }
      window.localStorage.setItem(WFH_TOKEN_KEY, data.token);
      setToken(data.token);
      setLoginPassword("");
      await fetchPortalData(data.token);
    } catch (err) {
      setAuthError(err instanceof Error ? err.message : "Login failed.");
    } finally {
      setAuthLoading(false);
    }
  }

  function handleLogout() {
    window.localStorage.removeItem(WFH_TOKEN_KEY);
    setToken(null);
    setUser(null);
    setProfile(null);
    setLeads([]);
    setReferrals([]);
    setAttendanceList([]);
    setBannerMsg("");
  }

  async function handleCheckIn() {
    if (!token || attBusy) return;
    setAttBusy(true);
    setBannerMsg("");
    try {
      const res = await fetch(`${API_BASE}/api/v1/wfh/attendance/check-in`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({ work_summary: workSummary.trim() }),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.error || "Check-In failed");
      await fetchPortalData(token);
      setBannerMsg("Today's Work From Home Attendance Check-In marked successfully!");
    } catch (err) {
      setBannerMsg(err instanceof Error ? err.message : "Check-In failed.");
    } finally {
      setAttBusy(false);
    }
  }

  async function handleCheckOut() {
    if (!token || attBusy) return;
    setAttBusy(true);
    setBannerMsg("");
    try {
      const res = await fetch(`${API_BASE}/api/v1/wfh/attendance/check-out`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({ work_summary: workSummary.trim() }),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.error || "Check-Out failed");
      await fetchPortalData(token);
      setBannerMsg("Today's Check-Out & Work Summary saved!");
    } catch (err) {
      setBannerMsg(err instanceof Error ? err.message : "Check-Out failed.");
    } finally {
      setAttBusy(false);
    }
  }

  async function handleAddLead(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    if (!token || leadBusy) return;
    setLeadBusy(true);
    setBannerMsg("");
    try {
      const res = await fetch(`${API_BASE}/api/v1/wfh/leads`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({
          lead_name: leadName.trim(),
          mobile_no: leadMobile.trim(),
          city: leadCity.trim(),
          loan_type: leadLoanType,
          loan_amount: leadAmount.trim(),
          source: leadSource,
          next_followup_at: leadFollowup || null,
          notes: leadNotes.trim(),
        }),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.error || "Could not add lead.");
      setLeadName("");
      setLeadMobile("");
      setLeadCity("");
      setLeadAmount("");
      setLeadFollowup("");
      setLeadNotes("");
      await fetchPortalData(token);
      setBannerMsg("Daily lead saved to your personal CRM desk!");
    } catch (err) {
      setBannerMsg(err instanceof Error ? err.message : "Could not add lead.");
    } finally {
      setLeadBusy(false);
    }
  }

  async function handleUpdateLeadStatus(id: string, status: string) {
    if (!token) return;
    try {
      await fetch(`${API_BASE}/api/v1/wfh/leads/${id}`, {
        method: "PUT",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({ status }),
      });
      await fetchPortalData(token);
    } catch {
      // ignore
    }
  }

  async function handleDeleteLead(id: string) {
    if (!token) return;
    try {
      await fetch(`${API_BASE}/api/v1/wfh/leads/${id}`, {
        method: "DELETE",
        headers: { Authorization: `Bearer ${token}` },
      });
      await fetchPortalData(token);
    } catch {
      // ignore
    }
  }

  async function handleReferLeadToDhankund(id: string) {
    if (!token || referringId) return;
    setReferringId(id);
    setBannerMsg("");
    try {
      const res = await fetch(`${API_BASE}/api/v1/wfh/leads/${id}/refer`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({}),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.error || "Could not refer lead.");
      await fetchPortalData(token);
      setBannerMsg(
        `Lead referred to Dhankund Loan Desk! Official Tracking Lead ID: ${data.lead_id || ""}`
      );
    } catch (err) {
      setBannerMsg(err instanceof Error ? err.message : "Referral submission failed.");
    } finally {
      setReferringId(null);
    }
  }

  async function handleSwitchMode(nextMode: "job" | "partner") {
    if (!token || profBusy) return;
    setProfBusy(true);
    try {
      const res = await fetch(`${API_BASE}/api/v1/wfh/profile`, {
        method: "PUT",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({ work_mode: nextMode }),
      });
      if (res.ok) {
        await fetchPortalData(token);
        setBannerMsg(
          nextMode === "job"
            ? "Switched to Work From Home Job Mode! Daily Attendance, Salary Slabs & Offline Employee ID Card unlocked."
            : "Switched to Work From Home Partner Mode (Flexible Commission Only)."
        );
      }
    } finally {
      setProfBusy(false);
    }
  }

  async function handleSaveProfile(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    if (!token || profBusy) return;
    setProfBusy(true);
    try {
      const res = await fetch(`${API_BASE}/api/v1/wfh/profile`, {
        method: "PUT",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({
          mobile: profMobile.trim(),
          city: profCity.trim(),
          state: profState.trim(),
        }),
      });
      if (res.ok) {
        await fetchPortalData(token);
        setBannerMsg("Profile & ID Card details updated!");
      }
    } finally {
      setProfBusy(false);
    }
  }

  async function handlePhotoUpload(e: ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file || !token) return;
    if (file.size > 5 * 1024 * 1024) {
      setBannerMsg("Photo must be under 5 MB.");
      return;
    }
    setUploadingPhoto(true);
    try {
      const ext = file.name.split(".").pop()?.toLowerCase() || "jpg";
      const safeExt = ["png", "jpg", "jpeg", "webp"].includes(ext) ? ext : "jpg";
      const key = `profile_pictures/wfh_${user?.id || "emp"}_${Date.now()}.${safeExt}`;
      const uploadRes = await fetch(
        `${API_BASE}/api/v1/upload?filename=${encodeURIComponent(key)}`,
        {
          method: "POST",
          headers: {
            "Content-Type": file.type || "image/jpeg",
            Authorization: `Bearer ${token}`,
          },
          body: await file.arrayBuffer(),
        }
      );
      const upData = await uploadRes.json();
      if (!uploadRes.ok || !upData.url) {
        throw new Error(upData.error || "Photo upload failed");
      }
      await fetch(`${API_BASE}/api/v1/wfh/profile`, {
        method: "PUT",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({ photo_url: upData.url }),
      });
      await fetchPortalData(token);
      setBannerMsg("ID Card photo uploaded successfully!");
    } catch (err) {
      setBannerMsg(err instanceof Error ? err.message : "Could not upload photo.");
    } finally {
      setUploadingPhoto(false);
    }
  }

  if (booting) {
    return (
      <div className="bg-white rounded-2xl border border-slate-200 p-10 text-center text-slate-500">
        Loading Dhankund Work From Home Portal...
      </div>
    );
  }

  // ---------- UNAUTHENTICATED: REGISTER & LOGIN ----------
  if (!token || !user || !profile) {
    return (
      <div id="wfh-portal" className="bg-white rounded-2xl border border-slate-200 shadow-md overflow-hidden">
        <div className="border-b border-slate-200 bg-slate-50 px-6 py-4 flex flex-wrap items-center justify-between gap-3">
          <div>
            <h3 className="text-xl font-extrabold text-slate-900">
              Start Your Work From Home Journey — Free Registration &amp; Login
            </h3>
            <p className="text-xs text-slate-600">
              ₹0 Investment • Instant Official WFH ID Generation • Same Login Works on Dhankund Mobile App
            </p>
          </div>
          <div className="inline-flex rounded-xl bg-slate-200 p-1">
            <button
              type="button"
              onClick={() => {
                setAuthTab("register");
                setAuthError("");
              }}
              className={`px-4 py-2 rounded-lg text-xs sm:text-sm font-bold transition-all ${
                authTab === "register"
                  ? "bg-primary text-white shadow-sm"
                  : "text-slate-700 hover:text-slate-900"
              }`}
            >
              New Registration
            </button>
            <button
              type="button"
              onClick={() => {
                setAuthTab("login");
                setAuthError("");
              }}
              className={`px-4 py-2 rounded-lg text-xs sm:text-sm font-bold transition-all ${
                authTab === "login"
                  ? "bg-primary text-white shadow-sm"
                  : "text-slate-700 hover:text-slate-900"
              }`}
            >
              Member Login
            </button>
          </div>
        </div>

        <div className="p-6">
          {authError && (
            <div className="mb-4 p-3.5 rounded-xl bg-red-50 border border-red-200 text-red-800 text-sm font-semibold">
              {authError}
            </div>
          )}

          {authTab === "register" ? (
            <form onSubmit={handleRegister} className="space-y-5">
              {/* Mode Selector */}
              <div>
                <label className="block text-sm font-extrabold text-slate-800 mb-2">
                  Select Your Work Mode *
                </label>
                <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                  <button
                    type="button"
                    onClick={() => setRegMode("job")}
                    className={`text-left p-4 rounded-xl border-2 transition-all ${
                      regMode === "job"
                        ? "border-emerald-500 bg-emerald-50/70 ring-2 ring-emerald-200"
                        : "border-slate-200 bg-white hover:border-emerald-300"
                    }`}
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span className="text-base font-extrabold text-slate-900">
                        Work From Home Job
                      </span>
                      <span className="px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-emerald-600 text-white">
                        ★ HIGHEST BENEFITS
                      </span>
                    </div>
                    <p className="text-xs text-slate-600 mt-1.5 leading-relaxed">
                      Official Offline / Remote Employee ID Card, Daily Attendance, Continuity Bonus (₹2,000), Monthly Target Salary Slabs (up to ₹30,000) + 1.25% Commission + Personal Daily Leads CRM.
                    </p>
                  </button>

                  <button
                    type="button"
                    onClick={() => setRegMode("partner")}
                    className={`text-left p-4 rounded-xl border-2 transition-all ${
                      regMode === "partner"
                        ? "border-primary bg-blue-50/60 ring-2 ring-blue-200"
                        : "border-slate-200 bg-white hover:border-primary/50"
                    }`}
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span className="text-base font-extrabold text-slate-900">
                        Work From Home Partner
                      </span>
                      <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-blue-100 text-primary">
                        FLEXIBLE
                      </span>
                    </div>
                    <p className="text-xs text-slate-600 mt-1.5 leading-relaxed">
                      Zero daily attendance obligation. Refer clients from your local area or network anytime and earn up to 1.25% direct commission on loan disbursement.
                    </p>
                  </button>
                </div>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div>
                  <label className="block text-xs font-bold text-slate-700 mb-1">Full Name *</label>
                  <input
                    required
                    value={regName}
                    onChange={(e) => setRegName(e.target.value)}
                    placeholder="e.g. Sunita Sharma"
                    className={inputCls}
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-slate-700 mb-1">Mobile Number (WhatsApp) *</label>
                  <input
                    required
                    type="tel"
                    value={regMobile}
                    onChange={(e) => setRegMobile(e.target.value)}
                    placeholder="10-digit mobile number"
                    className={inputCls}
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-slate-700 mb-1">Email Address *</label>
                  <input
                    required
                    type="email"
                    value={regEmail}
                    onChange={(e) => setRegEmail(e.target.value)}
                    placeholder="you@example.com"
                    className={inputCls}
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-slate-700 mb-1">Create Password *</label>
                  <input
                    required
                    minLength={6}
                    type="password"
                    value={regPassword}
                    onChange={(e) => setRegPassword(e.target.value)}
                    placeholder="Minimum 6 characters"
                    className={inputCls}
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-slate-700 mb-1">City *</label>
                  <input
                    required
                    value={regCity}
                    onChange={(e) => setRegCity(e.target.value)}
                    placeholder="e.g. Indore, Bhopal, Jaipur, Pune"
                    className={inputCls}
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-slate-700 mb-1">State *</label>
                  <input
                    required
                    value={regState}
                    onChange={(e) => setRegState(e.target.value)}
                    placeholder="e.g. Madhya Pradesh"
                    className={inputCls}
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-slate-700 mb-1">Pincode</label>
                  <input
                    value={regPincode}
                    onChange={(e) => setRegPincode(e.target.value)}
                    placeholder="e.g. 452010"
                    className={inputCls}
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold text-slate-700 mb-1">Qualification / Background (Optional)</label>
                  <input
                    value={regQualification}
                    onChange={(e) => setRegQualification(e.target.value)}
                    placeholder="e.g. Graduate, Homemaker, Student, Ex-Banker"
                    className={inputCls}
                  />
                </div>
              </div>

              <button
                type="submit"
                disabled={authLoading}
                className="w-full py-3.5 px-6 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white font-extrabold text-sm sm:text-base shadow-sm transition-colors disabled:opacity-60"
              >
                {authLoading
                  ? "Creating Your Official WFH Account..."
                  : regMode === "job"
                  ? "Register Free for Work From Home Job & Get Official ID Card →"
                  : "Register Free as Work From Home Partner →"}
              </button>
            </form>
          ) : (
            <form onSubmit={handleLogin} className="max-w-md mx-auto space-y-4 py-4">
              <div>
                <label className="block text-xs font-bold text-slate-700 mb-1">Registered Email *</label>
                <input
                  required
                  type="email"
                  value={loginEmail}
                  onChange={(e) => setLoginEmail(e.target.value)}
                  placeholder="you@example.com"
                  className={inputCls}
                />
              </div>
              <div>
                <label className="block text-xs font-bold text-slate-700 mb-1">Password *</label>
                <input
                  required
                  type="password"
                  value={loginPassword}
                  onChange={(e) => setLoginPassword(e.target.value)}
                  placeholder="Enter your password"
                  className={inputCls}
                />
              </div>
              <button
                type="submit"
                disabled={authLoading}
                className="w-full py-3 px-6 rounded-xl bg-primary hover:bg-blue-900 text-white font-extrabold text-sm shadow-sm transition-colors disabled:opacity-60"
              >
                {authLoading ? "Signing In..." : "Sign In to WFH Portal"}
              </button>
            </form>
          )}
        </div>
      </div>
    );
  }

  // ---------- AUTHENTICATED WFH WORKSPACE PORTAL ----------
  const isJob = profile.work_mode === "job";
  const filteredLeads =
    leadFilter === "All"
      ? leads
      : leads.filter((l) => l.status.toLowerCase() === leadFilter.toLowerCase());
  const resolvedPhotoUrl = resolveApiMediaUrl(profile.photo_url || user.profile_picture_url);
  const attProgressPct = Math.min(100, Math.round((stats.month_attendance_days / 22) * 100));

  return (
    <div id="wfh-portal" className="space-y-6">
      {/* Top Workspace Header */}
      <div className="bg-gradient-to-r from-primary via-blue-900 to-slate-900 text-white rounded-2xl p-6 shadow-md">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div>
            <div className="flex flex-wrap items-center gap-2">
              <span
                className={`px-3 py-1 rounded-full text-xs font-extrabold ${
                  isJob ? "bg-emerald-500 text-white" : "bg-amber-400 text-slate-900"
                }`}
              >
                {isJob ? "★ WORK FROM HOME JOB MODE" : "WORK FROM HOME PARTNER MODE"}
              </span>
              <span className="px-3 py-1 rounded-full text-xs font-bold bg-white/15 text-amber-200 border border-white/20">
                ID: {profile.wfh_code}
              </span>
            </div>
            <h3 className="text-2xl font-extrabold mt-2">
              Welcome, {user.name}
            </h3>
            <p className="text-xs sm:text-sm text-blue-100 mt-0.5">
              {profile.designation || (isJob ? "Work From Home Loan Executive" : "Work From Home Loan Partner")} •{" "}
              {[profile.city, profile.state].filter(Boolean).join(", ") || "All-India Remote"}
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-2.5">
            <a
              href={PLAY_STORE_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="px-3.5 py-2 rounded-xl bg-white/15 hover:bg-white/25 border border-white/20 text-xs font-bold text-white"
            >
              Download Mobile App
            </a>
            <button
              type="button"
              onClick={() => handleSwitchMode(isJob ? "partner" : "job")}
              disabled={profBusy}
              className="px-3.5 py-2 rounded-xl bg-amber-400 hover:bg-amber-300 text-slate-900 text-xs font-extrabold"
            >
              {isJob ? "Switch to Partner Mode" : "Upgrade to WFH Job Mode ★"}
            </button>
            <button
              type="button"
              onClick={handleLogout}
              className="px-3.5 py-2 rounded-xl bg-red-500/80 hover:bg-red-600 text-white text-xs font-bold"
            >
              Sign Out
            </button>
          </div>
        </div>

        {/* KPI Cards */}
        <div className="grid grid-cols-2 lg:grid-cols-4 gap-3 mt-5">
          <div className="bg-white/10 border border-white/15 rounded-xl p-3.5">
            <span className="text-[11px] text-blue-200 font-semibold">This Month Attendance</span>
            <div className="text-2xl font-extrabold mt-0.5">{stats.month_attendance_days} Days</div>
            <span className="text-[10px] text-emerald-300">
              {todayAtt ? "✓ Checked in today" : "Not marked today"}
            </span>
          </div>
          <div className="bg-white/10 border border-white/15 rounded-xl p-3.5">
            <span className="text-[11px] text-blue-200 font-semibold">My Daily Leads (CRM)</span>
            <div className="text-2xl font-extrabold mt-0.5">{stats.total_leads}</div>
            <span className="text-[10px] text-blue-100">Personal follow-up pipeline</span>
          </div>
          <div className="bg-white/10 border border-white/15 rounded-xl p-3.5">
            <span className="text-[11px] text-blue-200 font-semibold">Referred Loan Files</span>
            <div className="text-2xl font-extrabold mt-0.5">{stats.total_referrals}</div>
            <span className="text-[10px] text-amber-300">{stats.disbursed_cases} disbursed</span>
          </div>
          <div className="bg-white/10 border border-white/15 rounded-xl p-3.5">
            <span className="text-[11px] text-blue-200 font-semibold">Earned Commission</span>
            <div className="text-2xl font-extrabold text-emerald-300 mt-0.5">
              {formatInr(stats.estimated_commission)}
            </div>
            <span className="text-[10px] text-blue-100">Volume: {formatInr(stats.disbursed_volume)}</span>
          </div>
        </div>
      </div>

      {bannerMsg && (
        <div className="p-3.5 rounded-xl bg-emerald-50 border border-emerald-200 text-emerald-900 text-sm font-semibold flex justify-between items-center gap-3">
          <span>{bannerMsg}</span>
          <button
            type="button"
            onClick={() => setBannerMsg("")}
            className="text-xs font-bold text-emerald-700 hover:underline"
          >
            Dismiss
          </button>
        </div>
      )}

      {/* Workspace Tabs */}
      <div className="flex flex-wrap gap-2">
        {[
          { id: "attendance", label: isJob ? "1. Daily Attendance" : "1. Attendance (Job Mode)" },
          { id: "leads", label: `2. Daily Leads CRM (${leads.length})` },
          { id: "referrals", label: `3. My Referrals (${referrals.length})` },
          { id: "calculator", label: "4. Income & Salary Calculator" },
          { id: "idcard", label: "5. Official ID Card & Profile" },
        ].map((t) => (
          <button
            key={t.id}
            type="button"
            onClick={() => setPortalTab(t.id as typeof portalTab)}
            className={`px-4 py-2.5 rounded-xl text-xs sm:text-sm font-bold border transition-all ${
              portalTab === t.id
                ? "bg-primary text-white border-primary shadow-sm"
                : "bg-white text-slate-700 border-slate-200 hover:border-primary"
            }`}
          >
            {t.label}
          </button>
        ))}
      </div>

      {/* TAB 1: DAILY ATTENDANCE */}
      {portalTab === "attendance" && (
        <div className="bg-white rounded-2xl border border-slate-200 p-6 space-y-6">
          {!isJob && (
            <div className="p-4 rounded-xl bg-amber-50 border border-amber-300 flex flex-wrap items-center justify-between gap-3">
              <div>
                <h4 className="font-extrabold text-amber-950 text-sm">
                  You are currently in Partner Mode — Upgrade to WFH Job Mode for Extra Salary &amp; Continuity Bonus!
                </h4>
                <p className="text-xs text-amber-900 mt-0.5">
                  Marking 22+ active attendance days/month in WFH Job Mode unlocks ₹2,000 Attendance Continuity Bonus + up to ₹30,000 Monthly Target Salary Bonus + Official Offline Employee ID Card.
                </p>
              </div>
              <button
                type="button"
                onClick={() => handleSwitchMode("job")}
                className="px-4 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-extrabold"
              >
                Switch to WFH Job Mode Now
              </button>
            </div>
          )}

          <div className="grid grid-cols-1 md:grid-cols-2 gap-6 items-center">
            <div>
              <span className="text-xs font-bold uppercase tracking-wide text-primary">
                Today (IST): {todayIst || "Today"}
              </span>
              <h4 className="text-xl font-extrabold text-slate-900 mt-1">
                Daily Work From Home Attendance Desk
              </h4>
              <p className="text-xs text-slate-600 mt-1">
                Mark Check-In when you begin calling or sourcing local loan leads, and Check-Out after updating your daily leads.
              </p>

              <div className="mt-4">
                <div className="flex justify-between text-xs font-bold mb-1">
                  <span className="text-slate-700">Monthly Continuity Goal (22 Days = ₹2,000 Bonus)</span>
                  <span className="text-emerald-700">{stats.month_attendance_days} / 22 Days ({attProgressPct}%)</span>
                </div>
                <div className="w-full h-2.5 bg-slate-100 rounded-full overflow-hidden">
                  <div
                    className="h-full bg-emerald-500 rounded-full transition-all"
                    style={{ width: `${attProgressPct}%` }}
                  />
                </div>
              </div>
            </div>

            <div className="bg-slate-50 rounded-xl border border-slate-200 p-4 space-y-3">
              <textarea
                rows={2}
                value={workSummary}
                onChange={(e) => setWorkSummary(e.target.value)}
                placeholder="Today's work summary (e.g. Called 15 local shopkeepers, 3 interested in Business Loan)..."
                className={inputCls}
              />
              <div className="flex flex-wrap gap-3">
                <button
                  type="button"
                  onClick={handleCheckIn}
                  disabled={attBusy || !!todayAtt}
                  className="flex-1 py-2.5 px-4 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white font-bold text-sm disabled:opacity-50"
                >
                  {todayAtt
                    ? `✓ Checked In (${formatTimeIst(todayAtt.check_in_at)})`
                    : attBusy
                    ? "Marking..."
                    : "Mark Today's Check-In"}
                </button>
                <button
                  type="button"
                  onClick={handleCheckOut}
                  disabled={attBusy || !todayAtt}
                  className="flex-1 py-2.5 px-4 rounded-xl bg-primary hover:bg-blue-900 text-white font-bold text-sm disabled:opacity-50"
                >
                  {todayAtt?.check_out_at
                    ? `Updated Check-Out (${formatTimeIst(todayAtt.check_out_at)})`
                    : "Save Check-Out & Summary"}
                </button>
              </div>
            </div>
          </div>

          {/* Attendance History Table */}
          <div>
            <h5 className="text-sm font-extrabold text-slate-800 mb-3">
              This Month Attendance Log ({attendanceList.length} days)
            </h5>
            {attendanceList.length === 0 ? (
              <p className="text-xs text-slate-500 py-4 text-center bg-slate-50 rounded-xl border border-slate-200">
                No attendance marked this month yet. Click &ldquo;Mark Today&apos;s Check-In&rdquo; above to begin your streak!
              </p>
            ) : (
              <div className="overflow-x-auto border border-slate-200 rounded-xl">
                <table className="w-full text-xs text-left">
                  <thead className="bg-slate-50 text-slate-600 font-bold border-b border-slate-200">
                    <tr>
                      <th className="px-4 py-2.5">Date</th>
                      <th className="px-4 py-2.5">Status</th>
                      <th className="px-4 py-2.5">Check-In</th>
                      <th className="px-4 py-2.5">Check-Out</th>
                      <th className="px-4 py-2.5">Daily Work Summary</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-slate-100">
                    {attendanceList.map((a) => (
                      <tr key={a.id}>
                        <td className="px-4 py-2.5 font-bold text-slate-900">{a.attendance_date}</td>
                        <td className="px-4 py-2.5">
                          <span className="px-2 py-0.5 rounded-full bg-emerald-100 text-emerald-800 font-bold">
                            Present
                          </span>
                        </td>
                        <td className="px-4 py-2.5">{formatTimeIst(a.check_in_at)}</td>
                        <td className="px-4 py-2.5">{formatTimeIst(a.check_out_at)}</td>
                        <td className="px-4 py-2.5 text-slate-600">{a.work_summary || "—"}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </div>
        </div>
      )}

      {/* TAB 2: PERSONAL DAILY LEADS MINI-CRM */}
      {portalTab === "leads" && (
        <div className="space-y-6">
          <form onSubmit={handleAddLead} className="bg-white rounded-2xl border border-slate-200 p-6 space-y-4">
            <div>
              <h4 className="text-lg font-extrabold text-slate-900">
                Add Daily Loan Lead (Personal Mini-CRM)
              </h4>
              <p className="text-xs text-slate-600">
                Save every client you meet in your area or connect via phone/WhatsApp, track follow-ups, and refer to Dhankund Loan Desk in 1 click.
              </p>
            </div>
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3.5">
              <input
                required
                value={leadName}
                onChange={(e) => setLeadName(e.target.value)}
                placeholder="Customer Full Name *"
                className={inputCls}
              />
              <input
                required
                type="tel"
                value={leadMobile}
                onChange={(e) => setLeadMobile(e.target.value)}
                placeholder="Mobile Number *"
                className={inputCls}
              />
              <select
                value={leadLoanType}
                onChange={(e) => setLeadLoanType(e.target.value)}
                className={inputCls}
              >
                {WFH_COMMISSION_PRODUCTS.map((p) => (
                  <option key={p.name} value={p.name}>
                    {p.name} ({p.rateLabel})
                  </option>
                ))}
              </select>
              <input
                value={leadAmount}
                onChange={(e) => setLeadAmount(e.target.value)}
                placeholder="Loan Amount (₹ e.g. 500000)"
                className={inputCls}
              />
              <input
                value={leadCity}
                onChange={(e) => setLeadCity(e.target.value)}
                placeholder="Customer City / Area"
                className={inputCls}
              />
              <select
                value={leadSource}
                onChange={(e) => setLeadSource(e.target.value)}
                className={inputCls}
              >
                {LEAD_SOURCES.map((s) => (
                  <option key={s} value={s}>{s}</option>
                ))}
              </select>
              <input
                type="datetime-local"
                value={leadFollowup}
                onChange={(e) => setLeadFollowup(e.target.value)}
                className={inputCls}
                title="Next Follow-up Date & Time"
              />
              <input
                value={leadNotes}
                onChange={(e) => setLeadNotes(e.target.value)}
                placeholder="Call notes / CIBIL / income remarks"
                className={inputCls}
              />
            </div>
            <button
              type="submit"
              disabled={leadBusy}
              className="px-5 py-2.5 rounded-xl bg-primary hover:bg-blue-900 text-white text-sm font-bold disabled:opacity-60"
            >
              {leadBusy ? "Saving Lead..." : "+ Save Daily Lead"}
            </button>
          </form>

          {/* Leads List */}
          <div className="bg-white rounded-2xl border border-slate-200 p-6 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <h4 className="text-base font-extrabold text-slate-900">
                My Daily Leads &amp; Follow-ups ({filteredLeads.length})
              </h4>
              <div className="flex flex-wrap gap-1.5">
                {["All", ...LEAD_STATUSES].map((st) => (
                  <button
                    key={st}
                    type="button"
                    onClick={() => setLeadFilter(st)}
                    className={`px-3 py-1 rounded-full text-xs font-bold border ${
                      leadFilter === st
                        ? "bg-primary text-white border-primary"
                        : "bg-slate-50 text-slate-700 border-slate-200"
                    }`}
                  >
                    {st}
                  </button>
                ))}
              </div>
            </div>

            {filteredLeads.length === 0 ? (
              <p className="text-xs text-slate-500 py-8 text-center bg-slate-50 rounded-xl border border-slate-200">
                No leads found in this filter. Add your first daily lead above!
              </p>
            ) : (
              <div className="space-y-3">
                {filteredLeads.map((l) => {
                  const isReferred = !!l.referred_referral_id || l.status === "Referred";
                  const estComm = expectedCommissionFor(l.loan_type, l.loan_amount || "");
                  return (
                    <div
                      key={l.id}
                      className="p-4 rounded-xl border border-slate-200 bg-slate-50/50 flex flex-col md:flex-row md:items-center justify-between gap-3"
                    >
                      <div className="space-y-1">
                        <div className="flex flex-wrap items-center gap-2">
                          <span className="font-extrabold text-slate-900">{l.lead_name}</span>
                          <span className="text-xs font-bold text-primary bg-blue-50 px-2 py-0.5 rounded-md">
                            {l.loan_type}
                          </span>
                          {l.loan_amount && (
                            <span className="text-xs font-bold text-emerald-700 bg-emerald-50 px-2 py-0.5 rounded-md">
                              ₹{l.loan_amount} {estComm > 0 ? `(Est. Comm: ${formatInr(estComm)})` : ""}
                            </span>
                          )}
                          {l.referred_lead_id && (
                            <span className="text-[11px] font-bold bg-indigo-50 text-indigo-700 px-2 py-0.5 rounded-md">
                              Lead ID: #{l.referred_lead_id}
                            </span>
                          )}
                        </div>
                        <div className="text-xs text-slate-600 flex flex-wrap gap-3">
                          <span>Mobile: <strong>{l.mobile_no}</strong></span>
                          {l.city && <span>Area: {l.city}</span>}
                          <span>Source: {l.source || "Local Area"}</span>
                          {l.next_followup_at && (
                            <span className="text-amber-700 font-semibold">
                              Follow-up: {l.next_followup_at.replace("T", " ").slice(0, 16)}
                            </span>
                          )}
                        </div>
                        {l.notes && <p className="text-xs text-slate-600 italic">{l.notes}</p>}
                      </div>

                      <div className="flex flex-wrap items-center gap-2">
                        <select
                          value={l.status}
                          onChange={(e) => handleUpdateLeadStatus(l.id, e.target.value)}
                          className="px-2.5 py-1.5 rounded-lg border border-slate-300 bg-white text-xs font-bold text-slate-800"
                        >
                          {LEAD_STATUSES.map((s) => (
                            <option key={s} value={s}>{s}</option>
                          ))}
                        </select>
                        <button
                          type="button"
                          disabled={isReferred || referringId === l.id}
                          onClick={() => handleReferLeadToDhankund(l.id)}
                          className="px-3.5 py-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold disabled:bg-slate-400"
                        >
                          {isReferred
                            ? "✓ Referred to Dhankund"
                            : referringId === l.id
                            ? "Referring..."
                            : "Refer to Loan Desk →"}
                        </button>
                        {!isReferred && (
                          <button
                            type="button"
                            onClick={() => handleDeleteLead(l.id)}
                            className="px-2.5 py-1.5 rounded-lg border border-red-200 text-red-600 hover:bg-red-50 text-xs font-bold"
                          >
                            Delete
                          </button>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>
            )}
          </div>
        </div>
      )}

      {/* TAB 3: REFERRED CASES & PAYOUT TRACKER */}
      {portalTab === "referrals" && (
        <div className="bg-white rounded-2xl border border-slate-200 p-6 space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div>
              <h4 className="text-lg font-extrabold text-slate-900">
                My Referred Loan Files &amp; Live Status
              </h4>
              <p className="text-xs text-slate-600">
                Every lead you refer from your Daily Leads CRM or the Dhankund Mobile App appears here with live approval &amp; payout updates.
              </p>
            </div>
          </div>

          {referrals.length === 0 ? (
            <p className="text-xs text-slate-500 py-8 text-center bg-slate-50 rounded-xl border border-slate-200">
              No loan cases referred yet. Add a lead in &ldquo;Daily Leads CRM&rdquo; and click &ldquo;Refer to Loan Desk&rdquo;!
            </p>
          ) : (
            <div className="overflow-x-auto border border-slate-200 rounded-xl">
              <table className="w-full text-xs text-left">
                <thead className="bg-slate-50 text-slate-600 font-bold border-b border-slate-200">
                  <tr>
                    <th className="px-4 py-2.5">Lead ID</th>
                    <th className="px-4 py-2.5">Customer</th>
                    <th className="px-4 py-2.5">Loan Type</th>
                    <th className="px-4 py-2.5">Est. Amount</th>
                    <th className="px-4 py-2.5">Est. Commission</th>
                    <th className="px-4 py-2.5">Status</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {referrals.map((r) => {
                    const estComm = expectedCommissionFor(r.loan_type, r.estimated_amount);
                    return (
                      <tr key={r.id}>
                        <td className="px-4 py-2.5 font-bold text-primary">#{r.lead_id || r.id.slice(0, 8)}</td>
                        <td className="px-4 py-2.5">
                          <div className="font-bold text-slate-900">{r.friend_name}</div>
                          <div className="text-slate-500">{r.friend_mobile}</div>
                        </td>
                        <td className="px-4 py-2.5 font-semibold">{r.loan_type || "Personal Loan"}</td>
                        <td className="px-4 py-2.5">{r.estimated_amount ? `₹${r.estimated_amount}` : "—"}</td>
                        <td className="px-4 py-2.5 font-extrabold text-emerald-700">
                          {estComm > 0 ? formatInr(estComm) : "—"}
                        </td>
                        <td className="px-4 py-2.5">
                          <span className="px-2.5 py-1 rounded-full font-bold bg-blue-50 text-primary">
                            {r.status || "Invited"}
                          </span>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}
        </div>
      )}

      {/* TAB 4: INCOME & SALARY CALCULATOR */}
      {portalTab === "calculator" && (
        <WfhIncomeCalculator
          compact
          onSelectMode={(m) => handleSwitchMode(m)}
        />
      )}

      {/* TAB 5: OFFICIAL ID CARD & PROFILE */}
      {portalTab === "idcard" && (
        <div className="bg-white rounded-2xl border border-slate-200 p-6 space-y-6">
          <div className="text-center max-w-xl mx-auto">
            <h4 className="text-xl font-extrabold text-slate-900">
              Official Dhankund Work From Home Employee ID Card
            </h4>
            <p className="text-xs text-slate-600 mt-1">
              Upload your photo below to personalize your official ID Card, then download or print it to build trust with local loan clients.
            </p>
          </div>

          <WfhIdCard
            data={{
              name: user.name,
              wfhCode: profile.wfh_code,
              workMode: profile.work_mode,
              designation:
                profile.designation ||
                (isJob
                  ? "Work From Home Loan Executive (Offline Associate)"
                  : "Work From Home Loan Partner"),
              mobile: user.mobile,
              email: user.email,
              city: profile.city || "",
              state: profile.state || "",
              joinedAt: profile.joined_at,
              photoUrl: resolvedPhotoUrl,
            }}
          />

          <div className="max-w-2xl mx-auto pt-4 border-t border-slate-200 grid grid-cols-1 md:grid-cols-2 gap-6">
            <div className="space-y-2">
              <label className="block text-xs font-extrabold text-slate-800">
                Upload Passport Photo for ID Card
              </label>
              <input
                type="file"
                accept="image/png,image/jpeg,image/webp"
                onChange={handlePhotoUpload}
                disabled={uploadingPhoto}
                className="block w-full text-xs text-slate-600 file:mr-3 file:py-2 file:px-4 file:rounded-lg file:border-0 file:text-xs file:font-bold file:bg-blue-50 file:text-primary hover:file:bg-blue-100"
              />
              {uploadingPhoto && (
                <p className="text-xs text-primary font-semibold">Uploading photo to secure storage...</p>
              )}
            </div>

            <form onSubmit={handleSaveProfile} className="space-y-2.5">
              <label className="block text-xs font-extrabold text-slate-800">
                Update ID Card Contact &amp; Location
              </label>
              <input
                value={profMobile}
                onChange={(e) => setProfMobile(e.target.value)}
                placeholder="Mobile Number"
                className={inputCls}
              />
              <div className="grid grid-cols-2 gap-2">
                <input
                  value={profCity}
                  onChange={(e) => setProfCity(e.target.value)}
                  placeholder="City"
                  className={inputCls}
                />
                <input
                  value={profState}
                  onChange={(e) => setProfState(e.target.value)}
                  placeholder="State"
                  className={inputCls}
                />
              </div>
              <button
                type="submit"
                disabled={profBusy}
                className="px-4 py-2 rounded-xl bg-primary text-white text-xs font-bold"
              >
                {profBusy ? "Saving..." : "Save ID Card Details"}
              </button>
            </form>
          </div>
        </div>
      )}
    </div>
  );
}
