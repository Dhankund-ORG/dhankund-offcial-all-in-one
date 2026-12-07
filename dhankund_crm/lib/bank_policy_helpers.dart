const List<String> bankPolicyLoanCategories = [
  'Personal Loan',
  'Business Loan',
  'Home Loan',
  'Mortgage Loan',
  'Car Loan',
  'Commercial Vehicle Loan',
  'CC/OD Limit',
];

/// Parses a single or comma-separated `loan_type` value into normalized, unique category names.
List<String> parseLoanCategories(dynamic rawValue) {
  if (rawValue == null) return [];
  final raw = rawValue.toString().trim();
  if (raw.isEmpty) return [];
  final List<String> result = [];
  for (final part in raw.split(',')) {
    final trimmed = part.trim();
    if (trimmed.isEmpty) continue;
    final canonical = bankPolicyLoanCategories.firstWhere(
      (c) => c.toLowerCase() == trimmed.toLowerCase(),
      orElse: () => trimmed,
    );
    if (!result.any((e) => e.toLowerCase() == canonical.toLowerCase())) {
      result.add(canonical);
    }
  }
  return result;
}

/// Joins selected categories into a normalized comma-separated string for storage in `bank_policies.loan_type`.
String serializeLoanCategories(List<String> categories) {
  final List<String> unique = [];
  for (final cat in categories) {
    final trimmed = cat.trim();
    if (trimmed.isEmpty) continue;
    final canonical = bankPolicyLoanCategories.firstWhere(
      (c) => c.toLowerCase() == trimmed.toLowerCase(),
      orElse: () => trimmed,
    );
    if (!unique.any((e) => e.toLowerCase() == canonical.toLowerCase())) {
      unique.add(canonical);
    }
  }
  return unique.join(', ');
}

/// Returns true when a policy's `loan_type` (single or multi-product) matches [targetCategory].
bool policyMatchesLoanCategory(dynamic rawPolicyLoanType, String targetCategory) {
  final target = targetCategory.trim().toLowerCase();
  if (target.isEmpty || target == 'all') return true;
  final categories = parseLoanCategories(rawPolicyLoanType);
  if (categories.isEmpty) return false;
  return categories.any((cat) {
    final c = cat.toLowerCase();
    return c == target || target.contains(c) || c.contains(target);
  });
}

bool hasHomeOrMortgageCategory(List<String> categories) {
  return categories.any((t) {
    final l = t.toLowerCase();
    return l == 'home loan' || l == 'mortgage loan';
  });
}

bool hasPersonalLoanCategory(List<String> categories) {
  return categories.any((t) => t.toLowerCase() == 'personal loan');
}

bool hasBusinessLoanCategory(List<String> categories) {
  return categories.any((t) {
    final l = t.toLowerCase();
    return l == 'business loan' || l == 'cc/od limit';
  });
}

/// LTV ratio is hidden only when every selected product is strictly unsecured (Personal Loan / Business Loan).
bool isStrictlyUnsecuredCategories(List<String> categories) {
  if (categories.isEmpty) return false;
  return categories.every((t) {
    final l = t.toLowerCase();
    return l == 'personal loan' || l == 'business loan';
  });
}
