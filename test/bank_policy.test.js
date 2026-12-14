import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '..');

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
    .map((t) => t.trim().toLowerCase())
    .some((t) => t === 'home loan' || t === 'mortgage loan');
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

// Helper mirror function under test
function policyColumns(b) {
  return {
    bank_name: b.bank_name || null,
    banker_name: b.banker_name || null,
    banker_mobile: b.banker_mobile || null,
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
    approved_pincodes: b.approved_pincodes || b.approvedPincodes || null,
    one_pager_policy_url: b.one_pager_policy_url || b.onePagerPolicyUrl || null,
    status: b.status || 'approved',
    uploaded_by_uid: b.uploaded_by_uid || b.uploadedByUid || null,
    uploaded_by_name: b.uploaded_by_name || b.uploadedByName || null,
    uploaded_by_mobile: b.uploaded_by_mobile || b.uploadedByMobile || null,
    rejection_reason: b.rejection_reason || b.rejectionReason || null,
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
  };
}

function extractPincodesFromText(text) {
  const pinSet = new Set();
  const regex = /(?:^|[^\d])([1-9]\d{5})(?!\d)/g;
  let m;
  while ((m = regex.exec(text)) !== null) {
    pinSet.add(m[1]);
  }
  return Array.from(pinSet);
}

test('policyColumns properly formats Home Loan & Mortgage Loan underwriting fields', () => {
  const input = {
    bank_name: 'HDFC Bank',
    banker_name: 'Rahul Sharma',
    banker_mobile: '9876543210',
    loan_type: 'Home Loan',
    vertical: 'Prime',
    segment: 'DSA',
    min_cibil: 750,
    min_ticket_size: '₹10,00,000',
    max_ticket_size: '₹5,00,00,000',
    ltv_ratio: '1L-30L: 90% | 30L-75L: 80% | >=75L: 70%',
    ltv_on_plot: '1L-30L: 80% | 30L-75L: 70% | >=75L: 70%',
    age_limit: '21 - 65 Years',
    foir_norms: '1L-7L: 60% | 7L-10L: 65% | 10L-12L: 70% | >=12L: 75%',
    existing_obligations: 'Deducted from net income',
    employment_stability: 'Min 2 years total / 1 year current company',
    repayment_tenure: 'Up to 30 Years',
    road_winding_property_funding: 'YES',
    gram_panchayat_property_funding: 'YES',
    notary_to_registry_funding: 'YES',
    gram_panchayat_patta_funding: 'YES',
    dron_patta_funding: 'YES',
    highest_ticket_size_notary: 'YES',
    high_tension_line_funding: 'NO',
    without_diversion_property_funding: 'NO',
    only_diversion_property_funding: 'YES',
    akvn_property_funding: 'YES',
    green_belt_property_funding: 'NO',
    plot_purchase: 'YES',
    plot_mortgage: 'YES',
    geo_radius: '50 KM',
    approved_pincodes: '452001, 452010, 452016',
    one_pager_policy_url: 'https://api.dhankund.com/api/v1/storage/one_pager_policies/doc.pdf',
  };

  const output = policyColumns(input);

  assert.equal(output.bank_name, 'HDFC Bank');
  assert.equal(output.loan_type, 'Home Loan');
  assert.equal(output.vertical, 'Prime');
  assert.equal(output.segment, 'DSA');
  assert.equal(output.age_limit, '21 - 65 Years');
  assert.equal(output.foir_norms, '1L-7L: 60% | 7L-10L: 65% | 10L-12L: 70% | >=12L: 75%');
  assert.equal(output.ltv_ratio, '1L-30L: 90% | 30L-75L: 80% | >=75L: 70%');
  assert.equal(output.ltv_on_plot, '1L-30L: 80% | 30L-75L: 70% | >=75L: 70%');
  assert.equal(output.repayment_tenure, 'Up to 30 Years');
  assert.equal(output.road_winding_property_funding, 'YES');
  assert.equal(output.high_tension_line_funding, 'NO');
  assert.equal(output.green_belt_property_funding, 'NO');
  assert.equal(output.plot_purchase, 'YES');
  assert.equal(output.plot_mortgage, 'YES');
  assert.equal(output.approved_pincodes, '452001, 452010, 452016');
  assert.equal(output.one_pager_policy_url, 'https://api.dhankund.com/api/v1/storage/one_pager_policies/doc.pdf');
  assert.equal(output.status, 'approved');
});

test('policyColumns handles Personal Loan policies without LTV and with salary/residence norms', () => {
  const input = {
    bank_name: 'ICICI Bank',
    loan_type: 'Personal Loan',
    ltv_ratio: null,
    max_allowed_bounces: 0,
    is_salary_slip_required: 'YES - Mandatory (अनिवार्य)',
    residence_ownership_type: 'Owned Only Required (केवल खुद का मकान)',
    approvedPincodes: '462001, 462011',
  };

  const output = policyColumns(input);

  assert.equal(output.bank_name, 'ICICI Bank');
  assert.equal(output.loan_type, 'Personal Loan');
  assert.equal(output.ltv_ratio, null);
  assert.equal(output.max_allowed_bounces, 0);
  assert.equal(output.is_salary_slip_required, 'YES - Mandatory (अनिवार्य)');
  assert.equal(output.residence_ownership_type, 'Owned Only Required (केवल खुद का मकान)');
  assert.equal(output.approved_pincodes, '462001, 462011');
});

test('policyColumns handles Business Loan policies without LTV and with business/doc norms', () => {
  const input = {
    bank_name: 'Axis Bank',
    loan_type: 'Business Loan',
    ltv_ratio: null,
    business_ownership_type: 'At least One Owned Required (Residence or Office)',
    is_gst_required: 'YES',
    is_itr_required: 'YES',
    is_udyam_required: 'YES',
    is_current_account_required: 'YES',
    bankings_considered: '6+',
  };

  const output = policyColumns(input);

  assert.equal(output.bank_name, 'Axis Bank');
  assert.equal(output.loan_type, 'Business Loan');
  assert.equal(output.ltv_ratio, null);
  assert.equal(output.business_ownership_type, 'At least One Owned Required (Residence or Office)');
  assert.equal(output.is_gst_required, 'YES');
  assert.equal(output.is_itr_required, 'YES');
  assert.equal(output.is_udyam_required, 'YES');
  assert.equal(output.is_current_account_required, 'YES');
  assert.equal(output.bankings_considered, '6+');
});

test('policyColumns supports App Uploaded Policy pending_approval workflow and admin modification merge', () => {
  const bankerSubmission = policyColumns({
    bank_name: 'State Bank of India (SBI)',
    banker_name: 'Amit Verma',
    banker_mobile: '9988776655',
    loan_type: 'Home Loan',
    geo_radius: '40 KM',
    approved_pincodes: '452001, 452002',
    one_pager_policy_url: 'https://api.dhankund.com/api/v1/storage/one_pager_policies/sbi.pdf',
    status: 'pending_approval',
    uploaded_by_uid: 'banker-uid-1',
    uploaded_by_name: 'Amit Verma',
    uploaded_by_mobile: '9988776655',
  });

  assert.equal(bankerSubmission.status, 'pending_approval');
  assert.equal(bankerSubmission.uploaded_by_uid, 'banker-uid-1');
  assert.equal(bankerSubmission.approved_pincodes, '452001, 452002');

  // Admin modifies approved_pincodes and interest_rate before approving
  const adminModifications = {
    approved_pincodes: '452001, 452002, 452010',
    interest_rate: '8.40% p.a.',
  };
  const approvedPolicy = policyColumns({
    ...bankerSubmission,
    ...adminModifications,
    status: 'approved',
    rejection_reason: null,
  });

  assert.equal(approvedPolicy.status, 'approved');
  assert.equal(approvedPolicy.bank_name, 'State Bank of India (SBI)');
  assert.equal(approvedPolicy.approved_pincodes, '452001, 452002, 452010');
  assert.equal(approvedPolicy.interest_rate, '8.40% p.a.');
  assert.equal(approvedPolicy.one_pager_policy_url, 'https://api.dhankund.com/api/v1/storage/one_pager_policies/sbi.pdf');
});

test('extractPincodesFromText extracts unique 6-digit Indian PIN codes and ignores non-pincodes', () => {
  const sampleCsv = 'City,Pincode,Phone\nIndore,452001,9876543210\nIndore Vijay Nagar,452010,000123\nBhopal,462001,452001';
  const pins = extractPincodesFromText(sampleCsv);
  assert.deepEqual(pins, ['452001', '452010', '462001']);
});

test('CRM approval merge logic merges banker updated fields into existing approved CRM banker policy', () => {
  const existingApprovedCrmPolicy = policyColumns({
    bank_name: 'HDFC Bank',
    loan_type: 'Home Loan',
    vertical: 'Prime',
    segment: 'DSA',
    min_cibil: 750,
    interest_rate: '8.50%',
    approved_pincodes: '452001, 452010',
    road_winding_property_funding: 'YES',
    status: 'approved',
  });

  const pendingBankerPolicy = policyColumns({
    bank_name: 'HDFC Bank',
    loan_type: 'Home Loan',
    vertical: 'Prime',
    banker_name: 'Vikram Singh',
    banker_mobile: '9123456780',
    interest_rate: '8.35%',
    approved_pincodes: '452001, 452010, 452016',
    plot_purchase: 'YES',
    status: 'pending_approval',
    uploaded_by_uid: 'banker-uid-99',
  });

  const adminModifications = {
    tat_days: '4 Working Days',
  };

  // Merge non-empty updated fields on top of existingApprovedCrmPolicy
  const mergedInput = { ...existingApprovedCrmPolicy };
  for (const [k, v] of Object.entries(pendingBankerPolicy)) {
    if (v !== null && v !== undefined && String(v).trim() !== '') {
      mergedInput[k] = v;
    }
  }
  for (const [k, v] of Object.entries(adminModifications)) {
    if (v !== undefined) {
      mergedInput[k] = v;
    }
  }
  const finalMergedPolicy = policyColumns({
    ...mergedInput,
    status: 'approved',
    rejection_reason: null,
  });

  assert.equal(finalMergedPolicy.status, 'approved');
  assert.equal(finalMergedPolicy.bank_name, 'HDFC Bank');
  assert.equal(finalMergedPolicy.loan_type, 'Home Loan');
  assert.equal(finalMergedPolicy.vertical, 'Prime');
  assert.equal(finalMergedPolicy.segment, 'DSA'); // Preserved from existing CRM policy
  assert.equal(finalMergedPolicy.min_cibil, 750); // Preserved from existing CRM policy
  assert.equal(finalMergedPolicy.road_winding_property_funding, 'YES'); // Preserved
  assert.equal(finalMergedPolicy.banker_name, 'Vikram Singh'); // Updated from banker
  assert.equal(finalMergedPolicy.interest_rate, '8.35%'); // Updated from banker
  assert.equal(finalMergedPolicy.approved_pincodes, '452001, 452010, 452016'); // Updated from banker
  assert.equal(finalMergedPolicy.plot_purchase, 'YES'); // Updated from banker
  assert.equal(finalMergedPolicy.tat_days, '4 Working Days'); // Updated by admin during review
  assert.equal(finalMergedPolicy.uploaded_by_uid, 'banker-uid-99');
});

test('policyColumns safely handles missing fields and defaults to null', () => {
  const output = policyColumns({});
  assert.equal(output.bank_name, null);
  assert.equal(output.loan_type, null);
  assert.equal(output.age_limit, null);
  assert.equal(output.foir_norms, null);
  assert.equal(output.ltv_on_plot, null);
  assert.equal(output.segment, null);
  assert.equal(output.approved_pincodes, null);
  assert.equal(output.one_pager_policy_url, null);
  assert.equal(output.status, 'approved');
  assert.equal(output.road_winding_property_funding, null);
  assert.equal(output.is_salary_slip_required, null);
  assert.equal(output.residence_ownership_type, null);
  assert.equal(output.business_ownership_type, null);
  assert.equal(output.is_gst_required, null);
  assert.equal(output.is_itr_required, null);
  assert.equal(output.is_udyam_required, null);
  assert.equal(output.is_current_account_required, null);
  assert.equal(output.bankings_considered, null);
});

test('multi-product loan_type policies persist cleanly and match any included product token', () => {
  const output = policyColumns({
    bank_name: 'HDFC Bank',
    loan_type: 'Home Loan, Mortgage Loan, CC/OD Limit',
    min_cibil: 720,
    ltv_ratio: '1L-30L: 90% | 30L-75L: 80% | >=75L: 70%',
  });

  assert.equal(output.loan_type, 'Home Loan, Mortgage Loan, CC/OD Limit');
  assert.equal(output.ltv_ratio, '1L-30L: 90% | 30L-75L: 80% | >=75L: 70%');

  const matchesLoanType = (policyLoanType, requested) => {
    const loanType = (requested || '').trim().toLowerCase();
    const pTypes = (policyLoanType || '')
      .toString()
      .split(',')
      .map((t) => t.trim().toLowerCase())
      .filter(Boolean);
    return !loanType || pTypes.length === 0 || pTypes.some((t) => t === loanType || t.includes(loanType) || loanType.includes(t));
  };

  assert.equal(matchesLoanType(output.loan_type, 'Home Loan'), true);
  assert.equal(matchesLoanType(output.loan_type, 'Mortgage Loan'), true);
  assert.equal(matchesLoanType(output.loan_type, 'CC/OD Limit'), true);
  assert.equal(matchesLoanType(output.loan_type, 'Personal Loan'), false);
});

test('SENP income assessment programs persist for Home Loan & Mortgage Loan only and strip for other loan types', () => {
  const samplePrograms = {
    vanilla_income: { allowed: 'YES', norms: '2-3 yrs ITR with depreciation & partner salary add-back' },
    gross_receipts_turnover: { allowed: 'YES', norms: '15% - 25% of Gross Sales' },
    itr_presumptive_44ad: { allowed: 'YES', norms: 'Sec 44AD 6%/8% profit single/double ITR' },
    banking_surrogate_abb: { allowed: 'YES', norms: '12m ABB (5,10,15,20,25 dates)' },
    banking_turnover_credit_summation: { allowed: 'YES', norms: '10% - 25% of Business Credits' },
    gst_surrogate: { allowed: 'YES', norms: '12m GSTR-3B Trading 10-15%, Services 20-30%' },
    rtr_loan_surrogate: { allowed: 'YES', norms: '12-18m bounce-free EMI track' },
    lip_cash_flow: { allowed: 'YES', norms: 'PD visit daily sales & stock assessment' },
    low_ltv_no_income: { allowed: 'NO', norms: 'Should be cleared when NO' },
  };

  const homeOut = policyColumns({
    bank_name: 'HDFC Bank',
    loan_type: 'Home Loan',
    income_assessment_programs: samplePrograms,
  });
  assert.ok(homeOut.income_assessment_programs);
  const parsedHome = JSON.parse(homeOut.income_assessment_programs);
  assert.equal(Object.keys(parsedHome).length, 9);
  assert.equal(parsedHome.vanilla_income.allowed, 'YES');
  assert.equal(parsedHome.gst_surrogate.norms, '12m GSTR-3B Trading 10-15%, Services 20-30%');
  assert.equal(parsedHome.low_ltv_no_income.allowed, 'NO');
  assert.equal(parsedHome.low_ltv_no_income.norms, '');

  const mortgageOut = policyColumns({
    bank_name: 'ICICI Bank',
    loan_type: 'Mortgage Loan',
    income_assessment_programs: JSON.stringify(samplePrograms),
  });
  assert.ok(mortgageOut.income_assessment_programs);
  assert.equal(JSON.parse(mortgageOut.income_assessment_programs).lip_cash_flow.allowed, 'YES');

  const multiOut = policyColumns({
    bank_name: 'Axis Bank',
    loan_type: 'Business Loan, Mortgage Loan',
    income_assessment_programs: samplePrograms,
  });
  assert.ok(multiOut.income_assessment_programs);

  const personalOut = policyColumns({
    bank_name: 'Kotak Bank',
    loan_type: 'Personal Loan',
    income_assessment_programs: samplePrograms,
  });
  assert.equal(personalOut.income_assessment_programs, null);

  const businessOut = policyColumns({
    bank_name: 'IDFC First',
    loan_type: 'Business Loan',
    income_assessment_programs: samplePrograms,
  });
  assert.equal(businessOut.income_assessment_programs, null);
});

test('schema.sql and worker.js include income_assessment_programs column and migration', () => {
  const schemaSql = fs.readFileSync(path.join(repoRoot, 'schema.sql'), 'utf8');
  const workerJs = fs.readFileSync(path.join(repoRoot, 'worker.js'), 'utf8');

  assert.match(schemaSql, /income_assessment_programs\s+TEXT/);
  assert.match(workerJs, /'income_assessment_programs'/);
  assert.match(workerJs, /function\s+normalizeIncomeAssessmentPrograms\s*\(/);
  for (const key of SENP_INCOME_PROGRAM_KEYS) {
    assert.ok(workerJs.includes(`'${key}'`), `worker.js missing SENP program key ${key}`);
  }
});
