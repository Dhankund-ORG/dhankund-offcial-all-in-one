export const B2B_PARTNER_ROLES = ['partner', 'connector', 'builder', 'broker'];
export const B2B_ALL_ROLES = ['dsa', 'banker', ...B2B_PARTNER_ROLES];

export function normalizeB2bRole(rawRole) {
  const r = String(rawRole || '').trim().toLowerCase();
  if (!r) return 'partner';
  if (r === 'dsa' || r.includes('dsa')) return 'dsa';
  if (r === 'banker' || r.includes('bank')) return 'banker';
  if (r === 'customer') return 'customer';
  if (r.includes('connector')) return 'connector';
  if (r.includes('builder')) return 'builder';
  if (r.includes('broker')) return 'broker';
  if (r.includes('partner')) return 'partner';
  return 'partner';
}

export function isB2bRegistrationRole(role) {
  const r = String(role || '').trim().toLowerCase();
  if (!r || r === 'customer' || r === 'admin' || r === 'staff') return false;
  return B2B_ALL_ROLES.includes(normalizeB2bRole(r));
}

export function expandRegistrationQueryRoles(requestedRole) {
  const r = String(requestedRole || '').trim().toLowerCase();
  if (!r || r === 'all') return [...B2B_ALL_ROLES];
  if (r === 'dsa') return ['dsa'];
  if (r === 'banker') return ['banker'];
  if (B2B_PARTNER_ROLES.includes(r) || r.includes('partner') || r.includes('connector') || r.includes('builder') || r.includes('broker')) {
    return [...B2B_PARTNER_ROLES];
  }
  return [r];
}

export function buildRegistrationColumnsFromUser(userRow, { safeJson, nowIso, randomId }) {
  const data = safeJson(userRow.data, {});
  const pick = (col, key) => {
    const cVal = userRow[col];
    if (cVal != null && String(cVal).trim() !== '') return cVal;
    const dVal = data[key];
    if (dVal != null && String(dVal).trim() !== '') return dVal;
    return null;
  };
  const role = normalizeB2bRole(userRow.role || data.role);
  const createdAt = userRow.created_at || data.createdAt || nowIso();
  const id = randomId();
  const regData = Object.assign({}, data, {
    uid: userRow.id,
    email: userRow.email || data.email || null,
    role: role,
    name: pick('name', 'name') || '',
    mobile: pick('mobile', 'mobile') || '',
    timestamp: createdAt,
    signupOnly: !(userRow.profile_completed === 1 || userRow.profile_completed === true || data.profileCompleted === true),
    syncedFromUser: true,
  });
  delete regData.id;
  delete regData.status;
  delete regData.password_hash;
  delete regData.firebasePasswordHash;
  delete regData.firebaseSalt;

  return {
    id: id,
    uid: userRow.id,
    role: role,
    status: 'pending',
    name: pick('name', 'name'),
    mobile: pick('mobile', 'mobile'),
    email: userRow.email || data.email || null,
    gender: pick('gender', 'gender'),
    company: pick('company', 'company') || pick('company', 'companyName'),
    address: pick('address', 'address'),
    current_experience: pick('current_experience', 'currentExp') || pick('current_experience', 'currentExperience'),
    total_experience: pick('total_experience', 'totalExp') || pick('total_experience', 'totalExperience'),
    segment: pick('segment', 'segment'),
    profession: pick('profession', 'profession'),
    about: pick('about', 'about'),
    partner_name: pick('partner_name', 'partnerName'),
    partner_mobile: pick('partner_mobile', 'partnerMobile'),
    gumasta_url: pick('gumasta_url', 'gumastaUrl'),
    id_card_url: pick('id_card_url', 'idCardUrl'),
    manager_name: pick('manager_name', 'managerName'),
    manager_mobile: pick('manager_mobile', 'managerMobile'),
    area_manager_name: pick('area_manager_name', 'areaManagerName'),
    area_manager_mobile: pick('area_manager_mobile', 'areaManagerMobile'),
    nominee_name: pick('nominee_name', 'nomineeName'),
    office_address: pick('office_address', 'officeAddress') || pick('company_address', 'companyAddress'),
    data: JSON.stringify(regData),
    created_at: createdAt,
  };
}

export async function syncMissingB2bRegistrations(env, deps) {
  const { all, insertRow, safeJson, nowIso, randomId } = deps;
  const placeholders = B2B_ALL_ROLES.map(() => '?').join(', ');
  const [b2bUsers, existingRegs] = await Promise.all([
    all(env, `SELECT * FROM users WHERE lower(trim(coalesce(role, ''))) IN (${placeholders})`, B2B_ALL_ROLES),
    all(env, 'SELECT uid, lower(trim(coalesce(email, ""))) AS email_l FROM registrations'),
  ]);

  const seenUids = new Set();
  const seenEmails = new Set();
  for (const r of existingRegs || []) {
    if (r.uid) seenUids.add(String(r.uid));
    if (r.email_l) seenEmails.add(String(r.email_l));
  }

  let inserted = 0;
  for (const user of b2bUsers || []) {
    if (!user || !user.id) continue;
    const uid = String(user.id);
    const emailL = String(user.email || '').trim().toLowerCase();
    if (seenUids.has(uid) || (emailL && seenEmails.has(emailL))) continue;
    const cols = buildRegistrationColumnsFromUser(user, { safeJson, nowIso, randomId });
    await insertRow(env, 'registrations', cols);
    seenUids.add(uid);
    if (emailL) seenEmails.add(emailL);
    inserted += 1;
  }
  return inserted;
}

const PROFILE_TO_REG_COLUMNS = {
  name: 'name',
  mobile: 'mobile',
  gender: 'gender',
  company: 'company',
  companyName: 'company',
  address: 'address',
  officeAddress: 'office_address',
  companyAddress: 'office_address',
  currentExp: 'current_experience',
  currentExperience: 'current_experience',
  totalExp: 'total_experience',
  totalExperience: 'total_experience',
  segment: 'segment',
  profession: 'profession',
  about: 'about',
  partnerName: 'partner_name',
  partnerMobile: 'partner_mobile',
  gumastaUrl: 'gumasta_url',
  idCardUrl: 'id_card_url',
  managerName: 'manager_name',
  managerMobile: 'manager_mobile',
  areaManagerName: 'area_manager_name',
  areaManagerMobile: 'area_manager_mobile',
  nomineeName: 'nominee_name',
};

export async function syncProfilePatchToRegistration(env, uid, patch, deps) {
  const { first, updateRow, safeJson, nowIso } = deps;
  if (!uid || !patch || typeof patch !== 'object') return false;
  const reg = await first(env, 'SELECT * FROM registrations WHERE uid = ? ORDER BY created_at DESC LIMIT 1', [uid]);
  if (!reg) return false;

  const updates = {};
  const existingData = safeJson(reg.data, {});
  let changed = false;

  for (const key of Object.keys(patch)) {
    const col = PROFILE_TO_REG_COLUMNS[key];
    if (!col) continue;
    const val = patch[key];
    const cleanVal = (val === null || val === '') ? null : String(val);
    updates[col] = cleanVal;
    existingData[key] = cleanVal;
    changed = true;
  }

  if (!changed) return false;
  existingData.updatedAt = nowIso();
  updates.data = JSON.stringify(existingData);
  await updateRow(env, 'registrations', 'id', reg.id, updates);
  return true;
}
