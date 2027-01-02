import { Hono } from 'hono';
import { all, first, run, insertRow, updateRow, safeJson, nowIso, randomId } from './worker/db.js';
import { hashPassword, verifyPassword, signSession, verifySession, verifyFirebasePassword, signFileKey, verifyFileKey } from './worker/auth.js';
import { MAX_UPLOAD_BYTES, normalizeFileKey, isSafeFileKey, isPublicDownloadKey, isAdminOnlyDownloadKey, isAllowedContentType, isAllowedUploadKey, inferContentType } from './worker/files.js';
import { sendFcm } from './worker/fcm.js';
import { sendEmail, isEmailConfigured } from './worker/email.js';
import { routeIndex, openApiSpec, docsHtml } from './worker/openapi.js';
import { slugify, uniqueBlogSlug, blogPostOut, publicBlogPostOut, sanitizeBlogAuthorName, ensureBlogSchema } from './worker/blog.js';
import { allowedOrigins, isOriginAllowed } from './worker/cors.js';
import { registerWhatsappRoutes } from './worker/whatsapp_routes.js';
import { WhatsappBroadcastSender, resumePendingBroadcasts } from './worker/whatsapp_broadcast.js';
import { referralPayoutSumSql } from './worker/referrals.js';
import { registerDailyLeadsRoutes } from './worker/daily_leads.js';
import { registerEmployeeTargetsRoutes } from './worker/employee_targets.js';
import { registerCrmChatRoutes, CrmChatRoom } from './worker/crm_chat.js';
import {
  normalizeB2bRole,
  isB2bRegistrationRole,
  expandRegistrationQueryRoles,
  syncMissingB2bRegistrations,
  syncMissingCustomerRegistrations,
  syncProfilePatchToRegistration,
  buildRegisteredUsersXlsx,
} from './worker/b2b_registrations.js';
import { XLSX_MIME_TYPE } from './worker/xlsx_builder.js';
import { registerMonthlyReportRoutes } from './worker/monthly_reports.js';
import { registerAutoNotificationRoutes, runAutomatedReminders } from './worker/auto_notifications.js';
import { registerAppFeatureRoutes } from './worker/app_features.js';
import { registerHrAttendanceSalaryRoutes } from './worker/hr_attendance_salary.js';
import { registerCareerRoutes } from './worker/careers.js';
import { registerWfhPortalRoutes } from './worker/wfh_portal.js';
import { registerCibilAnalyzerRoutes } from './worker/cibil_analyzer.js';

const app = new Hono();

app.use('*', async function (c, next) {
  const origin = (c.req.header('Origin') || '').trim();
  if (isOriginAllowed(c.env, origin)) {
    c.header('Access-Control-Allow-Origin', origin);
    c.header('Access-Control-Allow-Credentials', 'true');
    c.header('Vary', 'Origin');
  }
  c.header('Access-Control-Allow-Methods', 'GET, POST, PUT, PATCH, DELETE, OPTIONS');
  c.header('Access-Control-Allow-Headers', 'Content-Type, Authorization');
  c.header('Access-Control-Max-Age', '86400');
  c.header('X-Content-Type-Options', 'nosniff');
  c.header('X-Frame-Options', 'DENY');
  c.header('Referrer-Policy', 'no-referrer');
  c.header('Strict-Transport-Security', 'max-age=31536000; includeSubDomains');
  if (c.req.method === 'OPTIONS') return c.text('', 204);
  await next();
});

app.onError(function (err, c) {
  console.error('API error', err);
  // WhatsApp routes carry the real reason back, so the CRM can show it instead
  // of an empty "internal server error" that hides which query broke.
  const path = c.req.path || '';
  if (path.indexOf('/api/v1/whatsapp/') === 0) {
    return c.json({
      error: 'Internal server error. Please try again later.',
      detail: err && err.message ? err.message : String(err),
      path: path,
    }, 500);
  }
  return c.json({ error: 'Internal server error. Please try again later.' }, 500);
});

async function readJson(c) { try { return await c.req.json(); } catch (e) { return {}; } }

function roleKey(role) {
  return normalizeB2bRole(role);
}

const PRIMARY_ADMIN_EMAIL = 'dhankundloans@gmail.com';
function isAdminRole(role) { const r = (role || '').toLowerCase(); return r === 'admin' || r === 'staff'; }
function isStrictAdminUser(payload) {
  if (!payload) return false;
  return String(payload.role || '').trim().toLowerCase() === 'admin';
}
function isPrimaryAdminUser(env, payload) {
  if (!payload) return false;
  const role = String(payload.role || '').trim().toLowerCase();
  const email = String(payload.email || '').trim().toLowerCase();
  const configuredAdmin = String((env && env.ADMIN_EMAIL) || '').trim().toLowerCase();
  return role === 'admin' && (email === PRIMARY_ADMIN_EMAIL || (!!configuredAdmin && email === configuredAdmin));
}

async function _verify(c) {
  const header = c.req.header('Authorization') || '';
  const token = header.indexOf('Bearer ') === 0 ? header.slice(7) : '';
  if (!token) return null;
  const payload = await verifySession(token, c.env.SESSION_SECRET || '');
  if (!payload) return null;
  return payload;
}

const auth = async function (c, next) { const p = await _verify(c); if (!p) return c.json({ error: 'Unauthorized' }, 401); c.set('user', p); await next(); };
const requireAdmin = async function (c, next) { const p = await _verify(c); if (!p) return c.json({ error: 'Unauthorized' }, 401); if (!isAdminRole(p.role)) return c.json({ error: 'Admin access required' }, 403); c.set('user', p); await next(); };
const requireStrictAdmin = async function (c, next) { const p = c.get('user') || await _verify(c); if (!p) return c.json({ error: 'Unauthorized' }, 401); if (!isStrictAdminUser(p)) return c.json({ error: 'Only Administrator accounts are allowed to perform this action' }, 403); c.set('user', p); await next(); };
const requirePrimaryAdmin = async function (c, next) { const p = await _verify(c); if (!p) return c.json({ error: 'Unauthorized' }, 401); if (!isPrimaryAdminUser(c.env, p)) return c.json({ error: 'Only the main Administrator (dhankundloans@gmail.com) can delete records' }, 403); c.set('user', p); await next(); };

function rowToRegistration(row) {
  const data = safeJson(row.data, {});
  function pick(col, key) { return (row[col] != null && row[col] !== '') ? row[col] : (data[key] != null ? data[key] : null); }
  const merged = Object.assign({}, data, {
    id: row.id, uid: row.uid, status: row.status, role: row.role,
    _source_collection: (row.role || 'partner') + '_registrations',
    name: pick('name', 'name') || '', email: pick('email', 'email') || '', mobile: pick('mobile', 'mobile') || '',
    gender: pick('gender', 'gender'), company: pick('company', 'company'), address: pick('address', 'address'),
    currentExp: pick('current_experience', 'currentExp'), totalExp: pick('total_experience', 'totalExp'),
    segment: pick('segment', 'segment'), profession: pick('profession', 'profession'), about: pick('about', 'about'),
    partnerName: pick('partner_name', 'partnerName'), partnerMobile: pick('partner_mobile', 'partnerMobile'),
    gumastaUrl: pick('gumasta_url', 'gumastaUrl'), idCardUrl: pick('id_card_url', 'idCardUrl'),
    managerName: pick('manager_name', 'managerName'), managerMobile: pick('manager_mobile', 'managerMobile'),
    areaManagerName: pick('area_manager_name', 'areaManagerName'), areaManagerMobile: pick('area_manager_mobile', 'areaManagerMobile'),
    nomineeName: pick('nominee_name', 'nomineeName'), officeAddress: pick('office_address', 'officeAddress'),
  });
  if (!merged.timestamp) merged.timestamp = row.created_at || nowIso();
  return merged;
}

function resolveUserPartnerId(row) {
  if (!row) return null;
  const data = safeJson(row.data, {});
  const role = String(row.role || data.role || '').trim().toLowerCase();
  if (role === 'admin' || role === 'staff') return null;
  const explicit = row.custom_id || data.customId || data.partnerId || data.customerId;
  if (explicit && String(explicit).trim()) return String(explicit).trim();
  const rawSeed = String(row.mobile || data.mobile || row.email || data.email || row.id || '').replace(/\D/g, '');
  const suffix = (rawSeed.length >= 6)
    ? rawSeed.slice(-6)
    : String(row.id || '000000').replace(/[^a-zA-Z0-9]/g, '').slice(-6).padStart(6, '0').toUpperCase();
  return role.includes('customer') ? ('CUST-' + suffix) : ('DK-PTR-' + suffix);
}

async function buildUserPartnerIdIndex(env) {
  const rows = await all(env, 'SELECT id, email, mobile, role, custom_id, id_card_url, data FROM users');
  const byId = new Map();
  const byEmail = new Map();
  const byMobile = new Map();
  for (const u of rows || []) {
    const pid = resolveUserPartnerId(u);
    const info = {
      id: u.id,
      partnerId: pid,
      idCardUrl: u.id_card_url || safeJson(u.data, {}).idCardUrl || null,
    };
    if (u.id) byId.set(String(u.id), info);
    if (u.email) byEmail.set(String(u.email).trim().toLowerCase(), info);
    const mob = String(u.mobile || '').replace(/\D/g, '').slice(-10);
    if (mob.length === 10) byMobile.set(mob, info);
  }
  return { byId, byEmail, byMobile };
}

function lookupPartnerId(idx, { uid, email, mobile }) {
  if (!idx) return null;
  if (uid && idx.byId.has(String(uid))) return idx.byId.get(String(uid)).partnerId;
  if (email) {
    const em = String(email).trim().toLowerCase();
    if (idx.byEmail.has(em)) return idx.byEmail.get(em).partnerId;
  }
  if (mobile) {
    const mob = String(mobile).replace(/\D/g, '').slice(-10);
    if (mob.length === 10 && idx.byMobile.has(mob)) return idx.byMobile.get(mob).partnerId;
  }
  return null;
}

function rowToUser(row) {
  const data = safeJson(row.data, {});
  function pick(col, key) { return (row[col] != null && row[col] !== '') ? row[col] : (data[key] != null ? data[key] : null); }
  return Object.assign({}, data, {
    id: row.id, uid: row.id, email: row.email, role: row.role,
    name: row.name || data.name || '', mobile: row.mobile || data.mobile || '',
    kycCompleted: !!row.kyc_completed, bankDetailsCompleted: !!row.bank_details_completed,
    mpinSet: !!row.mpin_hash,
    profileCompleted: (row.profile_completed != null) ? !!row.profile_completed : ((data.profileCompleted == null) ? true : data.profileCompleted),
    profilePictureUrl: pick('profile_picture_url', 'profilePictureUrl'),
    fcmToken: pick('fcm_token', 'fcmToken'),
    kycPan: pick('kyc_pan', 'kycPan'), kycAadhaar: pick('kyc_aadhaar', 'kycAadhaar'), kycDocUrl: pick('kyc_doc_url', 'kycDocUrl'),
    bankName: pick('bank_name', 'bankName'), bankAccountHolder: pick('bank_account_holder', 'bankAccountHolder'),
    bankAccountNumber: pick('bank_account_number', 'bankAccountNumber'), bankIfsc: pick('bank_ifsc', 'bankIfsc'), bankProofUrl: pick('bank_proof_url', 'bankProofUrl'),
    gender: pick('gender', 'gender'), company: pick('company', 'company'), address: pick('address', 'address'),
    currentExperience: pick('current_experience', 'currentExperience'), totalExperience: pick('total_experience', 'totalExperience'),
    segment: pick('segment', 'segment'), profession: pick('profession', 'profession'), about: pick('about', 'about'),
    partnerName: pick('partner_name', 'partnerName'), partnerMobile: pick('partner_mobile', 'partnerMobile'),
    gumastaUrl: pick('gumasta_url', 'gumastaUrl'), idCardUrl: pick('id_card_url', 'idCardUrl'),
    managerName: pick('manager_name', 'managerName'), managerMobile: pick('manager_mobile', 'managerMobile'),
    areaManagerName: pick('area_manager_name', 'areaManagerName'), areaManagerMobile: pick('area_manager_mobile', 'areaManagerMobile'),
    nomineeName: pick('nominee_name', 'nomineeName'), officeAddress: pick('office_address', 'officeAddress'),
    alternateMobile: pick('alternate_mobile', 'alternateMobile'),
    dob: pick('dob', 'dob'),
    panNumber: pick('pan_number', 'panNumber'),
    companyAddress: pick('company_address', 'companyAddress') || pick('office_address', 'officeAddress'),
    companyName: pick('company', 'companyName') || pick('company', 'company'),
    customId: (function() {
      const cid = resolveUserPartnerId(row);
      if (cid) return cid;
      const isCust = (row.role || data.role || '').toString().toLowerCase().includes('customer');
      const rawSeed = (row.mobile || data.mobile || row.email || data.email || row.id || '').toString().replace(/\D/g, '');
      const suffix = (rawSeed.length >= 6) ? rawSeed.slice(-6) : String(row.id || '000000').replace(/[^a-zA-Z0-9]/g, '').slice(-6).padStart(6, '0').toUpperCase();
      return isCust ? ('CUST-' + suffix) : ('DK-PTR-' + suffix);
    })(),
    customerId: (function() {
      const isCust = (row.role || data.role || '').toString().toLowerCase().includes('customer');
      return isCust ? resolveUserPartnerId(row) : null;
    })(),
    partnerId: (function() {
      const isCust = (row.role || data.role || '').toString().toLowerCase().includes('customer');
      return isCust ? null : resolveUserPartnerId(row);
    })(),
    designation: row.designation || data.designation || (String(row.role || '').toLowerCase() === 'admin' ? 'Administrator' : (String(row.role || '').toLowerCase() === 'staff' ? 'Relationship Executive' : null)),
    sinceDate: row.created_at || data.createdAt || data.sinceDate || nowIso(),
    createdAt: row.created_at || data.createdAt || nowIso(),
    updatedAt: row.updated_at || data.updatedAt || row.created_at || nowIso(),
  });
}

function rowToLoan(row) {
  return Object.assign({}, row, {
    applicant_documents: safeJson(row.applicant_documents, null),
    co_applicants: safeJson(row.co_applicants, null),
    financial_verifications: safeJson(row.financial_verifications, {}),
    is_multi_company_login: row.is_multi_company_login === 1 || row.is_multi_company_login === true,
    additional_company_logins: safeJson(row.additional_company_logins, []),
  });
}
function boolify(rows, fields) { return rows.map(function (r) { const o = Object.assign({}, r); for (const f of fields) { if (f in o) o[f] = !!o[f]; } return o; }); }
function parseJsonList(rows, field) { return rows.map(function (r) { const o = Object.assign({}, r); o[field] = safeJson(r[field], []); return o; }); }

async function upsertUserFromRegistration(env, uid, role, userDetails) {
  const now = nowIso(); const details = userDetails || {};
  const email = (details.email || '').toString().trim() || null;
  let existing = await first(env, 'SELECT * FROM users WHERE id = ?', [uid]);
  if (!existing && email) {
    // Approving a registration for an email that already has an account must reuse that
    // row: a second, passwordless row for the same email is what made login pick the
    // wrong one and reject a correct password.
    existing = await first(env, 'SELECT * FROM users WHERE lower(email) = lower(?) ORDER BY created_at ASC LIMIT 1', [email]);
  }
  const existingData = existing ? safeJson(existing.data, {}) : {};
  const data = Object.assign({}, existingData, details, { uid: existing ? existing.id : uid, role: role, profileCompleted: true, updatedAt: now });
  delete data.id; delete data.status; delete data.timestamp; delete data._source_collection; delete data.signupOnly;
  const name = (details.name || (existing && existing.name) || '').toString();
  const mobile = (details.mobile || (existing && existing.mobile) || '').toString();
  const pickVal = (val, fallback) => (val != null && String(val).trim() !== '') ? val : (fallback || null);
  const cols = { role: role, name: name, mobile: mobile, profile_completed: 1,
    gender: pickVal(details.gender, existing && existing.gender),
    company: pickVal(details.company, existing && existing.company),
    address: pickVal(details.address, existing && existing.address),
    current_experience: pickVal(details.currentExp || details.current_experience, existing && existing.current_experience),
    total_experience: pickVal(details.totalExp || details.total_experience, existing && existing.total_experience),
    segment: pickVal(details.segment, existing && existing.segment),
    profession: pickVal(details.profession, existing && existing.profession),
    about: pickVal(details.about, existing && existing.about),
    partner_name: pickVal(details.partnerName || details.partner_name, existing && existing.partner_name),
    partner_mobile: pickVal(details.partnerMobile || details.partner_mobile, existing && existing.partner_mobile),
    gumasta_url: pickVal(details.gumastaUrl || details.gumasta_url, existing && existing.gumasta_url),
    id_card_url: pickVal(details.idCardUrl || details.id_card_url, existing && existing.id_card_url),
    manager_name: pickVal(details.managerName || details.manager_name, existing && existing.manager_name),
    manager_mobile: pickVal(details.managerMobile || details.manager_mobile, existing && existing.manager_mobile),
    area_manager_name: pickVal(details.areaManagerName || details.area_manager_name, existing && existing.area_manager_name),
    area_manager_mobile: pickVal(details.areaManagerMobile || details.area_manager_mobile, existing && existing.area_manager_mobile),
    nominee_name: pickVal(details.nomineeName || details.nominee_name, existing && existing.nominee_name),
    office_address: pickVal(details.officeAddress || details.office_address, existing && existing.office_address) };
  if (existing) { await updateRow(env, 'users', 'id', existing.id, Object.assign({ data: JSON.stringify(data), updated_at: now }, cols)); }
  else { await insertRow(env, 'users', Object.assign({ id: uid, email: email, password_hash: null, kyc_completed: 0, bank_details_completed: 0, data: JSON.stringify(data), created_at: now, updated_at: now }, cols)); }
}

// The profile fields the API accepts, mapped to their users columns. One table for
// the writer and the reader (rowToUser) keeps the two from drifting apart.
const USER_PROFILE_COLUMNS = {
  name: 'name', mobile: 'mobile', gender: 'gender', company: 'company', companyName: 'company',
  address: 'address', currentExperience: 'current_experience', totalExperience: 'total_experience',
  segment: 'segment', profession: 'profession', about: 'about',
  partnerName: 'partner_name', partnerMobile: 'partner_mobile',
  gumastaUrl: 'gumasta_url', idCardUrl: 'id_card_url',
  managerName: 'manager_name', managerMobile: 'manager_mobile',
  areaManagerName: 'area_manager_name', areaManagerMobile: 'area_manager_mobile',
  nomineeName: 'nominee_name', officeAddress: 'office_address',
  profilePictureUrl: 'profile_picture_url', fcmToken: 'fcm_token',
  kycPan: 'kyc_pan', kycAadhaar: 'kyc_aadhaar', kycDocUrl: 'kyc_doc_url',
  bankName: 'bank_name', bankAccountHolder: 'bank_account_holder',
  bankAccountNumber: 'bank_account_number', bankIfsc: 'bank_ifsc', bankProofUrl: 'bank_proof_url',
  alternateMobile: 'alternate_mobile', dob: 'dob', panNumber: 'pan_number',
  companyAddress: 'company_address', customId: 'custom_id',
};

// Marks a row whose password was chosen by its owner. From then on the
// ADMIN_PASSWORD secret is no longer allowed to overwrite it.
async function markPasswordSetByUser(env, userId) {
  await run(env,
    "UPDATE users SET data = json_patch(CASE WHEN json_valid(data) THEN data ELSE '{}' END, ?) WHERE id = ?",
    [JSON.stringify({ passwordSetByUser: true }), userId]);
}

async function mergeUserData(env, uid, patch) {
  const row = await first(env, 'SELECT id FROM users WHERE id = ?', [uid]);
  if (!row) throw new Error('user not found');
  const incoming = patch || {};
  const now = nowIso();
  const jsonPatch = { updatedAt: now };
  const sets = [];
  const params = [];

  Object.keys(incoming).forEach(function (key) {
    if (key === 'updatedAt' || key === 'profileCompleted') return;
    const value = incoming[key];
    // null or '' means "clear this field": RFC 7396 json_patch drops the key and the
    // column is set to NULL, so a cleared value can no longer come back on the next read.
    jsonPatch[key] = (value === null || value === '') ? null : value;
    const column = USER_PROFILE_COLUMNS[key];
    if (!column) return;
    sets.push(column + ' = ?');
    params.push((value === null || value === '') ? null : String(value));
  });
  if (incoming.profileCompleted != null) {
    sets.push('profile_completed = ?');
    params.push(incoming.profileCompleted ? 1 : 0);
  }

  // One statement does the merge inside SQLite, so two saves running at the same time
  // can no longer overwrite each other's keys the way read-modify-write did.
  const sql = "UPDATE users SET data = json_patch(CASE WHEN json_valid(data) THEN data ELSE '{}' END, ?), " +
    sets.concat(['updated_at = ?']).join(', ') + ' WHERE id = ?';
  await run(env, sql, [JSON.stringify(jsonPatch)].concat(params, [now, uid]));

  const fresh = await first(env, 'SELECT data FROM users WHERE id = ?', [uid]);
  return Object.assign({}, safeJson(fresh && fresh.data, {}), { updatedAt: now });
}

// A field the API does not map is a bug in the caller, not something to swallow.
function warnDroppedFields(where, body, cols) {
  if (!body || typeof body !== 'object') return;
  const known = new Set(Object.keys(cols));
  const dropped = Object.keys(body).filter(function (key) { return !known.has(key); });
  if (dropped.length) console.warn(where + ': ignoring unmapped fields: ' + dropped.join(', '));
}

function loanColumns(b) {
  const cols = loanColumnsRaw(b);
  warnDroppedFields('loan application', b, cols);
  return cols;
}

function loanColumnsRaw(b) {
  return {
    lead_id: b.lead_id || null,
    referral_id: b.referral_id || null,
    referrer_id: b.referrer_id || null,
    referrer_name: b.referrer_name || null,
    loan_type: b.loan_type || null,
    full_name: b.full_name || null,
    pan_number: b.pan_number || null,
    aadhaar_number: b.aadhaar_number || null,
    mobile_number: b.mobile_number || null,
    email: b.email || null,
    loan_amount: b.loan_amount || null,
    salary: b.salary || null,
    turnover: b.turnover || null,
    father_name: b.father_name || null,
    mother_name: b.mother_name || null,
    marital_status: b.marital_status || null,
    spouse_name: b.spouse_name || null,
    occupation: b.occupation || null,
    personal_email: b.personal_email || null,
    official_email: b.official_email || null,
    current_address: b.current_address || null,
    office_address: b.office_address || null,
    ref1_name: b.ref1_name || null,
    ref1_mobile: b.ref1_mobile || null,
    ref1_address: b.ref1_address || null,
    ref2_name: b.ref2_name || null,
    ref2_mobile: b.ref2_mobile || null,
    ref2_address: b.ref2_address || null,
    applicant_documents: b.applicant_documents ? JSON.stringify(b.applicant_documents) : null,
    co_applicants: b.co_applicants ? JSON.stringify(b.co_applicants) : null,
    status: b.status || 'Pending',
    login_company_name: b.login_company_name || null,
    bank_executive_name: b.bank_executive_name || null,
    is_multi_company_login: (b.is_multi_company_login === true || b.is_multi_company_login === 1 || b.is_multi_company_login === '1' || b.is_multi_company_login === 'true') ? 1 : 0,
    additional_company_logins: Array.isArray(b.additional_company_logins)
      ? JSON.stringify(b.additional_company_logins)
      : (typeof b.additional_company_logins === 'string' && b.additional_company_logins.trim() ? b.additional_company_logins : null),
    gender: b.gender || null,
    applicant_cibil: (b.applicant_cibil != null) ? b.applicant_cibil : null,
    salary_slip_3m_available: b.salary_slip_3m_available || null,
    itr_3y_available: b.itr_3y_available || null,
    mode_of_salary: b.mode_of_salary || null,
    mode_of_income: b.mode_of_income || null,
    financial_verifications: b.financial_verifications
      ? (typeof b.financial_verifications === 'string' ? b.financial_verifications : JSON.stringify(b.financial_verifications))
      : null,
    rejection_reason: b.rejection_reason != null ? (String(b.rejection_reason).trim().slice(0, 1000) || null) : null,
  };
}

let bankPolicySchemaEnsured = false;
async function ensureBankPolicySchema(env) {
  if (bankPolicySchemaEnsured || !env || !env.DB) return;
  try {
    const cols = await all(env, 'PRAGMA table_info(bank_policies)');
    const colNames = new Set((cols || []).map(function (c) { return c.name; }));
    if (colNames.size > 0) {
      const newCols = [
        'segment', 'ltv_on_plot', 'age_limit', 'foir_norms', 'existing_obligations',
        'employment_stability', 'repayment_tenure', 'road_winding_property_funding',
        'gram_panchayat_property_funding', 'notary_to_registry_funding',
        'gram_panchayat_patta_funding', 'dron_patta_funding',
        'highest_ticket_size_notary', 'high_tension_line_funding',
        'without_diversion_property_funding', 'only_diversion_property_funding',
        'akvn_property_funding', 'green_belt_property_funding',
        'plot_purchase', 'plot_mortgage', 'income_assessment_programs',
        'is_salary_slip_required', 'residence_ownership_type',
        'business_ownership_type', 'is_gst_required', 'is_itr_required',
        'is_udyam_required', 'is_current_account_required', 'bankings_considered',
        'approved_pincodes', 'one_pager_policy_url', 'status',
        'uploaded_by_uid', 'uploaded_by_name', 'uploaded_by_mobile', 'rejection_reason',
        'banker_official_email', 'banker_id_card_url'
      ];
      for (const col of newCols) {
        if (!colNames.has(col)) {
          await run(env, 'ALTER TABLE bank_policies ADD COLUMN ' + col + ' TEXT');
        }
      }
    }
    bankPolicySchemaEnsured = true;
  } catch (err) {
    console.error('ensureBankPolicySchema warning:', err);
  }
}

function getIstDateParts(date = new Date()) {
  const istOffsetMs = 330 * 60 * 1000;
  const istTime = new Date(date.getTime() + istOffsetMs);
  const dd = String(istTime.getUTCDate()).padStart(2, '0');
  const mm = String(istTime.getUTCMonth() + 1).padStart(2, '0');
  const yy = String(istTime.getUTCFullYear()).slice(-2);
  const hh = String(istTime.getUTCHours()).padStart(2, '0');
  const min = String(istTime.getUTCMinutes()).padStart(2, '0');
  return { dd, mm, yy, hh, min, dateStr: `${dd}${mm}${yy}`, timeStr: `${hh}${min}` };
}

function formatLeadId(date = new Date(), sequence = 1) {
  const p = getIstDateParts(date);
  const seqStr = String(sequence).slice(-6).padStart(6, '0');
  return `${p.dateStr}${p.timeStr}${seqStr}`;
}

async function generateUniqueLeadId(env, date = new Date()) {
  const countRow = await first(env, 'SELECT (SELECT COUNT(*) FROM referrals) + (SELECT COUNT(*) FROM loan_applications) AS cnt');
  let seq = ((countRow && countRow.cnt != null) ? Number(countRow.cnt) : 0) + 1;
  for (let attempt = 0; attempt < 25; attempt++) {
    const candidate = formatLeadId(date, seq + attempt);
    const taken = await first(
      env,
      'SELECT 1 AS found FROM referrals WHERE lead_id = ? UNION ALL SELECT 1 AS found FROM loan_applications WHERE lead_id = ? LIMIT 1',
      [candidate, candidate]
    );
    if (!taken) return candidate;
  }
  return formatLeadId(date, seq + Math.floor(Math.random() * 9000 + 100));
}

function resolveReferrerName(referrerId, usersById, fallbackName) {
  const rid = (referrerId || '').toString().trim();
  if (!rid) return (fallbackName || '').toString().trim() || 'Direct Application';
  const low = rid.toLowerCase();
  if (low === 'website') return 'Website Lead (Contact Us)';
  if (low === 'whatsapp') return 'WhatsApp Lead';
  if (low === 'admin') return 'Admin Referral';
  const u = usersById && usersById.get(rid);
  if (u) {
    const name = (u.name || '').toString().trim();
    const role = (u.role || '').toString().trim();
    if (name && role) return `${name} (${role})`;
    if (name) return name;
    if (u.email) return u.email;
  }
  return (fallbackName || '').toString().trim() || rid;
}

let loanSchemaEnsured = false;
async function ensureLoanSchema(env) {
  if (loanSchemaEnsured || !env || !env.DB) return;
  try {
    const cols = await all(env, 'PRAGMA table_info(loan_applications)');
    const colNames = new Set((cols || []).map(function (c) { return c.name; }));
    if (colNames.size > 0) {
      if (!colNames.has('lead_id')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN lead_id TEXT');
      if (!colNames.has('referral_id')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN referral_id TEXT');
      if (!colNames.has('referrer_id')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN referrer_id TEXT');
      if (!colNames.has('referrer_name')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN referrer_name TEXT');
      if (!colNames.has('salary_slip_3m_available')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN salary_slip_3m_available TEXT');
      if (!colNames.has('itr_3y_available')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN itr_3y_available TEXT');
      if (!colNames.has('mode_of_salary')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN mode_of_salary TEXT');
      if (!colNames.has('mode_of_income')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN mode_of_income TEXT');
      if (!colNames.has('financial_verifications')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN financial_verifications TEXT');
      if (!colNames.has('is_multi_company_login')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN is_multi_company_login INTEGER NOT NULL DEFAULT 0');
      if (!colNames.has('additional_company_logins')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN additional_company_logins TEXT');
      if (!colNames.has('rejection_reason')) await run(env, 'ALTER TABLE loan_applications ADD COLUMN rejection_reason TEXT');
      await run(env, 'CREATE INDEX IF NOT EXISTS idx_loans_lead_id ON loan_applications (lead_id)');
      await run(env, 'CREATE INDEX IF NOT EXISTS idx_loans_referrer ON loan_applications (referrer_id)');
    }
    loanSchemaEnsured = true;
  } catch (err) {
    console.error('ensureLoanSchema warning:', err);
  }
}

async function enrichLoans(env, rows) {
  if (!rows || !rows.length) return [];
  const [usersRows, refRows] = await Promise.all([
    all(env, 'SELECT id, name, role, email, mobile, custom_id, data FROM users'),
    all(env, 'SELECT id, lead_id, referrer_id FROM referrals'),
  ]);
  const usersById = new Map();
  const usersByEmail = new Map();
  const usersByMobile = new Map();
  for (const u of usersRows) {
    usersById.set(u.id, u);
    if (u.email) usersByEmail.set(String(u.email).trim().toLowerCase(), u);
    const mob = String(u.mobile || '').replace(/\D/g, '').slice(-10);
    if (mob.length === 10) usersByMobile.set(mob, u);
  }
  const refById = new Map();
  for (const r of refRows) refById.set(r.id, r);

  return rows.map(function (row, idx) {
    const o = rowToLoan(row);
    const linkedRef = o.referral_id ? refById.get(o.referral_id) : null;
    if (!o.lead_id) {
      o.lead_id = (linkedRef && linkedRef.lead_id)
        ? linkedRef.lead_id
        : formatLeadId(row.submitted_at ? new Date(row.submitted_at) : new Date(), rows.length - idx);
    }
    const effectiveReferrerId = o.referrer_id || (linkedRef && linkedRef.referrer_id) || null;
    o.referrer_id = effectiveReferrerId;
    if (!o.referrer_name || o.referrer_name === effectiveReferrerId) {
      o.referrer_name = resolveReferrerName(effectiveReferrerId, usersById, o.referrer_name);
    }
    const refUser = effectiveReferrerId ? usersById.get(effectiveReferrerId) : null;
    o.referrer_partner_id = refUser ? resolveUserPartnerId(refUser) : null;
    const appEmail = String(o.email || o.personal_email || '').trim().toLowerCase();
    const appMob = String(o.mobile_number || '').replace(/\D/g, '').slice(-10);
    const appUser = (appEmail && usersByEmail.get(appEmail)) || (appMob.length === 10 && usersByMobile.get(appMob)) || null;
    o.applicant_partner_id = appUser ? resolveUserPartnerId(appUser) : null;
    o.partner_id = o.applicant_partner_id || o.referrer_partner_id || null;
    return o;
  });
}

let referralSchemaEnsured = false;
async function ensureReferralSchema(env) {
  if (referralSchemaEnsured || !env || !env.DB) return;
  try {
    const cols = await all(env, 'PRAGMA table_info(referrals)');
    const colNames = new Set((cols || []).map(function (c) { return c.name; }));
    if (colNames.size > 0) {
      if (!colNames.has('lead_id')) {
        await run(env, 'ALTER TABLE referrals ADD COLUMN lead_id TEXT');
      }
      if (!colNames.has('document_url')) {
        await run(env, 'ALTER TABLE referrals ADD COLUMN document_url TEXT');
      }
      if (!colNames.has('rejection_reason')) {
        await run(env, 'ALTER TABLE referrals ADD COLUMN rejection_reason TEXT');
      }
      await run(env, 'CREATE INDEX IF NOT EXISTS idx_referrals_lead_id ON referrals (lead_id)');
    }
    referralSchemaEnsured = true;
  } catch (err) {
    console.error('ensureReferralSchema warning:', err);
  }
}

let userSchemaEnsured = false;
async function ensureUserSchema(env) {
  if (userSchemaEnsured || !env || !env.DB) return;
  try {
    const cols = await all(env, 'PRAGMA table_info(users)');
    const colNames = new Set((cols || []).map(function (c) { return c.name; }));
    if (colNames.size > 0) {
      if (!colNames.has('alternate_mobile')) await run(env, 'ALTER TABLE users ADD COLUMN alternate_mobile TEXT');
      if (!colNames.has('dob')) await run(env, 'ALTER TABLE users ADD COLUMN dob TEXT');
      if (!colNames.has('pan_number')) await run(env, 'ALTER TABLE users ADD COLUMN pan_number TEXT');
      if (!colNames.has('company_address')) await run(env, 'ALTER TABLE users ADD COLUMN company_address TEXT');
      if (!colNames.has('custom_id')) await run(env, 'ALTER TABLE users ADD COLUMN custom_id TEXT');
      if (!colNames.has('mpin_hash')) await run(env, 'ALTER TABLE users ADD COLUMN mpin_hash TEXT');
      if (!colNames.has('is_active')) await run(env, 'ALTER TABLE users ADD COLUMN is_active INTEGER NOT NULL DEFAULT 1');
      if (!colNames.has('designation')) await run(env, 'ALTER TABLE users ADD COLUMN designation TEXT');
    }
    userSchemaEnsured = true;
  } catch (err) {
    console.error('ensureUserSchema warning:', err);
  }
}

let insuranceSchemaEnsured = false;
async function ensureInsuranceSchema(env) {
  if (insuranceSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS insurance_applications (
      id TEXT PRIMARY KEY,
      insurance_type TEXT,
      name TEXT,
      dob TEXT,
      mobile_number TEXT,
      email TEXT,
      address TEXT,
      yearly_income TEXT,
      dependents TEXT,
      occupation TEXT,
      status TEXT DEFAULT 'Pending',
      user_id TEXT,
      created_at TEXT,
      updated_at TEXT
    )`);
    insuranceSchemaEnsured = true;
  } catch (err) {
    console.error('ensureInsuranceSchema warning:', err);
  }
}

let newsFeedSchemaEnsured = false;
async function ensureNewsFeedSchema(env) {
  if (newsFeedSchemaEnsured || !env || !env.DB) return;
  try {
    const cols = await all(env, 'PRAGMA table_info(news_feed)');
    const colNames = new Set((cols || []).map(function (c) { return c.name; }));
    if (colNames.size > 0 && !colNames.has('comments')) {
      await run(env, 'ALTER TABLE news_feed ADD COLUMN comments TEXT');
    }
    newsFeedSchemaEnsured = true;
  } catch (err) {
    console.error('ensureNewsFeedSchema warning:', err);
  }
}

let bankerSharedFilesSchemaEnsured = false;
async function ensureBankerSharedFilesSchema(env) {
  if (bankerSharedFilesSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS banker_shared_files (
      id TEXT PRIMARY KEY,
      banker_id TEXT NOT NULL,
      banker_name TEXT,
      banker_email TEXT,
      banker_mobile TEXT,
      bank_name TEXT,
      lead_id TEXT NOT NULL,
      customer_name TEXT NOT NULL,
      customer_mobile TEXT NOT NULL,
      customer_email TEXT,
      loan_type TEXT NOT NULL,
      loan_amount REAL NOT NULL,
      cibil_score INTEGER,
      monthly_income REAL,
      employment_type TEXT,
      city TEXT,
      document_url TEXT,
      matched_policy_id TEXT,
      policy_notes TEXT,
      status TEXT NOT NULL DEFAULT 'New',
      banker_remarks TEXT,
      shared_by_uid TEXT,
      shared_by_name TEXT,
      created_at TEXT,
      updated_at TEXT
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_bsf_banker ON banker_shared_files (banker_id)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_bsf_lead ON banker_shared_files (lead_id)');
    bankerSharedFilesSchemaEnsured = true;
  } catch (err) {
    console.error('ensureBankerSharedFilesSchema warning:', err);
  }
}

const SENP_INCOME_PROGRAM_KEYS = [
  'vanilla_income',
  'gross_receipts_turnover',
  'itr_presumptive_44ad',
  'banking_surrogate_abb',
  'banking_turnover_credit_summation',
  'gst_surrogate',
  'rtr_loan_surrogate',
  'lip_cash_flow',
  'low_ltv_no_income',
];

function isHomeOrMortgageLoanType(loanType) {
  if (!loanType) return false;
  return String(loanType)
    .split(',')
    .map(function (t) { return t.trim().toLowerCase(); })
    .some(function (t) { return t === 'home loan' || t === 'mortgage loan'; });
}

function normalizeIncomeAssessmentPrograms(raw, loanType) {
  if (loanType && !isHomeOrMortgageLoanType(loanType)) return null;
  if (raw == null || raw === '') return null;
  let parsed = raw;
  if (typeof raw === 'string') {
    try {
      parsed = JSON.parse(raw);
    } catch (_) {
      return null;
    }
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return null;
  const cleaned = {};
  for (const key of SENP_INCOME_PROGRAM_KEYS) {
    const entry = parsed[key];
    if (entry == null) continue;
    if (typeof entry === 'string') {
      const upper = entry.trim().toUpperCase();
      cleaned[key] = { allowed: upper === 'YES' ? 'YES' : 'NO', norms: '' };
    } else if (typeof entry === 'boolean') {
      cleaned[key] = { allowed: entry ? 'YES' : 'NO', norms: '' };
    } else if (typeof entry === 'object' && !Array.isArray(entry)) {
      const allowedRaw = entry.allowed != null ? entry.allowed : entry.enabled;
      const isYes = typeof allowedRaw === 'boolean'
        ? allowedRaw
        : String(allowedRaw || '').trim().toUpperCase() === 'YES';
      const norms = entry.norms != null
        ? String(entry.norms).trim()
        : (entry.remarks != null ? String(entry.remarks).trim() : '');
      cleaned[key] = { allowed: isYes ? 'YES' : 'NO', norms: isYes ? norms : '' };
    }
  }
  return Object.keys(cleaned).length > 0 ? JSON.stringify(cleaned) : null;
}

function policyColumns(b) {
  return {
    bank_name: b.bank_name || null,
    banker_name: b.banker_name || null,
    banker_mobile: b.banker_mobile || null,
    banker_official_email: b.banker_official_email || b.official_email || null,
    banker_id_card_url: b.banker_id_card_url || b.id_card_url || null,
    office_address: b.office_address || null,
    l1_manager_name: b.l1_manager_name || null,
    l1_manager_mobile: b.l1_manager_mobile || null,
    l2_manager_name: b.l2_manager_name || null,
    l2_manager_mobile: b.l2_manager_mobile || null,
    loan_type: b.loan_type || null,
    product_type: b.product_type || null,
    vertical: b.vertical || null,
    segment: b.segment || null,
    min_cibil: (b.min_cibil != null) ? b.min_cibil : null,
    min_income: b.min_income || null,
    min_ticket_size: b.min_ticket_size || null,
    max_ticket_size: b.max_ticket_size || null,
    ticket_size: ((b.min_ticket_size || '') + ' - ' + (b.max_ticket_size || '')),
    max_loan_amount: b.max_ticket_size || null,
    ltv_ratio: b.ltv_ratio || null,
    ltv_on_plot: b.ltv_on_plot || null,
    m_profile_allowed: b.m_profile_allowed || null,
    max_allowed_bounces: (b.max_allowed_bounces != null) ? b.max_allowed_bounces : null,
    geo_radius: b.geo_radius || null,
    login_fee: b.login_fee || null,
    interest_rate: b.interest_rate || null,
    processing_fee: b.processing_fee || null,
    special_features: b.special_features || null,
    tat_days: b.tat_days || null,
    age_limit: b.age_limit || null,
    foir_norms: b.foir_norms || null,
    existing_obligations: b.existing_obligations || null,
    employment_stability: b.employment_stability || null,
    repayment_tenure: b.repayment_tenure || null,
    road_winding_property_funding: b.road_winding_property_funding || null,
    gram_panchayat_property_funding: b.gram_panchayat_property_funding || null,
    notary_to_registry_funding: b.notary_to_registry_funding || null,
    gram_panchayat_patta_funding: b.gram_panchayat_patta_funding || null,
    dron_patta_funding: b.dron_patta_funding || null,
    highest_ticket_size_notary: b.highest_ticket_size_notary || null,
    high_tension_line_funding: b.high_tension_line_funding || null,
    without_diversion_property_funding: b.without_diversion_property_funding || null,
    only_diversion_property_funding: b.only_diversion_property_funding || null,
    akvn_property_funding: b.akvn_property_funding || null,
    green_belt_property_funding: b.green_belt_property_funding || null,
    plot_purchase: b.plot_purchase || null,
    plot_mortgage: b.plot_mortgage || null,
    income_assessment_programs: normalizeIncomeAssessmentPrograms(
      b.income_assessment_programs != null ? b.income_assessment_programs : b.incomeAssessmentPrograms,
      b.loan_type
    ),
    is_salary_slip_required: b.is_salary_slip_required || null,
    residence_ownership_type: b.residence_ownership_type || null,
    business_ownership_type: b.business_ownership_type || null,
    is_gst_required: b.is_gst_required || null,
    is_itr_required: b.is_itr_required || null,
    is_udyam_required: b.is_udyam_required || null,
    is_current_account_required: b.is_current_account_required || null,
    bankings_considered: b.bankings_considered || null,
    approved_pincodes: b.approved_pincodes || null,
    one_pager_policy_url: b.one_pager_policy_url || null,
    status: b.status || 'approved',
    uploaded_by_uid: b.uploaded_by_uid || null,
    uploaded_by_name: b.uploaded_by_name || null,
    uploaded_by_mobile: b.uploaded_by_mobile || null,
    rejection_reason: b.rejection_reason || null,
    updated_at: nowIso()
  };
}

async function notifyAdmins(env, title, body) {
  try {
    const tokens = await all(env, "SELECT t.token FROM fcm_tokens t JOIN users u ON t.user_id = u.id WHERE lower(u.role) IN ('admin', 'staff')");
    for (const t of tokens) {
      if (!t.token) continue;
      try { await sendFcm(env, { token: t.token, title: title, body: body, data: {} }); } catch (e) { console.error('Admin push failed', e.message); }
    }
  } catch(err) { console.error('notifyAdmins error', err); }
}

app.get('/api/health', function (c) { return c.json({ ok: true, service: 'dhankund-api' }); });
app.get('/api', function (c) { return c.json({ name: 'Dhankund API', version: '1.0.0', endpoints: routeIndex() }); });
app.get('/api/openapi.json', function (c) { return c.json(openApiSpec()); });
app.get('/docs', function (c) { return c.html(docsHtml()); });

app.post('/api/v1/auth/signup', async function (c) {
  await ensureUserSchema(c.env);
  const b = await readJson(c);
  const email = (b.email || '').toString().trim().toLowerCase(); const password = (b.password || '').toString();
  const role = roleKey(b.role || 'customer'); const name = (b.name || '').toString().trim(); const mobile = (b.mobile || '').toString().trim();
  if (!email || !password) return c.json({ error: 'Email and password are required' }, 400);
  if (password.length < 6) return c.json({ error: 'Password must be at least 6 characters' }, 400);
  const existing = await first(c.env, 'SELECT id FROM users WHERE lower(email) = lower(?)', [email]);
  if (existing) return c.json({ error: 'An account with this email already exists' }, 409);
  const now = nowIso(); const uid = randomId(); const hash = await hashPassword(password);
  await insertRow(c.env, 'users', { id: uid, email: email, password_hash: hash, role: role, name: name, mobile: mobile, kyc_completed: 0, bank_details_completed: 0, profile_completed: 0, data: JSON.stringify({ uid: uid, role: role, name: name, mobile: mobile, profileCompleted: false, passwordSetByUser: true, createdAt: now }), created_at: now, updated_at: now });
  if (isB2bRegistrationRole(role)) {
    const regId = randomId();
    const regData = { uid: uid, email: email, role: role, name: name, mobile: mobile, timestamp: now, signupOnly: true };
    await insertRow(c.env, 'registrations', {
      id: regId, uid: uid, role: role, status: 'pending',
      name: name || null, mobile: mobile || null, email: email,
      data: JSON.stringify(regData), created_at: now,
    });
    if (c.executionCtx && c.executionCtx.waitUntil) {
      c.executionCtx.waitUntil(notifyAdmins(c.env, 'New B2B Signup', `${name || email} signed up as ${role.toUpperCase()} on the mobile app.`));
    }
  }
  const token = await signSession({ sub: uid, email: email, role: role, name: name, exp: Math.floor(Date.now() / 1000) + (7 * 24 * 60 * 60) }, c.env.SESSION_SECRET || '');
  const refreshToken = await signSession({ sub: uid, purpose: 'refresh', exp: Math.floor(Date.now() / 1000) + (90 * 24 * 60 * 60) }, c.env.SESSION_SECRET || '');
  return c.json({ token: token, refreshToken: refreshToken, user: { id: uid, email: email, role: role, name: name, mobile: mobile, profileCompleted: false } });
});

app.post('/api/v1/auth/login', async function (c) {
  // Same IP block list the OTP routes use: without this the login route was the one
  // unguarded way to keep guessing passwords.
  const ipCheck = await checkClientIpBlocked(c);
  if (ipCheck.blocked) {
    return c.json({ error: ipCheck.permanent ? 'Access permanently blocked due to suspicious activity.' : 'Too many failed attempts. Please try again later.' }, 429);
  }
  const body = await readJson(c);
  const email = (body.email || '').toString().trim().toLowerCase(); const password = (body.password || '').toString();
  if (!email || !password) return c.json({ error: 'Email and password are required' }, 400);
  // A row that has a password beats a passwordless duplicate, then an admin row, then
  // the oldest. Without this ORDER BY a case-variant duplicate could be picked at
  // random and every login would fail against a stale or empty hash.
  let user = await first(c.env,
    "SELECT * FROM users WHERE lower(email) = lower(?) " +
    "ORDER BY (password_hash IS NOT NULL) DESC, (lower(role) = 'admin') DESC, created_at ASC LIMIT 1",
    [email]);
  if (!user) {
    const adminEmail = (c.env.ADMIN_EMAIL || '').toString().trim().toLowerCase(); const adminPassword = (c.env.ADMIN_PASSWORD || '').toString();
    if (adminEmail && email === adminEmail && password === adminPassword) {
      const now = nowIso(); const uid = randomId(); const hash = await hashPassword(password);
      await insertRow(c.env, 'users', { id: uid, email: email, password_hash: hash, role: 'admin', name: 'Admin', mobile: null, kyc_completed: 0, bank_details_completed: 0, data: JSON.stringify({ uid: uid, role: 'admin', profileCompleted: true }), created_at: now, updated_at: now });
      user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [uid]);
    } else { await recordAuthFailure(c, email, 'login'); return c.json({ error: 'Invalid email or password' }, 401); }
  }
  if (!user.password_hash) {
    const adminEmail = (c.env.ADMIN_EMAIL || '').toString().trim().toLowerCase();
    const staffDefaultPwd = (c.env.CRM_STAFF_DEFAULT_PASSWORD || '').toString().trim();
    const userRoleLower = (user.role || '').toString().trim().toLowerCase();
    if ((c.env.ADMIN_PASSWORD || '').toString() === password && (email === adminEmail || email === PRIMARY_ADMIN_EMAIL)) {
      const hash = await hashPassword(password);
      await updateRow(c.env, 'users', 'id', user.id, { password_hash: hash, updated_at: nowIso() });
      user.password_hash = hash;
    } else if (userRoleLower === 'staff' && staffDefaultPwd && staffDefaultPwd === password) {
      const hash = await hashPassword(password);
      await updateRow(c.env, 'users', 'id', user.id, { password_hash: hash, updated_at: nowIso() });
      user.password_hash = hash;
    } else {
      // Try Firebase Auth password verification (for migrated users)
      const userData = safeJson(user.data, {});
      if (userData.firebasePasswordHash) {
        let fbOk = false;
        try {
          const signerKeyRow = await first(c.env, "SELECT value FROM migration_config WHERE key = 'firebase_signer_key'");
          const saltSepRow = await first(c.env, "SELECT value FROM migration_config WHERE key = 'firebase_salt_separator'");
          if (signerKeyRow && signerKeyRow.value) {
            fbOk = verifyFirebasePassword(password, userData.firebasePasswordHash, userData.firebaseSalt, signerKeyRow.value, saltSepRow ? saltSepRow.value : 'Bw==');
          }
        } catch (e) { console.error('Firebase password verify error:', e.message); }
        if (fbOk) {
          const hash = await hashPassword(password);
          await updateRow(c.env, 'users', 'id', user.id, { password_hash: hash, updated_at: nowIso() });
          await markPasswordSetByUser(c.env, user.id);
          user.password_hash = hash;
        } else { await recordAuthFailure(c, email, 'login'); return c.json({ error: 'Invalid email or password' }, 401); }
      } else { await recordAuthFailure(c, email, 'login'); return c.json({ error: 'Invalid email or password' }, 401); }
    }
  }
  let ok = await verifyPassword(password, user.password_hash);
  if (!ok) {
    // ADMIN_PASSWORD is a bootstrap and recovery credential, not the owner of the row.
    // Once a password has been set from the app or a reset link, the secret must never
    // overwrite it again: that overwrite is what made the admin password flip back and
    // forth and come back as "invalid email or password".
    const adminEmail = (c.env.ADMIN_EMAIL || '').toString().trim().toLowerCase();
    const adminPassword = (c.env.ADMIN_PASSWORD || '').toString();
    const secretStillOwns = !safeJson(user.data, {}).passwordSetByUser;
    if (secretStillOwns && adminEmail && email === adminEmail && adminPassword && adminPassword === password) {
      const hash = await hashPassword(password);
      await updateRow(c.env, 'users', 'id', user.id, { password_hash: hash, updated_at: nowIso() });
      user.password_hash = hash;
      ok = true;
    }
  }
  if (!ok) { await recordAuthFailure(c, email, 'login'); return c.json({ error: 'Invalid email or password' }, 401); }
  if (user.is_active === 0 || user.is_active === false || user.is_active === '0') {
    return c.json({ error: 'Account is deactivated. Please contact your administrator.' }, 403);
  }
  const token = await signSession({ sub: user.id, email: user.email, role: user.role, name: user.name, exp: Math.floor(Date.now() / 1000) + (7 * 24 * 60 * 60) }, c.env.SESSION_SECRET || '');
  const refreshToken = await signSession({ sub: user.id, purpose: 'refresh', exp: Math.floor(Date.now() / 1000) + (90 * 24 * 60 * 60) }, c.env.SESSION_SECRET || '');
  const userDesignation = (user.designation && String(user.designation).trim()) || (String(user.role || '').toLowerCase() === 'admin' ? 'Administrator' : 'Relationship Executive');
  return c.json({ token: token, refreshToken: refreshToken, user: { id: user.id, email: user.email, role: user.role, name: user.name, mobile: user.mobile || '', designation: userDesignation } });
});

app.get('/api/v1/auth/me', auth, async function (c) { await ensureUserSchema(c.env); const me = c.get('user'); const user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [me.sub]); if (!user) return c.json({ error: 'Not found' }, 404); if (user.is_active === 0 || user.is_active === false || user.is_active === '0') return c.json({ error: 'Account is deactivated' }, 403); const userDesignation = (user.designation && String(user.designation).trim()) || (String(user.role || '').toLowerCase() === 'admin' ? 'Administrator' : 'Relationship Executive'); return c.json({ id: user.id, email: user.email, role: user.role, name: user.name, mobile: user.mobile, designation: userDesignation }); });
app.post('/api/v1/auth/logout', auth, function (c) { return c.json({ success: true }); });
app.post('/api/v1/auth/refresh', async function (c) {
  await ensureUserSchema(c.env);
  const b = await readJson(c);
  const rawRefresh = (b.refreshToken || b.refresh_token || '').toString().trim();
  if (!rawRefresh) return c.json({ error: 'Refresh token is required' }, 400);
  const payload = await verifySession(rawRefresh, c.env.SESSION_SECRET || '');
  if (!payload || payload.purpose !== 'refresh' || !payload.sub) {
    return c.json({ error: 'Invalid or expired refresh token' }, 401);
  }
  const user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [payload.sub]);
  if (!user) return c.json({ error: 'User not found' }, 401);
  if (user.is_active === 0 || user.is_active === false || user.is_active === '0') {
    return c.json({ error: 'Account is deactivated' }, 403);
  }
  const token = await signSession({ sub: user.id, email: user.email, role: user.role, name: user.name, exp: Math.floor(Date.now() / 1000) + (7 * 24 * 60 * 60) }, c.env.SESSION_SECRET || '');
  const refreshToken = await signSession({ sub: user.id, purpose: 'refresh', exp: Math.floor(Date.now() / 1000) + (90 * 24 * 60 * 60) }, c.env.SESSION_SECRET || '');
  const userDesignation = (user.designation && String(user.designation).trim()) || (String(user.role || '').toLowerCase() === 'admin' ? 'Administrator' : 'Relationship Executive');
  return c.json({ token: token, refreshToken: refreshToken, user: { id: user.id, email: user.email, role: user.role, name: user.name, mobile: user.mobile || '', designation: userDesignation } });
});

function extractCount(row) {
  if (!row) return 0;
  const val = row.cnt !== undefined ? row.cnt : (row['COUNT(*)'] !== undefined ? row['COUNT(*)'] : row['count(*)']);
  const num = Number(val);
  return isNaN(num) ? 0 : num;
}

function escapeHtml(str) {
  return String(str || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#039;');
}

async function checkClientIpBlocked(c) {
  const clientIp = (c.req.header('cf-connecting-ip') || c.req.header('x-real-ip') || c.req.header('x-forwarded-for') || '').split(',')[0].trim() || 'unknown';
  if (!clientIp || clientIp === 'unknown') return { blocked: false, ip: clientIp };
  try {
    const record = await first(c.env, 'SELECT * FROM blocked_ips WHERE ip = ?', [clientIp]);
    if (!record) return { blocked: false, ip: clientIp };
    if (record.block_type === 'permanent') {
      return { blocked: true, permanent: true, ip: clientIp };
    }
    if (record.expires_at && new Date(record.expires_at).getTime() > Date.now()) {
      return { blocked: true, permanent: false, expires_at: record.expires_at, violation_count: record.violation_count || 1, ip: clientIp };
    }
    // Expired temporary block
    await run(c.env, 'DELETE FROM blocked_ips WHERE ip = ?', [clientIp]);
    return { blocked: false, ip: clientIp };
  } catch (e) {
    return { blocked: false, ip: clientIp };
  }
}

// Counts a failed credential attempt and escalates to a temporary block, so the
// login route cannot be brute forced the way it could before.
async function recordAuthFailure(c, email, action) {
  const clientIp = (c.req.header('cf-connecting-ip') || c.req.header('x-real-ip') || c.req.header('x-forwarded-for') || '').split(',')[0].trim() || 'unknown';
  if (!clientIp || clientIp === 'unknown') return;
  const country = (c.req.header('cf-ipcountry') || 'IN').toUpperCase();
  const userAgent = (c.req.header('user-agent') || 'Unknown Device').trim();
  try {
    const fifteenMinAgo = new Date(Date.now() - 15 * 60 * 1000).toISOString();
    await run(c.env, 'INSERT INTO ip_security_logs (id, ip, email, user_agent, country, action, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [randomId(), clientIp, (email || '').toString().slice(0, 100), userAgent.slice(0, 150), country, action, 'failed', nowIso()]);
    const row = await first(c.env, "SELECT COUNT(*) AS cnt FROM ip_security_logs WHERE ip = ? AND created_at >= ? AND status = 'failed'", [clientIp, fifteenMinAgo]);
    const failures = extractCount(row);
    if (failures >= 10) {
      const expires = new Date(Date.now() + 60 * 60 * 1000).toISOString();
      await run(c.env, 'INSERT OR REPLACE INTO blocked_ips (ip, block_type, reason, violation_count, expires_at, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [clientIp, 'temporary', 'Too many failed login attempts', failures, expires, nowIso(), nowIso()]);
    }
  } catch (err) {
    console.error('recordAuthFailure failed:', err && err.message);
  }
}

// ==================== Forgot Password (Email OTP) ====================
app.post('/api/v1/auth/forgot-password', async function (c) {
  const clientIp = (c.req.header('cf-connecting-ip') || c.req.header('x-real-ip') || c.req.header('x-forwarded-for') || '').split(',')[0].trim() || 'unknown';
  const country = (c.req.header('cf-ipcountry') || 'IN').toUpperCase();
  const userAgent = (c.req.header('user-agent') || 'Unknown Device').trim();

  // 1. Check IP Blocking (Permanent or Temporary)
  const ipCheck = await checkClientIpBlocked(c);
  if (ipCheck.blocked) {
    if (ipCheck.permanent) {
      return c.json({ error: 'Access permanently blocked due to suspicious activity.' }, 403);
    }
    // Increment violation count while blocked
    try {
      const newViolations = (ipCheck.violation_count || 1) + 1;
      if (newViolations >= 5) {
        await run(c.env, 'UPDATE blocked_ips SET block_type = ?, violation_count = ?, updated_at = ? WHERE ip = ?', ['permanent', newViolations, nowIso(), clientIp]);
        return c.json({ error: 'Repeated unauthorized activity. Access permanently blocked.' }, 403);
      } else {
        await run(c.env, 'UPDATE blocked_ips SET violation_count = ?, updated_at = ? WHERE ip = ?', [newViolations, nowIso(), clientIp]);
      }
    } catch (_) {}
    return c.json({ error: 'Access temporarily blocked due to repeated requests. Please try again later.' }, 403);
  }

  const body = await readJson(c);

  // 2. Bot & Honeypot Protection: Reject known bot crawler fields
  if (body.website || body.phone_number || body.username || body.bot_trap || body.address) {
    const tempExpiry = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
    try {
      await run(c.env, 'INSERT OR REPLACE INTO blocked_ips (ip, block_type, reason, violation_count, expires_at, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [clientIp, 'temporary', 'Honeypot triggered (bot activity)', 1, tempExpiry, nowIso(), nowIso()]);
      await run(c.env, 'INSERT INTO ip_security_logs (id, ip, email, user_agent, country, action, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [randomId(), clientIp, (body.email || 'bot').toString().slice(0, 100), userAgent.slice(0, 150), country, 'forgot-password-bot', 'blocked_honeypot', nowIso()]);
    } catch (_) {}
    return c.json({ error: 'Access blocked due to detected automated activity.' }, 403);
  }

  const email = (body.email || '').toString().trim().toLowerCase();
  if (!email) return c.json({ error: 'Email is required' }, 400);

  // 3. IP Rate Limiting & Escalation
  const oneDayAgo = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
  const fifteenMinAgo = new Date(Date.now() - 15 * 60 * 1000).toISOString();
  try {
    await run(c.env, 'DELETE FROM ip_security_logs WHERE created_at < ?', [oneDayAgo]);
    const ipLogs = await first(c.env, 'SELECT COUNT(*) as cnt FROM ip_security_logs WHERE ip = ? AND created_at >= ?', [clientIp, fifteenMinAgo]);
    const recentIpCount = extractCount(ipLogs);

    if (recentIpCount >= 3) {
      const prevBlock = await first(c.env, 'SELECT violation_count FROM blocked_ips WHERE ip = ?', [clientIp]);
      const prevCount = prevBlock ? (prevBlock.violation_count || 0) : 0;
      if (prevCount >= 2) {
        await run(c.env, 'INSERT OR REPLACE INTO blocked_ips (ip, block_type, reason, violation_count, expires_at, created_at, updated_at) VALUES (?, ?, ?, ?, NULL, ?, ?)',
          [clientIp, 'permanent', 'Persistent rate limit abuse', prevCount + 1, nowIso(), nowIso()]);
        return c.json({ error: 'Access permanently blocked due to persistent excessive requests.' }, 403);
      }
      const tempExpiry = new Date(Date.now() + 60 * 60 * 1000).toISOString(); // 1 hour block
      await run(c.env, 'INSERT OR REPLACE INTO blocked_ips (ip, block_type, reason, violation_count, expires_at, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [clientIp, 'temporary', 'Rate limit exceeded (rapid OTP requests)', prevCount + 1, tempExpiry, nowIso(), nowIso()]);
      return c.json({ error: 'Suspicious activity detected. Your IP has been temporarily blocked for 1 hour.' }, 429);
    }

    // Log the request attempt
    await run(c.env, 'INSERT INTO ip_security_logs (id, ip, email, user_agent, country, action, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [randomId(), clientIp, email, userAgent.slice(0, 150), country, 'forgot-password-request', 'allowed', nowIso()]);
  } catch (_) {}

  // 4. Verify user exists (Do not reveal existence to requester)
  const user = await first(c.env, 'SELECT * FROM users WHERE lower(email) = lower(?)', [email]);
  if (!user) return c.json({ success: true, message: 'If the email exists, an OTP has been sent.' });

  // 5. Email Rate Limits & Cooldown
  try {
    await run(c.env, 'DELETE FROM otp_rate_limits WHERE requested_at < ?', [oneDayAgo]);

    // Check Daily Limit per email (Max 2 per 24 hours)
    const countRow = await first(c.env, 'SELECT COUNT(*) as cnt FROM otp_rate_limits WHERE email = ?', [email]);
    const dailyCount = extractCount(countRow);
    if (dailyCount >= 2) {
      return c.json({ error: 'You have reached the maximum number of password reset requests (2) for today. Please try again tomorrow.' }, 429);
    }

    // Check Email Cooldown (15 minutes between requests)
    const lastRequest = await first(c.env, 'SELECT requested_at FROM otp_rate_limits WHERE email = ? ORDER BY requested_at DESC LIMIT 1', [email]);
    if (lastRequest && lastRequest.requested_at) {
      const elapsed = Date.now() - new Date(lastRequest.requested_at).getTime();
      const cooldownMs = 15 * 60 * 1000;
      if (elapsed < cooldownMs) {
        const waitMinutes = Math.ceil((cooldownMs - elapsed) / 60000);
        return c.json({ error: 'Please wait ' + waitMinutes + ' minute(s) before requesting another OTP.' }, 429);
      }
    }
  } catch (_) {}

  // 6. Generate OTP and store in DB
  if (!isEmailConfigured(c.env)) {
    return c.json({ error: 'Password reset email is not available right now. Please contact support.' }, 503);
  }
  const otp = String(Math.floor(100000 + Math.random() * 900000));
  const expiresAt = new Date(Date.now() + 10 * 60 * 1000).toISOString();
  await run(c.env, 'DELETE FROM password_reset_otps WHERE email = ?', [email]);
  await run(c.env, 'INSERT INTO password_reset_otps (email, otp, expires_at, created_at) VALUES (?, ?, ?, ?)', [email, otp, expiresAt, nowIso()]);
  await run(c.env, 'INSERT INTO otp_rate_limits (email, requested_at) VALUES (?, ?)', [email, nowIso()]);

  const requestTime = new Date().toLocaleString('en-IN', { timeZone: 'Asia/Kolkata', dateStyle: 'medium', timeStyle: 'medium' });

  // 7. Send Security-Enriched Email
  try {
    await sendEmail(c.env, {
      to: email,
      from: 'noreply@dhankund.com',
      subject: 'Dhankund - Password Reset OTP & Security Alert',
      html: '<div style="font-family:Arial,sans-serif;max-width:520px;margin:0 auto;padding:24px;border:1px solid #e2e8f0;border-radius:16px;background-color:#ffffff">' +
        '<div style="text-align:center;margin-bottom:20px">' +
        '<h2 style="color:#093a7a;margin:0 0 6px 0">Dhankund Global</h2>' +
        '<p style="color:#64748b;font-size:14px;margin:0">Password Reset Verification</p>' +
        '</div>' +
        '<p style="color:#334155;font-size:15px">Your One-Time Password (OTP) for password reset is:</p>' +
        '<div style="font-size:32px;font-weight:bold;letter-spacing:8px;color:#093a7a;text-align:center;padding:18px;background:#f8fafc;border:2px dashed #cbd5e1;border-radius:12px;margin:20px 0">' + otp + '</div>' +
        '<p style="color:#64748b;font-size:13px;text-align:center">This OTP expires in <strong>10 minutes</strong>. Do not share this OTP with anyone.</p>' +
        '<hr style="border:none;border-top:1px solid #e2e8f0;margin:24px 0" />' +
        '<div style="background-color:#f1f5f9;padding:16px;border-radius:10px;font-size:13px;color:#334155">' +
        '<div style="font-weight:bold;color:#0f172a;margin-bottom:10px">&#128737;&#65039; Request Security Details (अनुरोध सुरक्षा विवरण):</div>' +
        '<table style="width:100%;font-size:12px;color:#475569;border-collapse:collapse">' +
        '<tr><td style="padding:4px 0;font-weight:600">IP Address:</td><td style="padding:4px 0;color:#093a7a;font-family:monospace">' + escapeHtml(clientIp) + '</td></tr>' +
        '<tr><td style="padding:4px 0;font-weight:600">Location / Country:</td><td style="padding:4px 0">' + escapeHtml(country) + '</td></tr>' +
        '<tr><td style="padding:4px 0;font-weight:600">Timestamp:</td><td style="padding:4px 0">' + escapeHtml(requestTime) + ' (IST)</td></tr>' +
        '<tr><td style="padding:4px 0;font-weight:600">Device / Browser:</td><td style="padding:4px 0">' + escapeHtml(userAgent.slice(0, 75)) + '</td></tr>' +
        '</table>' +
        '</div>' +
        '<div style="margin-top:20px;padding:12px;background-color:#fef2f2;border-left:4px solid #ef4444;border-radius:4px;font-size:12px;color:#991b1b">' +
        '<strong>Did not request this? (क्या यह अनुरोध आपने नहीं किया?)</strong><br/>' +
        'यदि आपने यह अनुरोध नहीं किया है, तो कृपया इसे अनदेखा करें। आपका खाता पूरी तरह सुरक्षित है। हमारा स्वचालित सुरक्षा तंत्र किसी भी संदिग्ध गतिविधि पर संबंधित आईपी पते को तुरंत ब्लॉक कर देता है।' +
        '</div>' +
        '<p style="margin-top:24px;font-size:11px;color:#94a3b8;text-align:center">Dhankund Global Private Limited &bull; Indore, MP, India &bull; info@dhankund.com</p>' +
        '</div>',
      text: 'Dhankund Password Reset OTP: ' + otp + '\n\nValid for 10 minutes.\n\nSecurity Details:\n- IP Address: ' + clientIp + '\n- Location: ' + country + '\n- Time: ' + requestTime + ' IST\n- Device: ' + userAgent.slice(0, 75) + '\n\nIf you did not request this, please ignore this email. Repeated abuse is automatically blocked.'
    });
  } catch (e) {
    console.error('Email send error:', e && e.message);
    await run(c.env, 'DELETE FROM password_reset_otps WHERE email = ?', [email]).catch(function () {});
    return c.json({ error: 'We could not send the OTP email right now. Please try again later.' }, 502);
  }
  return c.json({ success: true, message: 'If the email exists, an OTP has been sent.' });
});

app.post('/api/v1/auth/verify-otp', async function (c) {
  const ipCheck = await checkClientIpBlocked(c);
  if (ipCheck.blocked) {
    return c.json({ error: ipCheck.permanent ? 'Access permanently blocked.' : 'Access temporarily blocked.' }, 403);
  }
  const body = await readJson(c);
  const email = (body.email || '').toString().trim().toLowerCase();
  const otp = (body.otp || '').toString().trim();
  if (!email || !otp) return c.json({ error: 'Email and OTP are required' }, 400);
  const record = await first(c.env, 'SELECT * FROM password_reset_otps WHERE email = ? AND otp = ?', [email, otp]);
  if (!record) return c.json({ error: 'Invalid OTP' }, 400);
  if (new Date(record.expires_at).getTime() < Date.now()) {
    await run(c.env, 'DELETE FROM password_reset_otps WHERE email = ?', [email]);
    return c.json({ error: 'OTP expired. Please request a new one.' }, 400);
  }
  // Generate reset token (JWT, 15 min expiry)
  const resetToken = await signSession({ email: email, purpose: 'password_reset', exp: Math.floor(Date.now() / 1000) + 900 }, c.env.SESSION_SECRET || '');
  await run(c.env, 'DELETE FROM password_reset_otps WHERE email = ?', [email]);
  return c.json({ success: true, reset_token: resetToken });
});

app.post('/api/v1/auth/reset-password', async function (c) {
  const body = await readJson(c);
  const resetToken = (body.reset_token || '').toString();
  const newPassword = (body.new_password || '').toString();
  if (!resetToken || !newPassword) return c.json({ error: 'Reset token and new password are required' }, 400);
  if (newPassword.length < 6) return c.json({ error: 'Password must be at least 6 characters' }, 400);
  const payload = await verifySession(resetToken, c.env.SESSION_SECRET || '');
  if (!payload || payload.purpose !== 'password_reset') return c.json({ error: 'Invalid or expired reset token' }, 400);
  const email = payload.email;
  const user = await first(c.env, 'SELECT * FROM users WHERE lower(email) = lower(?)', [email]);
  if (!user) return c.json({ error: 'User not found' }, 404);
  const hash = await hashPassword(newPassword);
  await updateRow(c.env, 'users', 'id', user.id, { password_hash: hash, updated_at: nowIso() });
  await markPasswordSetByUser(c.env, user.id);
  // Also clear Firebase password hash since user has a new D1 password now
  if (user.data) { const userData = safeJson(user.data, {}); if (userData.firebasePasswordHash) { delete userData.firebasePasswordHash; delete userData.firebaseSalt; await run(c.env, 'UPDATE users SET data = ? WHERE id = ?', [JSON.stringify(userData), user.id]); } }
  return c.json({ success: true, message: 'Password reset successfully. You can now login with your new password.' });
});
app.post('/api/v1/auth/verify-password', auth, async function (c) { const body = await readJson(c); const me = c.get('user'); const user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [me.sub]); if (!user || !user.password_hash) return c.json({ error: 'Not found' }, 404); const ok = await verifyPassword((body.password || '').toString(), user.password_hash); if (!ok) return c.json({ error: 'Incorrect password' }, 401); return c.json({ success: true }); });

app.get('/api/v1/me/profile', auth, async function (c) {
  await ensureUserSchema(c.env);
  const me = c.get('user'); const user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [me.sub]);
  if (!user) return c.json({ error: 'Not found' }, 404);
  const profile = rowToUser(user);
  if (!profile.profileCompleted) {
    const reg = await first(c.env, 'SELECT id, data FROM registrations WHERE uid = ? ORDER BY created_at DESC LIMIT 1', [me.sub]);
    if (reg && !safeJson(reg.data, {}).signupOnly) profile.profileCompleted = true;
  }
  if (!user.custom_id && profile.customId) {
    await updateRow(c.env, 'users', 'id', me.sub, { custom_id: profile.customId });
  }
  return c.json(profile);
});

app.put('/api/v1/me/profile', auth, async function (c) {
  await ensureUserSchema(c.env);
  const me = c.get('user');
  const b = await readJson(c);
  const merged = await mergeUserData(c.env, me.sub, b);
  await syncProfilePatchToRegistration(c.env, me.sub, b, { first, updateRow, safeJson, nowIso });
  return c.json({ success: true, data: merged });
});

// The app lock PIN lives in D1, hashed with the same PBKDF2 as passwords, so it
// survives a reinstall or a new phone and is never stored in plain text on the device.
const MPIN_PATTERN = /^[0-9]{4,6}$/;

app.post('/api/v1/me/mpin', auth, async function (c) {
  await ensureUserSchema(c.env);
  const me = c.get('user');
  const body = await readJson(c);
  const mpin = (body.mpin || '').toString().trim();
  if (!MPIN_PATTERN.test(mpin)) return c.json({ error: 'MPIN must be 4 to 6 digits' }, 400);
  await updateRow(c.env, 'users', 'id', me.sub, { mpin_hash: await hashPassword(mpin), updated_at: nowIso() });
  return c.json({ success: true, mpinSet: true });
});

app.post('/api/v1/me/mpin/verify', auth, async function (c) {
  const me = c.get('user');
  const body = await readJson(c);
  const mpin = (body.mpin || '').toString().trim();
  if (!mpin) return c.json({ error: 'MPIN is required' }, 400);
  const row = await first(c.env, 'SELECT mpin_hash FROM users WHERE id = ?', [me.sub]);
  if (!row || !row.mpin_hash) return c.json({ error: 'No MPIN is set for this account' }, 404);
  const valid = await verifyPassword(mpin, row.mpin_hash);
  if (!valid) {
    await recordAuthFailure(c, me.email, 'mpin');
    return c.json({ valid: false, error: 'Incorrect MPIN' }, 401);
  }
  return c.json({ valid: true });
});

app.delete('/api/v1/me/mpin', auth, async function (c) {
  const me = c.get('user');
  await updateRow(c.env, 'users', 'id', me.sub, { mpin_hash: null, updated_at: nowIso() });
  return c.json({ success: true, mpinSet: false });
});

app.post('/api/v1/me/kyc', auth, async function (c) {
  const me = c.get('user'); const b = await readJson(c);
  const kycPanVal = (b.pan || '').toString().toUpperCase(); const kycAadhaarVal = (b.aadhaar || '').toString(); const kycDocUrlVal = (b.docUrl || '').toString();
  // Submitting PAN/Aadhaar only stores the details: nothing is checked against
  // UIDAI or a bureau, so the submission must not mark KYC as completed. An
  // admin verifies the document in the CRM (PATCH /api/v1/users/:uid/kyc).
  // If a verified user changes any of the submitted details, the old approval
  // no longer covers the new identity and has to be re-earned.
  const current = await first(c.env, 'SELECT kyc_completed, kyc_pan, kyc_aadhaar, kyc_doc_url FROM users WHERE id = ?', [me.sub]);
  const identityChanged = !!current && (
    (current.kyc_pan || '') !== kycPanVal ||
    (current.kyc_aadhaar || '') !== kycAadhaarVal ||
    (current.kyc_doc_url || '') !== kycDocUrlVal
  );
  const verificationReset = !!(current && current.kyc_completed && identityChanged);
  const merged = { kycPan: kycPanVal, kycAadhaar: kycAadhaarVal, kycDocUrl: kycDocUrlVal, kycStatus: 'pending', kycSendBackReason: null };
  if (verificationReset) merged.kycCompleted = false;
  await mergeUserData(c.env, me.sub, merged);
  const rowPatch = { kyc_pan: kycPanVal, kyc_aadhaar: kycAadhaarVal, kyc_doc_url: kycDocUrlVal, updated_at: nowIso() };
  if (verificationReset) rowPatch.kyc_completed = 0;
  await updateRow(c.env, 'users', 'id', me.sub, rowPatch);
  if (c.executionCtx && c.executionCtx.waitUntil) {
    c.executionCtx.waitUntil(notifyAdmins(
      c.env,
      verificationReset ? 'KYC Details Changed' : 'KYC Submitted',
      verificationReset
        ? 'A verified user changed their KYC details, so verification was reset for review.'
        : 'A user has submitted their KYC details for review.'
    ));
  }
  return c.json({ success: true, pendingReview: true, verificationReset: verificationReset });
});

app.post('/api/v1/me/bank', auth, async function (c) {
  const me = c.get('user'); const b = await readJson(c);
  const bankNameVal = (b.bankName || '').toString().trim();
  const holderVal = (b.holderName || '').toString().trim();
  const acctVal = (b.accountNumber || '').toString().trim();
  const ifscVal = (b.ifsc || '').toString().trim().toUpperCase();
  const proofVal = (b.proofUrl || '').toString().trim();
  // Like KYC, bank account submission stores the latest details for admin
  // verification in the CRM (PATCH /api/v1/users/:uid/bank). If a verified
  // user edits any bank field, verification is reset so the new account is reviewed.
  const current = await first(
    c.env,
    'SELECT bank_details_completed, bank_name, bank_account_holder, bank_account_number, bank_ifsc, bank_proof_url FROM users WHERE id = ?',
    [me.sub]
  );
  const bankChanged = !!current && (
    (current.bank_name || '') !== bankNameVal ||
    (current.bank_account_holder || '') !== holderVal ||
    (current.bank_account_number || '') !== acctVal ||
    (current.bank_ifsc || '') !== ifscVal ||
    (current.bank_proof_url || '') !== proofVal
  );
  const verificationReset = !!(current && current.bank_details_completed && bankChanged);
  const merged = {
    bankName: bankNameVal,
    bankAccountHolder: holderVal,
    bankAccountNumber: acctVal,
    bankIfsc: ifscVal,
    bankProofUrl: proofVal,
    bankStatus: 'pending',
    bankSendBackReason: null,
  };
  if (verificationReset || !current || !current.bank_details_completed) {
    merged.bankDetailsCompleted = false;
  }
  await mergeUserData(c.env, me.sub, merged);
  const rowPatch = {
    bank_name: bankNameVal,
    bank_account_holder: holderVal,
    bank_account_number: acctVal,
    bank_ifsc: ifscVal,
    bank_proof_url: proofVal,
    updated_at: nowIso(),
  };
  if (verificationReset || !current || !current.bank_details_completed) {
    rowPatch.bank_details_completed = 0;
  }
  await updateRow(c.env, 'users', 'id', me.sub, rowPatch);
  if (c.executionCtx && c.executionCtx.waitUntil) {
    c.executionCtx.waitUntil(notifyAdmins(
      c.env,
      verificationReset ? 'Bank Details Changed' : 'Bank Details Submitted',
      verificationReset
        ? 'A verified user updated their bank account details, so verification was reset for CRM review.'
        : 'A user has submitted their bank details for review.'
    ));
  }
  return c.json({ success: true, pendingReview: true, verificationReset: verificationReset });
});

app.get('/api/v1/me/loans', auth, async function (c) {
  await ensureLoanSchema(c.env);
  await ensureReferralSchema(c.env);
  const me = c.get('user');
  const rows = await all(c.env, 'SELECT * FROM loan_applications WHERE lower(email) = lower(?) OR referrer_id = ? ORDER BY submitted_at DESC', [(me.email || '').toString().toLowerCase(), me.sub]);
  return c.json(await enrichLoans(c.env, rows));
});
app.get('/api/v1/me/referrals', auth, async function (c) {
  await ensureReferralSchema(c.env);
  const me = c.get('user');
  const rows = await all(c.env, 'SELECT * FROM referrals WHERE referrer_id = ? ORDER BY created_at DESC', [me.sub]);
  const mapped = rows.map(function (r, idx) {
    const o = Object.assign({}, r);
    if (!o.lead_id) {
      o.lead_id = formatLeadId(r.created_at ? new Date(r.created_at) : new Date(), rows.length - idx);
    }
    return o;
  });
  return c.json(boolify(mapped, ['consent_given']));
});

app.post('/api/v1/registrations', auth, async function (c) {
  await ensureUserSchema(c.env);
  const me = c.get('user'); const b = await readJson(c); const role = roleKey(b.role || 'customer'); const now = nowIso();
  const details = b.details || {};
  const existingUserForReg = await first(c.env, 'SELECT id_card_url FROM users WHERE id = ?', [me.sub]);
  const effectiveIdCardUrl = String(details.idCardUrl || details.id_card_url || (existingUserForReg && existingUserForReg.id_card_url) || '').trim();
  if (role === 'banker' && !effectiveIdCardUrl) {
    return c.json({ error: 'Banker Identity Card upload is required for Banker registration.' }, 400);
  }
  const data = Object.assign({}, details, { uid: me.sub, email: me.email, role: role, timestamp: now, signupOnly: false }); delete data.id; delete data.status;
  const regCols = { uid: me.sub, role: role, status: 'pending', data: JSON.stringify(data),
    name: details.name || null, mobile: details.mobile || null, email: details.email || me.email || null,
    gender: details.gender || null, company: details.company || null, address: details.address || null,
    current_experience: details.currentExp || details.current_experience || null,
    total_experience: details.totalExp || details.total_experience || null,
    segment: details.segment || null, profession: details.profession || null, about: details.about || null,
    partner_name: details.partnerName || details.partner_name || null, partner_mobile: details.partnerMobile || details.partner_mobile || null,
    gumasta_url: details.gumastaUrl || details.gumasta_url || null,
    id_card_url: details.idCardUrl || details.id_card_url || null,
    manager_name: details.managerName || details.manager_name || null, manager_mobile: details.managerMobile || details.manager_mobile || null,
    area_manager_name: details.areaManagerName || details.area_manager_name || null, area_manager_mobile: details.areaManagerMobile || details.area_manager_mobile || null,
    nominee_name: details.nomineeName || details.nominee_name || null, office_address: details.officeAddress || details.office_address || null };
  warnDroppedFields('registration', b, regCols);
  const existingReg = await first(c.env, 'SELECT id, status FROM registrations WHERE uid = ? ORDER BY created_at DESC LIMIT 1', [me.sub]);
  let id;
  if (existingReg) {
    id = existingReg.id;
    const preservedStatus = (existingReg.status && String(existingReg.status).toLowerCase() === 'approved') ? 'approved' : 'pending';
    await updateRow(c.env, 'registrations', 'id', id, Object.assign({}, regCols, { status: preservedStatus }));
  } else {
    id = randomId();
    await insertRow(c.env, 'registrations', Object.assign({ id: id, created_at: now }, regCols));
  }
  await upsertUserFromRegistration(c.env, me.sub, role, Object.assign({}, b.details || {}, { email: me.email }));
  if (c.executionCtx && c.executionCtx.waitUntil) c.executionCtx.waitUntil(notifyAdmins(c.env, 'New Registration', `${details.name || me.name || 'A user'} has submitted a new ${role} registration.`));
  return c.json({ success: true, id: id });
});

app.post('/api/v1/loans', auth, async function (c) {
  await ensureLoanSchema(c.env);
  await ensureReferralSchema(c.env);
  const me = c.get('user');
  const b = await readJson(c);
  const id = randomId();
  const cols = loanColumns(b);
  if (!cols.email) cols.email = me.email;
  if (!cols.lead_id) {
    cols.lead_id = await generateUniqueLeadId(c.env);
  }
  const effectiveReferrerId = (isAdminRole(me.role) && cols.referrer_id) ? cols.referrer_id : me.sub;
  cols.referrer_id = effectiveReferrerId;
  if (!cols.referrer_name) {
    const usersRows = await all(c.env, 'SELECT id, name, role, email FROM users WHERE id = ?', [effectiveReferrerId]);
    const usersById = new Map();
    for (const u of usersRows) usersById.set(u.id, u);
    cols.referrer_name = resolveReferrerName(effectiveReferrerId, usersById, me.name || me.email);
  }
  await insertRow(c.env, 'loan_applications', Object.assign({ id: id, submitted_at: nowIso(), updated_at: nowIso() }, cols));
  if (c.executionCtx && c.executionCtx.waitUntil) c.executionCtx.waitUntil(notifyAdmins(c.env, 'New Loan Application', `${me.name || 'A user'} has submitted a new ${b.loan_type || 'loan'} application. Lead ID: ${cols.lead_id}`));
  return c.json({ success: true, id: id, lead_id: cols.lead_id });
});
app.post('/api/v1/referrals', auth, async function (c) {
  await ensureReferralSchema(c.env);
  await ensureLoanSchema(c.env);
  const me = c.get('user');
  const b = await readJson(c);
  const id = randomId();
  const leadId = (b.lead_id && String(b.lead_id).trim()) ? String(b.lead_id).trim() : await generateUniqueLeadId(c.env);
  const referrerId = (isAdminRole(me.role) && b.referrer_id && String(b.referrer_id).trim()) ? String(b.referrer_id).trim() : me.sub;

  await insertRow(c.env, 'referrals', {
    id: id,
    lead_id: leadId,
    referrer_id: referrerId,
    friend_name: b.friend_name || null,
    friend_mobile: b.friend_mobile || null,
    friend_email: b.friend_email || null,
    relationship: b.relationship || null,
    loan_type: b.loan_type || null,
    estimated_amount: b.estimated_amount || null,
    document_url: b.document_url || b.documents || null,
    consent_given: b.consent_given ? 1 : 0,
    status: b.status || 'Invited',
    created_at: nowIso()
  });
  if (c.executionCtx && c.executionCtx.waitUntil) {
    c.executionCtx.waitUntil(notifyAdmins(c.env, 'New Referral', `${me.name || 'A user'} has referred ${b.friend_name || 'a friend'}. Lead ID: ${leadId}`));
  }
  return c.json({ success: true, id: id, lead_id: leadId });
});

app.get('/api/v1/statuses', auth, async function (c) {
  const cutoff = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
  try { await run(c.env, 'DELETE FROM statuses WHERE timestamp < ?', [cutoff]); } catch (_) {}
  const [rows, pidIdx] = await Promise.all([
    all(c.env, 'SELECT * FROM statuses WHERE timestamp >= ? ORDER BY timestamp DESC', [cutoff]),
    buildUserPartnerIdIndex(c.env),
  ]);
  return c.json((rows || []).map(function (r) {
    const pid = lookupPartnerId(pidIdx, { uid: r.uid, mobile: r.mobile });
    return Object.assign({}, r, { partnerId: pid, customId: pid });
  }));
});
app.post('/api/v1/statuses', auth, async function (c) {
  const me = c.get('user'); const b = await readJson(c); const user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [me.sub]); const data = user ? safeJson(user.data, {}) : {}; const id = randomId();
  await insertRow(c.env, 'statuses', { id: id, uid: me.sub, name: data.name || me.name || 'User', role: (user && user.role) || 'User', company: data.company || '', mobile: data.mobile || (user && user.mobile) || '', text: (b.text || '').toString(), gradientIndex: (b.gradientIndex != null) ? b.gradientIndex : 0, mediaUrl: b.mediaUrl || null, mediaType: b.mediaType || 'text', profilePictureUrl: data.profilePictureUrl || null, timestamp: nowIso() });
  return c.json({ success: true, id: id });
});
app.delete('/api/v1/statuses/:id', auth, async function (c) {
  const me = c.get('user'); const id = c.req.param('id');
  if (isAdminRole(me.role)) {
    await run(c.env, 'DELETE FROM statuses WHERE id = ?', [id]);
  } else {
    await run(c.env, 'DELETE FROM statuses WHERE id = ? AND uid = ?', [id, me.sub]);
  }
  return c.json({ success: true });
});

app.get('/api/v1/news-feed', auth, async function (c) {
  await ensureNewsFeedSchema(c.env);
  const [rows, pidIdx] = await Promise.all([
    all(c.env, 'SELECT * FROM news_feed ORDER BY timestamp DESC'),
    buildUserPartnerIdIndex(c.env),
  ]);
  const withLikes = parseJsonList(rows, 'likes');
  const parsed = parseJsonList(withLikes, 'comments');
  return c.json(parsed.map(function (r) {
    const pid = lookupPartnerId(pidIdx, { uid: r.uid, mobile: r.mobile });
    return Object.assign({}, r, { partnerId: pid, customId: pid });
  }));
});
app.post('/api/v1/news-feed', auth, async function (c) {
  await ensureNewsFeedSchema(c.env);
  const me = c.get('user'); const b = await readJson(c); const user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [me.sub]); const data = user ? safeJson(user.data, {}) : {}; const id = randomId();
  await insertRow(c.env, 'news_feed', { id: id, uid: me.sub, name: data.name || me.name || (user && user.name) || 'User', role: (user && user.role) || 'User', company: data.company || 'Independent', profilePictureUrl: data.profilePictureUrl || (user && user.profile_picture_url) || null, mobile: data.mobile || (user && user.mobile) || '', content: (b.content || '').toString(), imageUrl: b.imageUrl || null, likes: '[]', comments: '[]', timestamp: nowIso() });
  return c.json({ success: true, id: id });
});
app.delete('/api/v1/news-feed/:id', auth, async function (c) { const me = c.get('user'); const id = c.req.param('id'); if (isAdminRole(me.role)) { await run(c.env, 'DELETE FROM news_feed WHERE id = ?', [id]); } else { await run(c.env, 'DELETE FROM news_feed WHERE id = ? AND uid = ?', [id, me.sub]); } return c.json({ success: true }); });
app.patch('/api/v1/news-feed/:id/like', auth, async function (c) { const me = c.get('user'); const id = c.req.param('id'); const row = await first(c.env, 'SELECT likes FROM news_feed WHERE id = ?', [id]); if (!row) return c.json({ error: 'Not found' }, 404); let likes = safeJson(row.likes, []); const uid = me.sub; const idx = likes.indexOf(uid); if (idx >= 0) likes.splice(idx, 1); else likes.push(uid); await updateRow(c.env, 'news_feed', 'id', id, { likes: JSON.stringify(likes) }); return c.json({ success: true, likes: likes }); });
app.post('/api/v1/news-feed/:id/comments', auth, async function (c) {
  await ensureNewsFeedSchema(c.env);
  const me = c.get('user');
  const id = c.req.param('id');
  const b = await readJson(c);
  if (!b.text || !b.text.toString().trim()) return c.json({ error: 'Comment text is required' }, 400);
  const row = await first(c.env, 'SELECT comments FROM news_feed WHERE id = ?', [id]);
  if (!row) return c.json({ error: 'Post not found' }, 404);
  const user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [me.sub]);
  const data = user ? safeJson(user.data, {}) : {};
  let comments = safeJson(row.comments, []);
  const newComment = {
    id: randomId(),
    uid: me.sub,
    name: data.name || me.name || (user && user.name) || 'User',
    role: (user && user.role) || 'User',
    profilePictureUrl: data.profilePictureUrl || (user && user.profile_picture_url) || null,
    text: b.text.toString().trim(),
    timestamp: nowIso(),
  };
  comments.push(newComment);
  await updateRow(c.env, 'news_feed', 'id', id, { comments: JSON.stringify(comments) });
  return c.json({ success: true, comment: newComment, comments: comments });
});

// ---------- Banker Shared Customer Files ----------
app.get('/api/v1/banker/shared-files', auth, async function (c) {
  await ensureBankerSharedFilesSchema(c.env);
  const me = c.get('user');
  const rows = await all(c.env, 'SELECT * FROM banker_shared_files WHERE banker_id = ? ORDER BY created_at DESC', [me.sub]);
  return c.json(rows || []);
});

app.patch('/api/v1/banker/shared-files/:id/status', auth, async function (c) {
  await ensureBankerSharedFilesSchema(c.env);
  const me = c.get('user');
  const id = c.req.param('id');
  const b = await readJson(c);
  const existing = await first(c.env, 'SELECT * FROM banker_shared_files WHERE id = ?', [id]);
  if (!existing) return c.json({ error: 'Record not found' }, 404);
  if (existing.banker_id !== me.sub && !isAdminRole(me.role)) {
    return c.json({ error: 'Forbidden' }, 403);
  }
  const updates = { updated_at: nowIso() };
  if (b.status) updates.status = b.status;
  if (b.banker_remarks != null) updates.banker_remarks = b.banker_remarks;
  await updateRow(c.env, 'banker_shared_files', 'id', id, updates);
  return c.json({ success: true, updated: updates });
});

// A forwarded lead's document usually lives in a private R2 prefix. The banker
// is not the object owner, so a plain /api/v1/download/<key> link would 401.
// Sign it at share time (30 days), and drop it when the sharer cannot read it.
async function shareableDocumentUrl(env, me, rawUrl) {
  const raw = (rawUrl || '').toString().trim();
  if (!raw) return null;
  const marker = '/api/v1/download/';
  if (/^https?:\/\//i.test(raw) && !raw.includes(marker)) return raw;
  const index = raw.indexOf(marker);
  let key = index >= 0 ? raw.slice(index + marker.length) : raw;
  key = key.split('?')[0].split('#')[0];
  try { key = decodeURIComponent(key); } catch (_) {}
  key = normalizeFileKey(key);
  if (!key || !isSafeFileKey(key)) return null;
  if (isPublicDownloadKey(key)) return '/api/v1/download/' + encodeURIComponent(key);
  const head = await env.R2_BUCKET.head(key);
  if (!head) return null;
  const owner = head.customMetadata && head.customMetadata.owner;
  if (!isAdminRole(me.role) && String(owner || '') !== String(me.sub)) return null;
  const signed = await signFileKey(key, env.SESSION_SECRET || '', 30 * 24 * 60 * 60);
  return '/api/v1/download/' + encodeURIComponent(key) + '?exp=' + signed.exp + '&sig=' + signed.sig;
}

app.post('/api/v1/crm/share-file-banker', auth, async function (c) {
  await ensureBankerSharedFilesSchema(c.env);
  const me = c.get('user');
  const b = await readJson(c);
  if (!b.banker_id || !b.lead_id || !b.customer_name) {
    return c.json({ error: 'banker_id, lead_id, customer_name are required' }, 400);
  }
  const documentUrl = await shareableDocumentUrl(c.env, me, b.document_url);
  const id = randomId();
  const row = {
    id: id,
    banker_id: b.banker_id,
    banker_name: b.banker_name || null,
    banker_email: b.banker_email || null,
    banker_mobile: b.banker_mobile || null,
    bank_name: b.bank_name || null,
    lead_id: b.lead_id,
    customer_name: b.customer_name,
    customer_mobile: b.customer_mobile || '',
    customer_email: b.customer_email || null,
    loan_type: b.loan_type || 'Personal Loan',
    loan_amount: Number(b.loan_amount) || 0,
    cibil_score: (b.cibil_score != null) ? Number(b.cibil_score) : null,
    monthly_income: (b.monthly_income != null) ? Number(b.monthly_income) : null,
    employment_type: b.employment_type || null,
    city: b.city || null,
    document_url: documentUrl,
    matched_policy_id: b.matched_policy_id || null,
    policy_notes: b.policy_notes || null,
    status: b.status || 'New',
    banker_remarks: b.banker_remarks || null,
    shared_by_uid: me.sub,
    shared_by_name: me.name || 'Dhankund Admin',
    created_at: nowIso(),
    updated_at: nowIso(),
  };
  await insertRow(c.env, 'banker_shared_files', row);
  try {
    const bankerUser = await first(c.env, 'SELECT fcm_token FROM users WHERE id = ?', [b.banker_id]);
    if (bankerUser && bankerUser.fcm_token) {
      await sendFcmNotification(c.env, bankerUser.fcm_token, {
        title: 'New Customer Lead For You!',
        body: `Lead ${b.lead_id} (${b.customer_name} - ₹${b.loan_amount || ''}) forwarded to your bank policy.`,
        data: { type: 'banker_shared_file', file_id: id, lead_id: b.lead_id },
      });
    }
  } catch (err) {
    console.error('FCM notify banker error:', err);
  }
  return c.json({ success: true, id: id });
});

app.get('/api/v1/crm/banker-shared-files', auth, async function (c) {
  await ensureBankerSharedFilesSchema(c.env);
  const [rows, pidIdx] = await Promise.all([
    all(c.env, 'SELECT * FROM banker_shared_files ORDER BY created_at DESC'),
    buildUserPartnerIdIndex(c.env),
  ]);
  return c.json((rows || []).map(function (r) {
    const bankerPid = lookupPartnerId(pidIdx, { uid: r.banker_id, email: r.banker_email, mobile: r.banker_mobile });
    const customerPid = lookupPartnerId(pidIdx, { email: r.customer_email, mobile: r.customer_mobile });
    return Object.assign({}, r, {
      banker_partner_id: bankerPid,
      customer_partner_id: customerPid,
    });
  }));
});

function parsePolicyRupeeAmount(raw) {
  if (raw == null) return null;
  if (typeof raw === 'number' && Number.isFinite(raw)) return raw;
  const text = String(raw).trim().toLowerCase().replace(/,/g, '');
  if (!text) return null;
  const m = text.match(/(\d+(?:\.\d+)?)\s*(cr|crore|crores|l|lac|lacs|lakh|lakhs|k|thousand)?/);
  if (!m) return null;
  const val = parseFloat(m[1]);
  if (!Number.isFinite(val)) return null;
  const unit = m[2] || '';
  if (unit === 'cr' || unit === 'crore' || unit === 'crores') return val * 10000000;
  if (unit === 'l' || unit === 'lac' || unit === 'lacs' || unit === 'lakh' || unit === 'lakhs') return val * 100000;
  if (unit === 'k' || unit === 'thousand') return val * 1000;
  return val;
}

app.get('/api/v1/crm/bankers-matching-policy', auth, async function (c) {
  await ensureBankPolicySchema(c.env);
  const loanType = (c.req.query('loan_type') || '').trim().toLowerCase();
  const loanAmount = Number(c.req.query('loan_amount')) || 0;
  const cibil = Number(c.req.query('cibil_score')) || 0;

  const bankers = await all(
    c.env,
    "SELECT id, name, mobile, email, company, bank_name, role, custom_id, data FROM users WHERE lower(trim(coalesce(role, ''))) = 'banker' ORDER BY coalesce(updated_at, created_at) DESC"
  );
  const policies = await all(
    c.env,
    "SELECT * FROM bank_policies WHERE status = 'approved' OR status = 'active' OR status IS NULL"
  );

  const results = (bankers || []).map(function (b) {
    const bData = safeJson(b.data, {});
    const bankerBank = (b.bank_name || bData.bank_name || b.company || bData.company || '').toString().trim().toLowerCase();
    const bankerMobileDigits = (b.mobile || bData.mobile || '').toString().replace(/\D/g, '').slice(-10);

    const matchedPolicies = (policies || []).filter(function (p) {
      const pBank = (p.bank_name || '').toString().trim().toLowerCase();
      const pTypes = (p.loan_type || '')
        .toString()
        .split(',')
        .map(function (t) { return t.trim().toLowerCase(); })
        .filter(Boolean);
      const pMinAmount = parsePolicyRupeeAmount(p.min_ticket_size) || 0;
      const pMaxAmount = parsePolicyRupeeAmount(p.max_ticket_size || p.max_loan_amount) || 9999999999;
      const pMinCibil = Number(p.min_cibil) || 0;
      const pMobileDigits = (p.banker_mobile || p.uploaded_by_mobile || '').toString().replace(/\D/g, '').slice(-10);

      const ownerMatch = (p.uploaded_by_uid && String(p.uploaded_by_uid) === String(b.id)) ||
        (bankerMobileDigits.length === 10 && pMobileDigits === bankerMobileDigits);
      const bankMatch = ownerMatch || (!!bankerBank && !!pBank && (pBank.includes(bankerBank) || bankerBank.includes(pBank)));
      const typeMatch = !loanType || pTypes.length === 0 || pTypes.some(function (t) {
        return t === loanType || t.includes(loanType) || loanType.includes(t);
      });
      const amountMatch = !loanAmount || (loanAmount >= pMinAmount && loanAmount <= pMaxAmount);
      const cibilMatch = !cibil || cibil >= pMinCibil;

      return bankMatch && (typeMatch || !loanType) && amountMatch && cibilMatch;
    });

    return {
      banker_id: b.id,
      partner_id: resolveUserPartnerId(b),
      custom_id: resolveUserPartnerId(b),
      banker_name: b.name || bData.name || 'Banker',
      banker_mobile: b.mobile || bData.mobile || '',
      banker_email: b.email || '',
      bank_name: b.bank_name || bData.bank_name || b.company || bData.company || 'Bank Partner',
      matching_policies: matchedPolicies.map(function (mp) {
        return {
          id: mp.id,
          bank_name: mp.bank_name,
          loan_type: mp.loan_type,
          min_ticket_size: mp.min_ticket_size,
          max_ticket_size: mp.max_ticket_size || mp.max_loan_amount,
          max_loan_amount: mp.max_loan_amount || mp.max_ticket_size,
          min_cibil: mp.min_cibil,
          roi: mp.roi || mp.interest_rate,
        };
      }),
      is_policy_matched: matchedPolicies.length > 0,
    };
  });

  results.sort(function (a, b) {
    if (a.is_policy_matched !== b.is_policy_matched) return a.is_policy_matched ? -1 : 1;
    if (b.matching_policies.length !== a.matching_policies.length) {
      return b.matching_policies.length - a.matching_policies.length;
    }
    return String(a.bank_name || '').localeCompare(String(b.bank_name || ''));
  });

  return c.json(results);
});

app.get('/api/v1/admin-posts', auth, async function (c) { const rows = await all(c.env, 'SELECT * FROM admin_posts ORDER BY timestamp DESC'); return c.json(rows); });
app.post('/api/v1/admin-posts', auth, async function (c) { const me = c.get('user'); const b = await readJson(c); const id = randomId(); await insertRow(c.env, 'admin_posts', { id: id, uid: me.sub, name: isAdminRole(me.role) ? 'Admin' : (me.name || 'User'), title: b.title || null, content: b.content || null, imageUrl: b.imageUrl || null, timestamp: nowIso() }); return c.json({ success: true, id: id }); });
app.delete('/api/v1/admin-posts/:id', auth, async function (c) { const me = c.get('user'); const id = c.req.param('id'); if (isAdminRole(me.role)) { await run(c.env, 'DELETE FROM admin_posts WHERE id = ?', [id]); } else { await run(c.env, 'DELETE FROM admin_posts WHERE id = ? AND uid = ?', [id, me.sub]); } return c.json({ success: true }); });

// ---------- Blog (public) ----------
app.get('/api/v1/blog', async function (c) {
  await ensureBlogSchema(c.env);
  const category = (c.req.query('category') || '').toString().trim();
  const language = (c.req.query('language') || '').toString().trim();
  const q = (c.req.query('q') || '').toString().trim();
  const page = Math.max(1, parseInt(c.req.query('page') || '1', 10) || 1);
  const limit = Math.max(1, Math.min(50, parseInt(c.req.query('limit') || '10', 10) || 10));
  const where = ["status = 'published'"];
  const params = [];
  if (category) { where.push('category_id IN (SELECT id FROM blog_categories WHERE slug = ?)'); params.push(category); }
  if (language) { where.push('language = ?'); params.push(language); }
  if (q) { where.push('(title LIKE ? OR excerpt LIKE ? OR content LIKE ?)'); const like = '%' + q + '%'; params.push(like, like, like); }
  const offset = (page - 1) * limit;
  const countRow = await first(c.env, 'SELECT COUNT(*) AS cnt FROM blog_posts WHERE ' + where.join(' AND '), params);
  const rows = await all(c.env, 'SELECT * FROM blog_posts WHERE ' + where.join(' AND ') + ' ORDER BY published_at DESC LIMIT ? OFFSET ?', params.concat([limit, offset]));
  return c.json({ posts: rows.map(publicBlogPostOut), total: extractCount(countRow), page: page, limit: limit });
});

app.get('/api/v1/blog/:slug', async function (c) {
  await ensureBlogSchema(c.env);
  const row = await first(c.env, "SELECT * FROM blog_posts WHERE slug = ? AND status = 'published'", [c.req.param('slug')]);
  if (!row) return c.json({ error: 'Not found' }, 404);
  if (c.executionCtx && c.executionCtx.waitUntil) {
    c.executionCtx.waitUntil(run(c.env, 'UPDATE blog_posts SET views = views + 1 WHERE id = ?', [row.id]));
  } else {
    await run(c.env, 'UPDATE blog_posts SET views = views + 1 WHERE id = ?', [row.id]);
  }
  return c.json(publicBlogPostOut(row));
});

app.get('/api/v1/blog-categories', async function (c) {
  const rows = await all(c.env, 'SELECT * FROM blog_categories ORDER BY name ASC');
  return c.json(rows);
});

function normalizeMobile(m) {
  const digits = String(m || '').replace(/\D/g, '');
  if (digits.length === 10) return digits;
  if (digits.length === 12 && digits.startsWith('91')) return digits.slice(2);
  if (digits.length === 11 && digits.startsWith('0')) return digits.slice(1);
  return digits;
}
const AUTHORIZED_BLOG_MOBILE = '6268147177';
// Cryptographic PBKDF2 hash of authorized blog admin password (iterations: 100000, SHA-256)
const AUTHORIZED_BLOG_HASH = 'pbkdf2_sha256$100000$cowdOg7K0wvZlHBNBB2ykA==$msou4pPoSa3qlF9oEuP1Q3AEiAWLYKu/x3miH1pHMic=';

// ---------- Blog Admin Login (ID & Password) ----------
app.post('/api/v1/blog-admin/login', async function (c) {
  const ipCheck = await checkClientIpBlocked(c);
  if (ipCheck.blocked) {
    return c.json({ error: 'अत्यधिक प्रयासों के कारण आपका अनुरोध ब्लॉक कर दिया गया है। कृपया बाद में प्रयास करें।' }, 403);
  }

  const body = await readJson(c);
  const rawId = body.id || body.username || body.mobile || '';
  const mobile = normalizeMobile(rawId);
  const password = String(body.password || '').trim();

  if (mobile !== AUTHORIZED_BLOG_MOBILE) {
    return c.json({ error: 'यह यूजर आईडी अधिकृत नहीं है। केवल अधिकृत आईडी (6268147177) ही लॉगिन कर सकती है।' }, 403);
  }

  if (!password) {
    return c.json({ error: 'पासवर्ड दर्ज करना अनिवार्य है।' }, 400);
  }

  let isValid = false;
  const envPassword = (c.env.BLOG_ADMIN_PASSWORD || '').toString().trim();
  if (envPassword && password === envPassword) {
    isValid = true;
  } else {
    isValid = await verifyPassword(password, AUTHORIZED_BLOG_HASH);
  }

  if (!isValid) {
    return c.json({ error: 'अमान्य पासवर्ड (Invalid Password)। कृपया पुनः प्रयास करें।' }, 401);
  }

  // Issue 30-day session JWT token for blog admin
  const token = await signSession({
    sub: 'blog_admin_' + mobile,
    role: 'admin',
    mobile: mobile,
    name: 'Dhankund Blog Admin',
    exp: Math.floor(Date.now() / 1000) + (30 * 24 * 60 * 60)
  }, c.env.SESSION_SECRET || '');

  return c.json({
    success: true,
    token: token,
    user: {
      id: mobile,
      mobile: mobile,
      role: 'admin',
      name: 'Dhankund Blog Admin'
    }
  });
});

// ---------- Blog Admin OTP (Restricted to 6268147177) ----------
app.post('/api/v1/blog-admin/request-otp', async function (c) {

  const ipCheck = await checkClientIpBlocked(c);
  if (ipCheck.blocked) {
    return c.json({ error: 'Access blocked.' }, 403);
  }
  const body = await readJson(c);
  const mobile = normalizeMobile(body.mobile);
  if (mobile !== AUTHORIZED_BLOG_MOBILE) {
    return c.json({ error: 'यह मोबाइल नंबर ब्लॉग एडमिन के लिए अधिकृत नहीं है। केवल अधिकृत नंबर (6268147177) ही लॉगिन कर सकता है।' }, 403);
  }

  const now = nowIso();
  const tenMinutesFromNow = new Date(Date.now() + 10 * 60 * 1000).toISOString();
  await run(c.env, 'DELETE FROM blog_admin_otps WHERE expires_at < ?', [now]);

  const otp = String(Math.floor(100000 + Math.random() * 900000));
  await run(c.env, 'DELETE FROM blog_admin_otps WHERE mobile = ?', [mobile]);
  await run(c.env, 'INSERT INTO blog_admin_otps (mobile, otp, expires_at, created_at) VALUES (?, ?, ?, ?)', [mobile, otp, tenMinutesFromNow, now]);

  if (!isEmailConfigured(c.env)) {
    await run(c.env, 'DELETE FROM blog_admin_otps WHERE mobile = ?', [mobile]);
    return c.json({ error: 'OTP email is not configured on this Worker.' }, 503);
  }

  try {
    await sendEmail(c.env, {
      to: 'info@dhankund.com',
      from: 'noreply@dhankund.com',
      subject: 'Dhankund - Blog Admin Login OTP',
      text: `Your Blog Admin login OTP for mobile ${mobile} is: ${otp}\n\nValid for 10 minutes.`,
      html: `<div style="font-family:sans-serif;padding:20px;border:1px solid #e2e8f0;border-radius:12px;">
        <h2 style="color:#093a7a;">Dhankund Global - Blog Admin OTP</h2>
        <p>The One-Time Password (OTP) for Blog Admin login (${mobile}) is:</p>
        <div style="font-size:28px;font-weight:bold;letter-spacing:6px;color:#093a7a;padding:12px 24px;background:#f8fafc;border:2px dashed #cbd5e1;display:inline-block;border-radius:8px;">${otp}</div>
        <p style="color:#64748b;font-size:13px;margin-top:16px;">Valid for 10 minutes.</p>
      </div>`
    });
  } catch (e) {
    console.error('Email send error for blog otp:', e && e.message);
    await run(c.env, 'DELETE FROM blog_admin_otps WHERE mobile = ?', [mobile]);
    return c.json({ error: 'OTP email could not be sent. Please try again later.' }, 502);
  }

  return c.json({
    success: true,
    message: 'ओटीपी सफलतापूर्वक भेजा गया।',
    otp_sent: true
  });
});

app.post('/api/v1/blog-admin/verify-otp', async function (c) {
  const ipCheck = await checkClientIpBlocked(c);
  if (ipCheck.blocked) {
    return c.json({ error: 'Access blocked.' }, 403);
  }
  const body = await readJson(c);
  const mobile = normalizeMobile(body.mobile);
  const otp = String(body.otp || '').trim();

  if (mobile !== AUTHORIZED_BLOG_MOBILE) {
    return c.json({ error: 'यह मोबाइल नंबर ब्लॉग एडमिन के लिए अधिकृत नहीं है।' }, 403);
  }
  if (!otp) {
    return c.json({ error: 'ओटीपी दर्ज करना अनिवार्य है।' }, 400);
  }

  const record = await first(c.env, 'SELECT * FROM blog_admin_otps WHERE mobile = ? AND otp = ?', [mobile, otp]);
  if (!record) {
    return c.json({ error: 'अमान्य ओटीपी (Invalid OTP)' }, 400);
  }
  if (new Date(record.expires_at).getTime() < Date.now()) {
    await run(c.env, 'DELETE FROM blog_admin_otps WHERE mobile = ?', [mobile]);
    return c.json({ error: 'ओटीपी की समयसीमा समाप्त हो गई है (OTP Expired)' }, 400);
  }

  await run(c.env, 'DELETE FROM blog_admin_otps WHERE mobile = ?', [mobile]);

  const token = await signSession({
    sub: 'blog_admin_' + mobile,
    role: 'admin',
    mobile: mobile,
    name: 'Dhankund Blog Admin',
    exp: Math.floor(Date.now() / 1000) + (7 * 24 * 60 * 60)
  }, c.env.SESSION_SECRET || '');

  return c.json({
    success: true,
    token: token,
    user: {
      mobile: mobile,
      role: 'admin',
      name: 'Dhankund Blog Admin'
    }
  });
});

// ---------- Blog (admin) ----------
app.get('/api/v1/admin/blog', requireAdmin, async function (c) {
  await ensureBlogSchema(c.env);
  const status = (c.req.query('status') || '').toString().trim();
  const where = [];
  const params = [];
  if (status) { where.push('status = ?'); params.push(status); }
  const rows = await all(c.env, 'SELECT * FROM blog_posts' + (where.length ? ' WHERE ' + where.join(' AND ') : '') + ' ORDER BY updated_at DESC', params);
  return c.json(rows.map(blogPostOut));
});

app.post('/api/v1/admin/blog', requireAdmin, async function (c) {
  try {
    await ensureBlogSchema(c.env);
    const b = await readJson(c);
    const title = (b.title || '').toString().trim();
    if (!title) return c.json({ error: 'Title is required' }, 400);
    const slug = await uniqueBlogSlug(c.env, slugify(b.slug || title), '');
    const id = randomId();
    const status = b.status === 'published' ? 'published' : 'draft';
    const now = nowIso();
    await insertRow(c.env, 'blog_posts', {
      id: id, title: title, slug: slug,
      content: (b.content || '').toString(),
      excerpt: (b.excerpt || '').toString() || null,
      cover_image: b.cover_image || null,
      category_id: b.category_id || null,
      category_name: b.category_name || null,
      tags: Array.isArray(b.tags) ? JSON.stringify(b.tags) : (b.tags ? String(b.tags) : '[]'),
      language: b.language === 'en' ? 'en' : 'hi',
      status: status,
      author_name: sanitizeBlogAuthorName(b.author_name),
      seo_title: b.seo_title || null,
      seo_description: b.seo_description || null,
      keywords: b.keywords ? String(b.keywords).trim() : null,
      faqs: Array.isArray(b.faqs) ? JSON.stringify(b.faqs) : (b.faqs ? String(b.faqs) : '[]'),
      published_at: status === 'published' ? now : null,
      updated_at: now,
      views: 0,
      created_at: now,
    });
    return c.json({ success: true, id: id, slug: slug });
  } catch (err) {
    console.error('Create blog post error:', err);
    return c.json({ error: err.message || 'Failed to create blog post' }, 500);
  }
});

app.put('/api/v1/admin/blog/:id', requireAdmin, async function (c) {
  try {
    await ensureBlogSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT * FROM blog_posts WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Not found' }, 404);
    const b = await readJson(c);
    const title = b.title !== undefined && String(b.title).trim() ? String(b.title).trim() : existing.title;
    const slug = b.slug !== undefined && String(b.slug).trim() ? await uniqueBlogSlug(c.env, slugify(b.slug), id) : existing.slug;
    const status = b.status === 'published' || b.publish === true ? 'published' : (b.status === 'draft' ? 'draft' : existing.status);
    const now = nowIso();
    const published_at = status === 'published' && !existing.published_at ? now : existing.published_at;
    await updateRow(c.env, 'blog_posts', 'id', id, {
      title: title, slug: slug,
      content: b.content !== undefined ? (b.content || '').toString() : existing.content,
      excerpt: b.excerpt !== undefined ? (b.excerpt || '').toString() : existing.excerpt,
      cover_image: b.cover_image !== undefined ? b.cover_image : existing.cover_image,
      category_id: b.category_id !== undefined ? b.category_id : existing.category_id,
      category_name: b.category_name !== undefined ? b.category_name : existing.category_name,
      tags: b.tags !== undefined ? (Array.isArray(b.tags) ? JSON.stringify(b.tags) : String(b.tags)) : existing.tags,
      language: b.language !== undefined ? (b.language === 'en' ? 'en' : 'hi') : existing.language,
      status: status,
      author_name: b.author_name !== undefined ? sanitizeBlogAuthorName(b.author_name) : sanitizeBlogAuthorName(existing.author_name),
      seo_title: b.seo_title !== undefined ? b.seo_title : existing.seo_title,
      seo_description: b.seo_description !== undefined ? b.seo_description : existing.seo_description,
      keywords: b.keywords !== undefined ? (b.keywords ? String(b.keywords).trim() : null) : existing.keywords,
      faqs: b.faqs !== undefined ? (Array.isArray(b.faqs) ? JSON.stringify(b.faqs) : String(b.faqs)) : existing.faqs,
      published_at: published_at,
      updated_at: now,
    });
    return c.json({ success: true, id: id, slug: slug, status: status });
  } catch (err) {
    console.error('Update blog post error:', err);
    return c.json({ error: err.message || 'Failed to update blog post' }, 500);
  }
});


app.delete('/api/v1/admin/blog/:id', requireAdmin, async function (c) {
  await run(c.env, 'DELETE FROM blog_posts WHERE id = ?', [c.req.param('id')]);
  return c.json({ success: true });
});

app.get('/api/v1/admin/blog-categories', requireAdmin, async function (c) {
  const rows = await all(c.env, 'SELECT * FROM blog_categories ORDER BY name ASC');
  return c.json(rows);
});

app.post('/api/v1/admin/blog-categories', requireAdmin, async function (c) {
  const b = await readJson(c);
  const name = (b.name || '').toString().trim();
  if (!name) return c.json({ error: 'Category name is required' }, 400);
  const slug = slugify(b.slug || name) || 'category';
  const existing = await first(c.env, 'SELECT id FROM blog_categories WHERE slug = ?', [slug]);
  if (existing) return c.json({ error: 'Category with this slug already exists' }, 409);
  await insertRow(c.env, 'blog_categories', {
    id: randomId(), name: name, slug: slug,
    language: b.language === 'en' ? 'en' : 'hi',
    created_at: nowIso(),
  });
  return c.json({ success: true });
});

app.delete('/api/v1/admin/blog-categories/:id', requireAdmin, async function (c) {
  const id = c.req.param('id');
  await run(c.env, 'UPDATE blog_posts SET category_id = NULL, category_name = NULL, updated_at = ? WHERE category_id = ?', [nowIso(), id]);
  await run(c.env, 'DELETE FROM blog_categories WHERE id = ?', [id]);
  return c.json({ success: true });
});

app.get('/api/v1/directory', auth, async function (c) {
  const role = roleKey(c.req.query('role') || 'partner');
  const rows = await all(c.env, "SELECT * FROM registrations WHERE lower(role) = lower(?) AND lower(status) = 'approved' ORDER BY created_at DESC", [role]);
  return c.json(rows.map(rowToRegistration));
});
app.get('/api/v1/bank-policies', auth, async function (c) {
  await ensureBankPolicySchema(c.env);
  const rows = await all(c.env, "SELECT * FROM bank_policies WHERE status = 'approved' OR status IS NULL ORDER BY updated_at DESC");
  return c.json(rows);
});

app.get('/api/v1/banners', async function (c) { const rows = await all(c.env, 'SELECT * FROM banners WHERE is_active = 1 ORDER BY created_at DESC LIMIT 5'); return c.json(rows); });
app.get('/api/v1/admin/banners', requireAdmin, async function (c) { const rows = await all(c.env, 'SELECT * FROM banners ORDER BY created_at DESC'); return c.json(rows); });
app.post('/api/v1/banners', requireAdmin, async function (c) { const b = await readJson(c); const id = randomId(); await insertRow(c.env, 'banners', { id: id, title: b.title || '', subtitle: b.subtitle || '', color_hex: b.color_hex || '', image_url: b.image_url || null, is_active: (b.is_active !== undefined) ? (b.is_active ? 1 : 0) : 1, created_at: nowIso() }); return c.json({ success: true, id: id }); });
app.patch('/api/v1/banners/:id/status', requireAdmin, async function (c) { const id = c.req.param('id'); const b = await readJson(c); await updateRow(c.env, 'banners', 'id', id, { is_active: b.is_active ? 1 : 0 }); return c.json({ success: true }); });
app.delete('/api/v1/banners/:id', requireAdmin, async function (c) { const id = c.req.param('id'); await run(c.env, 'DELETE FROM banners WHERE id = ?', [id]); return c.json({ success: true }); });

app.post('/api/v1/insurance-applications', auth, async function (c) {
  await ensureInsuranceSchema(c.env);
  const me = c.get('user');
  const b = await readJson(c);
  const id = randomId();
  const isAdmin = isAdminRole(me.role);
  const requestedStatus = (b.status || '').toString().trim();
  const initialStatus = (isAdmin && INSURANCE_STATUSES.indexOf(requestedStatus) >= 0) ? requestedStatus : 'Pending';
  const nameVal = (b.name || (isAdmin ? '' : (me.name || ''))).toString().trim();
  const mobileVal = (b.mobile_number || b.mobileNumber || (isAdmin ? '' : (me.mobile || ''))).toString().trim();
  const emailVal = (b.email || b.mailId || (isAdmin ? '' : (me.email || ''))).toString().trim();
  if (isAdmin && !nameVal) {
    return c.json({ error: 'Customer name is required.' }, 400);
  }
  const now = nowIso();
  const row = {
    id: id,
    insurance_type: (b.insurance_type || b.insuranceType || 'General Insurance').toString().trim(),
    name: nameVal,
    dob: (b.dob || '').toString().trim(),
    mobile_number: mobileVal,
    email: emailVal,
    address: (b.address || '').toString().trim(),
    yearly_income: (b.yearly_income || b.yearlyIncome || '').toString().trim(),
    dependents: (b.dependents || '').toString().trim(),
    occupation: (b.occupation || '').toString().trim(),
    status: initialStatus,
    user_id: me.sub,
    created_at: now,
    updated_at: now
  };
  await insertRow(c.env, 'insurance_applications', row);
  if (!isAdmin && c.executionCtx && c.executionCtx.waitUntil) {
    c.executionCtx.waitUntil(notifyAdmins(c.env, 'New Insurance Application', `${nameVal || 'A customer'} applied for ${row.insurance_type || 'Insurance'}.`));
  }
  return c.json({ success: true, id: id, application: row, message: 'Insurance application submitted successfully.' });
});

app.get('/api/v1/insurance-applications', auth, async function (c) {
  await ensureInsuranceSchema(c.env);
  const me = c.get('user');
  let rows;
  if (isAdminRole(me.role)) {
    const [allRows, pidIdx] = await Promise.all([
      all(c.env, 'SELECT * FROM insurance_applications ORDER BY created_at DESC'),
      buildUserPartnerIdIndex(c.env),
    ]);
    rows = (allRows || []).map(function (r) {
      const pid = lookupPartnerId(pidIdx, { uid: r.user_id, email: r.email, mobile: r.mobile_number });
      return Object.assign({}, r, { partner_id: pid, custom_id: pid });
    });
  } else {
    rows = await all(c.env, 'SELECT * FROM insurance_applications WHERE user_id = ? ORDER BY created_at DESC', [me.sub]);
  }
  return c.json(rows);
});

const INSURANCE_STATUSES = ['Pending', 'Contacted', 'Quoted', 'Converted', 'Rejected'];
app.patch('/api/v1/insurance-applications/:id/status', requireAdmin, async function (c) {
  await ensureInsuranceSchema(c.env);
  const id = c.req.param('id');
  const b = await readJson(c);
  const status = (b.status || '').toString().trim();
  if (INSURANCE_STATUSES.indexOf(status) < 0) {
    return c.json({ error: 'status must be one of ' + INSURANCE_STATUSES.join(', ') }, 400);
  }
  const row = await first(c.env, 'SELECT id FROM insurance_applications WHERE id = ?', [id]);
  if (!row) return c.json({ error: 'Not found' }, 404);
  await updateRow(c.env, 'insurance_applications', 'id', id, { status: status, updated_at: nowIso() });
  return c.json({ success: true, status: status });
});

app.post('/api/v1/devices', auth, async function (c) {
  const me = c.get('user');
  const b = await readJson(c);
  const token = String(b.token || '').trim();
  if (!token) return c.json({ error: 'token is required' }, 400);
  if (token.length < 20 || token.length > 4096) return c.json({ error: 'invalid token' }, 400);
  const platform = String(b.platform || '').trim().toLowerCase();
  if (platform && ['android', 'ios', 'web'].indexOf(platform) < 0) return c.json({ error: 'platform must be android, ios or web' }, 400);
  const now = nowIso();
  const existing = await first(c.env, 'SELECT token FROM fcm_tokens WHERE token = ?', [token]);
  if (existing) {
    await updateRow(c.env, 'fcm_tokens', 'token', token, { user_id: me.sub, platform: platform || null, updated_at: now });
  } else {
    await insertRow(c.env, 'fcm_tokens', { token: token, user_id: me.sub, platform: platform || null, created_at: now, updated_at: now });
  }
  return c.json({ success: true });
});
app.post('/api/v1/files/sign', auth, async function (c) {
  const me = c.get('user');
  const b = await readJson(c);
  let rawKey = String((b && b.key) || '').trim();
  const marker = '/api/v1/download/';
  const mIdx = rawKey.indexOf(marker);
  if (mIdx >= 0) rawKey = rawKey.slice(mIdx + marker.length);
  rawKey = rawKey.split('?')[0].split('#')[0];
  let key = normalizeFileKey(rawKey);
  try {
    const decoded = decodeURIComponent(key);
    if (decoded) key = normalizeFileKey(decoded);
  } catch (_) {}
  if (!isSafeFileKey(key)) return c.json({ error: 'invalid file key' }, 400);
  if (isPublicDownloadKey(key)) {
    return c.json({ url: '/api/v1/download/' + encodeURIComponent(key), public: true });
  }
  if (isAdminOnlyDownloadKey(key) && !isAdminRole(me.role)) {
    return c.json({ error: 'Forbidden' }, 403);
  }
  let head = await c.env.R2_BUCKET.head(key);
  let resolvedKey = key;
  if (!head) {
    const altKey = normalizeFileKey(rawKey);
    if (altKey && altKey !== key && isSafeFileKey(altKey)) {
      head = await c.env.R2_BUCKET.head(altKey);
      if (head) resolvedKey = altKey;
    }
  }
  if (!head) return c.json({ error: 'Not found' }, 404);
  const owner = head.customMetadata && head.customMetadata.owner;
  // Objects uploaded before owner metadata existed are admin-only: without an
  // owner we cannot prove the caller is allowed to read them.
  if (!owner && !isAdminRole(me.role)) return c.json({ error: 'Forbidden' }, 403);
  if (owner && String(owner) !== String(me.sub) && !isAdminRole(me.role)) {
    return c.json({ error: 'Forbidden' }, 403);
  }
  const ttl = resolvedKey.startsWith('crm_chat/') ? 300 : 600;
  const signed = await signFileKey(resolvedKey, c.env.SESSION_SECRET || '', ttl);
  return c.json({
    url: '/api/v1/download/' + encodeURIComponent(resolvedKey) + '?exp=' + signed.exp + '&sig=' + signed.sig,
    expiresIn: ttl,
  });
});

function parseByteRange(rangeHeader) {
  if (!rangeHeader || !/^bytes=\d*-\d*$/i.test(rangeHeader.trim())) return undefined;
  const parts = rangeHeader.trim().replace(/^bytes=/i, '').split('-');
  const start = parts[0] !== '' ? parseInt(parts[0], 10) : 0;
  const end = parts[1] !== '' ? parseInt(parts[1], 10) : undefined;
  if (Number.isNaN(start) || start < 0) return undefined;
  return (end !== undefined && !Number.isNaN(end) && end >= start)
    ? { offset: start, length: (end - start) + 1 }
    : { offset: start };
}

app.get('/api/v1/download/:filename{.*}', async function (c) {
  let filename = normalizeFileKey(c.req.param('filename') || '');
  try {
    const decoded = decodeURIComponent(filename);
    if (decoded !== filename) filename = decoded;
  } catch (_) {}
  if (!isSafeFileKey(filename)) return c.json({ error: 'invalid file key' }, 400);
  const publicKey = isPublicDownloadKey(filename);
  const adminOnlyKey = isAdminOnlyDownloadKey(filename);
  let me = null;
  let signedOk = false;
  if (!publicKey) {
    me = await _verify(c);
    if (!me) {
      signedOk = await verifyFileKey(filename, c.env.SESSION_SECRET || '', c.req.query('exp'), c.req.query('sig'));
      if (!signedOk) return c.json({ error: 'Unauthorized' }, 401);
    } else if (adminOnlyKey && !isAdminRole(me.role)) {
      return c.json({ error: 'Forbidden' }, 403);
    }
  }
  const rangeOpts = parseByteRange(c.req.header('Range'));
  let object = await c.env.R2_BUCKET.get(filename, rangeOpts ? { range: rangeOpts } : undefined);
  if (!object) {
    try {
      const decoded = decodeURIComponent(filename);
      if (decoded !== filename) object = await c.env.R2_BUCKET.get(decoded, rangeOpts ? { range: rangeOpts } : undefined);
    } catch (_) {}
  }
  if (!object) return c.json({ error: 'Not found' }, 404);
  if (!publicKey && me && !signedOk) {
    const owner = object.customMetadata && object.customMetadata.owner;
    // Legacy private objects without owner metadata stay admin-only.
    if (!owner && !isAdminRole(me.role)) return c.json({ error: 'Forbidden' }, 403);
    if (owner && String(owner) !== String(me.sub) && !isAdminRole(me.role)) {
      return c.json({ error: 'Forbidden' }, 403);
    }
  }
  const headers = {
    'X-Content-Type-Options': 'nosniff',
    'Cross-Origin-Resource-Policy': 'cross-origin',
    'Accept-Ranges': 'bytes',
    'Cache-Control': publicKey ? 'public, max-age=300' : 'private, no-store',
  };
  const origin = (c.req.header('Origin') || '').trim();
  if (isOriginAllowed(c.env, origin)) {
    headers['Access-Control-Allow-Origin'] = origin;
    headers['Access-Control-Allow-Credentials'] = 'true';
    headers['Vary'] = 'Origin';
  } else if (publicKey) {
    headers['Access-Control-Allow-Origin'] = '*';
  }
  const contentType = inferContentType(filename, object.httpMetadata && object.httpMetadata.contentType);
  headers['Content-Type'] = contentType;
  if (!/^(image\/|audio\/|video\/|application\/pdf)/i.test(contentType)) {
    headers['Content-Disposition'] = 'attachment';
  }
  if (rangeOpts && typeof object.size === 'number' && object.size > 0) {
    const start = Math.min(rangeOpts.offset || 0, Math.max(0, object.size - 1));
    const reqLen = rangeOpts.length != null ? rangeOpts.length : (object.size - start);
    const end = Math.min(object.size - 1, start + reqLen - 1);
    headers['Content-Range'] = `bytes ${start}-${end}/${object.size}`;
    headers['Content-Length'] = String((end - start) + 1);
    return new Response(object.body, { status: 206, headers: headers });
  }
  if (typeof object.size === 'number') {
    headers['Content-Length'] = String(object.size);
  }
  return new Response(object.body, { headers: headers });
});

app.post('/api/v1/upload', auth, async function (c) {
  const me = c.get('user');
  const filename = normalizeFileKey(c.req.query('filename'));
  if (!isSafeFileKey(filename)) return c.json({ error: 'invalid filename' }, 400);
  if (!isAllowedUploadKey(filename, isAdminRole(me.role))) return c.json({ error: 'filename not allowed' }, 403);
  const contentType = c.req.header('Content-Type') || 'application/octet-stream';
  if (!isAllowedContentType(contentType)) return c.json({ error: 'file type not allowed' }, 415);
  const body = await c.req.raw.arrayBuffer();
  if (body.byteLength === 0) return c.json({ error: 'empty file' }, 400);
  if (body.byteLength > MAX_UPLOAD_BYTES) return c.json({ error: 'file is too large' }, 413);
  const visibility = isPublicDownloadKey(filename) ? 'public' : 'private';
  const storedContentType = inferContentType(filename, contentType);
  await c.env.R2_BUCKET.put(filename, body, {
    httpMetadata: { contentType: storedContentType },
    customMetadata: { owner: String(me.sub), visibility: visibility },
  });
  return c.json({ success: true, url: '/api/v1/download/' + encodeURIComponent(filename) });
});

app.get('/api/v1/overview', requireAdmin, async function (c) {
  const syncDeps = { all, insertRow, safeJson, nowIso, randomId };
  await syncMissingB2bRegistrations(c.env, syncDeps);
  await syncMissingCustomerRegistrations(c.env, syncDeps);

  const [allUsers, allRegs, allLoans, refRow] = await Promise.all([
    all(c.env, "SELECT id, role, created_at, kyc_completed, bank_details_completed FROM users WHERE lower(trim(coalesce(role, ''))) NOT IN ('admin', 'staff')"),
    all(c.env, 'SELECT id, role, status, created_at FROM registrations'),
    all(c.env, 'SELECT id, status, loan_amount FROM loan_applications'),
    first(c.env,
      'SELECT COUNT(*) AS total_referrals, ' +
      `(SELECT ${referralPayoutSumSql(['earned', 'disbursed'])} FROM referrals) AS disbursed, ` +
      `(SELECT ${referralPayoutSumSql(['approved', 'sanctioned'])} FROM referrals) AS pending_commission FROM referrals`),
  ]);

  const roleBreakdown = { dsa: 0, banker: 0, partner: 0, customer: 0 };
  const now = new Date();
  const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const monthBuckets = [];
  const bucketByKey = new Map();
  for (let i = 5; i >= 0; i -= 1) {
    const dt = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - i, 1));
    const key = dt.getUTCFullYear() + '-' + String(dt.getUTCMonth() + 1).padStart(2, '0');
    const entry = { key: key, label: monthNames[dt.getUTCMonth()], count: 0 };
    monthBuckets.push(entry);
    bucketByKey.set(key, entry);
  }

  for (const u of allUsers || []) {
    const r = normalizeB2bRole(u.role || 'customer');
    if (r === 'dsa') roleBreakdown.dsa += 1;
    else if (r === 'banker') roleBreakdown.banker += 1;
    else if (r === 'customer') roleBreakdown.customer += 1;
    else roleBreakdown.partner += 1;

    if (u.created_at) {
      const dt = new Date(u.created_at);
      if (!Number.isNaN(dt.getTime())) {
        const key = dt.getUTCFullYear() + '-' + String(dt.getUTCMonth() + 1).padStart(2, '0');
        const bucket = bucketByKey.get(key);
        if (bucket) bucket.count += 1;
      }
    }
  }

  let pendingApprovals = 0;
  const pendingByRole = { dsa: 0, banker: 0, partner: 0, customer: 0 };
  for (const reg of allRegs || []) {
    if (String(reg.status || 'pending').trim().toLowerCase() !== 'pending') continue;
    pendingApprovals += 1;
    const r = normalizeB2bRole(reg.role || 'partner');
    if (r === 'dsa') pendingByRole.dsa += 1;
    else if (r === 'banker') pendingByRole.banker += 1;
    else if (r === 'customer') pendingByRole.customer += 1;
    else pendingByRole.partner += 1;
  }

  let activeLoans = 0;
  let disbursedLoansCount = 0;
  let disbursedLoanVolume = 0;
  for (const l of allLoans || []) {
    const st = String(l.status || 'Pending').trim().toLowerCase();
    if (st === 'disbursed') {
      disbursedLoansCount += 1;
      const amt = Number(String(l.loan_amount || '0').replace(/[^0-9.]/g, '')) || 0;
      disbursedLoanVolume += amt;
    } else if (st !== 'rejected' && st !== 'customer not interested') {
      activeLoans += 1;
    }
  }

  const row = refRow || {};
  return c.json({
    totalUsers: (allUsers || []).length,
    roleBreakdown: roleBreakdown,
    totalLoans: (allLoans || []).length,
    activeLoans: activeLoans,
    disbursedLoansCount: disbursedLoansCount,
    disbursedLoanVolume: Math.round(disbursedLoanVolume),
    totalReferrals: Number(row.total_referrals) || 0,
    pendingApprovals: pendingApprovals,
    pendingByRole: pendingByRole,
    disbursedCommission: Number(row.disbursed) || 0,
    pendingCommission: Number(row.pending_commission) || 0,
    monthlyRegistrations: monthBuckets,
  });
});

app.get('/api/v1/registrations/summary', requireAdmin, async function (c) {
  const syncDeps = { all, insertRow, safeJson, nowIso, randomId };
  await syncMissingB2bRegistrations(c.env, syncDeps);
  await syncMissingCustomerRegistrations(c.env, syncDeps);
  const [regs, usersCountRow] = await Promise.all([
    all(c.env, "SELECT role, status FROM registrations WHERE lower(trim(coalesce(status, 'pending'))) = 'pending'"),
    first(c.env, "SELECT COUNT(*) AS cnt FROM users WHERE lower(trim(coalesce(role, ''))) NOT IN ('admin', 'staff')"),
  ]);
  const pendingByRole = { dsa: 0, banker: 0, partner: 0, customer: 0 };
  for (const r of regs || []) {
    const norm = normalizeB2bRole(r.role || 'partner');
    if (norm === 'dsa') pendingByRole.dsa += 1;
    else if (norm === 'banker') pendingByRole.banker += 1;
    else if (norm === 'customer') pendingByRole.customer += 1;
    else pendingByRole.partner += 1;
  }
  return c.json({
    totalPending: (regs || []).length,
    pendingByRole: pendingByRole,
    totalRegisteredUsers: Number(usersCountRow && usersCountRow.cnt) || 0,
  });
});

app.get('/api/v1/registrations', requireAdmin, async function (c) {
  const syncDeps = { all, insertRow, safeJson, nowIso, randomId };
  await syncMissingB2bRegistrations(c.env, syncDeps);
  await syncMissingCustomerRegistrations(c.env, syncDeps);
  const roles = expandRegistrationQueryRoles(c.req.query('role') || '');
  const placeholders = roles.map(function () { return '?'; }).join(', ');
  const [rows, pidIdx] = await Promise.all([
    all(c.env, `SELECT * FROM registrations WHERE lower(trim(coalesce(role, ''))) IN (${placeholders}) ORDER BY created_at DESC`, roles),
    buildUserPartnerIdIndex(c.env),
  ]);
  return c.json(rows.map(function (r) {
    const reg = rowToRegistration(r);
    const pid = lookupPartnerId(pidIdx, { uid: reg.uid, email: reg.email, mobile: reg.mobile }) || resolveUserPartnerId(r);
    reg.partnerId = pid;
    reg.customId = pid;
    return reg;
  }));
});

// Admin-only creation of new DSA, Banker, Connector, Partner, or Customer registration + user account.
app.post('/api/v1/admin/registrations', requireAdmin, requireStrictAdmin, async function (c) {
  await ensureUserSchema(c.env);
  const me = c.get('user');
  const b = await readJson(c);

  const rawRole = String(b.role || '').trim().toLowerCase();
  const allowedRoles = ['dsa', 'banker', 'connector', 'partner', 'customer'];
  const role = allowedRoles.includes(rawRole) ? rawRole : normalizeB2bRole(rawRole);
  if (!allowedRoles.includes(role)) {
    return c.json({ error: 'Invalid role. Allowed: dsa, banker, connector, partner, customer.' }, 400);
  }

  const name = String(b.name || '').trim().slice(0, 120);
  const mobile = String(b.mobile || '').trim().slice(0, 20);
  const email = String(b.email || '').trim().toLowerCase().slice(0, 160) || null;
  if (!name || !mobile) {
    return c.json({ error: 'Full Name and Mobile Number are required.' }, 400);
  }
  const mobileDigits = mobile.replace(/\D/g, '');
  if (mobileDigits.length < 10 || mobileDigits.length > 15) {
    return c.json({ error: 'Please enter a valid 10-digit mobile number.' }, 400);
  }
  if (email && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    return c.json({ error: 'Please enter a valid email address.' }, 400);
  }

  if (email) {
    const dupUser = await first(c.env, 'SELECT id, email FROM users WHERE lower(email) = lower(?) LIMIT 1', [email]);
    if (dupUser) {
      return c.json({ error: 'A user with this email address already exists.' }, 409);
    }
  }

  const rawPassword = String(b.password || '').trim();
  if (rawPassword && rawPassword.length < 6) {
    return c.json({ error: 'Password must be at least 6 characters.' }, 400);
  }
  const passwordHash = rawPassword ? await hashPassword(rawPassword) : null;

  const statusRaw = String(b.status || 'approved').trim().toLowerCase();
  const status = ['pending', 'approved', 'rejected'].includes(statusRaw) ? statusRaw : 'approved';

  const now = nowIso();
  const uid = 'usr_' + randomId();
  const regId = 'reg_' + randomId();
  const cleanStr = (v, maxLen) => {
    const s = String(v == null ? '' : v).trim();
    return s ? s.slice(0, maxLen || 300) : null;
  };

  const details = {
    uid,
    role,
    name,
    mobile,
    email,
    gender: cleanStr(b.gender, 40),
    dob: cleanStr(b.dob, 30),
    panNumber: cleanStr(b.panNumber || b.pan_number, 20),
    alternateMobile: cleanStr(b.alternateMobile || b.alternate_mobile, 20),
    company: cleanStr(b.company || b.companyName, 160),
    address: cleanStr(b.address, 500),
    officeAddress: cleanStr(b.officeAddress || b.office_address || b.companyAddress, 500),
    currentExp: cleanStr(b.currentExp || b.currentExperience || b.current_experience, 80),
    totalExp: cleanStr(b.totalExp || b.totalExperience || b.total_experience, 80),
    segment: cleanStr(b.segment, 120),
    profession: cleanStr(b.profession, 120),
    partnerName: cleanStr(b.partnerName || b.partner_name, 120),
    partnerMobile: cleanStr(b.partnerMobile || b.partner_mobile, 20),
    gumastaUrl: cleanStr(b.gumastaUrl || b.gumasta_url, 500),
    idCardUrl: cleanStr(b.idCardUrl || b.id_card_url, 500),
    managerName: cleanStr(b.managerName || b.manager_name, 120),
    managerMobile: cleanStr(b.managerMobile || b.manager_mobile, 20),
    areaManagerName: cleanStr(b.areaManagerName || b.area_manager_name, 120),
    areaManagerMobile: cleanStr(b.areaManagerMobile || b.area_manager_mobile, 20),
    nomineeName: cleanStr(b.nomineeName || b.nominee_name, 120),
    about: cleanStr(b.about, 1000),
    createdByAdmin: me.email || me.sub,
    profileCompleted: true,
    signupOnly: false,
    timestamp: now,
  };

  const suffix = mobileDigits.slice(-6);
  const customId = role === 'customer' ? ('CUST-' + suffix) : ('DK-PTR-' + suffix);
  details.customId = customId;

  await insertRow(c.env, 'users', {
    id: uid,
    email,
    password_hash: passwordHash,
    role,
    name,
    mobile,
    kyc_completed: 0,
    bank_details_completed: 0,
    profile_completed: 1,
    gender: details.gender,
    dob: details.dob,
    pan_number: details.panNumber,
    alternate_mobile: details.alternateMobile,
    company: details.company,
    address: details.address,
    office_address: details.officeAddress,
    company_address: details.officeAddress,
    current_experience: details.currentExp,
    total_experience: details.totalExp,
    segment: details.segment,
    profession: details.profession,
    partner_name: details.partnerName,
    partner_mobile: details.partnerMobile,
    gumasta_url: details.gumastaUrl,
    id_card_url: details.idCardUrl,
    manager_name: details.managerName,
    manager_mobile: details.managerMobile,
    area_manager_name: details.areaManagerName,
    area_manager_mobile: details.areaManagerMobile,
    nominee_name: details.nomineeName,
    about: details.about,
    custom_id: customId,
    is_active: 1,
    data: JSON.stringify(details),
    created_at: now,
    updated_at: now,
  });

  await insertRow(c.env, 'registrations', {
    id: regId,
    uid,
    role,
    status,
    name,
    mobile,
    email,
    gender: details.gender,
    company: details.company,
    address: details.address,
    current_experience: details.currentExp,
    total_experience: details.totalExp,
    segment: details.segment,
    profession: details.profession,
    about: details.about,
    partner_name: details.partnerName,
    partner_mobile: details.partnerMobile,
    gumasta_url: details.gumastaUrl,
    id_card_url: details.idCardUrl,
    manager_name: details.managerName,
    manager_mobile: details.managerMobile,
    area_manager_name: details.areaManagerName,
    area_manager_mobile: details.areaManagerMobile,
    nominee_name: details.nomineeName,
    office_address: details.officeAddress,
    data: JSON.stringify(details),
    created_at: now,
  });

  const createdReg = await first(c.env, 'SELECT * FROM registrations WHERE id = ?', [regId]);
  const out = rowToRegistration(createdReg);
  out.partnerId = customId;
  out.customId = customId;
  return c.json({ success: true, id: regId, uid, partnerId: customId, registration: out }, 201);
});

app.put('/api/v1/registrations/:id', requireAdmin, async function (c) {
  await ensureUserSchema(c.env);
  const id = c.req.param('id');
  const existing = await first(c.env, 'SELECT * FROM registrations WHERE id = ?', [id]);
  if (!existing) return c.json({ error: 'Registration not found' }, 404);
  const b = await readJson(c);
  const newRole = b.role !== undefined ? normalizeB2bRole(b.role) : existing.role;
  const existingData = safeJson(existing.data, {});
  const updatedData = Object.assign({}, existingData, {
    role: newRole,
    name: b.name !== undefined ? String(b.name || '').trim() : (existing.name || existingData.name || ''),
    mobile: b.mobile !== undefined ? String(b.mobile || '').trim() : (existing.mobile || existingData.mobile || ''),
    email: b.email !== undefined ? String(b.email || '').trim().toLowerCase() : (existing.email || existingData.email || ''),
    gender: b.gender !== undefined ? String(b.gender || '').trim() : (existing.gender || existingData.gender || null),
    company: b.company !== undefined ? String(b.company || '').trim() : (existing.company || existingData.company || null),
    address: b.address !== undefined ? String(b.address || '').trim() : (existing.address || existingData.address || null),
    officeAddress: b.officeAddress !== undefined ? String(b.officeAddress || '').trim() : (existing.office_address || existingData.officeAddress || null),
    currentExp: b.currentExp !== undefined ? String(b.currentExp || '').trim() : (existing.current_experience || existingData.currentExp || null),
    totalExp: b.totalExp !== undefined ? String(b.totalExp || '').trim() : (existing.total_experience || existingData.totalExp || null),
    segment: b.segment !== undefined ? String(b.segment || '').trim() : (existing.segment || existingData.segment || null),
    profession: b.profession !== undefined ? String(b.profession || '').trim() : (existing.profession || existingData.profession || null),
    managerName: b.managerName !== undefined ? String(b.managerName || '').trim() : (existing.manager_name || existingData.managerName || null),
    managerMobile: b.managerMobile !== undefined ? String(b.managerMobile || '').trim() : (existing.manager_mobile || existingData.managerMobile || null),
    areaManagerName: b.areaManagerName !== undefined ? String(b.areaManagerName || '').trim() : (existing.area_manager_name || existingData.areaManagerName || null),
    areaManagerMobile: b.areaManagerMobile !== undefined ? String(b.areaManagerMobile || '').trim() : (existing.area_manager_mobile || existingData.areaManagerMobile || null),
    nomineeName: b.nomineeName !== undefined ? String(b.nomineeName || '').trim() : (existing.nominee_name || existingData.nomineeName || null),
    about: b.about !== undefined ? String(b.about || '').trim() : (existing.about || existingData.about || null),
    updatedAt: nowIso(),
  });
  const regPatch = {
    role: newRole,
    name: updatedData.name || null,
    mobile: updatedData.mobile || null,
    email: updatedData.email || null,
    gender: updatedData.gender || null,
    company: updatedData.company || null,
    address: updatedData.address || null,
    office_address: updatedData.officeAddress || null,
    current_experience: updatedData.currentExp || null,
    total_experience: updatedData.totalExp || null,
    segment: updatedData.segment || null,
    profession: updatedData.profession || null,
    manager_name: updatedData.managerName || null,
    manager_mobile: updatedData.managerMobile || null,
    area_manager_name: updatedData.areaManagerName || null,
    area_manager_mobile: updatedData.areaManagerMobile || null,
    nominee_name: updatedData.nomineeName || null,
    about: updatedData.about || null,
    data: JSON.stringify(updatedData),
  };
  if (b.status !== undefined && String(b.status).trim()) {
    regPatch.status = String(b.status).trim().toLowerCase();
  }
  await updateRow(c.env, 'registrations', 'id', id, regPatch);

  if (existing.uid) {
    try {
      await upsertUserFromRegistration(c.env, existing.uid, newRole, updatedData);
      await updateRow(c.env, 'users', 'id', existing.uid, { role: newRole, updated_at: nowIso() });
    } catch (_) {}
  }
  const fresh = await first(c.env, 'SELECT * FROM registrations WHERE id = ?', [id]);
  return c.json({ success: true, registration: rowToRegistration(fresh) });
});

app.post('/api/v1/admin/registered-users/export-link', requireAdmin, async function (c) {
  const signed = await signFileKey('export/registered-users', c.env.SESSION_SECRET || '', 300);
  return c.json({
    url: '/api/v1/admin/registered-users/export?exp=' + signed.exp + '&sig=' + signed.sig,
    expiresIn: 300,
  });
});

app.get('/api/v1/admin/registered-users/export', async function (c) {
  let allowed = false;
  const me = await _verify(c);
  if (me && isAdminRole(me.role)) {
    allowed = true;
  } else {
    allowed = await verifyFileKey('export/registered-users', c.env.SESSION_SECRET || '', c.req.query('exp'), c.req.query('sig'));
  }
  if (!allowed) return c.json({ error: 'Unauthorized' }, 401);

  const [userRows, regRows] = await Promise.all([
    all(c.env, "SELECT * FROM users WHERE lower(trim(coalesce(role, ''))) NOT IN ('admin', 'staff') ORDER BY COALESCE(created_at, updated_at) DESC"),
    all(c.env, 'SELECT uid, status FROM registrations'),
  ]);
  const statusByUid = new Map();
  for (const r of regRows || []) {
    if (r.uid) statusByUid.set(String(r.uid), r.status || 'pending');
  }
  const enriched = (userRows || []).map(function (row) {
    const u = rowToUser(row);
    u.registrationStatus = statusByUid.get(String(row.id)) || (u.profileCompleted ? 'approved' : 'pending');
    return u;
  });
  const xlsxBytes = buildRegisteredUsersXlsx(enriched);
  const dateStr = nowIso().slice(0, 10);
  return new Response(xlsxBytes, {
    headers: {
      'Content-Type': XLSX_MIME_TYPE,
      'Content-Disposition': `attachment; filename="dhankund_registered_users_${dateStr}.xlsx"`,
      'Cache-Control': 'private, no-store',
    },
  });
});
app.patch('/api/v1/registrations/:id', requireAdmin, async function (c) { const id = c.req.param('id'); const body = await readJson(c); const status = (body.status || 'pending').toString(); const uid = (body.uid || '').toString(); const role = (body.role || '').toString(); await updateRow(c.env, 'registrations', 'id', id, { status: status }); if (status.toLowerCase() === 'approved' && uid) { await upsertUserFromRegistration(c.env, uid, role, (body.userDetails && typeof body.userDetails === 'object') ? body.userDetails : {}); } return c.json({ success: true }); });
app.delete('/api/v1/registrations/:id', requireAdmin, requirePrimaryAdmin, async function (c) { await run(c.env, 'DELETE FROM registrations WHERE id = ?', [c.req.param('id')]); return c.json({ success: true }); });
app.get('/api/v1/kyc-bank-users', requireAdmin, async function (c) {
  const rows = await all(c.env, 'SELECT * FROM users ORDER BY COALESCE(updated_at, created_at) DESC');
  return c.json(rows.map(rowToUser));
});
app.patch('/api/v1/users/:uid/kyc', requireAdmin, async function (c) {
  const uid = c.req.param('uid');
  const body = await readJson(c);
  const completed = !!body.completed;
  const now = nowIso();
  const rowPatch = { kyc_completed: completed ? 1 : 0, updated_at: now };
  const dataPatch = {
    kycCompleted: completed,
    kycStatus: completed ? 'verified' : 'pending',
    kycSendBackReason: completed ? null : undefined,
  };
  if (dataPatch.kycSendBackReason === undefined) delete dataPatch.kycSendBackReason;
  if (body.kycPan !== undefined) {
    const pan = String(body.kycPan || '').trim().toUpperCase();
    rowPatch.kyc_pan = pan;
    dataPatch.kycPan = pan;
  }
  if (body.kycAadhaar !== undefined) {
    const aadhaar = String(body.kycAadhaar || '').trim();
    rowPatch.kyc_aadhaar = aadhaar;
    dataPatch.kycAadhaar = aadhaar;
  }
  if (body.kycDocUrl !== undefined) {
    const docUrl = String(body.kycDocUrl || '').trim();
    rowPatch.kyc_doc_url = docUrl;
    dataPatch.kycDocUrl = docUrl;
  }
  await mergeUserData(c.env, uid, dataPatch);
  await updateRow(c.env, 'users', 'id', uid, rowPatch);
  const updated = await first(c.env, 'SELECT * FROM users WHERE id = ?', [uid]);
  return c.json({ success: true, user: updated ? rowToUser(updated) : null });
});
app.post('/api/v1/users/:uid/kyc/send-back', requireAdmin, async function (c) {
  const uid = c.req.param('uid');
  const body = await readJson(c);
  const reason = String(body.reason || '').trim().slice(0, 500);
  if (!reason) return c.json({ error: 'Please provide a reason for sending back KYC details.' }, 400);
  const user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [uid]);
  if (!user) return c.json({ error: 'User not found' }, 404);
  const now = nowIso();
  await mergeUserData(c.env, uid, {
    kycCompleted: false,
    kycStatus: 'sent_back',
    kycSendBackReason: reason,
    kycSentBackAt: now,
  });
  await updateRow(c.env, 'users', 'id', uid, { kyc_completed: 0, updated_at: now });
  if (user.fcm_token) {
    try {
      await sendFcm(c.env, {
        token: user.fcm_token,
        title: 'KYC Action Required — Dhankund',
        body: 'Your KYC was sent back by Admin: ' + reason + '. Please upload correct details & proof.',
        data: { type: 'kyc_send_back', reason: reason },
      });
    } catch (_) {}
  }
  if (user.email && isEmailConfigured(c.env)) {
    try {
      await sendEmail(c.env, {
        to: user.email,
        subject: 'Action Required: Please Re-upload Your KYC Details & Proof - Dhankund',
        html: `<p>Dear ${escapeHtml(user.name || 'Partner')},</p><p>Your KYC submission requires correction and has been sent back by Dhankund Admin.</p><p><strong>Admin Remark:</strong> ${escapeHtml(reason)}</p><p>Please open the Dhankund mobile app and upload the correct PAN/Aadhaar details and clear proof document.</p><p>Regards,<br/>Dhankund Global Private Limited</p>`,
      });
    } catch (_) {}
  }
  const fresh = await first(c.env, 'SELECT * FROM users WHERE id = ?', [uid]);
  return c.json({ success: true, user: fresh ? rowToUser(fresh) : null });
});
app.patch('/api/v1/users/:uid/bank', requireAdmin, async function (c) {
  const uid = c.req.param('uid');
  const body = await readJson(c);
  const completed = !!body.completed;
  const now = nowIso();
  const rowPatch = { bank_details_completed: completed ? 1 : 0, updated_at: now };
  const dataPatch = {
    bankDetailsCompleted: completed,
    bankStatus: completed ? 'verified' : 'pending',
    bankSendBackReason: completed ? null : undefined,
  };
  if (dataPatch.bankSendBackReason === undefined) delete dataPatch.bankSendBackReason;
  if (body.bankName !== undefined) {
    const val = String(body.bankName || '').trim();
    rowPatch.bank_name = val;
    dataPatch.bankName = val;
  }
  if (body.bankAccountHolder !== undefined) {
    const val = String(body.bankAccountHolder || '').trim();
    rowPatch.bank_account_holder = val;
    dataPatch.bankAccountHolder = val;
  }
  if (body.bankAccountNumber !== undefined) {
    const val = String(body.bankAccountNumber || '').trim();
    rowPatch.bank_account_number = val;
    dataPatch.bankAccountNumber = val;
  }
  if (body.bankIfsc !== undefined) {
    const val = String(body.bankIfsc || '').trim().toUpperCase();
    rowPatch.bank_ifsc = val;
    dataPatch.bankIfsc = val;
  }
  if (body.bankProofUrl !== undefined) {
    const val = String(body.bankProofUrl || '').trim();
    rowPatch.bank_proof_url = val;
    dataPatch.bankProofUrl = val;
  }
  await mergeUserData(c.env, uid, dataPatch);
  await updateRow(c.env, 'users', 'id', uid, rowPatch);
  const updated = await first(c.env, 'SELECT * FROM users WHERE id = ?', [uid]);
  return c.json({ success: true, user: updated ? rowToUser(updated) : null });
});
app.post('/api/v1/users/:uid/bank/send-back', requireAdmin, async function (c) {
  const uid = c.req.param('uid');
  const body = await readJson(c);
  const reason = String(body.reason || '').trim().slice(0, 500);
  if (!reason) return c.json({ error: 'Please provide a reason for sending back Bank details.' }, 400);
  const user = await first(c.env, 'SELECT * FROM users WHERE id = ?', [uid]);
  if (!user) return c.json({ error: 'User not found' }, 404);
  const now = nowIso();
  await mergeUserData(c.env, uid, {
    bankDetailsCompleted: false,
    bankStatus: 'sent_back',
    bankSendBackReason: reason,
    bankSentBackAt: now,
  });
  await updateRow(c.env, 'users', 'id', uid, { bank_details_completed: 0, updated_at: now });
  if (user.fcm_token) {
    try {
      await sendFcm(c.env, {
        token: user.fcm_token,
        title: 'Bank Details Action Required — Dhankund',
        body: 'Your Bank details were sent back by Admin: ' + reason + '. Please upload correct bank details & proof.',
        data: { type: 'bank_send_back', reason: reason },
      });
    } catch (_) {}
  }
  if (user.email && isEmailConfigured(c.env)) {
    try {
      await sendEmail(c.env, {
        to: user.email,
        subject: 'Action Required: Please Re-upload Your Bank Account Details & Proof - Dhankund',
        html: `<p>Dear ${escapeHtml(user.name || 'Partner')},</p><p>Your Bank Account submission requires correction and has been sent back by Dhankund Admin.</p><p><strong>Admin Remark:</strong> ${escapeHtml(reason)}</p><p>Please open the Dhankund mobile app and upload the correct bank details and clear passbook/cheque proof.</p><p>Regards,<br/>Dhankund Global Private Limited</p>`,
      });
    } catch (_) {}
  }
  const fresh = await first(c.env, 'SELECT * FROM users WHERE id = ?', [uid]);
  return c.json({ success: true, user: fresh ? rowToUser(fresh) : null });
});
app.delete('/api/v1/users/:uid', requireAdmin, requirePrimaryAdmin, async function (c) { const uid = c.req.param('uid'); const body = await readJson(c); await run(c.env, 'DELETE FROM users WHERE id = ?', [uid]); if (body.docId) { await run(c.env, 'DELETE FROM registrations WHERE id = ?', [String(body.docId)]); } return c.json({ success: true }); });
app.get('/api/v1/loans', requireAdmin, async function (c) {
  await ensureLoanSchema(c.env);
  await ensureReferralSchema(c.env);
  const rows = await all(c.env, 'SELECT * FROM loan_applications ORDER BY submitted_at DESC');
  return c.json(await enrichLoans(c.env, rows));
});
app.put('/api/v1/loans/:id', requireAdmin, async function (c) {
  await ensureLoanSchema(c.env);
  const id = c.req.param('id');
  const b = await readJson(c);
  const existing = await first(c.env, 'SELECT lead_id, referral_id, referrer_id, referrer_name, financial_verifications, is_multi_company_login, additional_company_logins, rejection_reason FROM loan_applications WHERE id = ?', [id]);
  const cols = loanColumns(b);
  if (existing) {
    if (!cols.lead_id && existing.lead_id) cols.lead_id = existing.lead_id;
    if (!cols.referral_id && existing.referral_id) cols.referral_id = existing.referral_id;
    // Allow admins/staff to explicitly update or clear referrer_id & referrer_name
    const hasExplicitReferrerId = Object.prototype.hasOwnProperty.call(b, 'referrer_id');
    const hasExplicitReferrerName = Object.prototype.hasOwnProperty.call(b, 'referrer_name');
    if (!hasExplicitReferrerId && !cols.referrer_id && existing.referrer_id) cols.referrer_id = existing.referrer_id;
    if (!hasExplicitReferrerName && !cols.referrer_name && existing.referrer_name) cols.referrer_name = existing.referrer_name;
    if (b.financial_verifications === undefined && existing.financial_verifications) {
      cols.financial_verifications = existing.financial_verifications;
    }
    if (b.is_multi_company_login === undefined && existing.is_multi_company_login != null) {
      cols.is_multi_company_login = existing.is_multi_company_login;
    }
    if (b.additional_company_logins === undefined && existing.additional_company_logins) {
      cols.additional_company_logins = existing.additional_company_logins;
    }
    if (b.rejection_reason === undefined && existing.rejection_reason) {
      cols.rejection_reason = existing.rejection_reason;
    }
  }
  cols.updated_at = nowIso();
  await updateRow(c.env, 'loan_applications', 'id', id, cols);
  // Keep linked referral's referrer_id in sync if referrer was changed on the loan
  if (existing && existing.referral_id && Object.prototype.hasOwnProperty.call(b, 'referrer_id')) {
    try {
      await updateRow(c.env, 'referrals', 'id', existing.referral_id, { referrer_id: cols.referrer_id || null });
    } catch (_) {}
  }
  return c.json({ success: true });
});

app.put('/api/v1/loans/:id/financial-verifications', requireAdmin, async function (c) {
  await ensureLoanSchema(c.env);
  const id = c.req.param('id');
  const b = await readJson(c);
  const existing = await first(c.env, 'SELECT * FROM loan_applications WHERE id = ?', [id]);
  if (!existing) return c.json({ error: 'Loan application not found' }, 404);

  const existingFv = safeJson(existing.financial_verifications, {});
  const nextFv = (b.financial_verifications && typeof b.financial_verifications === 'object')
    ? Object.assign({}, existingFv, b.financial_verifications)
    : existingFv;

  const updates = {
    financial_verifications: JSON.stringify(nextFv),
    updated_at: nowIso(),
  };

  if (b.applicant_cibil !== undefined) {
    const parsed = b.applicant_cibil === null || b.applicant_cibil === '' ? null : Number(b.applicant_cibil);
    updates.applicant_cibil = Number.isFinite(parsed) ? Math.round(parsed) : null;
  } else if (nextFv && nextFv.applicant && nextFv.applicant.cibil && nextFv.applicant.cibil.score != null) {
    const parsed = Number(nextFv.applicant.cibil.score);
    if (Number.isFinite(parsed) && parsed >= 300 && parsed <= 900) {
      updates.applicant_cibil = Math.round(parsed);
    }
  }

  if (Array.isArray(b.co_applicants)) {
    updates.co_applicants = JSON.stringify(b.co_applicants);
  } else if (nextFv && Array.isArray(nextFv.co_applicants)) {
    const existingCoApps = safeJson(existing.co_applicants, []);
    if (Array.isArray(existingCoApps) && existingCoApps.length > 0) {
      const mergedCoApps = existingCoApps.map(function (co, idx) {
        const coFv = nextFv.co_applicants[idx];
        const copy = Object.assign({}, co);
        if (coFv && coFv.cibil && coFv.cibil.score != null) {
          const parsed = Number(coFv.cibil.score);
          if (Number.isFinite(parsed) && parsed >= 300 && parsed <= 900) {
            copy.cibil = Math.round(parsed);
          }
        }
        return copy;
      });
      updates.co_applicants = JSON.stringify(mergedCoApps);
    }
  }

  await updateRow(c.env, 'loan_applications', 'id', id, updates);
  const fresh = await first(c.env, 'SELECT * FROM loan_applications WHERE id = ?', [id]);
  return c.json({
    success: true,
    loan: fresh ? rowToLoan(fresh) : null,
    financial_verifications: nextFv,
  });
});

app.post('/api/v1/loans/:id/financial-fetch', requireAdmin, async function (c) {
  await ensureLoanSchema(c.env);
  const id = c.req.param('id');
  const b = await readJson(c);
  const existing = await first(c.env, 'SELECT * FROM loan_applications WHERE id = ?', [id]);
  if (!existing) return c.json({ error: 'Loan application not found' }, 404);

  const fetchType = (b.type || '').toString().trim().toLowerCase();
  const target = (b.target || 'applicant').toString().trim().toLowerCase();
  const coIndex = Number.isInteger(Number(b.co_applicant_index)) ? Number(b.co_applicant_index) : 0;

  if (['cibil', 'bank_statement', 'itr'].indexOf(fetchType) < 0) {
    return c.json({ error: 'type must be one of cibil, bank_statement, itr' }, 400);
  }

  const secretMap = {
    cibil: { urlKey: 'CIBIL_API_URL', keyKey: 'CIBIL_API_KEY', label: 'CIBIL Bureau API' },
    bank_statement: { urlKey: 'BANK_STATEMENT_API_URL', keyKey: 'BANK_STATEMENT_API_KEY', label: 'Bank Statement / Account Aggregator API' },
    itr: { urlKey: 'ITR_API_URL', keyKey: 'ITR_API_KEY', label: 'ITR Verification API' },
  };
  const cfg = secretMap[fetchType];
  const providerUrl = (c.env[cfg.urlKey] || '').toString().trim();
  const providerKey = (c.env[cfg.keyKey] || '').toString().trim();

  if (!providerUrl || !providerKey) {
    return c.json({
      success: false,
      configured: false,
      type: fetchType,
      target: target,
      co_applicant_index: target === 'co_applicant' ? coIndex : null,
      missing_secrets: [cfg.urlKey, cfg.keyKey],
      error: `${cfg.label} credentials are not configured yet. Add ${cfg.urlKey} and ${cfg.keyKey} in GitHub Secrets to enable live one-click fetch, or record/upload the verified report manually below.`,
    }, 503);
  }

  try {
    const providerRes = await fetch(providerUrl, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ' + providerKey,
        'x-api-key': providerKey,
      },
      body: JSON.stringify({
        loan_id: id,
        target: target,
        co_applicant_index: target === 'co_applicant' ? coIndex : null,
        type: fetchType,
        full_name: b.full_name || '',
        pan_number: b.pan_number || '',
        mobile_number: b.mobile_number || '',
        consent: b.consent !== false,
        bank_name: b.bank_name || '',
        months: b.months || 6,
        assessment_year: b.assessment_year || '',
      }),
    });
    const rawText = await providerRes.text();
    let providerData = {};
    try { providerData = JSON.parse(rawText); } catch (_) { providerData = { raw: rawText }; }
    if (!providerRes.ok) {
      return c.json({
        success: false,
        configured: true,
        error: (providerData && (providerData.error || providerData.message)) || `${cfg.label} returned HTTP ${providerRes.status}`,
        detail: providerData,
      }, 502);
    }

    const existingFv = safeJson(existing.financial_verifications, {});
    const now = nowIso();
    const record = {
      status: 'Fetched',
      fetched_at: now,
      source: 'live_api',
      reference_id: providerData.reference_id || providerData.request_id || providerData.id || null,
      score: providerData.score || providerData.cibil_score || null,
      report_url: providerData.report_url || providerData.pdf_url || null,
      summary: providerData.summary || null,
      bank_name: b.bank_name || providerData.bank_name || null,
      assessment_year: b.assessment_year || providerData.assessment_year || null,
    };

    const nextFv = Object.assign({}, existingFv);
    const updates = { updated_at: now };

    if (target === 'co_applicant') {
      const coList = Array.isArray(nextFv.co_applicants) ? nextFv.co_applicants.slice() : [];
      while (coList.length <= coIndex) coList.push({});
      coList[coIndex] = Object.assign({}, coList[coIndex], { [fetchType]: record });
      nextFv.co_applicants = coList;
      if (fetchType === 'cibil' && record.score != null && Number.isFinite(Number(record.score))) {
        const coApps = safeJson(existing.co_applicants, []);
        if (Array.isArray(coApps) && coApps[coIndex]) {
          coApps[coIndex] = Object.assign({}, coApps[coIndex], { cibil: Math.round(Number(record.score)) });
          updates.co_applicants = JSON.stringify(coApps);
        }
      }
    } else {
      nextFv.applicant = Object.assign({}, nextFv.applicant || {}, { [fetchType]: record });
      if (fetchType === 'cibil' && record.score != null && Number.isFinite(Number(record.score))) {
        updates.applicant_cibil = Math.round(Number(record.score));
      }
    }

    updates.financial_verifications = JSON.stringify(nextFv);
    await updateRow(c.env, 'loan_applications', 'id', id, updates);

    return c.json({
      success: true,
      configured: true,
      result: record,
      financial_verifications: nextFv,
    });
  } catch (err) {
    return c.json({
      success: false,
      configured: true,
      error: `${cfg.label} request failed`,
      detail: err && err.message ? err.message : String(err),
    }, 502);
  }
});
app.patch('/api/v1/loans/:id/status', requireAdmin, async function (c) {
  await ensureLoanSchema(c.env);
  const id = c.req.param('id');
  const b = await readJson(c);
  const status = (b.status || 'Pending').toString().trim();
  const isRejected = status.toLowerCase() === 'rejected';
  const rawReason = b.rejection_reason !== undefined ? b.rejection_reason : b.reason;
  const reason = rawReason != null ? String(rawReason).trim().slice(0, 1000) : '';
  const patch = {
    status: status,
    updated_at: nowIso(),
  };
  if (isRejected) {
    if (rawReason !== undefined) {
      patch.rejection_reason = reason || null;
    }
  } else {
    patch.rejection_reason = rawReason !== undefined ? (reason || null) : null;
  }
  await updateRow(c.env, 'loan_applications', 'id', id, patch);
  return c.json({ success: true, status: status, rejection_reason: patch.rejection_reason ?? null });
});
app.delete('/api/v1/loans/:id', requireAdmin, requirePrimaryAdmin, async function (c) {
  const id = c.req.param('id');
  const existing = await first(c.env, 'SELECT id FROM loan_applications WHERE id = ?', [id]);
  if (!existing) return c.json({ error: 'Loan application not found' }, 404);
  await run(c.env, 'DELETE FROM loan_applications WHERE id = ?', [id]);
  try {
    await run(c.env, 'UPDATE daily_leads SET converted_loan_id = NULL, converted_at = NULL WHERE converted_loan_id = ?', [id]);
  } catch (_) {}
  return c.json({ success: true });
});
app.get('/api/v1/referrals', requireAdmin, async function (c) {
  await ensureReferralSchema(c.env);
  const [rows, usersRows] = await Promise.all([
    all(c.env, 'SELECT * FROM referrals ORDER BY created_at DESC'),
    all(c.env, 'SELECT id, name, role, email, mobile, custom_id, data FROM users'),
  ]);
  const usersById = new Map();
  for (const u of usersRows) usersById.set(u.id, u);
  const mapped = rows.map(function (r, idx) {
    const o = Object.assign({}, r);
    if (!o.lead_id) {
      o.lead_id = formatLeadId(r.created_at ? new Date(r.created_at) : new Date(), rows.length - idx);
    }
    o.referrer_name = resolveReferrerName(o.referrer_id, usersById, null);
    const refUser = o.referrer_id ? usersById.get(o.referrer_id) : null;
    o.referrer_partner_id = refUser ? resolveUserPartnerId(refUser) : null;
    return o;
  });
  return c.json(boolify(mapped, ['consent_given']));
});
app.patch('/api/v1/referrals/:id/status', requireAdmin, async function (c) {
  await ensureReferralSchema(c.env);
  const id = c.req.param('id');
  const b = await readJson(c);
  const status = (b.status || 'Invited').toString().trim();
  const isRejected = status.toLowerCase() === 'rejected';
  const rawReason = b.rejection_reason !== undefined ? b.rejection_reason : b.reason;
  const reason = rawReason != null ? String(rawReason).trim().slice(0, 1000) : '';
  const patch = { status: status };
  if (isRejected) {
    if (rawReason !== undefined) {
      patch.rejection_reason = reason || null;
    }
  } else {
    patch.rejection_reason = rawReason !== undefined ? (reason || null) : null;
  }
  await updateRow(c.env, 'referrals', 'id', id, patch);
  return c.json({ success: true, status: status, rejection_reason: patch.rejection_reason ?? null });
});
app.delete('/api/v1/referrals/:id', requireAdmin, requirePrimaryAdmin, async function (c) {
  const id = c.req.param('id');
  const existing = await first(c.env, 'SELECT id FROM referrals WHERE id = ?', [id]);
  if (!existing) return c.json({ error: 'Referral not found' }, 404);
  await run(c.env, 'DELETE FROM referrals WHERE id = ?', [id]);
  return c.json({ success: true });
});
app.post('/api/v1/bank-policies', requireAdmin, async function (c) { await ensureBankPolicySchema(c.env); const b = await readJson(c); const id = randomId(); await insertRow(c.env, 'bank_policies', Object.assign({ id: id }, policyColumns(b))); return c.json({ success: true, id: id }); });
app.put('/api/v1/bank-policies/:id', requireAdmin, async function (c) { await ensureBankPolicySchema(c.env); const id = c.req.param('id'); const b = await readJson(c); await updateRow(c.env, 'bank_policies', 'id', id, policyColumns(b)); return c.json({ success: true }); });
app.delete('/api/v1/bank-policies/:id', requireAdmin, requirePrimaryAdmin, async function (c) {
  const id = c.req.param('id');
  const existing = await first(c.env, 'SELECT id FROM bank_policies WHERE id = ?', [id]);
  if (!existing) return c.json({ error: 'Bank policy not found' }, 404);
  await run(c.env, 'DELETE FROM bank_policies WHERE id = ?', [id]);
  return c.json({ success: true });
});

// ---------- Excel / CSV Pin Code Parser Helper ----------
async function extractPincodesFromBuffer(uint8) {
  const texts = [];
  try {
    texts.push(new TextDecoder('utf-8', { fatal: false }).decode(uint8));
  } catch (_) {}

  if (uint8 && uint8.length > 4 && uint8[0] === 0x50 && uint8[1] === 0x4b && uint8[2] === 0x03 && uint8[3] === 0x04) {
    let offset = 0;
    while (offset + 30 < uint8.length) {
      if (uint8[offset] !== 0x50 || uint8[offset + 1] !== 0x4b || uint8[offset + 2] !== 0x03 || uint8[offset + 3] !== 0x04) {
        offset++;
        continue;
      }
      const method = uint8[offset + 8] | (uint8[offset + 9] << 8);
      const compSize = (uint8[offset + 18] | (uint8[offset + 19] << 8) | (uint8[offset + 20] << 16) | (uint8[offset + 21] << 24)) >>> 0;
      const nameLen = uint8[offset + 26] | (uint8[offset + 27] << 8);
      const extraLen = uint8[offset + 28] | (uint8[offset + 29] << 8);
      const dataStart = offset + 30 + nameLen + extraLen;
      if (dataStart >= uint8.length) break;
      const name = new TextDecoder().decode(uint8.subarray(offset + 30, Math.min(uint8.length, offset + 30 + nameLen)));

      let dataEnd = compSize > 0 ? dataStart + compSize : dataStart;
      if (compSize === 0) {
        for (let k = dataStart; k + 3 < uint8.length; k++) {
          if (uint8[k] === 0x50 && uint8[k + 1] === 0x4b && (uint8[k + 2] === 0x03 || uint8[k + 2] === 0x01 || uint8[k + 2] === 0x07)) {
            dataEnd = k;
            break;
          }
        }
        if (dataEnd === dataStart) dataEnd = uint8.length;
      }

      if (name.endsWith('.xml') || name.endsWith('.csv') || name.endsWith('.txt')) {
        const slice = uint8.subarray(dataStart, Math.min(dataEnd, uint8.length));
        if (method === 0) {
          texts.push(new TextDecoder('utf-8', { fatal: false }).decode(slice));
        } else if (method === 8 && typeof DecompressionStream !== 'undefined') {
          try {
            const ds = new DecompressionStream('deflate-raw');
            const writer = ds.writable.getWriter();
            writer.write(slice).catch(function () {});
            writer.close().catch(function () {});
            const reader = ds.readable.getReader();
            const chunks = [];
            while (true) {
              const r = await reader.read();
              if (r.done) break;
              if (r.value) chunks.push(r.value);
            }
            const total = chunks.reduce(function (acc, c) { return acc + c.length; }, 0);
            const out = new Uint8Array(total);
            let pos = 0;
            for (const c of chunks) { out.set(c, pos); pos += c.length; }
            texts.push(new TextDecoder('utf-8', { fatal: false }).decode(out));
          } catch (_) {}
        }
      }
      offset = Math.max(offset + 30, dataEnd);
    }
  }

  const pinSet = new Set();
  const pinRegex = /\b[1-9]\d{5}\b/g;
  for (const t of texts) {
    const clean = String(t || '').replace(/<[^>]+>/g, ' ');
    let m;
    while ((m = pinRegex.exec(clean)) !== null) {
      pinSet.add(m[0]);
    }
  }
  return Array.from(pinSet);
}

app.post('/api/v1/parse-pincodes', auth, async function (c) {
  try {
    const buf = await c.req.arrayBuffer();
    const pincodes = await extractPincodesFromBuffer(new Uint8Array(buf));
    return c.json({ pincodes: pincodes });
  } catch (e) {
    return c.json({ error: e.message || 'Failed to parse pincodes', pincodes: [] }, 400);
  }
});

// ---------- App Uploaded Policies (Review & Approval by Admin) ----------
app.get('/api/v1/admin/app-uploaded-policies', requireAdmin, async function (c) {
  await ensureBankPolicySchema(c.env);
  const [rows, pidIdx] = await Promise.all([
    all(c.env, "SELECT * FROM bank_policies WHERE status = 'pending_approval' ORDER BY updated_at DESC"),
    buildUserPartnerIdIndex(c.env),
  ]);
  return c.json((rows || []).map(function (r) {
    const pid = lookupPartnerId(pidIdx, { uid: r.uploaded_by_uid, mobile: r.uploaded_by_mobile || r.banker_mobile });
    const uInfo = r.uploaded_by_uid ? pidIdx.byId.get(String(r.uploaded_by_uid)) : null;
    return Object.assign({}, r, {
      uploaded_by_partner_id: pid,
      banker_id_card_url: r.banker_id_card_url || (uInfo && uInfo.idCardUrl) || null,
    });
  }));
});

app.patch('/api/v1/admin/bank-policies/:id/approve', requireAdmin, async function (c) {
  await ensureBankPolicySchema(c.env);
  const id = c.req.param('id');
  const existing = await first(c.env, 'SELECT * FROM bank_policies WHERE id = ?', [id]);
  if (!existing) return c.json({ error: 'Policy not found' }, 404);
  let b = {};
  try { b = await readJson(c); } catch (_) {}
  const merged = Object.assign({}, existing, b || {});
  const updates = Object.assign(policyColumns(merged), { status: 'approved', rejection_reason: null, updated_at: nowIso() });

  // Check if there is an existing approved CRM policy for the same bank + loan_type + vertical to merge into
  const bankName = (updates.bank_name || '').toString().trim();
  const loanType = (updates.loan_type || '').toString().trim();
  const vertical = (updates.vertical || updates.product_type || '').toString().trim();
  let crmTarget = null;
  if (bankName && loanType) {
    crmTarget = await first(
      c.env,
      "SELECT * FROM bank_policies WHERE id != ? AND lower(trim(bank_name)) = lower(?) AND lower(trim(loan_type)) = lower(?) AND lower(trim(coalesce(vertical, product_type, ''))) = lower(?) AND (status = 'approved' OR status IS NULL) ORDER BY updated_at DESC LIMIT 1",
      [id, bankName, loanType, vertical]
    );
  }

  if (crmTarget && crmTarget.id) {
    const combined = Object.assign({}, crmTarget);
    for (const k of Object.keys(updates)) {
      if (updates[k] !== null && updates[k] !== undefined && updates[k] !== '') {
        combined[k] = updates[k];
      }
    }
    const finalCols = Object.assign(policyColumns(combined), {
      status: 'approved',
      rejection_reason: null,
      uploaded_by_uid: updates.uploaded_by_uid || crmTarget.uploaded_by_uid || null,
      uploaded_by_name: updates.uploaded_by_name || crmTarget.uploaded_by_name || null,
      uploaded_by_mobile: updates.uploaded_by_mobile || crmTarget.uploaded_by_mobile || null,
      updated_at: nowIso()
    });
    await updateRow(c.env, 'bank_policies', 'id', crmTarget.id, finalCols);
    await run(c.env, 'DELETE FROM bank_policies WHERE id = ?', [id]);
    return c.json({ success: true, id: crmTarget.id, merged_into_existing: true });
  }

  await updateRow(c.env, 'bank_policies', 'id', id, updates);
  return c.json({ success: true, id: id, merged_into_existing: false });
});

app.patch('/api/v1/admin/bank-policies/:id/reject', requireAdmin, async function (c) {
  await ensureBankPolicySchema(c.env);
  const id = c.req.param('id');
  let b = {};
  try { b = await readJson(c); } catch (_) {}
  await updateRow(c.env, 'bank_policies', 'id', id, { status: 'rejected', rejection_reason: b.reason || 'Policy requires revision', updated_at: nowIso() });
  return c.json({ success: true });
});

// ---------- Banker Self-Policy Management (App) ----------
app.get('/api/v1/banker/my-policy', auth, async function (c) {
  await ensureBankPolicySchema(c.env);
  const me = c.get('user');
  const userRow = await first(c.env, 'SELECT * FROM users WHERE id = ?', [me.sub]);
  const regRow = await first(c.env, 'SELECT * FROM registrations WHERE uid = ? ORDER BY created_at DESC LIMIT 1', [me.sub]);
  const mobile = (userRow && userRow.mobile) || (regRow && regRow.mobile) || me.mobile || '';
  const email = (userRow && userRow.email) || (regRow && regRow.email) || me.email || '';
  const bankName = (userRow && (userRow.company || userRow.bank_name)) || (regRow && regRow.company) || '';

  // Strictly match ONLY policies actually uploaded by this specific banker (never match
  // another banker's or admin's approved policy solely by shared bank_name).
  const rows = await all(
    c.env,
    'SELECT * FROM bank_policies WHERE uploaded_by_uid = ? OR (banker_mobile = ? AND banker_mobile IS NOT NULL AND banker_mobile != "") OR (lower(trim(coalesce(banker_official_email, ""))) = lower(trim(?)) AND ? != "") ORDER BY updated_at DESC',
    [me.sub, mobile, email, email]
  );
  const row = (rows && rows.length > 0) ? rows[0] : null;
  const bankerInfo = {
    bank_name: bankName || (row && row.bank_name) || '',
    banker_name: (userRow && userRow.name) || (regRow && regRow.name) || me.name || '',
    banker_mobile: mobile,
    banker_official_email: (row && row.banker_official_email) || (userRow && userRow.email) || (regRow && regRow.email) || me.email || '',
    banker_id_card_url: (row && row.banker_id_card_url) || (userRow && userRow.id_card_url) || (regRow && regRow.id_card_url) || '',
    office_address: (userRow && (userRow.office_address || userRow.company_address)) || (regRow && regRow.office_address) || '',
    l1_manager_name: (userRow && userRow.manager_name) || (regRow && regRow.manager_name) || '',
    l1_manager_mobile: (userRow && userRow.manager_mobile) || (regRow && regRow.manager_mobile) || '',
    l2_manager_name: (userRow && userRow.area_manager_name) || (regRow && regRow.area_manager_name) || '',
    l2_manager_mobile: (userRow && userRow.area_manager_mobile) || (regRow && regRow.area_manager_mobile) || '',
    segment: (userRow && userRow.segment) || (regRow && regRow.segment) || 'DSA'
  };
  return c.json({ policy: row || null, policies: rows || [], banker_info: bankerInfo });
});

app.post('/api/v1/banker/policy', auth, async function (c) {
  await ensureBankPolicySchema(c.env);
  const me = c.get('user');
  const b = await readJson(c);
  const userRow = await first(c.env, 'SELECT * FROM users WHERE id = ?', [me.sub]);
  const regRow = await first(c.env, 'SELECT * FROM registrations WHERE uid = ? ORDER BY created_at DESC LIMIT 1', [me.sub]);
  const lockedBankName = (userRow && (userRow.company || userRow.bank_name)) || (regRow && regRow.company) || b.bank_name || '';

  const loanType = (b.loan_type || 'Home Loan').toString().trim();
  const vertical = (b.vertical || b.product_type || 'Prime').toString().trim();

  // Find if this banker already has a pending/rejected policy for the same loan_type + vertical (or explicit id if it belongs to this banker and is not yet approved, or if updating their own record)
  let existing = null;
  if (b.id) {
    const byId = await first(c.env, 'SELECT * FROM bank_policies WHERE id = ?', [String(b.id)]);
    if (byId && (byId.status === 'pending_approval' || byId.status === 'rejected')) {
      existing = byId;
    }
  }
  if (!existing) {
    existing = await first(
      c.env,
      "SELECT * FROM bank_policies WHERE uploaded_by_uid = ? AND lower(trim(loan_type)) = lower(?) AND lower(trim(coalesce(vertical, product_type, ''))) = lower(?) AND status IN ('pending_approval', 'rejected') ORDER BY updated_at DESC LIMIT 1",
      [me.sub, loanType, vertical]
    );
  }

  // Also check if there is an approved baseline policy for this bank + loan_type + vertical so we preserve any unset fields
  let baseline = null;
  if (!existing && lockedBankName) {
    baseline = await first(
      c.env,
      "SELECT * FROM bank_policies WHERE lower(trim(bank_name)) = lower(trim(?)) AND lower(trim(loan_type)) = lower(?) AND lower(trim(coalesce(vertical, product_type, ''))) = lower(?) ORDER BY updated_at DESC LIMIT 1",
      [lockedBankName, loanType, vertical]
    );
  }

  const merged = Object.assign({}, baseline || {}, existing || {}, b || {});
  if (lockedBankName) merged.bank_name = lockedBankName;
  const officialEmail = String(
    merged.banker_official_email || merged.official_email || ''
  ).trim().toLowerCase();
  if (!officialEmail || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(officialEmail)) {
    return c.json({ error: 'Valid Official Bank Email ID is required to update bank policy.' }, 400);
  }
  const bankerIdCardUrl = String(
    merged.banker_id_card_url ||
    merged.id_card_url ||
    (userRow && userRow.id_card_url) ||
    (regRow && regRow.id_card_url) ||
    ''
  ).trim();
  if (!bankerIdCardUrl) {
    return c.json({ error: 'Banker Identity Card upload is required to update bank policy.' }, 400);
  }
  merged.banker_official_email = officialEmail;
  merged.banker_id_card_url = bankerIdCardUrl;

  const cols = policyColumns(merged);
  cols.status = 'pending_approval';
  cols.uploaded_by_uid = me.sub;
  cols.uploaded_by_name = b.banker_name || (userRow && userRow.name) || me.name || null;
  cols.uploaded_by_mobile = b.banker_mobile || (userRow && userRow.mobile) || me.mobile || null;
  cols.rejection_reason = null;

  // Sync banker bank name & ID card back to their profile/registration if newly provided.
  try {
    const profilePatch = {};
    if (b.bank_name && (!userRow || (!userRow.company && !userRow.bank_name))) {
      profilePatch.company = String(b.bank_name).trim();
      profilePatch.companyName = String(b.bank_name).trim();
    }
    if (bankerIdCardUrl && (!userRow || !userRow.id_card_url)) {
      profilePatch.idCardUrl = bankerIdCardUrl;
      await updateRow(c.env, 'users', 'id', me.sub, { id_card_url: bankerIdCardUrl, updated_at: nowIso() });
      if (regRow && regRow.id) {
        await updateRow(c.env, 'registrations', 'id', regRow.id, { id_card_url: bankerIdCardUrl });
      }
    }
    if (Object.keys(profilePatch).length > 0) {
      await mergeUserData(c.env, me.sub, profilePatch);
    }
  } catch (_) {}

  if (existing) {
    await updateRow(c.env, 'bank_policies', 'id', existing.id, cols);
    await notifyAdmins(c.env, 'Bank Policy Updated', `${cols.bank_name || 'Bank'} (${cols.loan_type || 'Loan'}) policy updated by ${cols.uploaded_by_name || 'Banker'} for CRM review.`);
    return c.json({ success: true, id: existing.id, is_update: true });
  } else {
    const id = randomId();
    await insertRow(c.env, 'bank_policies', Object.assign({ id: id }, cols));
    await notifyAdmins(c.env, 'New App Bank Policy', `${cols.bank_name || 'Bank'} (${cols.loan_type || 'Loan'}) policy uploaded by ${cols.uploaded_by_name || 'Banker'} for CRM review.`);
    return c.json({ success: true, id: id, is_update: false });
  }
});

// ---------- Convert Lead to Loan Pipeline ----------
app.post('/api/v1/referrals/:id/convert-to-loan', requireAdmin, async function (c) {
  await ensureLoanSchema(c.env);
  await ensureReferralSchema(c.env);
  const id = c.req.param('id');
  const ref = await first(c.env, 'SELECT * FROM referrals WHERE id = ?', [id]);
  if (!ref) return c.json({ error: 'Referral lead not found' }, 404);

  const b = await readJson(c);
  const loanId = randomId();
  const now = nowIso();
  const leadId = (ref.lead_id && String(ref.lead_id).trim())
    ? String(ref.lead_id).trim()
    : await generateUniqueLeadId(c.env, ref.created_at ? new Date(ref.created_at) : new Date());

  const usersRows = ref.referrer_id
    ? await all(c.env, 'SELECT id, name, role, email FROM users WHERE id = ?', [ref.referrer_id])
    : [];
  const usersById = new Map();
  for (const u of usersRows) usersById.set(u.id, u);
  const referrerName = resolveReferrerName(ref.referrer_id, usersById, null);

  const initialDocs = b.applicant_documents || (ref.document_url ? { referral_document: ref.document_url } : null);
  const loanPayload = Object.assign({}, b, {
    lead_id: leadId,
    referral_id: ref.id,
    referrer_id: ref.referrer_id || null,
    referrer_name: referrerName,
    loan_type: b.loan_type || (ref.loan_type && ref.loan_type !== 'Website Lead' ? ref.loan_type : 'Personal Loan'),
    full_name: b.full_name || ref.friend_name || '',
    mobile_number: b.mobile_number || ref.friend_mobile || '',
    email: b.email || ref.friend_email || '',
    personal_email: b.personal_email || b.email || ref.friend_email || null,
    loan_amount: b.loan_amount || ref.estimated_amount || '',
    applicant_documents: initialDocs,
    status: b.status || 'Pending'
  });

  const rowToInsert = Object.assign({ id: loanId, submitted_at: now, updated_at: now }, loanColumns(loanPayload));
  await insertRow(c.env, 'loan_applications', rowToInsert);

  const refUpdate = { status: 'Converted to Pipeline' };
  if (!ref.lead_id) refUpdate.lead_id = leadId;
  await updateRow(c.env, 'referrals', 'id', id, refUpdate);

  return c.json({ success: true, loan_id: loanId, lead_id: leadId, loan: rowToLoan(rowToInsert) });
});

// ---------- Public Website Contact Lead Entry ----------
app.post('/api/v1/contact-lead', async function (c) {
  await ensureReferralSchema(c.env);
  await ensureLoanSchema(c.env);

  const ipCheck = await checkClientIpBlocked(c);
  if (ipCheck.blocked) {
    return c.json({ error: ipCheck.permanent ? 'Access permanently blocked.' : 'Too many requests. Please try again later.' }, 429);
  }

  const b = await readJson(c);

  // Invisible honeypot fields: real visitors never fill them.
  if (b.website || b.bot_trap) {
    try {
      const tempExpiry = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
      await run(c.env, 'INSERT OR REPLACE INTO blocked_ips (ip, block_type, reason, violation_count, expires_at, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [ipCheck.ip, 'temporary', 'Contact form honeypot', 1, tempExpiry, nowIso(), nowIso()]);
    } catch (_) {}
    return c.json({ error: 'Request rejected.' }, 403);
  }

  const clientIp = ipCheck.ip;
  const fifteenMinAgo = new Date(Date.now() - 15 * 60 * 1000).toISOString();
  if (clientIp && clientIp !== 'unknown') {
    try {
      const row = await first(c.env, "SELECT COUNT(*) AS cnt FROM ip_security_logs WHERE ip = ? AND action = 'contact-lead' AND created_at >= ?", [clientIp, fifteenMinAgo]);
      if (extractCount(row) >= 10) {
        return c.json({ error: 'Too many enquiries from this network. Please try again later.' }, 429);
      }
      await run(c.env, 'INSERT INTO ip_security_logs (id, ip, email, user_agent, country, action, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [randomId(), clientIp, (b.email || '').toString().slice(0, 100), (c.req.header('user-agent') || 'Unknown').slice(0, 150), (c.req.header('cf-ipcountry') || 'IN').toUpperCase(), 'contact-lead', 'allowed', nowIso()]);
    } catch (e) {
      console.error('contact-lead rate limit warning:', e && e.message);
    }
  }

  const firstName = (b.firstName || b.first_name || '').toString().trim();
  const lastName = (b.lastName || b.last_name || '').toString().trim();
  const fullName = [firstName, lastName].filter(Boolean).join(' ') || (b.name || 'Website Visitor').toString().trim();
  const mobile = (b.mobile || b.mobile_number || '').toString().trim();
  const email = (b.email || '').toString().trim();
  const message = (b.message || '').toString().trim();
  const city = (b.city || '').toString().trim().slice(0, 100);
  const state = (b.state || '').toString().trim().slice(0, 100);
  const loanType = (b.loanType || b.loan_type || '').toString().trim().slice(0, 100);
  const loanAmount = (b.loanAmount || b.loan_amount || '').toString().trim().slice(0, 60);

  if (!fullName || !mobile) {
    return c.json({ error: 'Name and Mobile Number are required.' }, 400);
  }
  if (fullName.length > 120) return c.json({ error: 'Name is too long.' }, 400);
  const mobileDigits = mobile.replace(/\D/g, '');
  if (mobileDigits.length < 10 || mobileDigits.length > 15) {
    return c.json({ error: 'Please enter a valid mobile number.' }, 400);
  }
  if (email && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    return c.json({ error: 'Please enter a valid email address.' }, 400);
  }
  if (message.length > 2000) return c.json({ error: 'Message is too long.' }, 400);

  const tenMinAgo = new Date(Date.now() - 10 * 60 * 1000).toISOString();
  const duplicate = await first(c.env, "SELECT id, lead_id FROM referrals WHERE created_at >= ? AND (friend_mobile = ? OR (friend_email IS NOT NULL AND friend_email <> '' AND lower(friend_email) = lower(?))) LIMIT 1", [tenMinAgo, mobile, email || '']);
  if (duplicate) {
    return c.json({ success: true, lead_id: duplicate.lead_id, id: duplicate.id, duplicate: true });
  }

  const id = randomId();
  const leadId = await generateUniqueLeadId(c.env, new Date());
  const locationTag = [city, state].filter(Boolean).join(', ');
  const leadSourceLabel = locationTag
    ? `Website Location Lead (${locationTag})`
    : 'Website Contact Form';
  const resolvedLoanType = loanType || 'Website Lead';
  const resolvedEstimatedAmount = loanAmount
    ? `${loanAmount}${locationTag ? ' • ' + locationTag : ''}${message ? ' | ' + message : ''}`
    : (message ? 'Message: ' + message : 'Website Inquiry');

  await insertRow(c.env, 'referrals', {
    id: id,
    lead_id: leadId,
    referrer_id: 'website',
    friend_name: fullName,
    friend_mobile: mobile,
    friend_email: email || null,
    relationship: leadSourceLabel,
    loan_type: resolvedLoanType,
    estimated_amount: resolvedEstimatedAmount,
    document_url: null,
    consent_given: 1,
    status: 'Invited',
    created_at: nowIso()
  });

  if (isEmailConfigured(c.env)) {
    try {
      const safeName = escapeHtml(fullName);
      const safeMobile = escapeHtml(mobile);
      const safeEmail = escapeHtml(email);
      const safeLocation = escapeHtml(locationTag || 'Not specified');
      const safeLoanType = escapeHtml(resolvedLoanType);
      const safeAmount = escapeHtml(loanAmount || 'Not specified');
      const safeMessage = escapeHtml(message);
      const subjectSuffix = locationTag ? ` (${locationTag})` : '';
      await sendEmail(c.env, {
        to: 'info@dhankund.com',
        from: 'noreply@dhankund.com',
        replyTo: email || undefined,
        subject: `New website enquiry from ${fullName.replace(/[\r\n]+/g, ' ').slice(0, 100)}${subjectSuffix.replace(/[\r\n]+/g, ' ').slice(0, 60)}`,
        text: `New contact enquiry received from the Dhankund website.\n\nName: ${fullName}\nMobile: ${mobile}\nEmail: ${email}\nLocation: ${locationTag || 'Not specified'}\nLoan Type: ${resolvedLoanType}\nLoan Amount: ${loanAmount || 'Not specified'}\n\nMessage:\n${message}\n`,
        html: `<h2>New website enquiry</h2><p>A visitor submitted an enquiry on the Dhankund website.</p><p><strong>Name:</strong> ${safeName}<br/><strong>Mobile:</strong> ${safeMobile}<br/><strong>Email:</strong> ${safeEmail}<br/><strong>Location:</strong> ${safeLocation}<br/><strong>Loan Type:</strong> ${safeLoanType}<br/><strong>Loan Amount:</strong> ${safeAmount}</p><p><strong>Message:</strong></p><blockquote>${safeMessage}</blockquote>`
      });
    } catch (e) {
      console.error('Email send warning:', e.message);
    }
  }

  return c.json({ success: true, lead_id: leadId, id: id });
});
// ---------- Email / push broadcast ----------
// The CRM composer used to write a history row and send nothing. This route
// now resolves the selected audiences to real users, emails them through the
// configured provider (Resend by default) and pushes to their registered
// devices, and records what was actually delivered.
const BROADCAST_EMAIL_CAP = 100;
const BROADCAST_EMAIL_RE = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
const BROADCAST_AUDIENCE_ROLES = { dsas: 'dsa', bankers: 'banker', 'builder partners': 'partner', customers: 'customer' };

function broadcastRoles(audiences) {
  const roles = [];
  for (const raw of audiences) {
    const key = String(raw || '').trim().toLowerCase();
    let role = BROADCAST_AUDIENCE_ROLES[key];
    if (!role) {
      if (key.indexOf('dsa') >= 0) role = 'dsa';
      else if (key.indexOf('banker') >= 0) role = 'banker';
      else if (key.indexOf('builder') >= 0 || key.indexOf('partner') >= 0) role = 'partner';
      else if (key.indexOf('customer') >= 0) role = 'customer';
    }
    if (role && roles.indexOf(role) < 0) roles.push(role);
  }
  return roles;
}

let broadcastSchemaEnsured = false;
async function ensureBroadcastSchema(env) {
  if (broadcastSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS broadcast_history (
      id TEXT PRIMARY KEY,
      audiences TEXT,
      send_whatsapp INTEGER NOT NULL DEFAULT 0,
      send_email INTEGER NOT NULL DEFAULT 0,
      send_push INTEGER NOT NULL DEFAULT 0,
      subject TEXT,
      message TEXT,
      recipient_count INTEGER NOT NULL DEFAULT 0,
      email_sent INTEGER NOT NULL DEFAULT 0,
      email_failed INTEGER NOT NULL DEFAULT 0,
      email_skipped INTEGER NOT NULL DEFAULT 0,
      push_sent INTEGER NOT NULL DEFAULT 0,
      timestamp TEXT
    )`);
    const cols = await all(env, 'PRAGMA table_info(broadcast_history)');
    const names = new Set((cols || []).map(function (c) { return c.name; }));
    const newCols = ['email_sent', 'email_failed', 'email_skipped', 'push_sent'];
    for (const col of newCols) {
      if (!names.has(col)) await run(env, 'ALTER TABLE broadcast_history ADD COLUMN ' + col + ' INTEGER NOT NULL DEFAULT 0');
    }
    broadcastSchemaEnsured = true;
  } catch (err) {
    console.error('ensureBroadcastSchema warning:', err);
  }
}

function broadcastEmailHtml(message) {
  return '<div style="font-family:Arial,sans-serif;max-width:560px;margin:0 auto;padding:24px;color:#0f172a;line-height:1.6">' +
    '<h2 style="color:#093a7a;margin:0 0 16px">Dhankund</h2>' +
    '<div style="white-space:pre-wrap">' + escapeHtml(message) + '</div>' +
    '<hr style="border:none;border-top:1px solid #e2e8f0;margin:24px 0" />' +
    '<p style="color:#64748b;font-size:12px">You are receiving this because you registered with Dhankund. Reply to this email to opt out.</p>' +
    '</div>';
}

app.get('/api/v1/broadcasts', requireAdmin, async function (c) {
  await ensureBroadcastSchema(c.env);
  const rows = await all(c.env, 'SELECT * FROM broadcast_history ORDER BY timestamp DESC');
  return c.json(parseJsonList(boolify(rows, ['send_whatsapp', 'send_email', 'send_push']), 'audiences'));
});

app.post('/api/v1/broadcasts', requireAdmin, async function (c) {
  await ensureBroadcastSchema(c.env);
  const b = await readJson(c);
  const id = randomId();
  const audiences = (Array.isArray(b.audiences) ? b.audiences : []).map(function (a) { return String(a || '').trim(); }).filter(Boolean);
  const sendWhatsapp = !!b.send_whatsapp || !!b.sendWhatsapp;
  const sendEmail = !!b.send_email || !!b.sendEmail;
  const sendPush = !!b.send_push || !!b.sendPush;
  const subject = (b.subject || '').toString().trim();
  const message = (b.message || '').toString().trim();

  if (!audiences.length) return c.json({ error: 'Select at least one target audience.' }, 400);
  if (sendWhatsapp) return c.json({ error: 'WhatsApp campaigns are sent from the WhatsApp section, not this route.' }, 400);
  if (!sendEmail && !sendPush) return c.json({ error: 'Select at least one delivery channel.' }, 400);
  if (!message) return c.json({ error: 'Message body is required.' }, 400);
  if (sendEmail && !subject) return c.json({ error: 'Subject is required for an email broadcast.' }, 400);
  if (sendEmail && !isEmailConfigured(c.env)) {
    return c.json({ error: 'Email sending is not configured on this Worker.' }, 503);
  }

  const roles = broadcastRoles(audiences);
  if (!roles.length) return c.json({ error: 'Unknown target audience.' }, 400);
  const placeholders = roles.map(function () { return '?'; }).join(',');

  // Email recipients: one row per address, personalised with the user's name.
  const emailMap = new Map();
  if (sendEmail) {
    const rows = await all(c.env,
      'SELECT name, lower(email) AS email FROM users WHERE lower(role) IN (' + placeholders + ') ORDER BY created_at ASC',
      roles);
    for (const row of rows) {
      const mail = (row.email || '').toString().trim();
      if (!BROADCAST_EMAIL_RE.test(mail) || emailMap.has(mail)) continue;
      emailMap.set(mail, (row.name || '').toString().trim());
    }
  }
  const allRecipients = Array.from(emailMap.entries()).map(function (entry) { return { email: entry[0], name: entry[1] }; });
  const targets = allRecipients.slice(0, BROADCAST_EMAIL_CAP);
  let emailSent = 0;
  let emailFailed = 0;
  const errors = [];

  for (const target of targets) {
    const personalName = target.name || 'there';
    const mailSubject = subject.replace(/\{\{\s*name\s*\}\}/gi, personalName);
    const mailBody = message.replace(/\{\{\s*name\s*\}\}/gi, personalName);
    try {
      await sendEmail(c.env, {
        to: target.email,
        from: 'noreply@dhankund.com',
        replyTo: 'info@dhankund.com',
        subject: mailSubject,
        text: mailBody + '\n\nYou are receiving this because you registered with Dhankund. Reply to this email to opt out.\n',
        html: broadcastEmailHtml(mailBody)
      });
      emailSent += 1;
    } catch (e) {
      emailFailed += 1;
      if (errors.length < 5) {
        errors.push({ email: target.email, code: (e && e.code) ? String(e.code) : '', message: (e && e.message) ? String(e.message) : String(e) });
      }
      console.error('broadcast email failed for', target.email, e && e.message);
    }
  }
  const emailSkipped = allRecipients.length - targets.length;

  let pushSent = 0;
  let pushTargets = 0;
  if (sendPush) {
    const tokens = await all(c.env,
      'SELECT t.token FROM fcm_tokens t JOIN users u ON t.user_id = u.id WHERE lower(u.role) IN (' + placeholders + ')',
      roles);
    pushTargets = tokens.length;
    for (const row of tokens) {
      try {
        await sendFcm(c.env, { token: row.token, title: subject || 'Dhankund', body: message, data: {} });
        pushSent += 1;
      } catch (e) {
        console.error('broadcast push failed', e && e.message);
      }
    }
  }

  if (sendEmail && allRecipients.length === 0 && !sendPush) {
    return c.json({ error: 'No users with an email address matched the selected audiences.' }, 400);
  }
  if (sendPush && pushTargets === 0 && !sendEmail) {
    return c.json({ error: 'No registered devices matched the selected audiences.' }, 400);
  }

  const recipientCount = sendEmail ? allRecipients.length : pushTargets;
  await insertRow(c.env, 'broadcast_history', {
    id: id,
    audiences: JSON.stringify(audiences),
    send_whatsapp: 0,
    send_email: sendEmail ? 1 : 0,
    send_push: sendPush ? 1 : 0,
    subject: subject || null,
    message: message || null,
    recipient_count: recipientCount,
    email_sent: emailSent,
    email_failed: emailFailed,
    email_skipped: emailSkipped,
    push_sent: pushSent,
    timestamp: nowIso()
  });

  return c.json({
    success: true,
    id: id,
    recipients: recipientCount,
    email_sent: emailSent,
    email_failed: emailFailed,
    email_skipped: emailSkipped,
    push_sent: pushSent,
    errors: errors
  });
});
app.post('/api/v1/push', requireAdmin, async function (c) { const b = await readJson(c); if (!b.token) return c.json({ error: 'token is required' }, 400); await sendFcm(c.env, { token: String(b.token), title: b.title || '', body: b.body || '', data: b.data || {} }); return c.json({ success: true }); });


// ---------- WhatsApp Cloud API ----------
// Routes live in worker/whatsapp_routes.js so this file stays readable.
registerWhatsappRoutes(app, { auth, requireAdmin, readJson, formatLeadId, notifyAdmins });

// ---------- CRM Daily Leads ----------
registerDailyLeadsRoutes(app, {
  requireAdmin,
  requirePrimaryAdmin,
  readJson,
  isPrimaryAdminUser,
  ensureLoanSchema,
  ensureReferralSchema,
  generateUniqueLeadId,
  formatLeadId,
  loanColumns,
  rowToLoan,
});

// ---------- CRM Employee Targets & Directory ----------
registerEmployeeTargetsRoutes(app, {
  requireAdmin,
  isPrimaryAdminUser,
  readJson,
  ensureUserSchema,
});

// ---------- CRM Internal Office Chat & Staff Management ----------
registerCrmChatRoutes(app, {
  requireAdmin,
  readJson,
  ensureUserSchema,
});

// ---------- Monthly Excel (.xlsx) Reports ----------
registerMonthlyReportRoutes(app, {
  requireAdmin,
  verifyAdminRequest: async (c) => {
    const me = await _verify(c);
    return !!(me && isAdminRole(me.role));
  },
  signFileKey,
  verifyFileKey,
  readJson,
  ensureLoanSchema,
});

// ---------- Automated Mobile App Notifications (KYC/Bank & Banker Policy) ----------
registerAutoNotificationRoutes(app, {
  auth,
  requireAdmin,
  readJson,
});

// ---------- Bank/NBFC Code List, Home Promo Video & AI Loan Chat ----------
registerAppFeatureRoutes(app, {
  auth,
  requireAdmin,
  readJson,
});

// ---------- CRM Attendance, Leaves (1 Paid Sick Leave/Month) & Automatic Salary Slips ----------
registerHrAttendanceSalaryRoutes(app, {
  requireAdmin,
  requireStrictAdmin,
  isStrictAdminUser,
  verifyRequestUser: _verify,
  signFileKey,
  verifyFileKey,
  readJson,
  ensureUserSchema,
});

// ---------- Official Website Career Applications ----------
registerCareerRoutes(app, {
  requireAdmin,
  requireStrictAdmin,
  requirePrimaryAdmin,
  checkClientIpBlocked,
  extractCount,
  readJson,
  notifyAdmins,
});

// ---------- Official Website Work From Home (WFH) Job & Partner Portal ----------
registerWfhPortalRoutes(app, {
  auth,
  requireAdmin,
  readJson,
  checkClientIpBlocked,
  ensureUserSchema,
  ensureReferralSchema,
  ensureLoanSchema,
  generateUniqueLeadId,
  notifyAdmins,
});

// ---------- CRM CIBIL PDF Analyzer & Complete Excel (.xlsx) Export ----------
registerCibilAnalyzerRoutes(app, {
  requireAdmin,
  verifyAdminRequest: async (c) => {
    const me = await _verify(c);
    return !!(me && isAdminRole(me.role));
  },
  signFileKey,
  verifyFileKey,
  readJson,
});

export { WhatsappBroadcastSender, CrmChatRoom };

// Cron Trigger (every 5 minutes in wrangler.toml) restarts any campaign that
// stopped half way and dispatches daily automated mobile reminders with cooldown.
export async function scheduled(event, env, ctx) {
  ctx.waitUntil(
    Promise.allSettled([
      resumePendingBroadcasts(env, { limit: 20 }),
      runAutomatedReminders(env),
    ])
  );
}

export default app;
