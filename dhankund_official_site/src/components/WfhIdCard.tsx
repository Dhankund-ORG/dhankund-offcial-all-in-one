"use client";

import { useState } from "react";

export type WfhIdCardData = {
  name: string;
  wfhCode: string;
  workMode: "job" | "partner";
  designation: string;
  mobile: string;
  email: string;
  city?: string;
  state?: string;
  joinedAt?: string;
  photoUrl?: string | null;
};

function formatJoinDate(raw?: string): string {
  if (!raw) return new Date().toLocaleDateString("en-IN", { day: "2-digit", month: "short", year: "numeric" });
  const d = new Date(raw);
  if (Number.isNaN(d.getTime())) return raw;
  return d.toLocaleDateString("en-IN", { day: "2-digit", month: "short", year: "numeric" });
}

function loadImg(src: string): Promise<HTMLImageElement | null> {
  return new Promise((resolve) => {
    if (!src) return resolve(null);
    const img = new Image();
    img.crossOrigin = "anonymous";
    let settled = false;
    const done = (v: HTMLImageElement | null) => {
      if (settled) return;
      settled = true;
      resolve(v);
    };
    img.onload = () => done(img);
    img.onerror = () => done(null);
    setTimeout(() => done(null), 5000);
    img.src = src;
  });
}

export default function WfhIdCard({ data }: { data: WfhIdCardData }) {
  const [downloading, setDownloading] = useState(false);

  const isJob = data.workMode === "job";
  const location = [data.city, data.state].filter(Boolean).join(", ") || "All-India Remote";
  const joinedLabel = formatJoinDate(data.joinedAt);
  const badgeText = isJob
    ? "WORK FROM HOME • AUTHORIZED OFFLINE EMPLOYEE"
    : "WORK FROM HOME • AUTHORIZED LOAN PARTNER";

  const initials = data.name
    .trim()
    .split(/\s+/)
    .slice(0, 2)
    .map((p) => p[0]?.toUpperCase() || "")
    .join("") || "DG";

  async function handleDownloadPng() {
    setDownloading(true);
    try {
      const w = 1050;
      const h = 640;
      const canvas = document.createElement("canvas");
      canvas.width = w;
      canvas.height = h;
      const ctx = canvas.getContext("2d");
      if (!ctx) return;

      // White card background
      ctx.fillStyle = "#FFFFFF";
      ctx.fillRect(0, 0, w, h);

      // Subtle border
      ctx.strokeStyle = "#CBD5E1";
      ctx.lineWidth = 4;
      ctx.strokeRect(2, 2, w - 4, h - 4);

      // Corporate Header Gradient
      const headerGrad = ctx.createLinearGradient(0, 0, w, 170);
      headerGrad.addColorStop(0, "#093A7A");
      headerGrad.addColorStop(1, "#1E3A8A");
      ctx.fillStyle = headerGrad;
      ctx.fillRect(0, 0, w, 162);

      // Gold accent bar
      ctx.fillStyle = "#D4AF37";
      ctx.fillRect(0, 162, w, 8);

      // Company logo
      const logoImg = await loadImg("/images/dhankund-logo-96.png");
      if (logoImg) {
        ctx.save();
        ctx.beginPath();
        ctx.arc(82, 82, 46, 0, Math.PI * 2);
        ctx.fillStyle = "#FFFFFF";
        ctx.fill();
        ctx.clip();
        ctx.drawImage(logoImg, 38, 38, 88, 88);
        ctx.restore();
      }

      // Company Name & Subtitle
      ctx.fillStyle = "#FFFFFF";
      ctx.font = "800 32px system-ui, -apple-system, Segoe UI, sans-serif";
      ctx.fillText("DHANKUND GLOBAL PRIVATE LIMITED", 150, 74);
      ctx.fillStyle = "#FDE68A";
      ctx.font = "700 18px system-ui, -apple-system, Segoe UI, sans-serif";
      ctx.fillText("CORPORATE DSA & ALL-INDIA LOAN NETWORK", 150, 106);
      ctx.fillStyle = "#DBEAFE";
      ctx.font = "500 15px system-ui, -apple-system, Segoe UI, sans-serif";
      ctx.fillText("Orbit Mall, Vijaynagar, Indore (M.P.) • www.dhankund.com • Helpline: +91 96690 84666", 150, 134);

      // Work From Home Official Strip
      ctx.fillStyle = isJob ? "#ECFDF5" : "#EFF6FF";
      ctx.fillRect(42, 192, w - 84, 44);
      ctx.strokeStyle = isJob ? "#10B981" : "#3B82F6";
      ctx.lineWidth = 2;
      ctx.strokeRect(42, 192, w - 84, 44);
      ctx.fillStyle = isJob ? "#065F46" : "#1E40AF";
      ctx.font = "800 18px system-ui, -apple-system, Segoe UI, sans-serif";
      ctx.fillText(badgeText, 64, 221);

      // Left Photo Box
      const px = 46;
      const py = 264;
      const pw = 210;
      const ph = 248;
      ctx.fillStyle = "#F1F5F9";
      ctx.fillRect(px, py, pw, ph);
      ctx.strokeStyle = "#093A7A";
      ctx.lineWidth = 3;
      ctx.strokeRect(px, py, pw, ph);

      const photoImg = data.photoUrl ? await loadImg(data.photoUrl) : null;
      if (photoImg) {
        const iw = photoImg.naturalWidth || photoImg.width;
        const ih = photoImg.naturalHeight || photoImg.height;
        const scale = Math.max(pw / iw, ph / ih);
        const dw = iw * scale;
        const dh = ih * scale;
        ctx.save();
        ctx.beginPath();
        ctx.rect(px, py, pw, ph);
        ctx.clip();
        ctx.drawImage(photoImg, px + (pw - dw) / 2, py + (ph - dh) / 2, dw, dh);
        ctx.restore();
      } else {
        ctx.fillStyle = "#093A7A";
        ctx.font = "800 72px system-ui, -apple-system, Segoe UI, sans-serif";
        ctx.textAlign = "center";
        ctx.fillText(initials, px + pw / 2, py + ph / 2 + 24);
        ctx.textAlign = "left";
      }

      // Details Column
      const dx = 290;
      ctx.fillStyle = "#0F172A";
      ctx.font = "800 36px system-ui, -apple-system, Segoe UI, sans-serif";
      ctx.fillText(data.name.toUpperCase().slice(0, 32), dx, 304);

      ctx.fillStyle = "#093A7A";
      ctx.font = "700 21px system-ui, -apple-system, Segoe UI, sans-serif";
      ctx.fillText(data.designation.slice(0, 48), dx, 338);

      const rows: [string, string][] = [
        ["EMPLOYEE ID CODE", data.wfhCode],
        ["WORK MODE", isJob ? "Work From Home (Offline / Remote Job)" : "Work From Home Partner"],
        ["MOBILE NUMBER", data.mobile || "N/A"],
        ["LOCATION", location],
        ["DATE OF JOINING", joinedLabel],
      ];

      let ry = 384;
      for (const [label, val] of rows) {
        ctx.fillStyle = "#64748B";
        ctx.font = "700 14px system-ui, -apple-system, Segoe UI, sans-serif";
        ctx.fillText(label, dx, ry);
        ctx.fillStyle = "#0F172A";
        ctx.font = "700 19px system-ui, -apple-system, Segoe UI, sans-serif";
        ctx.fillText(String(val).slice(0, 44), dx + 195, ry);
        ry += 34;
      }

      // Authorized Signatory Box
      ctx.strokeStyle = "#94A3B8";
      ctx.lineWidth = 1.5;
      ctx.beginPath();
      ctx.moveTo(w - 280, 520);
      ctx.lineTo(w - 48, 520);
      ctx.stroke();
      ctx.fillStyle = "#093A7A";
      ctx.font = "italic 700 18px Georgia, serif";
      ctx.fillText("Dhankund Global HR", w - 255, 510);
      ctx.fillStyle = "#475569";
      ctx.font = "700 13px system-ui, -apple-system, Segoe UI, sans-serif";
      ctx.fillText("AUTHORIZED SIGNATORY", w - 245, 540);

      // Footer Verification Band
      ctx.fillStyle = "#0F172A";
      ctx.fillRect(0, h - 56, w, 56);
      ctx.fillStyle = "#F8FAFC";
      ctx.font = "600 15px system-ui, -apple-system, Segoe UI, sans-serif";
      ctx.fillText(
        "OFFICIAL DIGITAL ID • Authorized for Loan Lead Sourcing & Client Referrals • info@dhankund.com",
        46,
        h - 22
      );

      const link = document.createElement("a");
      link.download = `Dhankund_WFH_ID_${data.wfhCode}.png`;
      link.href = canvas.toDataURL("image/png");
      link.click();
    } finally {
      setDownloading(false);
    }
  }

  return (
    <div className="space-y-4">
      {/* Live Visual Preview */}
      <div className="max-w-2xl mx-auto rounded-2xl overflow-hidden border-2 border-slate-300 shadow-lg bg-white print:shadow-none">
        {/* Header */}
        <div className="bg-gradient-to-r from-primary to-blue-900 text-white px-5 py-4 border-b-4 border-amber-400">
          <div className="flex items-center gap-3.5">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src="/images/dhankund-logo-96.png"
              alt="Dhankund Logo"
              className="w-12 h-12 rounded-full bg-white p-0.5 object-contain flex-shrink-0"
            />
            <div className="min-w-0">
              <div className="text-sm sm:text-base font-extrabold tracking-tight uppercase truncate">
                DHANKUND GLOBAL PRIVATE LIMITED
              </div>
              <div className="text-[11px] font-bold text-amber-300 tracking-wide uppercase">
                Corporate DSA &amp; All-India Loan Network
              </div>
              <div className="text-[10px] text-blue-100 truncate">
                www.dhankund.com • Helpline: +91 96690 84666
              </div>
            </div>
          </div>
        </div>

        {/* Badge */}
        <div className="px-5 pt-4">
          <div
            className={`px-3.5 py-2 rounded-lg border text-xs font-extrabold tracking-wide text-center ${
              isJob
                ? "bg-emerald-50 border-emerald-400 text-emerald-800"
                : "bg-blue-50 border-blue-400 text-primary"
            }`}
          >
            {badgeText}
          </div>
        </div>

        {/* Body */}
        <div className="p-5 flex flex-col sm:flex-row gap-5 items-center sm:items-start">
          <div className="w-28 h-32 rounded-xl border-2 border-primary bg-slate-100 overflow-hidden flex items-center justify-center flex-shrink-0">
            {data.photoUrl ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img
                src={data.photoUrl}
                alt={data.name}
                className="w-full h-full object-cover"
              />
            ) : (
              <span className="text-3xl font-extrabold text-primary">{initials}</span>
            )}
          </div>

          <div className="flex-1 w-full space-y-1.5 text-sm">
            <h4 className="text-xl font-extrabold text-slate-900 uppercase">
              {data.name}
            </h4>
            <p className="text-xs font-bold text-primary">{data.designation}</p>
            <div className="pt-2 grid grid-cols-1 sm:grid-cols-2 gap-y-1.5 gap-x-4 text-xs">
              <div>
                <span className="text-slate-500 font-semibold block">Employee ID Code</span>
                <span className="font-extrabold text-slate-900">{data.wfhCode}</span>
              </div>
              <div>
                <span className="text-slate-500 font-semibold block">Work Mode</span>
                <span className="font-bold text-emerald-700">
                  {isJob ? "Work From Home (Offline Employee)" : "Work From Home Partner"}
                </span>
              </div>
              <div>
                <span className="text-slate-500 font-semibold block">Mobile Number</span>
                <span className="font-bold text-slate-900">{data.mobile || "N/A"}</span>
              </div>
              <div>
                <span className="text-slate-500 font-semibold block">Location</span>
                <span className="font-bold text-slate-900">{location}</span>
              </div>
              <div>
                <span className="text-slate-500 font-semibold block">Date of Joining</span>
                <span className="font-bold text-slate-900">{joinedLabel}</span>
              </div>
              <div>
                <span className="text-slate-500 font-semibold block">Email</span>
                <span className="font-semibold text-slate-800 break-all">{data.email}</span>
              </div>
            </div>
          </div>
        </div>

        {/* Footer */}
        <div className="bg-slate-900 text-slate-200 px-5 py-2.5 flex flex-wrap justify-between items-center gap-2 text-[11px]">
          <span>Authorized for Loan Lead Sourcing &amp; Client Referrals</span>
          <span className="font-bold text-amber-300">Authorized Signatory • Dhankund HR</span>
        </div>
      </div>

      {/* Download / Print Actions */}
      <div className="flex flex-wrap justify-center gap-3">
        <button
          type="button"
          onClick={handleDownloadPng}
          disabled={downloading}
          className="px-5 py-2.5 rounded-xl bg-primary hover:bg-blue-900 text-white text-sm font-bold shadow-sm inline-flex items-center gap-2 disabled:opacity-60"
        >
          <span>{downloading ? "Preparing ID Card..." : "Download Official ID Card (PNG)"}</span>
        </button>
        <button
          type="button"
          onClick={() => window.print()}
          className="px-5 py-2.5 rounded-xl border border-slate-300 hover:border-primary text-slate-800 text-sm font-bold bg-white"
        >
          Print ID Card
        </button>
      </div>
    </div>
  );
}
