// Complete CIBIL / Credit Bureau PDF Analysis & Genuine Excel (.xlsx) Export Engine
// Built exclusively for Cloudflare Workers (D1 + R2 + Workers AI) with zero external npm dependencies.
//
// Extracts all 16 requested tradeline columns from Indian Credit Bureau PDFs
// (TransUnion CIBIL CIR, Bank-Pulled CIBIL, Experian, Equifax, CRIF High Mark):
//   1. Account Type
//   2. Account Number
//   3. Lender Type
//   4. Loan Amount / Disbd Amt / High Credit
//   5. Credit Grantor / Company Name / Bank Name / Institution Name
//   6. Ownership
//   7. Loan Disbursement Date
//   8. Loan Status
//   9. Loan Closure Date
//  10. Current Balance
//  11. EMI
//  12. Tenure
//  13. Overdue Amount
//  14. Total Writeoff Amount
//  15. Settlement Amount
//  16. Payment History Status

import { all, first, run, insertRow, updateRow, safeJson, nowIso, randomId } from './db.js';
import { buildXlsxWorkbook, XLSX_MIME_TYPE } from './xlsx_builder.js';
import { MAX_UPLOAD_BYTES } from './files.js';

export const CIBIL_EXCEL_HEADERS = [
  'Account Type',
  'Account Number',
  'Lender Type',
  'Loan Amount / Disbd Amt / High Credit',
  'Credit Grantor / Company Name / Bank Name / Institution Name',
  'Ownership',
  'Loan Disbursement Date',
  'Loan Status',
  'Loan Closure Date',
  'Current Balance',
  'EMI',
  'Tenure',
  'Overdue Amount',
  'Total Writeoff Amount',
  'Settlement Amount',
  'Payment History Status',
];

let _cibilSchemaReady = false;

export async function ensureCibilSchema(env) {
  if (_cibilSchemaReady) return;
  try {
    await run(
      env,
      `CREATE TABLE IF NOT EXISTS cibil_analyses (
        id TEXT PRIMARY KEY,
        applicant_name TEXT,
        pan_number TEXT,
        dob TEXT,
        gender TEXT,
        mobile TEXT,
        email TEXT,
        cibil_score INTEGER,
        control_number TEXT,
        report_date TEXT,
        bureau_name TEXT DEFAULT 'TransUnion CIBIL',
        file_name TEXT,
        pdf_r2_key TEXT,
        loan_application_id TEXT,
        total_accounts INTEGER NOT NULL DEFAULT 0,
        active_accounts INTEGER NOT NULL DEFAULT 0,
        closed_accounts INTEGER NOT NULL DEFAULT 0,
        total_sanctioned REAL NOT NULL DEFAULT 0,
        total_current_balance REAL NOT NULL DEFAULT 0,
        total_active_emi REAL NOT NULL DEFAULT 0,
        total_overdue REAL NOT NULL DEFAULT 0,
        total_writeoff REAL NOT NULL DEFAULT 0,
        total_settlement REAL NOT NULL DEFAULT 0,
        summary_json TEXT,
        accounts_json TEXT,
        enquiries_json TEXT,
        extraction_engine TEXT,
        analyzed_by_uid TEXT,
        analyzed_by_name TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )`
    );
    await run(
      env,
      `CREATE INDEX IF NOT EXISTS idx_cibil_analyses_created ON cibil_analyses (created_at DESC)`
    );
    await run(
      env,
      `CREATE INDEX IF NOT EXISTS idx_cibil_analyses_loan ON cibil_analyses (loan_application_id)`
    );
    _cibilSchemaReady = true;
  } catch (err) {
    console.error('ensureCibilSchema warning:', err && err.message ? err.message : err);
  }
}

// ---------- Indian Lender Type Classification ----------

const PSU_BANKS = [
  'state bank of india', 'sbi', 'punjab national bank', 'pnb', 'bank of baroda', 'bob',
  'canara bank', 'union bank of india', 'union bank', 'bank of india', 'indian bank',
  'central bank of india', 'indian overseas bank', 'iob', 'uco bank', 'bank of maharashtra',
  'punjab & sind bank', 'punjab and sind bank', 'allahabad bank', 'andhra bank',
  'corporation bank', 'oriental bank', 'syndicate bank', 'united bank of india', 'vijaya bank',
  'dena bank', 'state bank of',
];

const PRIVATE_BANKS = [
  'hdfc bank', 'icici bank', 'axis bank', 'kotak mahindra bank', 'indusind bank', 'yes bank',
  'idfc first bank', 'idfc bank', 'federal bank', 'rbl bank', 'bandhan bank', 'south indian bank',
  'karur vysya bank', 'kvb', 'city union bank', 'csb bank', 'karnataka bank', 'dcb bank',
  'tamilnad mercantile bank', 'jammu & kashmir bank', 'j&k bank', 'dhanlaxmi bank',
  'nainital bank', 'idbi bank', 'catholic syrian bank', 'lakshmi vilas bank', 'sbi cards',
  'sbicard', 'hdfc', 'icici', 'axis', 'kotak', 'indusind',
];

const FOREIGN_BANKS = [
  'standard chartered', 'citibank', 'citi bank', 'hsbc', 'american express', 'amex',
  'dbs bank', 'deutsche bank', 'barclays', 'bank of america', 'jp morgan', 'jpmorgan',
  'royal bank of scotland', 'rbs', 'shinhan bank', 'scb',
];

const SMALL_FINANCE_BANKS = [
  'small finance bank', 'au small finance', 'au sfb', 'equitas small finance', 'ujjivan small finance',
  'jana small finance', 'suryoday small finance', 'utkarsh small finance', 'esaf small finance',
  'fincare small finance', 'unity small finance', 'shivalik small finance', 'capital small finance',
  'north east small finance', 'sfb',
];

const HFC_KEYWORDS = [
  'housing finance', 'home finance', 'home loan', 'lic housing', 'lichfl', 'pnb housing',
  'bajaj housing', 'tata capital housing', 'aditya birla housing', 'aadhar housing',
  'aavas financiers', 'home first', 'aptus value housing', 'can fin homes', 'canfin',
  'gic housing', 'hudco', 'indiabulls housing', 'sammaan capital', 'repco home',
  'motilal oswal home', 'piramal capital & housing', 'piramal housing', 'icici home finance',
  'godrej housing', 'gruh finance', 'dewan housing', 'dhfl', 'shubham housing',
  'vastu housing', 'grihum housing', 'poonawalla housing', 'smfg india home', 'fullerton india home',
  'muthoot homefin', 'manappuram home', 'iifl home finance', 'shriram housing', 'hfc',
];

const COOP_KEYWORDS = [
  'co-operative', 'cooperative', 'co-op', 'sahakari', 'saraswat', 'cosmos bank',
  'shamrao vithal', 'svc bank', 'tjsb', 'abhyudaya', 'kalupur', 'mehsana urban',
  'nkgsb', 'apna sahakari', 'janata sahakari', 'bharat co-op', 'urban bank', 'gramin bank',
  'regional rural bank', 'rrb',
];

const NBFC_KEYWORDS = [
  'bajaj finance', 'bajaj finserv', 'tata capital', 'hdb financial', 'aditya birla finance',
  'l&t finance', 'l & t finance', 'shriram finance', 'shriram transport', 'shriram city',
  'mahindra finance', 'mahindra & mahindra financial', 'cholamandalam', 'chola',
  'muthoot finance', 'muthoot fincorp', 'manappuram', 'iifl finance', 'iifl', 'hero fincorp',
  'fullerton', 'smfg india credit', 'tvs credit', 'sundaram finance', 'poonawalla fincorp',
  'axis finance', 'kotak mahindra prime', 'hinduja leyland', 'dmi finance', 'credit saison',
  'kisetsu saison', 'northern arc', 'incred', 'neogrowth', 'lendingkart', 'kreditbee',
  'krazybee', 'navi finserv', 'payu finance', 'lazypay', 'slice', 'quadrillion',
  'earlysalary', 'fibe', 'moneytap', 'ring', 'kissht', 'cashe', 'clix capital',
  'protium', 'capri global', 'fedbank financial', 'fedfina', 'five-star business',
  'vistaar', 'veritas', 'kogta', 'electronica finance', 'kinara capital', 'piramal',
  'indifi', 'ugro capital', 'vivriti', 'avanse', 'auxilo', 'credila', 'hdfc credila',
  'paytm', 'one97', 'whizdm', 'moneyview', 'mpokket', 'stashfin', 'akara capital',
  'branch international', 'true balance', 'true credits', 'smartcoin', 'olyv',
  'capital float', 'axio', 'amazon pay', 'flipkart', 'zestmoney', 'simpl', 'uni cards',
  'fincorp', 'finserv', 'finance', 'financial', 'capital', 'credit', 'leasing', 'nbfc',
  'microfinance', 'mfi', 'spandana', 'creditaccess', 'arohan', 'fusion micro', 'satin creditcare',
];

export function classifyLenderType(grantorName, explicitLenderType = '') {
  const explicit = cleanText(explicitLenderType);
  if (explicit && !/^(-|n\/a|na|none|unknown|not\s+available)$/i.test(explicit)) {
    return explicit;
  }
  const raw = cleanText(grantorName);
  if (!raw || /^(-|n\/a|na|not\s*disclosed|undisclosed|unknown)$/i.test(raw)) {
    return 'Not Disclosed';
  }
  const lower = raw.toLowerCase();

  if (SMALL_FINANCE_BANKS.some((k) => lower.includes(k))) return 'Small Finance Bank';
  if (HFC_KEYWORDS.some((k) => lower.includes(k))) return 'Housing Finance Company (HFC)';
  if (COOP_KEYWORDS.some((k) => lower.includes(k))) {
    return lower.includes('gramin') || lower.includes('rural') ? 'Regional Rural Bank' : 'Co-operative Bank';
  }
  if (FOREIGN_BANKS.some((k) => lower.includes(k))) return 'Foreign Bank';
  if (PSU_BANKS.some((k) => lower === k || lower.includes(k))) {
    if (lower.includes('sbi card') || lower.includes('sbicard')) return 'NBFC / Card Issuer';
    return 'Public Sector Bank';
  }
  // Check NBFC keywords before generic private bank prefix matches (e.g., "HDFC Credila" vs "HDFC Bank")
  if (
    !lower.includes(' bank') &&
    NBFC_KEYWORDS.some((k) => lower.includes(k))
  ) {
    return 'NBFC';
  }
  if (PRIVATE_BANKS.some((k) => lower.includes(k))) return 'Private Sector Bank';
  if (NBFC_KEYWORDS.some((k) => lower.includes(k))) return 'NBFC';
  if (/\bbank\b/i.test(lower)) return 'Bank';
  return 'NBFC / Financial Institution';
}

// ---------- Formatting & Normalization Helpers ----------

function cleanText(v) {
  if (v == null) return '';
  return String(v)
    .replace(/\u00a0/g, ' ')
    .replace(/[\r\t]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

export function parseIndianAmount(raw) {
  if (raw == null) return 0;
  if (typeof raw === 'number') return Number.isFinite(raw) ? raw : 0;
  const s = String(raw)
    .replace(/[₹$,]/g, '')
    .replace(/\b(?:INR|RS\.?|RUPEES)\b/gi, '')
    .trim();
  if (!s || /^(-|--|n\/a|na|nil|none|not\s+available|not\s+reported|xx+)$/i.test(s)) return 0;
  const m = s.match(/-?\d+(?:\.\d+)?/);
  if (!m) return 0;
  const n = Number(m[0]);
  return Number.isFinite(n) ? Math.round(n * 100) / 100 : 0;
}

export function normalizeDateString(raw) {
  const s = cleanText(raw);
  if (!s || /^(-|--|n\/a|na|none|not\s+reported|not\s+available|00-00-0000)$/i.test(s)) return '';
  // DD-MM-YYYY or DD/MM/YYYY
  const dmy = s.match(/\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})\b/);
  if (dmy) {
    const dd = dmy[1].padStart(2, '0');
    const mm = dmy[2].padStart(2, '0');
    let yyyy = dmy[3];
    if (yyyy.length === 2) yyyy = Number(yyyy) > 40 ? `19${yyyy}` : `20${yyyy}`;
    return `${dd}-${mm}-${yyyy}`;
  }
  // YYYY-MM-DD
  const ymd = s.match(/\b(19\d{2}|20\d{2})[-/.](\d{1,2})[-/.](\d{1,2})\b/);
  if (ymd) {
    return `${ymd[3].padStart(2, '0')}-${ymd[2].padStart(2, '0')}-${ymd[1]}`;
  }
  // DD-MMM-YYYY or DD MMM YYYY (e.g., 15-Jan-2023)
  const monMap = {
    jan: '01', feb: '02', mar: '03', apr: '04', may: '05', jun: '06',
    jul: '07', aug: '08', sep: '09', oct: '10', nov: '11', dec: '12',
  };
  const dMonY = s.match(/\b(\d{1,2})[\s-/]+([A-Za-z]{3,9})[\s-/,]+(\d{2,4})\b/);
  if (dMonY) {
    const mon = monMap[dMonY[2].slice(0, 3).toLowerCase()];
    if (mon) {
      let yyyy = dMonY[3];
      if (yyyy.length === 2) yyyy = Number(yyyy) > 40 ? `19${yyyy}` : `20${yyyy}`;
      return `${dMonY[1].padStart(2, '0')}-${mon}-${yyyy}`;
    }
  }
  return s;
}

export function normalizeTenure(raw) {
  const s = cleanText(raw);
  if (!s || /^(-|--|0|n\/a|na|none|not\s+reported|not\s+available)$/i.test(s)) return '';
  const m = s.match(/(\d{1,4})\s*(months?|mos?|m|years?|yrs?|y)?/i);
  if (!m) return s;
  const val = Number(m[1]);
  if (!Number.isFinite(val) || val <= 0) return '';
  const unit = (m[2] || '').toLowerCase();
  if (unit.startsWith('y')) {
    return `${val * 12} Months`;
  }
  return `${val} Months`;
}

export function deriveLoanStatus(rawStatus, closureDate, writeoffAmount, settlementAmount, currentBalance, suitFiled = '') {
  const st = cleanText(rawStatus);
  const suit = cleanText(suitFiled);
  const combined = `${st} ${suit}`.toLowerCase();

  if (/wilful\s*default/i.test(combined)) return 'Wilful Default';
  if (/suit\s*filed/i.test(combined)) return 'Suit Filed';
  if (/post\s*\(?wo\)?\s*settled|post\s*write[-\s]*off\s*settled/i.test(combined)) return 'Post Write-Off Settled';
  if (/written[\s-]*off|write[\s-]*off/i.test(combined) || writeoffAmount > 0) {
    if (/settled/i.test(combined) || settlementAmount > 0) return 'Written-Off & Settled';
    return 'Written-Off';
  }
  if (/settled/i.test(combined) || settlementAmount > 0) return 'Settled';
  if (/restructured/i.test(combined)) return 'Restructured';
  if (/sold\/purchased/i.test(combined)) return 'Sold / Transferred';
  if (/closed|paid\s*off|inactive/i.test(st)) return 'Closed';
  if (closureDate && !/^(-|active|open)$/i.test(closureDate)) return 'Closed';
  if (/active|open|current|regular|standard/i.test(st)) return 'Active';
  if (currentBalance > 0) return 'Active';
  return st || 'Active';
}

// ---------- Payment History (DPD) Analyzer ----------

const ASSET_CLASS_CODES = new Set(['STD', 'SMA', 'SUB', 'DBT', 'LSS']);

export function analyzePaymentHistoryTokens(tokensInput) {
  const rawTokens = Array.isArray(tokensInput) ? tokensInput : [];
  const tokens = [];

  for (const item of rawTokens) {
    const t = cleanText(typeof item === 'object' && item ? item.code || item.dpd || item.status : item).toUpperCase();
    if (!t) continue;
    if (/^(?:\d{1,3}|XXX|STD|SMA|SUB|DBT|LSS|CLSD|NEW|000)$/i.test(t)) {
      tokens.push({
        month: typeof item === 'object' && item && item.month ? cleanText(item.month) : '',
        code: /^\d{1,2}$/.test(t) ? t.padStart(3, '0') : t,
      });
    }
  }

  if (tokens.length === 0) {
    return {
      status: 'Not Available',
      total_months: 0,
      on_time_count: 0,
      dpd_1_29_count: 0,
      dpd_30_plus_count: 0,
      dpd_60_plus_count: 0,
      dpd_90_plus_count: 0,
      not_reported_count: 0,
      max_dpd: 0,
      asset_classes: [],
      sequence: '',
    };
  }

  let onTime = 0;
  let dpd1to29 = 0;
  let dpd30 = 0;
  let dpd60 = 0;
  let dpd90 = 0;
  let notReported = 0;
  let maxDpd = 0;
  const assetSet = new Set();

  for (const entry of tokens) {
    const c = entry.code;
    if (c === 'XXX' || c === 'NEW') {
      notReported++;
      continue;
    }
    if (c === '000' || c === 'STD' || c === 'CLSD') {
      onTime++;
      if (c === 'STD') assetSet.add('STD');
      continue;
    }
    if (ASSET_CLASS_CODES.has(c)) {
      assetSet.add(c);
      if (c === 'SMA') {
        dpd30++;
        if (maxDpd < 30) maxDpd = 30;
      } else if (c === 'SUB' || c === 'DBT' || c === 'LSS') {
        dpd90++;
        if (maxDpd < 90) maxDpd = 90;
      }
      continue;
    }
    if (/^\d{1,3}$/.test(c)) {
      const n = Number(c);
      if (n === 0) {
        onTime++;
      } else {
        if (n > maxDpd) maxDpd = n;
        if (n >= 90) dpd90++;
        else if (n >= 60) dpd60++;
        else if (n >= 30) dpd30++;
        else dpd1to29++;
      }
    }
  }

  const severeClasses = [...assetSet].filter((x) => x !== 'STD');
  const recentSeq = tokens.slice(0, 12).map((t) => (t.month ? `${t.month}:${t.code}` : t.code)).join(', ');
  const totalDelayed = dpd1to29 + dpd30 + dpd60 + dpd90;

  let status = '';
  if (severeClasses.some((x) => x === 'SUB' || x === 'DBT' || x === 'LSS')) {
    const parts = [`High Risk (${severeClasses.join('/')})`];
    if (maxDpd > 0) parts.push(`Max DPD: ${maxDpd}`);
    if (dpd90 > 0) parts.push(`90+ DPD: ${dpd90}x`);
    if (dpd60 > 0) parts.push(`60+ DPD: ${dpd60}x`);
    if (dpd30 > 0) parts.push(`30+ DPD: ${dpd30}x`);
    status = parts.join(' | ');
  } else if (totalDelayed === 0 && onTime > 0) {
    status = notReported > 0
      ? `Clean (000: ${onTime}M, Not Reported: ${notReported}M)`
      : `Clean (000 across ${onTime}M)`;
  } else if (totalDelayed === 0 && notReported > 0) {
    status = `Not Reported (${notReported}M XXX)`;
  } else {
    const severity = dpd90 > 0 ? 'Critical Delay' : (dpd60 > 0 ? 'Severe Delay' : (dpd30 > 0 ? 'Moderate Delay' : 'Minor Delay'));
    const parts = [`${severity} (Max DPD: ${maxDpd})`];
    if (dpd1to29 > 0) parts.push(`1-29 DPD: ${dpd1to29}x`);
    if (dpd30 > 0) parts.push(`30-59 DPD: ${dpd30}x`);
    if (dpd60 > 0) parts.push(`60-89 DPD: ${dpd60}x`);
    if (dpd90 > 0) parts.push(`90+ DPD: ${dpd90}x`);
    if (severeClasses.length > 0) parts.push(`Class: ${severeClasses.join('/')}`);
    parts.push(`On-Time: ${onTime}/${tokens.length}M`);
    status = parts.join(' | ');
  }

  return {
    status,
    total_months: tokens.length,
    on_time_count: onTime,
    dpd_1_29_count: dpd1to29,
    dpd_30_plus_count: dpd30,
    dpd_60_plus_count: dpd60,
    dpd_90_plus_count: dpd90,
    not_reported_count: notReported,
    max_dpd: maxDpd,
    asset_classes: [...assetSet],
    sequence: recentSeq,
  };
}

// ---------- Zero-Dependency Fallback PDF Text Extractor ----------

export function isPdfEncryptedBytes(pdfBytes) {
  if (!pdfBytes || pdfBytes.length < 8) return false;
  // Decode as latin1 to inspect PDF trailer / cross-reference dictionaries
  let text = '';
  const step = 32768;
  for (let i = 0; i < pdfBytes.length; i += step) {
    const slice = pdfBytes.subarray(i, Math.min(pdfBytes.length, i + step));
    text += String.fromCharCode.apply(null, slice);
  }
  return /\/Encrypt\s+(?:\d+\s+\d+\s+R|<<)/.test(text);
}

function unescapePdfLiteral(str) {
  let out = '';
  for (let i = 0; i < str.length; i++) {
    const ch = str[i];
    if (ch === '\\' && i + 1 < str.length) {
      const next = str[++i];
      if (next === 'n') out += '\n';
      else if (next === 'r') out += '\r';
      else if (next === 't') out += '\t';
      else if (next === 'b') out += '\b';
      else if (next === 'f') out += '\f';
      else if (next === '(' || next === ')' || next === '\\') out += next;
      else if (/[0-7]/.test(next)) {
        let oct = next;
        if (i + 1 < str.length && /[0-7]/.test(str[i + 1])) oct += str[++i];
        if (i + 1 < str.length && /[0-7]/.test(str[i + 1])) oct += str[++i];
        out += String.fromCharCode(parseInt(oct, 8));
      } else {
        out += next;
      }
    } else {
      out += ch;
    }
  }
  return out;
}

function decodePdfHexString(hexRaw) {
  const hex = hexRaw.replace(/\s+/g, '');
  if (!hex) return '';
  const padded = hex.length % 2 === 1 ? `${hex}0` : hex;
  // UTF-16BE BOM check
  if (padded.toLowerCase().startsWith('feff') && padded.length >= 8) {
    let out = '';
    for (let i = 4; i < padded.length; i += 4) {
      const code = parseInt(padded.slice(i, i + 4), 16);
      if (code > 0) out += String.fromCharCode(code);
    }
    return out;
  }
  let out = '';
  for (let i = 0; i < padded.length; i += 2) {
    const byte = parseInt(padded.slice(i, i + 2), 16);
    if (byte >= 32 && byte <= 126) out += String.fromCharCode(byte);
    else if (byte === 10 || byte === 13 || byte === 9) out += ' ';
  }
  return out;
}

function extractTextOpsFromContentStream(streamText) {
  const lines = [];
  let currentLine = '';

  const flushLine = () => {
    const cleaned = currentLine.replace(/\s+/g, ' ').trim();
    if (cleaned) lines.push(cleaned);
    currentLine = '';
  };

  // Tokenize PDF text blocks BT ... ET
  const btRegex = /BT([\s\S]*?)ET/g;
  let btMatch;
  while ((btMatch = btRegex.exec(streamText)) !== null) {
    const block = btMatch[1];
    // Extract literal strings (...) and TJ arrays [...]
    const opRegex = /(\((?:\\.|[^\\()])*\)|<[0-9A-Fa-f\s]+>|\[(?:[^\[\]]|\((?:\\.|[^\\()])*\))*\])\s*(Tj|TJ|'|")|(?:^|\s)(T\*|TD|Td|Tm)(?=\s|$)/g;
    let m;
    while ((m = opRegex.exec(block)) !== null) {
      if (m[3]) {
        if (m[3] === 'T*' || m[3] === 'TD' || m[3] === 'Td' || m[3] === 'Tm') {
          if (currentLine.trim()) flushLine();
        }
        continue;
      }
      const token = m[1];
      const op = m[2];
      if (op === "'" || op === '"') flushLine();
      if (token.startsWith('(') && token.endsWith(')')) {
        currentLine += unescapePdfLiteral(token.slice(1, -1));
      } else if (token.startsWith('<') && token.endsWith('>')) {
        currentLine += decodePdfHexString(token.slice(1, -1));
      } else if (token.startsWith('[') && token.endsWith(']')) {
        const inner = token.slice(1, -1);
        const partRegex = /(\((?:\\.|[^\\()])*\)|<[0-9A-Fa-f\s]+>|-?\d+(?:\.\d+)?)/g;
        let pm;
        while ((pm = partRegex.exec(inner)) !== null) {
          const p = pm[1];
          if (p.startsWith('(')) currentLine += unescapePdfLiteral(p.slice(1, -1));
          else if (p.startsWith('<')) currentLine += decodePdfHexString(p.slice(1, -1));
          else {
            const kerning = Number(p);
            if (Number.isFinite(kerning) && kerning < -180) currentLine += ' ';
          }
        }
      }
    }
    flushLine();
  }
  return lines.join('\n');
}

async function inflateBytes(bytes) {
  if (typeof DecompressionStream === 'undefined') return null;
  for (const format of ['deflate', 'deflate-raw']) {
    try {
      const ds = new DecompressionStream(format);
      const writer = ds.writable.getWriter();
      writer.write(bytes);
      writer.close();
      const resp = new Response(ds.readable);
      const buf = await resp.arrayBuffer();
      if (buf && buf.byteLength > 0) return new Uint8Array(buf);
    } catch (_) {
      // try next format
    }
  }
  return null;
}

export async function extractTextFromPdfBytesFallback(pdfBytes) {
  if (!pdfBytes || pdfBytes.length < 8) return '';
  let latin = '';
  const chunk = 32768;
  for (let i = 0; i < pdfBytes.length; i += chunk) {
    latin += String.fromCharCode.apply(null, pdfBytes.subarray(i, Math.min(pdfBytes.length, i + chunk)));
  }

  const parts = [];
  // Scan stream ... endstream blocks
  const streamRegex = /(<<[\s\S]{0,600}?>>)\s*stream\r?\n([\s\S]*?)\r?\n?endstream/g;
  let m;
  let count = 0;
  while ((m = streamRegex.exec(latin)) !== null && count < 400) {
    count++;
    const dict = m[1];
    const bodyStr = m[2];
    const isFlate = /\/FlateDecode/.test(dict);
    let streamText = '';
    if (isFlate) {
      const rawBytes = new Uint8Array(bodyStr.length);
      for (let i = 0; i < bodyStr.length; i++) rawBytes[i] = bodyStr.charCodeAt(i) & 0xff;
      const inflated = await inflateBytes(rawBytes);
      if (inflated) {
        let s = '';
        for (let i = 0; i < inflated.length; i += chunk) {
          s += String.fromCharCode.apply(null, inflated.subarray(i, Math.min(inflated.length, i + chunk)));
        }
        streamText = s;
      }
    } else {
      streamText = bodyStr;
    }

    if (streamText && streamText.includes('BT') && streamText.includes('ET')) {
      const extracted = extractTextOpsFromContentStream(streamText);
      if (extracted) parts.push(extracted);
    }
  }

  return parts.join('\n');
}

export async function extractPdfTextWithWorkersAi(env, pdfBytes, fileName) {
  if (!env || !env.AI || typeof env.AI.toMarkdown !== 'function') return '';
  try {
    const blob = new Blob([pdfBytes], { type: 'application/pdf' });
    const result = await env.AI.toMarkdown(
      [{ name: fileName || 'cibil_report.pdf', blob }],
      { conversionOptions: { pdf: { metadata: false } } }
    );
    if (Array.isArray(result) && result.length > 0) {
      return result
        .map((r) => (r && typeof r.data === 'string' ? r.data : ''))
        .filter(Boolean)
        .join('\n\n');
    }
    if (result && typeof result.data === 'string') return result.data;
    return '';
  } catch (err) {
    console.error('env.AI.toMarkdown failed:', err && err.message ? err.message : err);
    return '';
  }
}

// ---------- Deterministic Indian CIBIL / Bureau Report Parser ----------

function matchFirst(text, regexes) {
  for (const rx of regexes) {
    const m = text.match(rx);
    if (m && m[1] != null) {
      const val = cleanText(m[1]);
      if (val) return val;
    }
  }
  return '';
}

function detectBureauName(text) {
  const head = text.slice(0, 4000).toLowerCase();
  if (head.includes('transunion cibil') || head.includes('cibil transunion') || head.includes('cibil score')) {
    return 'TransUnion CIBIL';
  }
  if (head.includes('experian')) return 'Experian';
  if (head.includes('equifax')) return 'Equifax';
  if (head.includes('crif high mark') || head.includes('crif')) return 'CRIF High Mark';
  return 'TransUnion CIBIL';
}

export function extractApplicantProfile(text) {
  const head = text.slice(0, 10000);

  const name = matchFirst(head, [
    /(?:CONSUMER\s+NAME|APPLICANT\s+NAME|BORROWER\s+NAME|FULL\s+NAME)\s*[:|\-]\s*([A-Z][A-Za-z.\s]{2,60}?)(?=\s*(?:DATE\s+OF\s+BIRTH|DOB|GENDER|CONTROL\s+NUMBER|REPORT\s+DATE|PAN|\n|$))/i,
    /\bNAME\s*[:|\-]\s*([A-Z][A-Za-z.\s]{2,55}?)(?=\s*(?:DATE\s+OF\s+BIRTH|DOB|GENDER|AGE|TELEPHONE|MOBILE|PAN|\n|$))/i,
  ]);

  const pan = matchFirst(head, [
    /(?:INCOME\s+TAX\s+ID\s+NUMBER|PAN(?:\s+CARD)?(?:\s+NUMBER)?|PERMANENT\s+ACCOUNT\s+NUMBER)\s*[:|\-]?\s*([A-Z]{5}\d{4}[A-Z])\b/i,
    /\b([A-Z]{5}\d{4}[A-Z])\b/,
  ]).toUpperCase();

  const dob = normalizeDateString(matchFirst(head, [
    /(?:DATE\s+OF\s+BIRTH|DOB)\s*[:|\-]\s*([0-9A-Za-z\-\/ ]{6,20})/i,
  ]));

  const gender = matchFirst(head, [
    /\bGENDER\s*[:|\-]\s*(MALE|FEMALE|TRANSGENDER|OTHER)\b/i,
  ]);

  const mobile = matchFirst(head, [
    /(?:MOBILE(?:\s+NUMBER)?|TELEPHONE(?:\s+NUMBER)?|PHONE)\s*[:|\-]\s*(?:\+?91[\s-]?)?([6-9]\d{9})\b/i,
  ]);

  const email = matchFirst(head, [
    /(?:EMAIL(?:\s+ADDRESS|\s+ID)?)\s*[:|\-]\s*([A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,})/i,
    /\b([A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,})\b/,
  ]);

  const scoreRaw = matchFirst(head, [
    /(?:(?:TRANSUNION\s+)?CIBIL\s+(?:TRANSUNION\s+)?SCORE(?:\s*[\d.]+)?|CREDIT\s+SCORE|EXPERIAN\s+SCORE|CRIF\s+SCORE|EQUIFAX\s+SCORE)\s*[:|\-]?\s*\n?\s*([3-9]\d{2})\b/i,
    /\bSCORE\s*[:|\-]\s*([3-9]\d{2})\b/i,
  ]);
  const cibilScore = scoreRaw ? Number(scoreRaw) : null;

  const controlNumber = matchFirst(head, [
    /(?:CONTROL\s+NUMBER|ECN|REPORT\s+ORDER\s+NO\.?|REPORT\s+ID)\s*[:|\-]\s*([A-Z0-9,\-]{5,32})/i,
  ]);

  const reportDate = normalizeDateString(matchFirst(head, [
    /(?:REPORT\s+DATE|DATE\s+OF\s+REPORT|GENERATED\s+ON|AS\s+ON\s+DATE|DATE)\s*[:|\-]\s*([0-9A-Za-z\-\/ ]{6,20})/i,
  ]));

  return {
    applicant_name: name || '',
    pan_number: pan || '',
    dob: dob || '',
    gender: gender ? gender.charAt(0).toUpperCase() + gender.slice(1).toLowerCase() : '',
    mobile: mobile || '',
    email: email || '',
    cibil_score: (cibilScore && cibilScore >= 300 && cibilScore <= 900) ? cibilScore : null,
    control_number: controlNumber || '',
    report_date: reportDate || '',
    bureau_name: detectBureauName(text),
  };
}

function extractFieldFromBlock(block, labels) {
  const stopWords = [
    'MEMBER\\s+NAME', 'CREDIT\\s+GRANTOR', 'INSTITUTION\\s+NAME', 'BANK\\s+NAME', 'LENDER\\s+NAME', 'COMPANY\\s+NAME',
    'LENDER\\s+TYPE', 'INSTITUTION\\s+TYPE',
    'ACCOUNT\\s+TYPE', 'LOAN\\s+TYPE', 'FACILITY\\s+TYPE', 'TYPE\\s+OF\\s+ACCOUNT',
    'ACCOUNT\\s+NUMBER', 'ACCOUNT\\s+NO\\.?', 'LOAN\\s+ACCOUNT\\s+NO\\.?',
    'OWNERSHIP', 'ACCOUNT\\s+OWNERSHIP', 'RELATIONSHIP',
    'DATE\\s+OPENED', 'DATE\\s+DISBURSED', 'DISBURSEMENT\\s+DATE', 'LOAN\\s+DISBURSEMENT\\s+DATE', 'OPENED\\s+DATE',
    'DATE\\s+CLOSED', 'CLOSURE\\s+DATE', 'LOAN\\s+CLOS(?:URE|ER)\\s+DATE', 'CLOSED\\s+DATE',
    'DATE\\s+REPORTED', 'DATE\\s+OF\\s+LAST\\s+PAYMENT', 'LAST\\s+PAYMENT\\s+DATE',
    'HIGH\\s+CREDIT', 'SANCTIONED\\s+AMOUNT', 'LOAN\\s+AMOUNT', 'DISBURSED\\s+AMOUNT', 'DISBD\\s+AMT', 'CREDIT\\s+LIMIT',
    'CURRENT\\s+BALANCE', 'OUTSTANDING\\s+BALANCE',
    'AMOUNT\\s+OVERDUE', 'OVERDUE\\s+AMOUNT',
    'EMI(?:\\s+AMOUNT)?', 'INSTALLMENT\\s+AMOUNT',
    'REPAYMENT\\s+TENURE', 'TENURE', 'PAYMENT\\s+FREQUENCY',
    'WRITTEN[\\s-]*OFF\\s+AMOUNT\\s*\\(TOTAL\\)', 'TOTAL\\s+WRITE[\\s-]*OFF\\s+AMOUNT', 'WRITTEN[\\s-]*OFF\\s+AMOUNT',
    'WRITTEN[\\s-]*OFF\\s+AMOUNT\\s*\\(PRINCIPAL\\)',
    'SETTLEMENT\\s+AMOUNT',
    'WRITTEN[\\s-]*OFF\\s+AND\\s+SETTLED\\s+STATUS', 'ACCOUNT\\s+STATUS', 'LOAN\\s+STATUS', 'STATUS',
    'SUIT\\s+FILED', 'COLLATERAL', 'RATE\\s+OF\\s+INTEREST', 'INTEREST\\s+RATE',
    'PAYMENT\\s+HISTORY', 'DPD', 'DATES', 'AMOUNTS', 'ACCOUNT\\s+DETAILS',
  ].join('|');

  for (const label of labels) {
    const rx = new RegExp(
      `(?:^|[\\n|•])\\s*(?:${label})\\s*[:|\\-]?\\s*([^\\n|]{1,120})`,
      'i'
    );
    const m = block.match(rx);
    if (m && m[1]) {
      let val = m[1].trim();
      // Trim if another label starts on the same line (multi-column PDF layout)
      const cutRx = new RegExp(`\\s+(?:${stopWords})\\s*[:|\\-]?.*$`, 'i');
      val = val.replace(cutRx, '').trim();
      // Clean trailing markdown table pipe or stray colon
      val = val.replace(/^[:|\-\s]+/, '').replace(/[|]+$/, '').trim();
      if (val && !new RegExp(`^(?:${stopWords})$`, 'i').test(val)) {
        return val;
      }
    }
    // Also check inline label anywhere on the line (for 2-3 column tables)
    const inlineRx = new RegExp(
      `\\b(?:${label})\\s*[:|\\-]\\s*([^\\n|]{1,90})`,
      'i'
    );
    const im = block.match(inlineRx);
    if (im && im[1]) {
      let val = im[1].trim();
      const cutRx = new RegExp(`\\s+(?:${stopWords})\\s*[:|\\-]?.*$`, 'i');
      val = val.replace(cutRx, '').trim();
      val = val.replace(/^[:|\-\s]+/, '').replace(/[|]+$/, '').trim();
      if (val && !new RegExp(`^(?:${stopWords})$`, 'i').test(val)) {
        return val;
      }
    }
  }
  return '';
}

function extractPaymentHistoryFromBlock(block) {
  // Isolate payment history / DPD section if present
  const phStart = block.search(/(?:PAYMENT\s+HISTORY|DAYS\s+PAST\s+DUE|\bDPD\b)/i);
  const phSection = phStart >= 0 ? block.slice(phStart) : '';
  if (!phSection) {
    return analyzePaymentHistoryTokens([]);
  }

  // Pattern A: Paired Month-Year + DPD tokens (e.g., "Dec-25 000", "Nov 2025: 030", "01-25 000")
  const tokens = [];
  const pairedRegex = /\b((?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[-\s']?\d{2,4}|\d{2}[-/]\d{2,4})\s*[:|\-]?\s*(000|\d{3}|XXX|STD|SMA|SUB|DBT|LSS)\b/gi;
  let pm;
  while ((pm = pairedRegex.exec(phSection)) !== null) {
    tokens.push({ month: cleanText(pm[1]), code: pm[2].toUpperCase() });
  }
  if (tokens.length >= 2) {
    return analyzePaymentHistoryTokens(tokens);
  }

  // Pattern B: TransUnion CIBIL two-row grid (row of DPD codes above/below row of Month-Year headers)
  // e.g.:
  //   000 000 030 000 000 XXX
  //   Dec-25 Nov-25 Oct-25 Sep-25 Aug-25 Jul-25
  const lines = phSection.split('\n').map((l) => l.trim()).filter(Boolean);
  const monthTokens = [];
  const dpdTokens = [];

  for (const line of lines) {
    if (/^(?:PAYMENT\s+HISTORY|START\s+DATE|END\s+DATE|DAYS\s+PAST\s+DUE|DPD\s+HISTORY)/i.test(line)) {
      // Check if inline DPD codes appear right after a colon on the same line
      const afterColon = line.split(':').slice(1).join(':');
      if (afterColon) {
        const inlineCodes = afterColon.match(/\b(?:000|\d{3}|XXX|STD|SMA|SUB|DBT|LSS)\b/g);
        if (inlineCodes && inlineCodes.length >= 2) {
          for (const c of inlineCodes) dpdTokens.push(c.toUpperCase());
        }
      }
      continue;
    }
    const lineMonths = line.match(/\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[-\s']?\d{2,4}\b/gi);
    if (lineMonths && lineMonths.length >= 2) {
      for (const lm of lineMonths) monthTokens.push(cleanText(lm));
      continue;
    }
    // Strip dates like 01-12-2025 before scanning for 3-digit DPD tokens
    const sanitized = line.replace(/\b\d{1,2}[-/]\d{1,2}[-/]\d{2,4}\b/g, ' ');
    const lineCodes = sanitized.match(/\b(?:000|\d{3}|XXX|STD|SMA|SUB|DBT|LSS)\b/g);
    if (lineCodes && lineCodes.length >= 2) {
      // Avoid picking up 3-digit years or amounts with commas
      if (!/[₹,]/.test(sanitized)) {
        for (const c of lineCodes) dpdTokens.push(c.toUpperCase());
      }
    }
  }

  if (dpdTokens.length > 0) {
    const merged = dpdTokens.map((code, idx) => ({
      month: monthTokens[idx] || '',
      code,
    }));
    return analyzePaymentHistoryTokens(merged);
  }

  // Pattern C: Explicit textual payment history status (e.g., "Payment History Status: Clean (000)")
  const explicit = extractFieldFromBlock(phSection, [
    'PAYMENT\\s+HISTORY\\s+STATUS',
    'DPD\\s+STATUS',
    'REPAYMENT\\s+TRACK',
  ]);
  if (explicit) {
    return {
      status: explicit,
      total_months: 0,
      on_time_count: 0,
      dpd_1_29_count: 0,
      dpd_30_plus_count: 0,
      dpd_60_plus_count: 0,
      dpd_90_plus_count: 0,
      not_reported_count: 0,
      max_dpd: 0,
      asset_classes: [],
      sequence: explicit,
    };
  }

  return analyzePaymentHistoryTokens([]);
}

function splitAccountBlocks(fullText) {
  // Trim enquiries section from the end so enquiries are not misparsed as accounts
  const enqMatch = fullText.match(/\n\s*(?:ENQUIR(?:Y|IES)\s+(?:INFORMATION|DETAILS|SECTION)|CREDIT\s+ENQUIRIES|ENQUIRIES\s*\(\d+\))/i);
  const accountsZone = enqMatch ? fullText.slice(0, enqMatch.index) : fullText;

  // Locate where the Accounts section begins if labeled
  const accStartMatch = accountsZone.match(/(?:^|\n)\s*(?:ACCOUNT\s*\(S\)|ACCOUNT\s+INFORMATION|ACCOUNT\s+DETAILS|ALL\s+ACCOUNTS|CREDIT\s+ACCOUNT\s+DETAILS|TRADELINE\s+DETAILS)/i);
  const body = accStartMatch ? accountsZone.slice(accStartMatch.index) : accountsZone;

  // Strategy 1: Split on repeated "MEMBER NAME" or "ACCOUNT DETAILS" or "CREDIT GRANTOR" headers
  const splitters = [
    /(?=(?:^|\n)\s*(?:ACCOUNT\s+#?\d+|ACCOUNT\s+DETAILS\b))/gi,
    /(?=(?:^|\n)\s*(?:MEMBER\s+NAME|CREDIT\s+GRANTOR|LENDER\s+NAME|INSTITUTION\s+NAME|BANK\s+NAME)\s*[:|\-])/gi,
    /(?=(?:^|\n)\s*(?:ACCOUNT\s+TYPE|LOAN\s+TYPE|TYPE\s+OF\s+ACCOUNT)\s*[:|\-])/gi,
  ];

  for (const rx of splitters) {
    const rawParts = body.split(rx).map((s) => s.trim()).filter(Boolean);
    // Keep only chunks that look like real tradeline blocks (must contain at least 2 account keywords)
    const valid = rawParts.filter((part) => {
      let score = 0;
      if (/account\s+type|loan\s+type|facility\s+type/i.test(part)) score++;
      if (/account\s+num|account\s+no/i.test(part)) score++;
      if (/member\s+name|credit\s+grantor|bank\s+name|institution|lender/i.test(part)) score++;
      if (/high\s+credit|sanctioned|loan\s+amount|disbursed|credit\s+limit/i.test(part)) score++;
      if (/current\s+balance|amount\s+overdue|date\s+opened|date\s+disbursed/i.test(part)) score++;
      return score >= 2;
    });
    if (valid.length >= 1) return valid;
  }

  return [];
}

function parseSingleAccountBlock(block) {
  const accountType = extractFieldFromBlock(block, [
    'ACCOUNT\\s+TYPE',
    'LOAN\\s+TYPE',
    'TYPE\\s+OF\\s+ACCOUNT',
    'FACILITY\\s+TYPE',
    'TYPE',
  ]);

  const accountNumber = extractFieldFromBlock(block, [
    'ACCOUNT\\s+NUMBER',
    'ACCOUNT\\s+NO\\.?',
    'LOAN\\s+ACCOUNT\\s+NUMBER',
    'LOAN\\s+ACCOUNT\\s+NO\\.?',
  ]);

  const creditGrantor = extractFieldFromBlock(block, [
    'MEMBER\\s+NAME',
    'CREDIT\\s+GRANTOR(?:\\s*/\\s*COMPANY\\s+NAME)?',
    'INSTITUTION\\s+NAME',
    'REPORTING\\s+INSTITUTION',
    'BANK\\s+NAME',
    'LENDER\\s+NAME',
    'COMPANY\\s+NAME',
    'FINANCIER',
  ]) || 'Not Disclosed';

  const explicitLenderType = extractFieldFromBlock(block, [
    'LENDER\\s+TYPE',
    'INSTITUTION\\s+TYPE',
    'MEMBER\\s+TYPE',
  ]);

  const ownership = extractFieldFromBlock(block, [
    'OWNERSHIP',
    'ACCOUNT\\s+OWNERSHIP',
    'OWNERSHIP\\s+INDICATOR',
    'RELATIONSHIP',
  ]) || 'Individual';

  const disbursementDate = normalizeDateString(extractFieldFromBlock(block, [
    'DATE\\s+OPENED\\s*/\\s*DISBURSED',
    'DATE\\s+OPENED',
    'DATE\\s+DISBURSED',
    'LOAN\\s+DISBURSEMENT\\s+DATE',
    'DISBURSEMENT\\s+DATE',
    'OPENED\\s+DATE',
    'SANCTION\\s+DATE',
  ]));

  const closureDate = normalizeDateString(extractFieldFromBlock(block, [
    'DATE\\s+CLOSED',
    'LOAN\\s+CLOS(?:URE|ER)\\s+DATE',
    'CLOSURE\\s+DATE',
    'CLOSED\\s+DATE',
    'DATE\\s+OF\\s+CLOSURE',
  ]));

  const loanAmountRaw = extractFieldFromBlock(block, [
    'HIGH\\s+CREDIT\\s*/\\s*SANCTIONED\\s+AMOUNT',
    'SANCTIONED\\s+AMOUNT\\s*/\\s*HIGH\\s+CREDIT',
    'LOAN\\s+AMOUNT\\s*/\\s*DISBD\\s+AMT\\s*/\\s*HIGH\\s+CREDIT',
    'HIGH\\s+CREDIT',
    'SANCTIONED\\s+AMOUNT',
    'DISBURSED\\s+AMOUNT',
    'DISBD\\s+AMT',
    'LOAN\\s+AMOUNT',
    'CREDIT\\s+LIMIT',
  ]);

  const currentBalanceRaw = extractFieldFromBlock(block, [
    'CURRENT\\s+BALANCE',
    'OUTSTANDING\\s+BALANCE',
    'BALANCE',
  ]);

  const emiRaw = extractFieldFromBlock(block, [
    'EMI\\s+AMOUNT',
    'EMI',
    'INSTALLMENT\\s+AMOUNT',
    'MONTHLY\\s+EMI',
  ]);

  const tenureRaw = extractFieldFromBlock(block, [
    'REPAYMENT\\s+TENURE',
    'LOAN\\s+TENURE',
    'TENURE',
  ]);

  const overdueRaw = extractFieldFromBlock(block, [
    'AMOUNT\\s+OVERDUE',
    'OVERDUE\\s+AMOUNT',
    'OVERDUE',
  ]);

  const writeoffRaw = extractFieldFromBlock(block, [
    'WRITTEN[\\s-]*OFF\\s+AMOUNT\\s*\\(TOTAL\\)',
    'TOTAL\\s+WRITE[\\s-]*OFF\\s+AMOUNT',
    'WRITTEN[\\s-]*OFF\\s+AMOUNT',
    'WRITE[\\s-]*OFF\\s+AMOUNT',
  ]);

  const settlementRaw = extractFieldFromBlock(block, [
    'SETTLEMENT\\s+AMOUNT',
    'SETTLED\\s+AMOUNT',
  ]);

  const rawStatus = extractFieldFromBlock(block, [
    'WRITTEN[\\s-]*OFF\\s+AND\\s+SETTLED\\s+STATUS',
    'WRITTEN[\\s-]*OFF\\s*/\\s*SETTLED\\s+STATUS',
    'LOAN\\s+STATUS',
    'ACCOUNT\\s+STATUS',
    'STATUS',
  ]);

  const suitFiled = extractFieldFromBlock(block, [
    'SUIT\\s+FILED\\s*/\\s*WILFUL\\s+DEFAULT',
    'SUIT\\s+FILED',
  ]);

  const loanAmount = parseIndianAmount(loanAmountRaw);
  const currentBalance = parseIndianAmount(currentBalanceRaw);
  const emi = parseIndianAmount(emiRaw);
  const overdueAmount = parseIndianAmount(overdueRaw);
  const totalWriteoffAmount = parseIndianAmount(writeoffRaw);
  const settlementAmount = parseIndianAmount(settlementRaw);
  const tenure = normalizeTenure(tenureRaw);

  const loanStatus = deriveLoanStatus(
    rawStatus,
    closureDate,
    totalWriteoffAmount,
    settlementAmount,
    currentBalance,
    suitFiled
  );

  const lenderType = classifyLenderType(creditGrantor, explicitLenderType);
  const ph = extractPaymentHistoryFromBlock(block);

  return normalizeAccountRecord({
    account_type: accountType,
    account_number: accountNumber,
    lender_type: lenderType,
    loan_amount: loanAmount,
    credit_grantor: creditGrantor,
    ownership,
    loan_disbursement_date: disbursementDate,
    loan_status: loanStatus,
    loan_closure_date: closureDate,
    current_balance: currentBalance,
    emi,
    tenure,
    overdue_amount: overdueAmount,
    total_writeoff_amount: totalWriteoffAmount,
    settlement_amount: settlementAmount,
    payment_history_status: ph.status,
    payment_history_meta: ph,
  });
}

function parseMarkdownTableAccounts(fullText) {
  // Support Markdown/pipe-delimited tables produced by toMarkdown or tabular bureau exports
  const lines = fullText.split('\n');
  const accounts = [];
  let headerMap = null;

  for (const rawLine of lines) {
    const line = rawLine.trim();
    if (!line.includes('|')) {
      headerMap = null;
      continue;
    }
    const cells = line.replace(/^\|/, '').replace(/\|$/, '').split('|').map((c) => cleanText(c));
    if (cells.length < 4) continue;
    if (cells.every((c) => /^[-:\s]+$/.test(c))) continue; // markdown separator row

    const joinedLower = cells.join(' ').toLowerCase();
    if (
      !headerMap &&
      (joinedLower.includes('account type') || joinedLower.includes('loan type')) &&
      (joinedLower.includes('balance') || joinedLower.includes('sanctioned') || joinedLower.includes('high credit') || joinedLower.includes('disbursed') || joinedLower.includes('status'))
    ) {
      headerMap = cells.map((h) => h.toLowerCase());
      continue;
    }

    if (headerMap && cells.length >= 4) {
      const getBy = (patterns) => {
        for (let i = 0; i < headerMap.length; i++) {
          if (patterns.some((p) => p.test(headerMap[i]))) {
            return cells[i] || '';
          }
        }
        return '';
      };

      const accType = getBy([/account\s*type|loan\s*type|facility/i]);
      if (!accType || /^total$/i.test(accType)) continue;
      const grantor = getBy([/grantor|member|bank|institution|company|lender\s*name/i]) || 'Not Disclosed';
      const explicitLenderType = getBy([/lender\s*type|institution\s*type/i]);
      const closureDate = normalizeDateString(getBy([/clos(?:ure|er|ed)\s*date/i]));
      const loanAmount = parseIndianAmount(getBy([/loan\s*amt|loan\s*amount|disb(?:d|ursed)|high\s*credit|sanctioned|credit\s*limit/i]));
      const currentBalance = parseIndianAmount(getBy([/current\s*bal|outstanding|balance/i]));
      const emi = parseIndianAmount(getBy([/\bemi\b|installment/i]));
      const overdueAmount = parseIndianAmount(getBy([/overdue/i]));
      const totalWriteoffAmount = parseIndianAmount(getBy([/write[\s-]*off|written[\s-]*off/i]));
      const settlementAmount = parseIndianAmount(getBy([/settlement|settled\s*amt/i]));
      const rawStatus = getBy([/loan\s*status|account\s*status|^status$/i]);
      const phRaw = getBy([/payment\s*history|dpd/i]);

      accounts.push(
        normalizeAccountRecord({
          account_type: accType,
          account_number: getBy([/account\s*no|account\s*num/i]),
          lender_type: classifyLenderType(grantor, explicitLenderType),
          loan_amount: loanAmount,
          credit_grantor: grantor,
          ownership: getBy([/ownership|relation/i]) || 'Individual',
          loan_disbursement_date: normalizeDateString(getBy([/disburs|open(?:ed)?\s*date/i])),
          loan_status: deriveLoanStatus(rawStatus, closureDate, totalWriteoffAmount, settlementAmount, currentBalance),
          loan_closure_date: closureDate,
          current_balance: currentBalance,
          emi,
          tenure: normalizeTenure(getBy([/tenure/i])),
          overdue_amount: overdueAmount,
          total_writeoff_amount: totalWriteoffAmount,
          settlement_amount: settlementAmount,
          payment_history_status: phRaw || 'Not Available',
        })
      );
    }
  }

  return accounts;
}

export function extractEnquiries(fullText) {
  const enqMatch = fullText.match(/(?:^|\n)\s*(?:ENQUIR(?:Y|IES)\s+(?:INFORMATION|DETAILS|SECTION)|CREDIT\s+ENQUIRIES|ENQUIRIES\s*\(\d+\))/i);
  if (!enqMatch) return [];
  const section = fullText.slice(enqMatch.index);
  const enquiries = [];
  const lines = section.split('\n').map((l) => l.trim()).filter(Boolean);

  for (const line of lines) {
    // Match date + institution + purpose + amount pattern
    const dateM = line.match(/\b(\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4}|\d{1,2}[\s-][A-Za-z]{3}[\s-]\d{2,4})\b/);
    if (!dateM) continue;
    if (/report\s+date|date\s+of\s+enquiry|enquiry\s+date/i.test(line)) continue;

    const cleanLine = line.replace(/^\|/, '').replace(/\|$/, '');
    if (cleanLine.includes('|')) {
      const cols = cleanLine.split('|').map((c) => cleanText(c)).filter(Boolean);
      if (cols.length >= 2) {
        const dt = normalizeDateString(dateM[1]);
        const nonDate = cols.filter((c) => normalizeDateString(c) !== dt);
        const amtCol = nonDate.find((c) => /^[₹Rs.\s]*[\d,]+(?:\.\d+)?$/i.test(c));
        const textCols = nonDate.filter((c) => c !== amtCol);
        enquiries.push({
          enquiry_date: dt,
          member_name: textCols[0] || 'Not Disclosed',
          enquiry_purpose: textCols[1] || '',
          enquiry_amount: parseIndianAmount(amtCol || 0),
        });
        continue;
      }
    }

    // Space-separated row: "HDFC BANK   12-10-2025   Personal Loan   500000" or "12-10-2025  HDFC BANK  Personal Loan  5,00,000"
    const dt = normalizeDateString(dateM[1]);
    const rest = cleanText(line.replace(dateM[0], ' '));
    const amtM = rest.match(/([₹]?\s?\d[\d,]{2,})\s*$/);
    const amount = amtM ? parseIndianAmount(amtM[1]) : 0;
    const textPart = amtM ? cleanText(rest.slice(0, amtM.index)) : rest;
    const purposeM = textPart.match(/(Personal\s+Loan|Home\s+Loan|Business\s+Loan|Auto\s+Loan|Credit\s+Card|Consumer\s+Loan|Gold\s+Loan|Two-?Wheeler\s+Loan|Property\s+Loan|Loan\s+Against\s+Property|Education\s+Loan|Overdraft|Commercial\s+Vehicle\s+Loan|Microfinance|Other)/i);
    const purpose = purposeM ? cleanText(purposeM[1]) : '';
    const member = purposeM ? cleanText(textPart.replace(purposeM[0], '')) : textPart;

    if (member || purpose || amount > 0) {
      enquiries.push({
        enquiry_date: dt,
        member_name: member || 'Not Disclosed',
        enquiry_purpose: purpose,
        enquiry_amount: amount,
      });
    }
  }

  return enquiries.slice(0, 150);
}

export function normalizeAccountRecord(raw) {
  const r = raw && typeof raw === 'object' ? raw : {};
  const grantor = cleanText(
    r.credit_grantor || r.bank_name || r.institution_name || r.company_name || r.member_name || ''
  ) || 'Not Disclosed';

  const loanAmount = parseIndianAmount(
    r.loan_amount ?? r.disbursed_amount ?? r.sanctioned_amount ?? r.high_credit ?? 0
  );
  const currentBalance = parseIndianAmount(r.current_balance ?? 0);
  const emi = parseIndianAmount(r.emi ?? 0);
  const overdueAmount = parseIndianAmount(r.overdue_amount ?? 0);
  const totalWriteoffAmount = parseIndianAmount(r.total_writeoff_amount ?? r.writeoff_amount ?? 0);
  const settlementAmount = parseIndianAmount(r.settlement_amount ?? 0);
  const disbursementDate = normalizeDateString(r.loan_disbursement_date ?? r.date_opened ?? '');
  const closureDate = normalizeDateString(r.loan_closure_date ?? r.date_closed ?? '');
  const tenure = normalizeTenure(r.tenure ?? r.repayment_tenure ?? '');
  const lenderType = classifyLenderType(grantor, r.lender_type || '');
  const loanStatus = deriveLoanStatus(
    r.loan_status || r.account_status || '',
    closureDate,
    totalWriteoffAmount,
    settlementAmount,
    currentBalance
  );

  const phStatus = cleanText(r.payment_history_status || '') || 'Not Available';
  const phMeta = (r.payment_history_meta && typeof r.payment_history_meta === 'object')
    ? r.payment_history_meta
    : {
        status: phStatus,
        total_months: 0,
        on_time_count: 0,
        dpd_1_29_count: 0,
        dpd_30_plus_count: 0,
        dpd_60_plus_count: 0,
        dpd_90_plus_count: 0,
        not_reported_count: 0,
        max_dpd: 0,
        asset_classes: [],
        sequence: '',
      };

  return {
    account_type: cleanText(r.account_type || 'Unknown'),
    account_number: cleanText(r.account_number || '-'),
    lender_type: lenderType,
    loan_amount: loanAmount,
    credit_grantor: grantor,
    ownership: cleanText(r.ownership || 'Individual'),
    loan_disbursement_date: disbursementDate || '-',
    loan_status: loanStatus,
    loan_closure_date: closureDate || (loanStatus === 'Active' ? '-' : ''),
    current_balance: currentBalance,
    emi,
    tenure: tenure || '-',
    overdue_amount: overdueAmount,
    total_writeoff_amount: totalWriteoffAmount,
    settlement_amount: settlementAmount,
    payment_history_status: phStatus,
    payment_history_meta: phMeta,
  };
}

export function computeCibilSummary(profile, accounts, enquiries = []) {
  let activeAccounts = 0;
  let closedAccounts = 0;
  let writtenOffAccounts = 0;
  let settledAccounts = 0;
  let overdueAccounts = 0;
  let delayedAccounts = 0;
  let totalSanctioned = 0;
  let totalCurrentBalance = 0;
  let totalActiveEmi = 0;
  let totalOverdue = 0;
  let totalWriteoff = 0;
  let totalSettlement = 0;
  let maxDpdOverall = 0;

  for (const acc of accounts) {
    const st = String(acc.loan_status || '').toLowerCase();
    const isClosed = st === 'closed';
    if (isClosed) closedAccounts++;
    else activeAccounts++;

    if (st.includes('written') || st.includes('write-off') || acc.total_writeoff_amount > 0) writtenOffAccounts++;
    if (st.includes('settled') || acc.settlement_amount > 0) settledAccounts++;
    if (acc.overdue_amount > 0) overdueAccounts++;

    totalSanctioned += Number(acc.loan_amount) || 0;
    totalCurrentBalance += Number(acc.current_balance) || 0;
    if (!isClosed) totalActiveEmi += Number(acc.emi) || 0;
    totalOverdue += Number(acc.overdue_amount) || 0;
    totalWriteoff += Number(acc.total_writeoff_amount) || 0;
    totalSettlement += Number(acc.settlement_amount) || 0;

    const maxDpd = Number(acc.payment_history_meta && acc.payment_history_meta.max_dpd) || 0;
    if (maxDpd > maxDpdOverall) maxDpdOverall = maxDpd;
    if (maxDpd > 0 || /delay|high\s*risk|30\+|60\+|90\+/i.test(acc.payment_history_status || '')) {
      delayedAccounts++;
    }
  }

  let riskGrade = 'Low Risk (Prime)';
  const score = profile.cibil_score;
  if (writtenOffAccounts > 0 || settledAccounts > 0 || totalOverdue > 0 || maxDpdOverall >= 90 || (score != null && score < 650)) {
    riskGrade = 'High Risk (Derogatory / Delinquent)';
  } else if (delayedAccounts > 0 || maxDpdOverall >= 30 || (score != null && score < 720)) {
    riskGrade = 'Moderate Risk (Review DPD)';
  }

  return {
    applicant_name: profile.applicant_name || '',
    pan_number: profile.pan_number || '',
    dob: profile.dob || '',
    gender: profile.gender || '',
    mobile: profile.mobile || '',
    email: profile.email || '',
    cibil_score: profile.cibil_score ?? null,
    control_number: profile.control_number || '',
    report_date: profile.report_date || '',
    bureau_name: profile.bureau_name || 'TransUnion CIBIL',
    total_accounts: accounts.length,
    active_accounts: activeAccounts,
    closed_accounts: closedAccounts,
    written_off_accounts: writtenOffAccounts,
    settled_accounts: settledAccounts,
    overdue_accounts: overdueAccounts,
    delayed_accounts: delayedAccounts,
    max_dpd_overall: maxDpdOverall,
    total_sanctioned: Math.round(totalSanctioned * 100) / 100,
    total_current_balance: Math.round(totalCurrentBalance * 100) / 100,
    total_active_emi: Math.round(totalActiveEmi * 100) / 100,
    total_overdue: Math.round(totalOverdue * 100) / 100,
    total_writeoff: Math.round(totalWriteoff * 100) / 100,
    total_settlement: Math.round(totalSettlement * 100) / 100,
    total_enquiries: enquiries.length,
    risk_grade: riskGrade,
  };
}

export function parseCibilTextDeterministic(rawText) {
  const normalizedText = String(rawText || '')
    .replace(/\r\n/g, '\n')
    .replace(/\r/g, '\n');

  const profile = extractApplicantProfile(normalizedText);
  const blocks = splitAccountBlocks(normalizedText);
  let accounts = blocks.map(parseSingleAccountBlock).filter((a) => {
    return (
      a.account_type !== 'Unknown' ||
      (a.account_number && a.account_number !== '-') ||
      a.loan_amount > 0 ||
      a.current_balance > 0
    );
  });

  if (accounts.length === 0) {
    accounts = parseMarkdownTableAccounts(normalizedText);
  }

  const enquiries = extractEnquiries(normalizedText);
  const summary = computeCibilSummary(profile, accounts, enquiries);

  return {
    summary,
    accounts,
    enquiries,
    engine: 'deterministic-bureau-parser',
  };
}

// ---------- Cloudflare Workers AI Structured Verification / Enrichment ----------

async function runWorkersAiCibilExtraction(env, rawText) {
  if (!env || !env.AI || typeof env.AI.run !== 'function') return null;
  const text = String(rawText || '').trim();
  if (text.length < 40) return null;

  const systemPrompt =
    'You are an expert Indian Credit Bureau (TransUnion CIBIL, Experian, Equifax, CRIF High Mark) PDF underwriter parser. ' +
    'Extract ONLY factual information explicitly present in the provided credit report text. NEVER invent or fabricate values. ' +
    'Return ONLY valid JSON (no markdown fences) with exact keys: ' +
    '{"applicant_name":"","pan_number":"","dob":"","gender":"","mobile":"","email":"","cibil_score":null,"control_number":"","report_date":"","bureau_name":"TransUnion CIBIL",' +
    '"accounts":[{"account_type":"","account_number":"","lender_type":"","loan_amount":0,"credit_grantor":"","ownership":"","loan_disbursement_date":"","loan_status":"","loan_closure_date":"","current_balance":0,"emi":0,"tenure":"","overdue_amount":0,"total_writeoff_amount":0,"settlement_amount":0,"payment_history_status":""}]}. ' +
    'All numeric amounts must be plain numbers (no commas or currency symbols). Dates should be DD-MM-YYYY. If a field is absent use "" or 0.';

  // Chunk large reports so every tradeline is captured within token limits
  const chunkSize = 9500;
  const chunks = [];
  for (let i = 0; i < text.length && chunks.length < 5; i += chunkSize) {
    chunks.push(text.slice(i, i + chunkSize));
  }

  let mergedProfile = {};
  const allAccounts = [];
  const models = ['@cf/meta/llama-3.3-70b-instruct-fp8-fast', '@cf/meta/llama-3.1-8b-instruct'];

  for (let idx = 0; idx < chunks.length; idx++) {
    let chunkParsed = null;
    for (const model of models) {
      try {
        const res = await env.AI.run(model, {
          messages: [
            { role: 'system', content: systemPrompt },
            {
              role: 'user',
              content: `Extract CIBIL report data from part ${idx + 1}/${chunks.length}:\n\n${chunks[idx]}`,
            },
          ],
          max_tokens: 2048,
        });
        const rawOut = res && (res.response || (res.result && res.result.response))
          ? String(res.response || res.result.response).trim()
          : '';
        const jsonMatch = rawOut.match(/\{[\s\S]*\}/);
        if (jsonMatch) {
          chunkParsed = JSON.parse(jsonMatch[0]);
          break;
        }
      } catch (err) {
        console.error(`Workers AI (${model}) CIBIL parse warning:`, err && err.message ? err.message : err);
      }
    }

    if (chunkParsed && typeof chunkParsed === 'object') {
      if (idx === 0) {
        mergedProfile = {
          applicant_name: cleanText(chunkParsed.applicant_name || ''),
          pan_number: cleanText(chunkParsed.pan_number || '').toUpperCase(),
          dob: normalizeDateString(chunkParsed.dob || ''),
          gender: cleanText(chunkParsed.gender || ''),
          mobile: cleanText(chunkParsed.mobile || ''),
          email: cleanText(chunkParsed.email || ''),
          cibil_score: (Number(chunkParsed.cibil_score) >= 300 && Number(chunkParsed.cibil_score) <= 900)
            ? Number(chunkParsed.cibil_score)
            : null,
          control_number: cleanText(chunkParsed.control_number || ''),
          report_date: normalizeDateString(chunkParsed.report_date || ''),
          bureau_name: cleanText(chunkParsed.bureau_name || 'TransUnion CIBIL'),
        };
      }
      if (Array.isArray(chunkParsed.accounts)) {
        for (const a of chunkParsed.accounts) {
          if (a && typeof a === 'object') {
            allAccounts.push(normalizeAccountRecord(a));
          }
        }
      }
    }
  }

  if (allAccounts.length === 0 && !mergedProfile.applicant_name && !mergedProfile.cibil_score) {
    return null;
  }

  return { profile: mergedProfile, accounts: allAccounts };
}

function deduplicateAccounts(accounts) {
  const seen = new Set();
  const result = [];
  for (const acc of accounts) {
    const sig = [
      (acc.account_type || '').toLowerCase(),
      (acc.account_number || '').toLowerCase(),
      (acc.credit_grantor || '').toLowerCase(),
      acc.loan_disbursement_date || '',
      acc.loan_amount || 0,
    ].join('|');
    if (seen.has(sig)) continue;
    seen.add(sig);
    result.push(acc);
  }
  return result;
}

export async function analyzeCibilDocument({ env, pdfBytes, fileName, extractedText }) {
  let workingText = String(extractedText || '').trim();
  let textSource = workingText ? 'client-pdfjs' : '';

  if (!workingText && pdfBytes && pdfBytes.byteLength > 0) {
    if (isPdfEncryptedBytes(pdfBytes)) {
      return {
        error: 'PASSWORD_REQUIRED',
        code: 'PASSWORD_REQUIRED',
        message: 'This CIBIL PDF is password-protected. Please enter the PDF password to unlock and analyze it.',
      };
    }
    const aiMd = await extractPdfTextWithWorkersAi(env, pdfBytes, fileName);
    if (aiMd && aiMd.trim().length >= 30) {
      workingText = aiMd.trim();
      textSource = 'cloudflare-ai-tomarkdown';
    } else {
      const fallbackText = await extractTextFromPdfBytesFallback(pdfBytes);
      if (fallbackText && fallbackText.trim().length >= 20) {
        workingText = fallbackText.trim();
        textSource = 'edge-pdf-stream-parser';
      }
    }
  }

  if (!workingText || workingText.length < 20) {
    return {
      error: 'UNREADABLE_PDF',
      code: 'UNREADABLE_PDF',
      message: 'Could not extract readable text from this PDF. If it is a scanned image PDF or password-locked file, please upload an original digital CIBIL PDF or provide its password.',
    };
  }

  const deterministic = parseCibilTextDeterministic(workingText);
  let finalProfile = { ...deterministic.summary };
  let finalAccounts = deterministic.accounts;
  const finalEnquiries = deterministic.enquiries;
  let engine = `${textSource || 'text'} + deterministic-bureau-parser`;

  // Use Cloudflare Workers AI LLM to enrich if deterministic parser found 0 accounts
  // or if key profile/account fields are largely missing
  const needsAiEnrichment =
    finalAccounts.length === 0 ||
    finalAccounts.every((a) => a.loan_amount === 0 && a.current_balance === 0) ||
    (!finalProfile.applicant_name && !finalProfile.cibil_score);

  if (needsAiEnrichment && env && env.AI && typeof env.AI.run === 'function') {
    const aiResult = await runWorkersAiCibilExtraction(env, workingText);
    if (aiResult) {
      const p = aiResult.profile || {};
      finalProfile = {
        applicant_name: finalProfile.applicant_name || p.applicant_name || '',
        pan_number: finalProfile.pan_number || p.pan_number || '',
        dob: finalProfile.dob || p.dob || '',
        gender: finalProfile.gender || p.gender || '',
        mobile: finalProfile.mobile || p.mobile || '',
        email: finalProfile.email || p.email || '',
        cibil_score: finalProfile.cibil_score ?? p.cibil_score ?? null,
        control_number: finalProfile.control_number || p.control_number || '',
        report_date: finalProfile.report_date || p.report_date || '',
        bureau_name: finalProfile.bureau_name || p.bureau_name || 'TransUnion CIBIL',
      };
      if (aiResult.accounts && aiResult.accounts.length > finalAccounts.length) {
        finalAccounts = deduplicateAccounts(aiResult.accounts);
      }
      engine = `${textSource || 'text'} + cloudflare-workers-ai`;
    }
  }

  finalAccounts = deduplicateAccounts(finalAccounts);
  const summary = computeCibilSummary(finalProfile, finalAccounts, finalEnquiries);

  return {
    summary,
    accounts: finalAccounts,
    enquiries: finalEnquiries,
    extraction_engine: engine,
  };
}

// ---------- Genuine Multi-Sheet Excel (.xlsx) Workbook Generator ----------

export function buildCibilAnalysisWorkbook(analysis) {
  const summary = (analysis && analysis.summary && typeof analysis.summary === 'object') ? analysis.summary : {};
  const accounts = Array.isArray(analysis && analysis.accounts) ? analysis.accounts.map(normalizeAccountRecord) : [];
  const enquiries = Array.isArray(analysis && analysis.enquiries) ? analysis.enquiries : [];

  // Sheet 1: Exact 16 columns requested by user + Highlighted Total Row
  const mainRows = accounts.map((a) => [
    a.account_type || '-',
    a.account_number || '-',
    a.lender_type || '-',
    Number(a.loan_amount) || 0,
    a.credit_grantor || 'Not Disclosed',
    a.ownership || 'Individual',
    a.loan_disbursement_date || '-',
    a.loan_status || '-',
    a.loan_closure_date || '-',
    Number(a.current_balance) || 0,
    Number(a.emi) || 0,
    a.tenure || '-',
    Number(a.overdue_amount) || 0,
    Number(a.total_writeoff_amount) || 0,
    Number(a.settlement_amount) || 0,
    a.payment_history_status || 'Not Available',
  ]);

  if (accounts.length > 0) {
    const totals = computeCibilSummary(summary, accounts, enquiries);
    const totalRow = [
      `TOTAL (${accounts.length} Accounts)`,
      `Active: ${totals.active_accounts} | Closed: ${totals.closed_accounts}`,
      '',
      totals.total_sanctioned,
      '',
      '',
      '',
      totals.risk_grade,
      '',
      totals.total_current_balance,
      totals.total_active_emi,
      '',
      totals.total_overdue,
      totals.total_writeoff,
      totals.total_settlement,
      `Delayed Accounts: ${totals.delayed_accounts} | Max DPD: ${totals.max_dpd_overall}`,
    ];
    totalRow._highlight = true;
    mainRows.push(totalRow);
  } else {
    mainRows.push([
      'No tradeline accounts detected in PDF',
      '-', '-', 0, '-', '-', '-', '-', '-', 0, 0, '-', 0, 0, 0, '-',
    ]);
  }

  // Sheet 2: Applicant & Score Summary
  const computed = computeCibilSummary(summary, accounts, enquiries);
  const summaryRows = [
    ['Applicant Name', computed.applicant_name || '-'],
    ['PAN Number', computed.pan_number || '-'],
    ['Date of Birth', computed.dob || '-'],
    ['Gender', computed.gender || '-'],
    ['Mobile Number', computed.mobile || '-'],
    ['Email Address', computed.email || '-'],
    ['Credit Bureau', computed.bureau_name || 'TransUnion CIBIL'],
    ['CIBIL / Credit Score', computed.cibil_score != null ? computed.cibil_score : 'Not Available'],
    ['Control Number', computed.control_number || '-'],
    ['Report Date', computed.report_date || '-'],
    ['Overall Risk Assessment', computed.risk_grade],
    ['Total Accounts', computed.total_accounts],
    ['Active Accounts', computed.active_accounts],
    ['Closed Accounts', computed.closed_accounts],
    ['Written-Off Accounts', computed.written_off_accounts],
    ['Settled Accounts', computed.settled_accounts],
    ['Accounts with Overdue', computed.overdue_accounts],
    ['Accounts with DPD / Late Payments', computed.delayed_accounts],
    ['Maximum DPD Observed (Days)', computed.max_dpd_overall],
    ['Total Loan Amount / High Credit (INR)', computed.total_sanctioned],
    ['Total Current Balance (INR)', computed.total_current_balance],
    ['Total Active Monthly EMI (INR)', computed.total_active_emi],
    ['Total Overdue Amount (INR)', computed.total_overdue],
    ['Total Write-off Amount (INR)', computed.total_writeoff],
    ['Total Settlement Amount (INR)', computed.total_settlement],
    ['Total Credit Enquiries', computed.total_enquiries],
    ['Source PDF File', analysis && analysis.file_name ? analysis.file_name : '-'],
    ['Analyzed At', analysis && analysis.created_at ? analysis.created_at : nowIso()],
  ];

  const sheets = [
    {
      name: 'CIBIL Complete Analysis',
      headers: CIBIL_EXCEL_HEADERS,
      rows: mainRows,
    },
    {
      name: 'Applicant & Score Summary',
      headers: ['Metric / Field', 'Value'],
      rows: summaryRows,
    },
  ];

  // Sheet 3: Detailed DPD Payment History Breakdown
  if (accounts.length > 0) {
    const dpdRows = accounts.map((a, idx) => {
      const m = a.payment_history_meta || {};
      return [
        idx + 1,
        a.account_type || '-',
        a.credit_grantor || 'Not Disclosed',
        a.account_number || '-',
        a.loan_status || '-',
        Number(m.total_months) || 0,
        Number(m.on_time_count) || 0,
        Number(m.dpd_1_29_count) || 0,
        Number(m.dpd_30_plus_count) || 0,
        Number(m.dpd_60_plus_count) || 0,
        Number(m.dpd_90_plus_count) || 0,
        Number(m.max_dpd) || 0,
        Array.isArray(m.asset_classes) && m.asset_classes.length ? m.asset_classes.join(', ') : '-',
        a.payment_history_status || 'Not Available',
        m.sequence || '-',
      ];
    });
    sheets.push({
      name: 'DPD Payment History',
      headers: [
        'Sr. No.',
        'Account Type',
        'Credit Grantor',
        'Account Number',
        'Loan Status',
        'Months Tracked',
        'On-Time (000)',
        '1-29 DPD',
        '30-59 DPD',
        '60-89 DPD',
        '90+ DPD',
        'Max DPD',
        'Asset Classification',
        'Payment History Status',
        'Recent DPD Sequence',
      ],
      rows: dpdRows,
    });
  }

  // Sheet 4: Credit Enquiries (if present)
  if (enquiries.length > 0) {
    sheets.push({
      name: 'Credit Enquiries',
      headers: ['Sr. No.', 'Enquiry Date', 'Reporting Member / Institution', 'Enquiry Purpose', 'Enquiry Amount (INR)'],
      rows: enquiries.map((e, idx) => [
        idx + 1,
        e.enquiry_date || '-',
        e.member_name || 'Not Disclosed',
        e.enquiry_purpose || '-',
        Number(e.enquiry_amount) || 0,
      ]),
    });
  }

  return buildXlsxWorkbook(sheets);
}

// ---------- Helpers for Row Serialization ----------

function rowToCibilAnalysis(row, includeDetails = true) {
  if (!row) return null;
  const summary = safeJson(row.summary_json, null) || {
    applicant_name: row.applicant_name || '',
    pan_number: row.pan_number || '',
    dob: row.dob || '',
    gender: row.gender || '',
    mobile: row.mobile || '',
    email: row.email || '',
    cibil_score: row.cibil_score ?? null,
    control_number: row.control_number || '',
    report_date: row.report_date || '',
    bureau_name: row.bureau_name || 'TransUnion CIBIL',
    total_accounts: row.total_accounts || 0,
    active_accounts: row.active_accounts || 0,
    closed_accounts: row.closed_accounts || 0,
    total_sanctioned: row.total_sanctioned || 0,
    total_current_balance: row.total_current_balance || 0,
    total_active_emi: row.total_active_emi || 0,
    total_overdue: row.total_overdue || 0,
    total_writeoff: row.total_writeoff || 0,
    total_settlement: row.total_settlement || 0,
  };
  const base = {
    id: row.id,
    applicant_name: row.applicant_name || '',
    pan_number: row.pan_number || '',
    cibil_score: row.cibil_score ?? null,
    control_number: row.control_number || '',
    report_date: row.report_date || '',
    bureau_name: row.bureau_name || 'TransUnion CIBIL',
    file_name: row.file_name || '',
    pdf_r2_key: row.pdf_r2_key || '',
    pdf_url: row.pdf_r2_key ? '/api/v1/download/' + encodeURIComponent(row.pdf_r2_key) : '',
    loan_application_id: row.loan_application_id || '',
    total_accounts: row.total_accounts || 0,
    active_accounts: row.active_accounts || 0,
    closed_accounts: row.closed_accounts || 0,
    total_sanctioned: row.total_sanctioned || 0,
    total_current_balance: row.total_current_balance || 0,
    total_active_emi: row.total_active_emi || 0,
    total_overdue: row.total_overdue || 0,
    total_writeoff: row.total_writeoff || 0,
    total_settlement: row.total_settlement || 0,
    extraction_engine: row.extraction_engine || '',
    analyzed_by_uid: row.analyzed_by_uid || '',
    analyzed_by_name: row.analyzed_by_name || '',
    created_at: row.created_at || '',
    updated_at: row.updated_at || '',
    summary,
  };
  if (includeDetails) {
    base.accounts = safeJson(row.accounts_json, []);
    base.enquiries = safeJson(row.enquiries_json, []);
  }
  return base;
}

function sanitizeFilenameSegment(raw) {
  return String(raw || 'Report')
    .replace(/[^A-Za-z0-9_-]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 48) || 'Report';
}

// ---------- Route Registration ----------

export function registerCibilAnalyzerRoutes(app, deps) {
  const { requireAdmin, verifyAdminRequest, signFileKey, verifyFileKey, readJson } = deps;

  // 1. Upload & Analyze CIBIL PDF (supports multipart/form-data OR JSON with base64 pdf + extracted_text)
  app.post('/api/v1/admin/cibil/analyze', requireAdmin, async function (c) {
    await ensureCibilSchema(c.env);
    const me = c.get('user') || {};
    const contentType = (c.req.header('content-type') || '').toLowerCase();

    let pdfBytes = null;
    let fileName = 'cibil_report.pdf';
    let extractedText = '';
    let loanApplicationId = '';

    if (contentType.includes('multipart/form-data')) {
      const form = await c.req.formData().catch(() => null);
      if (!form) return c.json({ error: 'Invalid multipart form data.' }, 400);
      const file = form.get('file');
      extractedText = String(form.get('extracted_text') || '').trim();
      loanApplicationId = String(form.get('loan_application_id') || '').trim();
      if (file && typeof file === 'object' && typeof file.arrayBuffer === 'function') {
        fileName = cleanText(file.name || 'cibil_report.pdf');
        if (!fileName.toLowerCase().endsWith('.pdf')) {
          return c.json({ error: 'Only PDF (.pdf) CIBIL reports are allowed.' }, 400);
        }
        const buf = await file.arrayBuffer();
        if (buf.byteLength > MAX_UPLOAD_BYTES) {
          return c.json({ error: 'PDF file exceeds 25 MB limit.' }, 413);
        }
        pdfBytes = new Uint8Array(buf);
      }
    } else {
      const b = await readJson(c);
      fileName = cleanText(b.file_name || 'cibil_report.pdf');
      if (!fileName.toLowerCase().endsWith('.pdf')) {
        fileName = `${fileName}.pdf`;
      }
      extractedText = String(b.extracted_text || '').trim();
      loanApplicationId = String(b.loan_application_id || '').trim();
      if (typeof b.pdf_base64 === 'string' && b.pdf_base64.trim()) {
        try {
          const cleanB64 = b.pdf_base64.includes(',') ? b.pdf_base64.split(',')[1] : b.pdf_base64;
          const bin = atob(cleanB64.trim());
          if (bin.length > MAX_UPLOAD_BYTES) {
            return c.json({ error: 'PDF file exceeds 25 MB limit.' }, 413);
          }
          const arr = new Uint8Array(bin.length);
          for (let i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);
          pdfBytes = arr;
        } catch (_) {
          return c.json({ error: 'Invalid base64 PDF payload.' }, 400);
        }
      }
    }

    if (!pdfBytes && !extractedText) {
      return c.json({ error: 'Please upload a CIBIL PDF file.' }, 400);
    }

    // Validate PDF magic header when bytes are provided
    if (pdfBytes && pdfBytes.byteLength >= 4) {
      const hdr = String.fromCharCode(pdfBytes[0], pdfBytes[1], pdfBytes[2], pdfBytes[3]);
      if (hdr !== '%PDF') {
        return c.json({ error: 'Uploaded file is not a valid PDF document.' }, 400);
      }
    }

    const analysisResult = await analyzeCibilDocument({
      env: c.env,
      pdfBytes,
      fileName,
      extractedText,
    });

    if (analysisResult.error) {
      return c.json(analysisResult, 422);
    }

    const id = randomId();
    const now = nowIso();
    let pdfR2Key = '';

    // Store private CIBIL PDF in Cloudflare R2 under admin-only prefix `cibil_reports/`
    if (pdfBytes && pdfBytes.byteLength > 0 && c.env && c.env.R2_BUCKET) {
      const safeName = fileName.replace(/[^A-Za-z0-9._-]+/g, '_').slice(0, 120);
      pdfR2Key = `cibil_reports/${id}/${safeName}`;
      await c.env.R2_BUCKET.put(pdfR2Key, pdfBytes, {
        httpMetadata: { contentType: 'application/pdf' },
        customMetadata: {
          owner: String(me.uid || ''),
          uploaded_by: String(me.name || me.email || 'CRM Staff'),
          analysis_id: id,
        },
      });
    }

    const s = analysisResult.summary;
    const record = {
      id,
      applicant_name: s.applicant_name || '',
      pan_number: s.pan_number || '',
      dob: s.dob || '',
      gender: s.gender || '',
      mobile: s.mobile || '',
      email: s.email || '',
      cibil_score: s.cibil_score ?? null,
      control_number: s.control_number || '',
      report_date: s.report_date || '',
      bureau_name: s.bureau_name || 'TransUnion CIBIL',
      file_name: fileName,
      pdf_r2_key: pdfR2Key,
      loan_application_id: loanApplicationId || null,
      total_accounts: s.total_accounts || 0,
      active_accounts: s.active_accounts || 0,
      closed_accounts: s.closed_accounts || 0,
      total_sanctioned: s.total_sanctioned || 0,
      total_current_balance: s.total_current_balance || 0,
      total_active_emi: s.total_active_emi || 0,
      total_overdue: s.total_overdue || 0,
      total_writeoff: s.total_writeoff || 0,
      total_settlement: s.total_settlement || 0,
      summary_json: JSON.stringify(s),
      accounts_json: JSON.stringify(analysisResult.accounts || []),
      enquiries_json: JSON.stringify(analysisResult.enquiries || []),
      extraction_engine: analysisResult.extraction_engine || '',
      analyzed_by_uid: String(me.uid || ''),
      analyzed_by_name: String(me.name || me.email || 'CRM Staff'),
      created_at: now,
      updated_at: now,
    };

    await insertRow(c.env, 'cibil_analyses', record);

    const signKey = `export/cibil-analysis/${id}`;
    const signed = await signFileKey(signKey, c.env.SESSION_SECRET || '', 600);

    return c.json({
      success: true,
      analysis: rowToCibilAnalysis(record, true),
      excel_download_url: `/api/v1/admin/cibil/analyses/${encodeURIComponent(id)}/excel?exp=${signed.exp}&sig=${signed.sig}`,
      excel_headers: CIBIL_EXCEL_HEADERS,
    });
  });

  // 2. List Past CIBIL Analyses
  app.get('/api/v1/admin/cibil/analyses', requireAdmin, async function (c) {
    await ensureCibilSchema(c.env);
    const loanId = cleanText(c.req.query('loan_application_id') || '');
    const search = cleanText(c.req.query('q') || '').toLowerCase();
    const limit = Math.min(200, Math.max(1, Number(c.req.query('limit')) || 100));

    let rows;
    if (loanId) {
      rows = await all(
        c.env,
        'SELECT * FROM cibil_analyses WHERE loan_application_id = ? ORDER BY created_at DESC LIMIT ?',
        [loanId, limit]
      );
    } else {
      rows = await all(
        c.env,
        'SELECT * FROM cibil_analyses ORDER BY created_at DESC LIMIT ?',
        [limit]
      );
    }

    let list = (rows || []).map((r) => rowToCibilAnalysis(r, false));
    if (search) {
      list = list.filter((item) =>
        `${item.applicant_name} ${item.pan_number} ${item.file_name} ${item.control_number} ${item.analyzed_by_name}`
          .toLowerCase()
          .includes(search)
      );
    }
    return c.json({ analyses: list });
  });

  // 3. Get Full Single CIBIL Analysis
  app.get('/api/v1/admin/cibil/analyses/:id', requireAdmin, async function (c) {
    await ensureCibilSchema(c.env);
    const id = c.req.param('id');
    const row = await first(c.env, 'SELECT * FROM cibil_analyses WHERE id = ?', [id]);
    if (!row) return c.json({ error: 'CIBIL analysis record not found.' }, 404);
    return c.json({ analysis: rowToCibilAnalysis(row, true) });
  });

  // 4. Update/Correct Extracted Account Rows or Applicant Summary before Excel Export
  app.put('/api/v1/admin/cibil/analyses/:id', requireAdmin, async function (c) {
    await ensureCibilSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT * FROM cibil_analyses WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'CIBIL analysis record not found.' }, 404);

    const b = await readJson(c);
    const currentObj = rowToCibilAnalysis(existing, true);
    const nextAccounts = Array.isArray(b.accounts)
      ? b.accounts.map(normalizeAccountRecord)
      : currentObj.accounts;
    const nextEnquiries = Array.isArray(b.enquiries) ? b.enquiries : currentObj.enquiries;

    const mergedProfile = {
      ...currentObj.summary,
      ...(b.summary && typeof b.summary === 'object' ? b.summary : {}),
      applicant_name: b.applicant_name !== undefined ? cleanText(b.applicant_name) : (b.summary?.applicant_name ?? currentObj.applicant_name),
      pan_number: b.pan_number !== undefined ? cleanText(b.pan_number).toUpperCase() : (b.summary?.pan_number ?? currentObj.pan_number),
      cibil_score: b.cibil_score !== undefined
        ? (b.cibil_score === null || b.cibil_score === '' ? null : Number(b.cibil_score))
        : (b.summary?.cibil_score ?? currentObj.cibil_score),
    };

    const nextSummary = computeCibilSummary(mergedProfile, nextAccounts, nextEnquiries);
    const now = nowIso();

    const updates = {
      applicant_name: nextSummary.applicant_name,
      pan_number: nextSummary.pan_number,
      dob: nextSummary.dob,
      gender: nextSummary.gender,
      mobile: nextSummary.mobile,
      email: nextSummary.email,
      cibil_score: nextSummary.cibil_score,
      control_number: nextSummary.control_number,
      report_date: nextSummary.report_date,
      bureau_name: nextSummary.bureau_name,
      total_accounts: nextSummary.total_accounts,
      active_accounts: nextSummary.active_accounts,
      closed_accounts: nextSummary.closed_accounts,
      total_sanctioned: nextSummary.total_sanctioned,
      total_current_balance: nextSummary.total_current_balance,
      total_active_emi: nextSummary.total_active_emi,
      total_overdue: nextSummary.total_overdue,
      total_writeoff: nextSummary.total_writeoff,
      total_settlement: nextSummary.total_settlement,
      summary_json: JSON.stringify(nextSummary),
      accounts_json: JSON.stringify(nextAccounts),
      enquiries_json: JSON.stringify(nextEnquiries),
      updated_at: now,
    };

    await updateRow(c.env, 'cibil_analyses', id, updates);
    const refreshed = await first(c.env, 'SELECT * FROM cibil_analyses WHERE id = ?', [id]);
    return c.json({ success: true, analysis: rowToCibilAnalysis(refreshed, true) });
  });

  // 5. Issue Short-Lived Signed Excel (.xlsx) Download Link
  app.post('/api/v1/admin/cibil/analyses/:id/excel-link', requireAdmin, async function (c) {
    await ensureCibilSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT id FROM cibil_analyses WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'CIBIL analysis record not found.' }, 404);

    const signKey = `export/cibil-analysis/${id}`;
    const signed = await signFileKey(signKey, c.env.SESSION_SECRET || '', 600);
    return c.json({
      url: `/api/v1/admin/cibil/analyses/${encodeURIComponent(id)}/excel?exp=${signed.exp}&sig=${signed.sig}`,
      expiresIn: 600,
    });
  });

  // 6. Download Complete CIBIL Analysis Genuine Excel (.xlsx)
  app.get('/api/v1/admin/cibil/analyses/:id/excel', async function (c) {
    await ensureCibilSchema(c.env);
    const id = c.req.param('id');

    let allowed = await verifyAdminRequest(c);
    if (!allowed) {
      const signKey = `export/cibil-analysis/${id}`;
      allowed = await verifyFileKey(signKey, c.env.SESSION_SECRET || '', c.req.query('exp'), c.req.query('sig'));
    }
    if (!allowed) return c.json({ error: 'Unauthorized' }, 401);

    const row = await first(c.env, 'SELECT * FROM cibil_analyses WHERE id = ?', [id]);
    if (!row) return c.json({ error: 'CIBIL analysis record not found.' }, 404);

    const analysis = rowToCibilAnalysis(row, true);
    const xlsxBytes = buildCibilAnalysisWorkbook(analysis);
    const namePart = sanitizeFilenameSegment(analysis.applicant_name || analysis.pan_number || 'CIBIL');
    const datePart = (analysis.created_at || nowIso()).slice(0, 10);
    const filename = `Dhankund_CIBIL_Analysis_${namePart}_${datePart}.xlsx`;

    return new Response(xlsxBytes, {
      headers: {
        'Content-Type': XLSX_MIME_TYPE,
        'Content-Disposition': `attachment; filename="${filename}"`,
        'Cache-Control': 'private, no-store',
      },
    });
  });

  // 7. Delete a CIBIL Analysis Record (and remove private PDF from R2)
  app.delete('/api/v1/admin/cibil/analyses/:id', requireAdmin, async function (c) {
    await ensureCibilSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT id, pdf_r2_key FROM cibil_analyses WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'CIBIL analysis record not found.' }, 404);

    if (existing.pdf_r2_key && c.env && c.env.R2_BUCKET) {
      try {
        await c.env.R2_BUCKET.delete(existing.pdf_r2_key);
      } catch (err) {
        console.error('R2 delete warning for CIBIL PDF:', err && err.message ? err.message : err);
      }
    }

    await run(c.env, 'DELETE FROM cibil_analyses WHERE id = ?', [id]);
    return c.json({ success: true, id });
  });
}
