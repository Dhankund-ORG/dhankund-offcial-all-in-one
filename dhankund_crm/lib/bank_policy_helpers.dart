import 'package:flutter/material.dart';

const List<String> bankPolicyLoanCategories = [
  'Personal Loan',
  'Business Loan',
  'Home Loan',
  'Mortgage Loan',
  'Car Loan',
  'Commercial Vehicle Loan',
  'CC/OD Limit',
];

/// Standard corporate fintech color tokens shared across Banker Policies
/// and App Uploaded Policies so every detail badge stays crisp and readable
/// on the light corporate surface without clashing neon colors.
class PolicyPalette {
  // Primary Corporate Navy / Indigo (bank headers, loan categories)
  static const Color primaryFg = Color(0xFF1E3A8A);
  static const Color primaryBg = Color(0xFFEEF2FF);
  static const Color primaryBorder = Color(0xFFC7D2FE);

  // Secondary Brand Slate-Blue (vertical / segment metadata)
  static const Color infoFg = Color(0xFF1E40AF);
  static const Color infoBg = Color(0xFFEFF6FF);
  static const Color infoBorder = Color(0xFFBFDBFE);

  // Neutral Slate (standard underwriting parameters: Ticket, ROI, LTV, Fees, TAT, etc.)
  static const Color neutralFg = Color(0xFF1E293B);
  static const Color neutralMuted = Color(0xFF475569);
  static const Color neutralBg = Color(0xFFF8FAFC);
  static const Color neutralBorder = Color(0xFFCBD5E1);

  // Semantic Positive (YES, Allowed, Approved, Attached)
  static const Color positiveFg = Color(0xFF065F46);
  static const Color positiveBg = Color(0xFFECFDF5);
  static const Color positiveBorder = Color(0xFFA7F3D0);

  // Semantic Caution / Pending (Pending Review, Caution)
  static const Color cautionFg = Color(0xFF92400E);
  static const Color cautionBg = Color(0xFFFFFBEB);
  static const Color cautionBorder = Color(0xFFFDE68A);

  // Semantic Negative / Restricted (NO, Restricted)
  static const Color negativeFg = Color(0xFF9F1239);
  static const Color negativeBg = Color(0xFFFFF1F2);
  static const Color negativeBorder = Color(0xFFFECDD3);

  static const Color cardBorder = Color(0xFFE2E8F0);
  static const Color subtleSurface = Color(0xFFF8FAFC);
}

class BankPolicySummary {
  final int totalPolicies;
  final int activeBanksCount;
  final List<String> bankNames;
  final double? maxPropertyLtvPercent;
  final int securedPoliciesCount;
  final int mProfileSupportedCount;
  final double? minTicketRupees;
  final double? maxTicketRupees;

  const BankPolicySummary({
    required this.totalPolicies,
    required this.activeBanksCount,
    required this.bankNames,
    required this.maxPropertyLtvPercent,
    required this.securedPoliciesCount,
    required this.mProfileSupportedCount,
    required this.minTicketRupees,
    required this.maxTicketRupees,
  });

  String get activeBanksLabel =>
      activeBanksCount == 1 ? '1 Bank' : '$activeBanksCount Banks';

  String get activeBanksSubtitle {
    if (bankNames.isEmpty) return 'No partner banks added yet';
    final shown = bankNames.take(3).join(', ');
    final extra = bankNames.length - 3;
    if (extra > 0) return '$shown +$extra more ($totalPolicies policies)';
    return '$shown ($totalPolicies policies)';
  }

  String get maxLtvLabel {
    if (maxPropertyLtvPercent == null) return 'N/A';
    final v = maxPropertyLtvPercent!;
    final formatted = v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
    return 'Up to $formatted% LTV';
  }

  String get maxLtvSubtitle => securedPoliciesCount == 0
      ? 'No LTV policies listed'
      : '$securedPoliciesCount secured / property ${securedPoliciesCount == 1 ? 'policy' : 'policies'}';

  String get mProfileLabel => '$mProfileSupportedCount / $totalPolicies Policies';

  String get mProfileSubtitle {
    if (totalPolicies == 0) return 'No policies available';
    final pct = ((mProfileSupportedCount / totalPolicies) * 100).round();
    return '$pct% minority segment acceptance';
  }

  String get ticketRangeLabel {
    if (minTicketRupees == null && maxTicketRupees == null) return 'N/A';
    if (minTicketRupees != null && maxTicketRupees != null) {
      return '${formatCompactRupees(minTicketRupees!)} to ${formatCompactRupees(maxTicketRupees!)}';
    }
    if (minTicketRupees != null) return 'From ${formatCompactRupees(minTicketRupees!)}';
    return 'Up to ${formatCompactRupees(maxTicketRupees!)}';
  }

  String get ticketRangeSubtitle => totalPolicies == 0
      ? 'Add policies to view range'
      : 'Across $totalPolicies active ${totalPolicies == 1 ? 'policy' : 'policies'}';
}

/// Parses an Indian currency ticket string (e.g. `₹1,00,000`, `50K`, `25 Lakh`, `5 Cr`)
/// into rupees. Returns null if no numeric amount is present.
double? parseIndianRupeeAmount(dynamic raw) {
  if (raw == null) return null;
  if (raw is num) return raw > 0 ? raw.toDouble() : null;
  final text = raw.toString().trim().toLowerCase().replaceAll(',', '');
  if (text.isEmpty) return null;
  final match = RegExp(r'(\d+(?:\.\d+)?)\s*(cr|crore|crores|l|lac|lacs|lakh|lakhs|k|thousand)?')
      .firstMatch(text);
  if (match == null) return null;
  final numVal = double.tryParse(match.group(1) ?? '');
  if (numVal == null || numVal <= 0) return null;
  final unit = match.group(2) ?? '';
  if (unit == 'cr' || unit == 'crore' || unit == 'crores') return numVal * 10000000;
  if (unit == 'l' || unit == 'lac' || unit == 'lacs' || unit == 'lakh' || unit == 'lakhs') {
    return numVal * 100000;
  }
  if (unit == 'k' || unit == 'thousand') return numVal * 1000;
  return numVal;
}

String formatCompactRupees(double rupees) {
  String trimZero(double val) {
    final s = val.toStringAsFixed(val == val.roundToDouble() ? 0 : 1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  if (rupees >= 10000000) {
    return '₹${trimZero(rupees / 10000000)} Cr';
  }
  if (rupees >= 100000) {
    return '₹${trimZero(rupees / 100000)}L';
  }
  if (rupees >= 1000) {
    return '₹${trimZero(rupees / 1000)}K';
  }
  return '₹${rupees.round()}';
}

double? extractMaxPercentage(dynamic raw) {
  if (raw == null) return null;
  final text = raw.toString();
  if (text.trim().isEmpty) return null;
  double? highest;
  for (final m in RegExp(r'(\d+(?:\.\d+)?)\s*%').allMatches(text)) {
    final v = double.tryParse(m.group(1) ?? '');
    if (v != null && v > 0 && v <= 100) {
      if (highest == null || v > highest) highest = v;
    }
  }
  return highest;
}

BankPolicySummary computeBankPolicySummary(List<Map<String, dynamic>> policies) {
  final Map<String, String> uniqueBanks = {};
  double? maxLtv;
  int securedCount = 0;
  int mProfileYes = 0;
  double? minTicket;
  double? maxTicket;

  for (final p in policies) {
    final rawBank = (p['bank_name'] ?? '').toString().trim();
    if (rawBank.isNotEmpty) {
      uniqueBanks.putIfAbsent(rawBank.toLowerCase(), () => rawBank);
    }

    final categories = parseLoanCategories(p['loan_type']);
    final ltvPercent = extractMaxPercentage(p['ltv_ratio']) ?? extractMaxPercentage(p['ltv_on_plot']);
    if (!isStrictlyUnsecuredCategories(categories) && ltvPercent != null) {
      securedCount += 1;
      if (maxLtv == null || ltvPercent > maxLtv) {
        maxLtv = ltvPercent;
      }
    }

    final mVal = (p['m_profile_allowed'] ?? '').toString().trim().toUpperCase();
    if (mVal == 'YES' || mVal.startsWith('YES')) {
      mProfileYes += 1;
    }

    final minAmt = parseIndianRupeeAmount(p['min_ticket_size']);
    final maxAmt = parseIndianRupeeAmount(p['max_ticket_size']) ??
        parseIndianRupeeAmount(p['max_loan_amount']);
    if (minAmt != null && (minTicket == null || minAmt < minTicket)) {
      minTicket = minAmt;
    }
    if (maxAmt != null && (maxTicket == null || maxAmt > maxTicket)) {
      maxTicket = maxAmt;
    }
  }

  return BankPolicySummary(
    totalPolicies: policies.length,
    activeBanksCount: uniqueBanks.length,
    bankNames: uniqueBanks.values.toList(),
    maxPropertyLtvPercent: maxLtv,
    securedPoliciesCount: securedCount,
    mProfileSupportedCount: mProfileYes,
    minTicketRupees: minTicket,
    maxTicketRupees: maxTicket,
  );
}

bool policyMatchesProductTier(Map<String, dynamic> policy, String selectedTier) {
  final target = selectedTier.trim().toLowerCase();
  if (target.isEmpty || target == 'all') return true;
  final productType = (policy['product_type'] ?? '').toString().trim().toLowerCase();
  final vertical = (policy['vertical'] ?? '').toString().trim().toLowerCase();
  return productType == target || vertical == target;
}

bool policyMatchesChannelSegment(Map<String, dynamic> policy, String selectedSegment) {
  final target = selectedSegment.trim().toLowerCase();
  if (target.isEmpty || target == 'all') return true;
  final segment = (policy['segment'] ?? '').toString().trim().toLowerCase();
  final vertical = (policy['vertical'] ?? '').toString().trim().toLowerCase();
  return segment == target || (segment.isEmpty && vertical == target);
}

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
