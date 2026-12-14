import 'dart:convert';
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

/// Specification for a SENP (Self-Employed Non-Professional) income calculation
/// or surrogate eligibility program offered for Home Loan & Mortgage Loan policies.
class SenpIncomeProgramSpec {
  final String key;
  final String group; // 'income_based' | 'surrogate'
  final String title;
  final String shortLabel;
  final String hindiLabel;
  final String description;
  final String normHint;
  final String defaultAllowed;

  const SenpIncomeProgramSpec({
    required this.key,
    required this.group,
    required this.title,
    required this.shortLabel,
    required this.hindiLabel,
    required this.description,
    required this.normHint,
    this.defaultAllowed = 'NO',
  });
}

const List<SenpIncomeProgramSpec> senpIncomeProgramSpecs = [
  // 1. Income-Based / Financial Programs
  SenpIncomeProgramSpec(
    key: 'vanilla_income',
    group: 'income_based',
    title: 'Vanilla Income / Cash Profit Program',
    shortLabel: 'Vanilla Income / Cash Profit',
    hindiLabel: 'वैनीला इनकम / कैश प्रॉफिट प्रोग्राम (ITR, P&L व Add-backs + FOIR)',
    description:
        '2–3 yrs ITR, Balance Sheet & P&L; Net Profit + Depreciation + Partner Salary + Interest add-backs with FOIR.',
    normHint: 'e.g. 2-3 yrs ITR, Net Profit + Depreciation + Partner Salary + Interest (FOIR)',
    defaultAllowed: 'YES',
  ),
  SenpIncomeProgramSpec(
    key: 'gross_receipts_turnover',
    group: 'income_based',
    title: 'Gross Receipts / Turnover Program',
    shortLabel: 'Gross Receipts / Turnover',
    hindiLabel: 'ग्रॉस रिसीप्ट्स / टर्नओवर प्रोग्राम (सालाना टर्नओवर का तय प्रतिशत)',
    description:
        'Eligibility based on a fixed percentage (typically 15%–25%) of annual Gross Sales / Turnover instead of Net Profit.',
    normHint: 'e.g. 15% to 25% of Annual Gross Sales / Turnover',
  ),
  SenpIncomeProgramSpec(
    key: 'itr_presumptive_44ad',
    group: 'income_based',
    title: 'ITR Presumptive Program (Section 44AD)',
    shortLabel: 'ITR Presumptive (Sec 44AD)',
    hindiLabel: 'ITR प्रिजम्प्टिव प्रोग्राम — धारा 44AD (बिना ऑडिट, 6%/8% प्रॉफिट)',
    description:
        'For non-audited small businesses filing Single/Double ITR under Section 44AD showing 6% or 8% profit on turnover.',
    normHint: 'e.g. Single / Double ITR under Sec 44AD (6% digital / 8% cash profit)',
  ),

  // 2. Surrogate Programs
  SenpIncomeProgramSpec(
    key: 'banking_surrogate_abb',
    group: 'surrogate',
    title: 'Banking Surrogate (ABB - Average Bank Balance)',
    shortLabel: 'Banking Surrogate (ABB)',
    hindiLabel: 'बैंकिंग सरोगेट — औसत बैंक बैलेंस (6–12 माह ABB बनाम EMI)',
    description:
        'Based on 6–12 months Current/Savings Average Bank Balance (5th/10th/15th/20th/25th dates) compared against proposed EMI.',
    normHint: 'e.g. 6-12 months ABB (5/10/15/20/25 dates), min 1.5x-2x EMI coverage',
  ),
  SenpIncomeProgramSpec(
    key: 'banking_turnover_credit_summation',
    group: 'surrogate',
    title: 'Banking Turnover (Credit Summation) Program',
    shortLabel: 'Banking Turnover (Credit Sum)',
    hindiLabel: 'बैंकिंग टर्नओवर / क्रेडिट समेशन प्रोग्राम (कुल बिजनेस क्रेडिट का 10%–25%)',
    description:
        'Total Business Credits in bank account; a fixed share (typically 10%–25%) considered with negligible cheque bounces.',
    normHint: 'e.g. 10% to 25% of Total Business Credits, zero/low cheque returns',
  ),
  SenpIncomeProgramSpec(
    key: 'gst_surrogate',
    group: 'surrogate',
    title: 'GST Surrogate Program',
    shortLabel: 'GST Surrogate (GSTR-3B)',
    hindiLabel: 'GST सरोगेट प्रोग्राम (12 माह GSTR-3B टर्नओवर व श्रेणी मार्जिन)',
    description:
        'Based on last 12 months GSTR-3B turnover with category margin (Trading 10–15%, Manufacturing 15–20%, Services 20–30%).',
    normHint: 'e.g. 12m GSTR-3B: Trading 10-15%, Manufacturing 15-20%, Services 20-30%',
  ),
  SenpIncomeProgramSpec(
    key: 'rtr_loan_surrogate',
    group: 'surrogate',
    title: 'RTR (Repayment Track Record) / Loan Surrogate',
    shortLabel: 'RTR / Loan Surrogate',
    hindiLabel: 'RTR / लोन सरोगेट (12–18 माह बिना बाउंस पुरानी EMI ट्रैक आधारित)',
    description:
        'Existing HL/Car/Business Loan with 12–18+ months bounce-free EMI track record used to sanction new loan or top-up.',
    normHint: 'e.g. Min 12-18 months bounce-free EMI track, multiplier up to 1.5x-2x',
  ),
  SenpIncomeProgramSpec(
    key: 'lip_cash_flow',
    group: 'surrogate',
    title: 'LIP (Liquid Income Program) / Cash Flow Assessment',
    shortLabel: 'LIP / Cash Flow Assessment',
    hindiLabel: 'LIP / कैश फ्लो आकलन (क्रेडिट मैनेजर PD विजिट — बिक्री, स्टॉक व खर्च)',
    description:
        'Home Loan & LAP specific PD (Personal Discussion) at shop/factory assessing daily sales, stock and operating expenses.',
    normHint: 'e.g. Credit Manager PD at shop/factory; assessed net cash margin',
  ),
  SenpIncomeProgramSpec(
    key: 'low_ltv_no_income',
    group: 'surrogate',
    title: 'Low LTV (Loan-to-Value) / No Income Proof Program',
    shortLabel: 'Low LTV / No Income Proof',
    hindiLabel: 'लो LTV / बिना इनकम प्रूफ प्रोग्राम (प्रॉपर्टी मार्केट वैल्यू का 40%–55%)',
    description:
        'Property value-driven sanction without formal income documents at conservative LTV (typically 40%–55% of market value).',
    normHint: 'e.g. 40% to 55% LTV on property market value, no formal income proof',
  ),
];

/// Parses `bank_policies.income_assessment_programs` (JSON string or Map) into a
/// complete map keyed by each [SenpIncomeProgramSpec.key] with `allowed` ('YES'|'NO')
/// and `norms` (String). When [useDefaultsIfEmpty] is true and no stored value exists,
/// spec defaults are used (useful when creating a new HL/LAP policy).
Map<String, Map<String, String>> parseIncomeAssessmentPrograms(
  dynamic raw, {
  bool useDefaultsIfEmpty = false,
}) {
  Map<String, dynamic> decoded = {};
  if (raw is Map) {
    decoded = raw.map((k, v) => MapEntry(k.toString(), v));
  } else if (raw is String && raw.trim().isNotEmpty) {
    try {
      final parsed = jsonDecode(raw);
      if (parsed is Map) {
        decoded = parsed.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {}
  }

  final bool hasStored = decoded.isNotEmpty;
  final Map<String, Map<String, String>> result = {};
  for (final spec in senpIncomeProgramSpecs) {
    final entry = decoded[spec.key];
    String allowed = (!hasStored && useDefaultsIfEmpty) ? spec.defaultAllowed : 'NO';
    String norms = '';
    if (entry is String) {
      allowed = entry.trim().toUpperCase() == 'YES' ? 'YES' : 'NO';
    } else if (entry is bool) {
      allowed = entry ? 'YES' : 'NO';
    } else if (entry is Map) {
      final rawAllowed = entry['allowed'] ?? entry['enabled'];
      if (rawAllowed is bool) {
        allowed = rawAllowed ? 'YES' : 'NO';
      } else if (rawAllowed != null) {
        allowed = rawAllowed.toString().trim().toUpperCase() == 'YES' ? 'YES' : 'NO';
      }
      final rawNorms = entry['norms'] ?? entry['remarks'];
      if (rawNorms != null) {
        norms = rawNorms.toString().trim();
      }
    }
    result[spec.key] = {
      'allowed': allowed,
      'norms': allowed == 'YES' ? norms : '',
    };
  }
  return result;
}

/// Serializes the SENP income program map into a clean JSON string for storage in
/// `bank_policies.income_assessment_programs`.
String serializeIncomeAssessmentPrograms(Map<String, Map<String, String>> programs) {
  final Map<String, Map<String, String>> cleaned = {};
  for (final spec in senpIncomeProgramSpecs) {
    final entry = programs[spec.key];
    final isYes = (entry?['allowed'] ?? 'NO').toUpperCase() == 'YES';
    final norms = isYes ? (entry?['norms'] ?? '').trim() : '';
    cleaned[spec.key] = {
      'allowed': isYes ? 'YES' : 'NO',
      'norms': norms,
    };
  }
  return jsonEncode(cleaned);
}

int countEnabledIncomePrograms(dynamic raw) {
  if (raw == null || raw.toString().trim().isEmpty) return 0;
  final parsed = parseIncomeAssessmentPrograms(raw);
  return parsed.values.where((v) => v['allowed'] == 'YES').length;
}

String incomeProgramsSearchText(dynamic raw) {
  if (raw == null || raw.toString().trim().isEmpty) return '';
  final parsed = parseIncomeAssessmentPrograms(raw);
  final parts = <String>[];
  for (final spec in senpIncomeProgramSpecs) {
    final entry = parsed[spec.key];
    if (entry != null && entry['allowed'] == 'YES') {
      parts.add(spec.title);
      parts.add(spec.shortLabel);
      parts.add(spec.hindiLabel);
      if ((entry['norms'] ?? '').isNotEmpty) {
        parts.add(entry['norms']!);
      }
    }
  }
  return parts.join(' ').toLowerCase();
}
