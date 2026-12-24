// Work From Home (WFH) Job & Partner Portal API module.
// Built exclusively on Cloudflare Workers + D1 + R2.
// Supports dual engagement modes:
//   - 'job'     : Work From Home Loan Executive (Offline/Remote Associate) with
//                 Daily Attendance, Personal Daily Leads CRM, Official ID Card,
//                 Commission + Attendance Consistency Bonus + Target Salary Bonus.
//   - 'partner' : Flexible Work From Home Loan Partner with zero attendance
//                 obligation and direct commission payouts on loan disbursal.

import { all, first, run, insertRow, updateRow, nowIso, randomId } from './db.js';
import { hashPassword, verifyPassword, signSession } from './auth.js';

export const WFH_COMMISSION_RATES = {
  'Personal Loan': 0.0125, // 1.25%
  'Business Loan': 0.0125, // 1.25%
  'Home Loan': 0.0040, // 0.40%
  'Mortgage Loan': 0.0060, // 0.60%
  'Car Loan': 0.0040, // 0.40%
};

export const WFH_JOB_SALARY_SLABS = [
  { minVolume: 10000000, bonus: 30000, label: '₹1 Cr+ Monthly Disbursal' },
  { minVolume: 5000000, bonus: 18000, label: '₹50L – ₹99.99L Monthly Disbursal' },
  { minVolume: 2500000, bonus: 10000, label: '₹25L – ₹49.99L Monthly Disbursal' },
  { minVolume: 1000000, bonus: 5000, label: '₹10L – ₹24.99L Monthly Disbursal' },
];

export const WFH_LEAD_STATUSES = [
  'New',
  'Follow-up',
  'Interested',
  'Referred',
  'Not Interested',
];

export const WFH_LEAD_SOURCES = [
  'Local Area',
  'Calling',
  'WhatsApp',
  'Offline Visit',
  'Reference',
  'Social Media',
];

let wfhSchemaEnsured = false;

export async function ensureWfhSchema(env) {
  if (wfhSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS wfh_profiles (
      user_id TEXT PRIMARY KEY,
      work_mode TEXT NOT NULL DEFAULT 'job',
      wfh_code TEXT NOT NULL UNIQUE,
      city TEXT,
      state TEXT,
      pincode TEXT,
      qualification TEXT,
      photo_url TEXT,
      designation TEXT,
      status TEXT NOT NULL DEFAULT 'active',
      joined_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_wfh_profiles_mode ON wfh_profiles (work_mode, joined_at DESC)');

    await run(env, `CREATE TABLE IF NOT EXISTS wfh_attendance (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      attendance_date TEXT NOT NULL,
      check_in_at TEXT,
      check_out_at TEXT,
      status TEXT NOT NULL DEFAULT 'present',
      work_summary TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      UNIQUE (user_id, attendance_date)
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_wfh_attendance_user_date ON wfh_attendance (user_id, attendance_date DESC)');

    await run(env, `CREATE TABLE IF NOT EXISTS wfh_leads (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      lead_name TEXT NOT NULL,
      mobile_no TEXT NOT NULL,
      city TEXT,
      loan_type TEXT NOT NULL DEFAULT 'Personal Loan',
      loan_amount TEXT,
      source TEXT DEFAULT 'Local Area',
      status TEXT NOT NULL DEFAULT 'New',
      next_followup_at TEXT,
      notes TEXT,
      referred_referral_id TEXT,
      referred_lead_id TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_wfh_leads_user_created ON wfh_leads (user_id, created_at DESC)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_wfh_leads_status ON wfh_leads (user_id, status)');

    wfhSchemaEnsured = true;
  } catch (err) {
    console.error('ensureWfhSchema warning:', err && err.message ? err.message : err);
  }
}

export function resetWfhSchemaCache() {
  wfhSchemaEnsured = false;
}

export function normalizeWorkMode(raw) {
  const s = String(raw || '').trim().toLowerCase();
  if (s === 'partner' || s === 'wfh_partner') return 'partner';
  return 'job';
}

export function defaultDesignationForWfhMode(mode) {
  return normalizeWorkMode(mode) === 'partner'
    ? 'Work From Home Loan Partner'
    : 'Work From Home Loan Executive (Offline Associate)';
}

export function getWfhCommissionRate(loanType) {
  const raw = String(loanType || '').trim().toLowerCase();
  if (raw.includes('personal')) return WFH_COMMISSION_RATES['Personal Loan'];
  if (raw.includes('business')) return WFH_COMMISSION_RATES['Business Loan'];
  if (raw.includes('mortgage') || raw.includes('lap') || raw.includes('property')) {
    return WFH_COMMISSION_RATES['Mortgage Loan'];
  }
  if (raw.includes('home') || raw.includes('housing')) return WFH_COMMISSION_RATES['Home Loan'];
  if (raw.includes('car') || raw.includes('auto') || raw.includes('vehicle')) {
    return WFH_COMMISSION_RATES['Car Loan'];
  }
  return WFH_COMMISSION_RATES['Personal Loan'];
}

export function calculateWfhEarnings(input) {
  const cfg = input && typeof input === 'object' ? input : {};
  const attendanceDays = Math.max(0, Math.min(31, Math.floor(Number(cfg.attendanceDays) || 0)));

  let totalVolume = 0;
  let totalCases = 0;
  let baseCommission = 0;

  if (Array.isArray(cfg.items) && cfg.items.length > 0) {
    for (const item of cfg.items) {
      if (!item) continue;
      const count = Math.max(0, Math.floor(Number(item.count) || 0));
      const amount = Math.max(0, Number(String(item.amount || 0).replace(/[^0-9.]/g, '')) || 0);
      if (count <= 0 || amount <= 0) continue;
      const vol = count * amount;
      const rate = getWfhCommissionRate(item.loanType);
      totalVolume += vol;
      totalCases += count;
      baseCommission += vol * rate;
    }
  } else {
    const count = Math.max(0, Math.floor(Number(cfg.casesPerMonth) || 0));
    const amount = Math.max(0, Number(String(cfg.loanAmount || 0).replace(/[^0-9.]/g, '')) || 0);
    const rate = getWfhCommissionRate(cfg.loanType || 'Personal Loan');
    totalVolume = count * amount;
    totalCases = count;
    baseCommission = totalVolume * rate;
  }

  baseCommission = Math.round(baseCommission);

  // Job Mode Exclusive Benefits:
  // 1) Attendance Consistency Bonus
  let attendanceBonus = 0;
  if (totalCases >= 1) {
    if (attendanceDays >= 22) attendanceBonus = 2000;
    else if (attendanceDays >= 15) attendanceBonus = 1000;
  }

  // 2) Monthly Performance Salary Slab
  let performanceSalaryBonus = 0;
  for (const slab of WFH_JOB_SALARY_SLABS) {
    if (totalVolume >= slab.minVolume) {
      performanceSalaryBonus = slab.bonus;
      break;
    }
  }

  const partnerMonthlyIncome = baseCommission;
  const jobMonthlyIncome = baseCommission + attendanceBonus + performanceSalaryBonus;

  return {
    totalVolume: Math.round(totalVolume),
    totalCases,
    attendanceDays,
    baseCommission,
    attendanceBonus,
    performanceSalaryBonus,
    partnerMonthlyIncome,
    jobMonthlyIncome,
    extraJobAdvantage: jobMonthlyIncome - partnerMonthlyIncome,
  };
}

export function getIstDateStr(date = new Date()) {
  const ist = new Date(date.getTime() + 330 * 60 * 1000);
  const y = ist.getUTCFullYear();
  const m = String(ist.getUTCMonth() + 1).padStart(2, '0');
  const d = String(ist.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export function generateWfhCode(date = new Date()) {
  const yr = new Date(date.getTime() + 330 * 60 * 1000).getUTCFullYear();
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const rand = randomId().replace(/[^a-zA-Z0-9]/g, '').toUpperCase();
  let suffix = '';
  for (let i = 0; i < 4; i += 1) {
    const idx = (rand.charCodeAt(i % rand.length) + i * 7) % alphabet.length;
    suffix += alphabet[idx];
  }
  return `DGPL-WFH-${yr}-${suffix}`;
}

async function createUniqueWfhCode(env) {
  for (let attempt = 0; attempt < 8; attempt += 1) {
    const candidate = generateWfhCode();
    const exists = await first(env, 'SELECT user_id FROM wfh_profiles WHERE wfh_code = ?', [candidate]);
    if (!exists) return candidate;
  }
  return `DGPL-WFH-${Date.now().toString().slice(-6)}`;
}

async function ensureUserWfhProfile(env, user, preferredMode, extra = {}) {
  await ensureWfhSchema(env);
  const existing = await first(env, 'SELECT * FROM wfh_profiles WHERE user_id = ?', [user.id]);
  if (existing) return existing;

  const mode = normalizeWorkMode(preferredMode || (String(user.role || '').toLowerCase() === 'wfh_partner' ? 'partner' : 'job'));
  const wfhCode = await createUniqueWfhCode(env);
  const now = nowIso();
  const row = {
    user_id: user.id,
    work_mode: mode,
    wfh_code: wfhCode,
    city: String(extra.city || '').trim().slice(0, 100) || null,
    state: String(extra.state || '').trim().slice(0, 100) || null,
    pincode: String(extra.pincode || '').trim().slice(0, 16) || null,
    qualification: String(extra.qualification || '').trim().slice(0, 120) || null,
    photo_url: String(extra.photo_url || user.profile_picture_url || '').trim().slice(0, 600) || null,
    designation: defaultDesignationForWfhMode(mode),
    status: 'active',
    joined_at: user.created_at || now,
    updated_at: now,
  };
  await insertRow(env, 'wfh_profiles', row);
  return row;
}

function normalizeLeadStatus(raw) {
  const s = String(raw || '').trim().toLowerCase();
  for (const st of WFH_LEAD_STATUSES) {
    if (st.toLowerCase() === s) return st;
  }
  return 'New';
}

export function registerWfhPortalRoutes(app, deps) {
  const {
    auth,
    requireAdmin,
    readJson,
    checkClientIpBlocked,
    ensureUserSchema,
    ensureReferralSchema,
    ensureLoanSchema,
    generateUniqueLeadId,
    notifyAdmins,
  } = deps;

  // Public commission structure & Job bonus slabs (single source of truth)
  app.get('/api/v1/wfh/commission-rates', function (c) {
    return c.json({
      rates: WFH_COMMISSION_RATES,
      job_salary_slabs: WFH_JOB_SALARY_SLABS,
      attendance_bonus: {
        days_22_plus: 2000,
        days_15_plus: 1000,
      },
    });
  });

  // Register a new Work From Home Job or Partner account
  app.post('/api/v1/wfh/register', async function (c) {
    if (typeof checkClientIpBlocked === 'function') {
      const ipCheck = await checkClientIpBlocked(c);
      if (ipCheck.blocked) {
        return c.json({ error: 'Too many requests. Please try again later.' }, 429);
      }
    }
    await ensureUserSchema(c.env);
    await ensureWfhSchema(c.env);

    const b = await readJson(c);
    const name = String(b.name || '').trim().slice(0, 120);
    const email = String(b.email || '').trim().toLowerCase().slice(0, 160);
    const mobile = String(b.mobile || '').trim().slice(0, 24);
    const password = String(b.password || '');
    const workMode = normalizeWorkMode(b.work_mode || b.mode);
    const city = String(b.city || '').trim().slice(0, 100);
    const state = String(b.state || '').trim().slice(0, 100);
    const pincode = String(b.pincode || '').trim().slice(0, 16);
    const qualification = String(b.qualification || '').trim().slice(0, 120);

    if (!name) return c.json({ error: 'Full name is required' }, 400);
    if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      return c.json({ error: 'Valid email address is required' }, 400);
    }
    const mobileDigits = mobile.replace(/\D/g, '');
    if (mobileDigits.length < 10) {
      return c.json({ error: 'Valid 10-digit mobile number is required' }, 400);
    }
    if (password.length < 6) {
      return c.json({ error: 'Password must be at least 6 characters' }, 400);
    }

    const existing = await first(c.env, 'SELECT id FROM users WHERE lower(email) = lower(?)', [email]);
    if (existing) {
      return c.json({ error: 'An account with this email already exists. Please sign in instead.' }, 409);
    }

    const now = nowIso();
    const uid = randomId();
    const role = workMode === 'partner' ? 'wfh_partner' : 'wfh_job';
    const hash = await hashPassword(password);
    const wfhCode = await createUniqueWfhCode(c.env);
    const designation = defaultDesignationForWfhMode(workMode);

    await insertRow(c.env, 'users', {
      id: uid,
      email: email,
      password_hash: hash,
      role: role,
      name: name,
      mobile: mobile,
      address: [city, state, pincode].filter(Boolean).join(', ') || null,
      custom_id: wfhCode,
      designation: designation,
      kyc_completed: 0,
      bank_details_completed: 0,
      profile_completed: 1,
      data: JSON.stringify({
        uid: uid,
        role: role,
        workMode: workMode,
        wfhCode: wfhCode,
        name: name,
        mobile: mobile,
        city: city,
        state: state,
        pincode: pincode,
        qualification: qualification,
        passwordSetByUser: true,
        createdAt: now,
      }),
      created_at: now,
      updated_at: now,
    });

    const profile = {
      user_id: uid,
      work_mode: workMode,
      wfh_code: wfhCode,
      city: city || null,
      state: state || null,
      pincode: pincode || null,
      qualification: qualification || null,
      photo_url: null,
      designation: designation,
      status: 'active',
      joined_at: now,
      updated_at: now,
    };
    await insertRow(c.env, 'wfh_profiles', profile);

    // Sync into registrations so CRM shows the new WFH onboarding entry too
    try {
      await insertRow(c.env, 'registrations', {
        id: randomId(),
        uid: uid,
        role: role,
        status: 'approved',
        name: name,
        mobile: mobile,
        email: email,
        address: [city, state, pincode].filter(Boolean).join(', ') || null,
        profession: designation,
        data: JSON.stringify({
          uid: uid,
          role: role,
          workMode: workMode,
          wfhCode: wfhCode,
          city: city,
          state: state,
          qualification: qualification,
          source: 'Website WFH Portal',
        }),
        created_at: now,
      });
    } catch (_) {}

    if (typeof notifyAdmins === 'function' && c.executionCtx && c.executionCtx.waitUntil) {
      c.executionCtx.waitUntil(
        notifyAdmins(
          c.env,
          workMode === 'job' ? 'New WFH Job Registration' : 'New WFH Partner Registration',
          `${name} (${city || 'India'}) joined as ${workMode === 'job' ? 'WFH Job Executive' : 'WFH Partner'} (${wfhCode}).`
        )
      );
    }

    const token = await signSession(
      { sub: uid, email: email, role: role, name: name, exp: Math.floor(Date.now() / 1000) + 7 * 24 * 60 * 60 },
      c.env.SESSION_SECRET || ''
    );
    const refreshToken = await signSession(
      { sub: uid, purpose: 'refresh', exp: Math.floor(Date.now() / 1000) + 90 * 24 * 60 * 60 },
      c.env.SESSION_SECRET || ''
    );

    return c.json({
      success: true,
      token: token,
      refreshToken: refreshToken,
      user: {
        id: uid,
        name: name,
        email: email,
        mobile: mobile,
        role: role,
        custom_id: wfhCode,
        designation: designation,
      },
      profile: profile,
    }, 201);
  });

  // Login to WFH Job / Partner Portal
  app.post('/api/v1/wfh/login', async function (c) {
    if (typeof checkClientIpBlocked === 'function') {
      const ipCheck = await checkClientIpBlocked(c);
      if (ipCheck.blocked) {
        return c.json({ error: 'Too many failed attempts. Please try again later.' }, 429);
      }
    }
    await ensureUserSchema(c.env);
    await ensureWfhSchema(c.env);

    const b = await readJson(c);
    const email = String(b.email || '').trim().toLowerCase();
    const password = String(b.password || '');
    if (!email || !password) {
      return c.json({ error: 'Email and password are required' }, 400);
    }

    const user = await first(
      c.env,
      "SELECT * FROM users WHERE lower(email) = lower(?) ORDER BY (password_hash IS NOT NULL) DESC, created_at ASC LIMIT 1",
      [email]
    );
    if (!user || !user.password_hash) {
      return c.json({ error: 'Invalid email or password' }, 401);
    }
    if (user.is_active === 0 || user.is_active === false || user.is_active === '0') {
      return c.json({ error: 'Account is deactivated. Please contact Dhankund support.' }, 403);
    }
    const ok = await verifyPassword(password, user.password_hash);
    if (!ok) {
      return c.json({ error: 'Invalid email or password' }, 401);
    }

    const profile = await ensureUserWfhProfile(c.env, user, b.work_mode);
    const token = await signSession(
      { sub: user.id, email: user.email, role: user.role, name: user.name, exp: Math.floor(Date.now() / 1000) + 7 * 24 * 60 * 60 },
      c.env.SESSION_SECRET || ''
    );
    const refreshToken = await signSession(
      { sub: user.id, purpose: 'refresh', exp: Math.floor(Date.now() / 1000) + 90 * 24 * 60 * 60 },
      c.env.SESSION_SECRET || ''
    );

    return c.json({
      success: true,
      token: token,
      refreshToken: refreshToken,
      user: {
        id: user.id,
        name: user.name || user.email,
        email: user.email,
        mobile: user.mobile || '',
        role: user.role,
        custom_id: user.custom_id || profile.wfh_code,
        designation: profile.designation || user.designation || defaultDesignationForWfhMode(profile.work_mode),
        profile_picture_url: profile.photo_url || user.profile_picture_url || null,
      },
      profile: profile,
    });
  });

  // Logged-in WFH dashboard bootstrap (profile + attendance summary + leads summary + referrals)
  app.get('/api/v1/wfh/me', auth, async function (c) {
    await ensureUserSchema(c.env);
    await ensureWfhSchema(c.env);
    await ensureReferralSchema(c.env);

    const me = c.get('user');
    const user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [me.sub]);
    if (!user) return c.json({ error: 'Account not found' }, 404);

    const profile = await ensureUserWfhProfile(c.env, user);
    const todayIst = getIstDateStr();
    const ymPrefix = todayIst.slice(0, 7);

    const [todayAtt, monthAttRows, leadRows, referralRows] = await Promise.all([
      first(c.env, 'SELECT * FROM wfh_attendance WHERE user_id = ? AND attendance_date = ?', [user.id, todayIst]),
      all(c.env, 'SELECT * FROM wfh_attendance WHERE user_id = ? AND attendance_date LIKE ? ORDER BY attendance_date DESC', [user.id, `${ymPrefix}%`]),
      all(c.env, 'SELECT * FROM wfh_leads WHERE user_id = ? ORDER BY created_at DESC LIMIT 200', [user.id]),
      all(c.env, 'SELECT * FROM referrals WHERE referrer_id = ? ORDER BY created_at DESC LIMIT 200', [user.id]),
    ]);

    let disbursedVolume = 0;
    let estimatedCommission = 0;
    let disbursedCases = 0;
    for (const r of referralRows || []) {
      const st = String(r.status || '').trim().toLowerCase();
      if (st === 'earned' || st === 'disbursed') {
        const amt = Number(String(r.estimated_amount || 0).replace(/[^0-9.]/g, '')) || 0;
        disbursedVolume += amt;
        estimatedCommission += Math.round(amt * getWfhCommissionRate(r.loan_type));
        disbursedCases += 1;
      }
    }

    return c.json({
      user: {
        id: user.id,
        name: user.name || user.email,
        email: user.email,
        mobile: user.mobile || '',
        role: user.role,
        custom_id: user.custom_id || profile.wfh_code,
        designation: profile.designation || defaultDesignationForWfhMode(profile.work_mode),
        profile_picture_url: profile.photo_url || user.profile_picture_url || null,
      },
      profile: profile,
      today_ist: todayIst,
      today_attendance: todayAtt || null,
      attendance: monthAttRows || [],
      leads: leadRows || [],
      referrals: referralRows || [],
      stats: {
        month_attendance_days: (monthAttRows || []).length,
        total_leads: (leadRows || []).length,
        total_referrals: (referralRows || []).length,
        disbursed_cases: disbursedCases,
        disbursed_volume: Math.round(disbursedVolume),
        estimated_commission: estimatedCommission,
      },
    });
  });

  // Update WFH profile, switch mode (job <-> partner), or attach R2 profile photo for ID card
  app.put('/api/v1/wfh/profile', auth, async function (c) {
    await ensureUserSchema(c.env);
    await ensureWfhSchema(c.env);
    const me = c.get('user');
    const user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [me.sub]);
    if (!user) return c.json({ error: 'Account not found' }, 404);
    const existingProfile = await ensureUserWfhProfile(c.env, user);

    const b = await readJson(c);
    const now = nowIso();
    const userPatch = { updated_at: now };
    const profilePatch = { updated_at: now };

    if (b.name !== undefined) {
      const name = String(b.name || '').trim().slice(0, 120);
      if (name) userPatch.name = name;
    }
    if (b.mobile !== undefined) {
      userPatch.mobile = String(b.mobile || '').trim().slice(0, 24) || null;
    }
    if (b.work_mode !== undefined) {
      const mode = normalizeWorkMode(b.work_mode);
      profilePatch.work_mode = mode;
      profilePatch.designation = defaultDesignationForWfhMode(mode);
      userPatch.designation = profilePatch.designation;
      // Only update user.role when the user is a WFH role (never overwrite admin/staff/dsa roles)
      const curRole = String(user.role || '').toLowerCase();
      if (curRole === 'wfh_job' || curRole === 'wfh_partner' || curRole === 'customer') {
        userPatch.role = mode === 'partner' ? 'wfh_partner' : 'wfh_job';
      }
    }
    if (b.city !== undefined) profilePatch.city = String(b.city || '').trim().slice(0, 100) || null;
    if (b.state !== undefined) profilePatch.state = String(b.state || '').trim().slice(0, 100) || null;
    if (b.pincode !== undefined) profilePatch.pincode = String(b.pincode || '').trim().slice(0, 16) || null;
    if (b.qualification !== undefined) profilePatch.qualification = String(b.qualification || '').trim().slice(0, 120) || null;
    if (b.photo_url !== undefined) {
      const photo = String(b.photo_url || '').trim().slice(0, 600) || null;
      profilePatch.photo_url = photo;
      userPatch.profile_picture_url = photo;
    }

    await updateRow(c.env, 'users', 'id', user.id, userPatch);
    await updateRow(c.env, 'wfh_profiles', 'user_id', user.id, profilePatch);

    const [freshUser, freshProfile] = await Promise.all([
      first(c.env, 'SELECT id, name, email, mobile, role, custom_id, designation, profile_picture_url FROM users WHERE id = ?', [user.id]),
      first(c.env, 'SELECT * FROM wfh_profiles WHERE user_id = ?', [user.id]),
    ]);

    return c.json({
      success: true,
      user: freshUser,
      profile: freshProfile || existingProfile,
    });
  });

  // Daily Attendance (Check-In / Check-Out / History)
  app.get('/api/v1/wfh/attendance', auth, async function (c) {
    await ensureWfhSchema(c.env);
    const me = c.get('user');
    const monthParam = String(c.req.query('month') || getIstDateStr().slice(0, 7)).trim();
    const ym = /^\d{4}-\d{2}$/.test(monthParam) ? monthParam : getIstDateStr().slice(0, 7);
    const rows = await all(
      c.env,
      'SELECT * FROM wfh_attendance WHERE user_id = ? AND attendance_date LIKE ? ORDER BY attendance_date DESC',
      [me.sub, `${ym}%`]
    );
    return c.json({
      month: ym,
      today_ist: getIstDateStr(),
      days_present: (rows || []).length,
      records: rows || [],
    });
  });

  app.post('/api/v1/wfh/attendance/check-in', auth, async function (c) {
    await ensureWfhSchema(c.env);
    const me = c.get('user');
    const b = await readJson(c);
    const todayIst = getIstDateStr();
    const now = nowIso();
    const existing = await first(
      c.env,
      'SELECT * FROM wfh_attendance WHERE user_id = ? AND attendance_date = ?',
      [me.sub, todayIst]
    );
    if (existing) {
      return c.json({ success: true, already_checked_in: true, record: existing });
    }
    const row = {
      id: 'wfhatt_' + randomId(),
      user_id: me.sub,
      attendance_date: todayIst,
      check_in_at: now,
      check_out_at: null,
      status: 'present',
      work_summary: String(b.work_summary || '').trim().slice(0, 500) || null,
      created_at: now,
      updated_at: now,
    };
    await insertRow(c.env, 'wfh_attendance', row);
    return c.json({ success: true, already_checked_in: false, record: row }, 201);
  });

  app.post('/api/v1/wfh/attendance/check-out', auth, async function (c) {
    await ensureWfhSchema(c.env);
    const me = c.get('user');
    const b = await readJson(c);
    const todayIst = getIstDateStr();
    const now = nowIso();
    const existing = await first(
      c.env,
      'SELECT * FROM wfh_attendance WHERE user_id = ? AND attendance_date = ?',
      [me.sub, todayIst]
    );
    if (!existing) {
      return c.json({ error: 'Please mark Check-In first for today.' }, 400);
    }
    const patch = {
      check_out_at: now,
      updated_at: now,
    };
    if (b.work_summary !== undefined) {
      patch.work_summary = String(b.work_summary || '').trim().slice(0, 500) || null;
    }
    await updateRow(c.env, 'wfh_attendance', 'id', existing.id, patch);
    const updated = await first(c.env, 'SELECT * FROM wfh_attendance WHERE id = ?', [existing.id]);
    return c.json({ success: true, record: updated });
  });

  // Personal WFH Daily Leads Mini-CRM
  app.get('/api/v1/wfh/leads', auth, async function (c) {
    await ensureWfhSchema(c.env);
    const me = c.get('user');
    const rows = await all(
      c.env,
      'SELECT * FROM wfh_leads WHERE user_id = ? ORDER BY created_at DESC LIMIT 300',
      [me.sub]
    );
    return c.json(rows || []);
  });

  app.post('/api/v1/wfh/leads', auth, async function (c) {
    await ensureWfhSchema(c.env);
    const me = c.get('user');
    const b = await readJson(c);
    const leadName = String(b.lead_name || b.name || '').trim().slice(0, 140);
    const mobileNo = String(b.mobile_no || b.mobile || '').trim().slice(0, 24);
    if (!leadName) return c.json({ error: 'Customer name is required' }, 400);
    if (mobileNo.replace(/\D/g, '').length < 10) {
      return c.json({ error: 'Valid 10-digit customer mobile number is required' }, 400);
    }
    const now = nowIso();
    const id = 'wfhl_' + randomId();
    const row = {
      id: id,
      user_id: me.sub,
      lead_name: leadName,
      mobile_no: mobileNo,
      city: String(b.city || '').trim().slice(0, 100) || null,
      loan_type: String(b.loan_type || 'Personal Loan').trim().slice(0, 80) || 'Personal Loan',
      loan_amount: String(b.loan_amount || '').trim().slice(0, 48) || null,
      source: String(b.source || 'Local Area').trim().slice(0, 64) || 'Local Area',
      status: normalizeLeadStatus(b.status || 'New'),
      next_followup_at: String(b.next_followup_at || '').trim() || null,
      notes: String(b.notes || '').trim().slice(0, 1500) || null,
      referred_referral_id: null,
      referred_lead_id: null,
      created_at: now,
      updated_at: now,
    };
    await insertRow(c.env, 'wfh_leads', row);
    return c.json({ success: true, id: id, lead: row }, 201);
  });

  app.put('/api/v1/wfh/leads/:id', auth, async function (c) {
    await ensureWfhSchema(c.env);
    const me = c.get('user');
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT * FROM wfh_leads WHERE id = ? AND user_id = ?', [id, me.sub]);
    if (!existing) return c.json({ error: 'Lead not found' }, 404);

    const b = await readJson(c);
    const patch = { updated_at: nowIso() };
    if (b.lead_name !== undefined || b.name !== undefined) {
      const nm = String(b.lead_name !== undefined ? b.lead_name : b.name).trim().slice(0, 140);
      if (nm) patch.lead_name = nm;
    }
    if (b.mobile_no !== undefined || b.mobile !== undefined) {
      const mob = String(b.mobile_no !== undefined ? b.mobile_no : b.mobile).trim().slice(0, 24);
      if (mob.replace(/\D/g, '').length >= 10) patch.mobile_no = mob;
    }
    if (b.city !== undefined) patch.city = String(b.city || '').trim().slice(0, 100) || null;
    if (b.loan_type !== undefined) patch.loan_type = String(b.loan_type || '').trim().slice(0, 80) || 'Personal Loan';
    if (b.loan_amount !== undefined) patch.loan_amount = String(b.loan_amount || '').trim().slice(0, 48) || null;
    if (b.source !== undefined) patch.source = String(b.source || '').trim().slice(0, 64) || 'Local Area';
    if (b.status !== undefined) patch.status = normalizeLeadStatus(b.status);
    if (b.next_followup_at !== undefined) patch.next_followup_at = String(b.next_followup_at || '').trim() || null;
    if (b.notes !== undefined) patch.notes = String(b.notes || '').trim().slice(0, 1500) || null;

    await updateRow(c.env, 'wfh_leads', 'id', id, patch);
    const updated = await first(c.env, 'SELECT * FROM wfh_leads WHERE id = ?', [id]);
    return c.json({ success: true, lead: updated });
  });

  app.delete('/api/v1/wfh/leads/:id', auth, async function (c) {
    await ensureWfhSchema(c.env);
    const me = c.get('user');
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT id FROM wfh_leads WHERE id = ? AND user_id = ?', [id, me.sub]);
    if (!existing) return c.json({ error: 'Lead not found' }, 404);
    await run(c.env, 'DELETE FROM wfh_leads WHERE id = ? AND user_id = ?', [id, me.sub]);
    return c.json({ success: true });
  });

  // 1-Click Refer WFH Lead directly into Dhankund CRM Referrals table (with 16-digit Lead ID)
  app.post('/api/v1/wfh/leads/:id/refer', auth, async function (c) {
    await ensureWfhSchema(c.env);
    await ensureReferralSchema(c.env);
    await ensureLoanSchema(c.env);
    const me = c.get('user');
    const id = c.req.param('id');
    const lead = await first(c.env, 'SELECT * FROM wfh_leads WHERE id = ? AND user_id = ?', [id, me.sub]);
    if (!lead) return c.json({ error: 'Lead not found' }, 404);
    if (lead.referred_referral_id) {
      return c.json({
        success: true,
        already_referred: true,
        referral_id: lead.referred_referral_id,
        lead_id: lead.referred_lead_id,
      });
    }

    const now = nowIso();
    const referralId = randomId();
    const leadId = await generateUniqueLeadId(c.env, new Date());
    await insertRow(c.env, 'referrals', {
      id: referralId,
      lead_id: leadId,
      referrer_id: me.sub,
      friend_name: lead.lead_name,
      friend_mobile: lead.mobile_no,
      friend_email: null,
      relationship: `WFH Portal (${lead.source || 'Local Area'})`,
      loan_type: lead.loan_type || 'Personal Loan',
      estimated_amount: lead.loan_amount || null,
      document_url: null,
      consent_given: 1,
      status: 'Invited',
      created_at: now,
    });

    await updateRow(c.env, 'wfh_leads', 'id', id, {
      status: 'Referred',
      referred_referral_id: referralId,
      referred_lead_id: leadId,
      updated_at: now,
    });

    if (typeof notifyAdmins === 'function' && c.executionCtx && c.executionCtx.waitUntil) {
      c.executionCtx.waitUntil(
        notifyAdmins(
          c.env,
          'New WFH Loan Referral',
          `${me.name || me.email} referred ${lead.lead_name} (${lead.loan_type}) — Lead ID ${leadId}.`
        )
      );
    }

    const updated = await first(c.env, 'SELECT * FROM wfh_leads WHERE id = ?', [id]);
    return c.json({
      success: true,
      already_referred: false,
      referral_id: referralId,
      lead_id: leadId,
      lead: updated,
    }, 201);
  });

  // CRM Admin Directory of all WFH Job & Partner Associates
  app.get('/api/v1/admin/wfh-associates', requireAdmin, async function (c) {
    await ensureUserSchema(c.env);
    await ensureWfhSchema(c.env);
    await ensureReferralSchema(c.env);

    const todayIst = getIstDateStr();
    const ymPrefix = todayIst.slice(0, 7);

    const [profiles, users, attRows, leadRows, refRows] = await Promise.all([
      all(c.env, 'SELECT * FROM wfh_profiles ORDER BY joined_at DESC'),
      all(c.env, 'SELECT id, name, email, mobile, role, profile_picture_url, created_at FROM users'),
      all(c.env, 'SELECT user_id, attendance_date FROM wfh_attendance WHERE attendance_date LIKE ?', [`${ymPrefix}%`]),
      all(c.env, 'SELECT user_id, status FROM wfh_leads'),
      all(c.env, 'SELECT referrer_id, status, estimated_amount, loan_type FROM referrals'),
    ]);

    const userMap = new Map();
    for (const u of users || []) userMap.set(u.id, u);

    const attCountByUser = new Map();
    const todayPresentSet = new Set();
    for (const a of attRows || []) {
      attCountByUser.set(a.user_id, (attCountByUser.get(a.user_id) || 0) + 1);
      if (a.attendance_date === todayIst) todayPresentSet.add(a.user_id);
    }

    const leadCountByUser = new Map();
    for (const l of leadRows || []) {
      leadCountByUser.set(l.user_id, (leadCountByUser.get(l.user_id) || 0) + 1);
    }

    const refStatsByUser = new Map();
    for (const r of refRows || []) {
      if (!r.referrer_id) continue;
      const cur = refStatsByUser.get(r.referrer_id) || { total: 0, disbursed: 0, commission: 0 };
      cur.total += 1;
      const st = String(r.status || '').trim().toLowerCase();
      if (st === 'earned' || st === 'disbursed') {
        const amt = Number(String(r.estimated_amount || 0).replace(/[^0-9.]/g, '')) || 0;
        cur.disbursed += 1;
        cur.commission += Math.round(amt * getWfhCommissionRate(r.loan_type));
      }
      refStatsByUser.set(r.referrer_id, cur);
    }

    const associates = (profiles || []).map(function (p) {
      const u = userMap.get(p.user_id) || {};
      const rs = refStatsByUser.get(p.user_id) || { total: 0, disbursed: 0, commission: 0 };
      return {
        user_id: p.user_id,
        wfh_code: p.wfh_code,
        work_mode: p.work_mode || 'job',
        designation: p.designation || defaultDesignationForWfhMode(p.work_mode),
        name: u.name || u.email || 'Associate',
        email: u.email || '',
        mobile: u.mobile || '',
        city: p.city || '',
        state: p.state || '',
        pincode: p.pincode || '',
        qualification: p.qualification || '',
        photo_url: p.photo_url || u.profile_picture_url || null,
        joined_at: p.joined_at,
        present_today: todayPresentSet.has(p.user_id),
        month_attendance_days: attCountByUser.get(p.user_id) || 0,
        daily_leads_count: leadCountByUser.get(p.user_id) || 0,
        referrals_count: rs.total,
        disbursed_count: rs.disbursed,
        estimated_commission: rs.commission,
      };
    });

    return c.json({
      today_ist: todayIst,
      month: ymPrefix,
      total_associates: associates.length,
      job_count: associates.filter(function (a) { return a.work_mode === 'job'; }).length,
      partner_count: associates.filter(function (a) { return a.work_mode === 'partner'; }).length,
      present_today_count: associates.filter(function (a) { return a.present_today; }).length,
      associates: associates,
    });
  });
}
