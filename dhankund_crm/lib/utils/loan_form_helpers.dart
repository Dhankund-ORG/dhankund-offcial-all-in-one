/// Shared business rules for Loan Pipeline forms (Primary Applicant & Co-Applicants).

const List<String> kLoanPipelineTypes = [
  'Personal Loan',
  'Business Loan',
  'Home Loan',
  'Mortgage Loan',
  'Car Loan',
  'Commercial Vehicle Loan',
  'Credit Card',
  'CC/OD Limit',
];

const List<String> kLoanLeadStatuses = [
  'Pending Details',
  'Login done',
  'Sanctioned',
  'Partially Disbursed',
  'Disbursed but query pending',
  'Disbursed',
  'Customer Not interested',
  'Rejected',
];

const List<String> kOccupationTypes = [
  'Salaried',
  'SENP',
  'SEP',
];

const List<String> kYesNoOptions = ['Yes', 'No'];
const List<String> kModeOfSalaryOptions = ['Cash', 'Account'];
const List<String> kModeOfIncomeOptions = ['Cash', 'Account', 'Both'];

/// Returns true for all loan types EXCEPT Personal Loan and Business Loan.
/// These loan types show additional occupation-specific income proof and
/// mode-of-salary / mode-of-income options for both Applicant & Co-Applicants.
bool requiresOccupationIncomeOptions(String loanType) {
  final normalized = loanType.trim().toLowerCase();
  if (normalized == 'personal loan' || normalized == 'business loan') {
    return false;
  }
  return true;
}

/// Returns false for Personal Loan, Business Loan, and Credit Card, where
/// Property Papers must NOT appear in the required documents list.
bool requiresPropertyPapers(String loanType) {
  final normalized = loanType.trim().toLowerCase();
  if (normalized == 'personal loan' ||
      normalized == 'business loan' ||
      normalized == 'credit card') {
    return false;
  }
  return true;
}

String normalizeLoanLeadStatus(String? status) {
  if (status == null) return 'Pending Details';
  final s = status.toLowerCase().trim();
  if (s == 'pending details' || s == 'pending') return 'Pending Details';
  if (s == 'login done') return 'Login done';
  if (s == 'sanctioned' || s == 'approved') return 'Sanctioned';
  if (s == 'partially disbursed') return 'Partially Disbursed';
  if (s == 'disbursed but query pending') return 'Disbursed but query pending';
  if (s == 'disbursed') return 'Disbursed';
  if (s == 'customer not interested') return 'Customer Not interested';
  if (s == 'rejected') return 'Rejected';
  return 'Pending Details';
}

String safeLoanOccupation(dynamic raw) {
  final val = (raw ?? '').toString().trim();
  if (val == 'Salaried' || val == 'SENP' || val == 'SEP') return val;
  return 'Salaried';
}

String safeOption(dynamic raw, List<String> allowed, String fallback) {
  final val = (raw ?? '').toString().trim();
  for (final opt in allowed) {
    if (opt.toLowerCase() == val.toLowerCase()) return opt;
  }
  return fallback;
}
