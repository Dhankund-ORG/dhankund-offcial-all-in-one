import 'dart:math' as math;

/// Pure client-side helper matching the backend incentive calculation engine
/// in `worker/hr_attendance_salary.js` for the 3 official Dhankund
/// Bumper Incentive Dhamaka structures.
class IncentiveCategoryConfig {
  final String category;
  final String shortLabel;
  final String title;
  final String subtitle;
  final String loanScope;
  final double minTargetAmount;
  final double bumperIncentive;
  final double unsecuredRatePct;
  final double securedRatePct;
  final bool requireBothSecuredUnsecured;
  final String defaultAssetPath;
  final String? posterImageUrl;
  final String notes;
  final String exampleSummary;

  const IncentiveCategoryConfig({
    required this.category,
    required this.shortLabel,
    required this.title,
    required this.subtitle,
    required this.loanScope,
    required this.minTargetAmount,
    required this.bumperIncentive,
    required this.unsecuredRatePct,
    required this.securedRatePct,
    required this.requireBothSecuredUnsecured,
    required this.defaultAssetPath,
    this.posterImageUrl,
    required this.notes,
    required this.exampleSummary,
  });

  IncentiveCategoryConfig copyWithApiMap(Map<String, dynamic> m) {
    return IncentiveCategoryConfig(
      category: category,
      shortLabel: shortLabel,
      title: (m['title']?.toString().trim().isNotEmpty ?? false)
          ? m['title'].toString().trim()
          : title,
      subtitle: (m['subtitle']?.toString().trim().isNotEmpty ?? false)
          ? m['subtitle'].toString().trim()
          : subtitle,
      loanScope: (m['loan_scope']?.toString().trim().isNotEmpty ?? false)
          ? m['loan_scope'].toString().trim()
          : loanScope,
      minTargetAmount: (m['min_target_amount'] as num?)?.toDouble() ?? minTargetAmount,
      bumperIncentive: (m['bumper_incentive'] as num?)?.toDouble() ?? bumperIncentive,
      unsecuredRatePct: (m['unsecured_rate_pct'] as num?)?.toDouble() ?? unsecuredRatePct,
      securedRatePct: (m['secured_rate_pct'] as num?)?.toDouble() ?? securedRatePct,
      requireBothSecuredUnsecured: m['require_both_secured_unsecured'] != null
          ? ((m['require_both_secured_unsecured'] == true) ||
              (m['require_both_secured_unsecured'] is num &&
                  (m['require_both_secured_unsecured'] as num) != 0))
          : requireBothSecuredUnsecured,
      defaultAssetPath: defaultAssetPath,
      posterImageUrl: (m['poster_image_url']?.toString().trim().isNotEmpty ?? false)
          ? m['poster_image_url'].toString().trim()
          : posterImageUrl,
      notes: (m['notes']?.toString().trim().isNotEmpty ?? false)
          ? m['notes'].toString().trim()
          : notes,
      exampleSummary: exampleSummary,
    );
  }
}

class IncentivePreviewResult {
  final String category;
  final double unsecuredDisbursement;
  final double securedDisbursement;
  final double eligibleDisbursement;
  final double minTargetAmount;
  final bool salaryJustified;
  final bool requireBothMissing;
  final double bumperIncentive;
  final double extraUnsecuredDisbursement;
  final double extraSecuredDisbursement;
  final double extraUnsecuredIncentive;
  final double extraSecuredIncentive;
  final double extraIncentive;
  final double totalIncentive;

  const IncentivePreviewResult({
    required this.category,
    required this.unsecuredDisbursement,
    required this.securedDisbursement,
    required this.eligibleDisbursement,
    required this.minTargetAmount,
    required this.salaryJustified,
    required this.requireBothMissing,
    required this.bumperIncentive,
    required this.extraUnsecuredDisbursement,
    required this.extraSecuredDisbursement,
    required this.extraUnsecuredIncentive,
    required this.extraSecuredIncentive,
    required this.extraIncentive,
    required this.totalIncentive,
  });
}

class IncentiveCalculator {
  static const List<String> categoryOrder = [
    'operations_head',
    'telecaller',
    'marketing_support',
  ];

  static const Map<String, IncentiveCategoryConfig> defaults = {
    'operations_head': IncentiveCategoryConfig(
      category: 'operations_head',
      shortLabel: 'Operations Head',
      title: 'Operations Head — Whole Branch Disbursement',
      subtitle: 'Whole Branch Disbursement Incentive Structure (PL, BL, HL, LAP)',
      loanScope: 'PL, BL, HL, LAP (Unsecured & Secured Both)',
      minTargetAmount: 40000000,
      bumperIncentive: 3000,
      unsecuredRatePct: 0.35,
      securedRatePct: 0.10,
      requireBothSecuredUnsecured: true,
      defaultAssetPath: 'assets/incentives/operations_head_incentive.jpg',
      notes: 'Minimum Target ₹4 Crore (Unsecured & Secured dono se). ₹4 Cr+ par Salary Justify + ₹3,000 Bumper Incentive. ₹4 Cr ke upar Unsecured par 0.35% aur Secured par 0.10% incentive.',
      exampleSummary: 'Example: ₹13,000 Basic + ₹5 Cr Branch (Extra ₹50L Secured @ 0.10% = ₹5,000 + ₹50L Unsecured @ 0.35% = ₹17,500) + ₹3,000 Bumper = ₹38,500',
    ),
    'telecaller': IncentiveCategoryConfig(
      category: 'telecaller',
      shortLabel: 'Telecalling Team',
      title: 'Telecalling Team — Direct Lead Disbursement',
      subtitle: 'Telecaller Direct Lead Disbursement Incentive Structure (PL & BL)',
      loanScope: 'Personal Loan & Business Loan (Unsecured Only)',
      minTargetAmount: 1500000,
      bumperIncentive: 3000,
      unsecuredRatePct: 0.70,
      securedRatePct: 0,
      requireBothSecuredUnsecured: false,
      defaultAssetPath: 'assets/incentives/telecaller_incentive.jpg',
      notes: 'Minimum Target ₹15 Lakh (Personal Loan & Business Loan — Unsecured only). ₹15 Lakh+ par Salary Justify + ₹3,000 Bumper Incentive. ₹15 Lakh ke upar flat 0.70% unlimited incentive.',
      exampleSummary: 'Example: ₹13,000 Basic + ₹30 Lakh (PL+BL) → ₹3,000 Bumper + ₹10,500 (Extra ₹15L @ 0.70%) = ₹26,500',
    ),
    'marketing_support': IncentiveCategoryConfig(
      category: 'marketing_support',
      shortLabel: 'Marketing & Customer Support',
      title: 'Marketing & Customer Support Managers',
      subtitle: 'Home Loan & Mortgage Loan (LAP) Secured Disbursement Incentive Structure',
      loanScope: 'Home Loan & Mortgage Loan / LAP (Secured Only)',
      minTargetAmount: 5000000,
      bumperIncentive: 3000,
      unsecuredRatePct: 0,
      securedRatePct: 0.20,
      requireBothSecuredUnsecured: false,
      defaultAssetPath: 'assets/incentives/marketing_support_incentive.jpg',
      notes: 'Minimum Target ₹50 Lakh (Home Loan & Mortgage Loan — Secured only). ₹50 Lakh+ par Salary Justify + ₹3,000 Bumper Incentive. ₹50 Lakh ke upar flat 0.20% unlimited incentive.',
      exampleSummary: 'Example: ₹13,000 Basic + ₹2 Cr (HL+LAP) → ₹3,000 Bumper + ₹30,000 (Extra ₹1.5 Cr @ 0.20%) = ₹46,000',
    ),
  };

  static double _roundMoney(double val) => (val * 100).round() / 100.0;

  static String? normalizeCategory(String? raw) {
    final s = (raw ?? '').trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
    if (defaults.containsKey(s)) return s;
    if (s == 'operation_head' || s == 'ops_head' || s == 'operations') return 'operations_head';
    if (s == 'telecalling' || s == 'telecalling_team' || s == 'relationship_manager') return 'telecaller';
    if (s == 'marketing' || s == 'customer_support' || s == 'marketing_and_customer_support' || s == 'bdm') {
      return 'marketing_support';
    }
    return null;
  }

  static String inferCategory({
    String? explicitCategory,
    String? designation,
    String? employeeId,
    String? employeeEmail,
  }) {
    final explicit = normalizeCategory(explicitCategory);
    if (explicit != null) return explicit;

    final desig = (designation ?? '').trim().toLowerCase();
    if (desig.isNotEmpty) {
      if (RegExp(r'operation|ops\s*head|branch\s*head').hasMatch(desig)) {
        return 'operations_head';
      }
      if (RegExp(r'marketing|customer\s*support|support|business\s*dev|\bbdm\b').hasMatch(desig)) {
        return 'marketing_support';
      }
      if (RegExp(r'telecall|relationship|calling|telesales').hasMatch(desig)) {
        return 'telecaller';
      }
    }

    final key = '${(employeeId ?? '').toLowerCase()} ${(employeeEmail ?? '').toLowerCase()}';
    if (key.contains('mayank')) return 'operations_head';
    if (key.contains('anil') || key.contains('pawan')) return 'marketing_support';
    if (key.contains('divya') || key.contains('preeti')) return 'telecaller';
    return 'telecaller';
  }

  static String labelForCategory(String? category) {
    final norm = normalizeCategory(category) ?? 'telecaller';
    return defaults[norm]?.shortLabel ?? 'Telecalling Team';
  }

  static Map<String, IncentiveCategoryConfig> mergeFromApiList(List<Map<String, dynamic>>? apiList) {
    final map = Map<String, IncentiveCategoryConfig>.from(defaults);
    if (apiList == null) return map;
    for (final item in apiList) {
      final cat = normalizeCategory(item['category']?.toString());
      if (cat != null && map.containsKey(cat)) {
        map[cat] = map[cat]!.copyWithApiMap(item);
      }
    }
    return map;
  }

  static IncentivePreviewResult calculate({
    required String category,
    IncentiveCategoryConfig? config,
    double unsecuredDisbursement = 0,
    double securedDisbursement = 0,
    double? extraUnsecuredOverride,
    double? extraSecuredOverride,
  }) {
    final cat = normalizeCategory(category) ?? 'telecaller';
    final cfg = config ?? defaults[cat]!;
    final unsec = math.max(0.0, _roundMoney(unsecuredDisbursement));
    final sec = math.max(0.0, _roundMoney(securedDisbursement));
    final minTarget = math.max(0.0, _roundMoney(cfg.minTargetAmount));

    double eligible = 0;
    bool targetMet = false;
    bool requireBothMissing = false;
    double bumper = 0;
    double extraUnsec = 0;
    double extraSec = 0;
    double extraUnsecInc = 0;
    double extraSecInc = 0;

    if (cat == 'telecaller') {
      eligible = unsec;
      targetMet = minTarget > 0 ? eligible >= minTarget : eligible > 0;
      if (targetMet) {
        bumper = cfg.bumperIncentive;
        extraUnsec = _roundMoney(math.max(0.0, eligible - minTarget));
        extraUnsecInc = _roundMoney(extraUnsec * (cfg.unsecuredRatePct / 100.0));
      }
    } else if (cat == 'marketing_support') {
      eligible = sec;
      targetMet = minTarget > 0 ? eligible >= minTarget : eligible > 0;
      if (targetMet) {
        bumper = cfg.bumperIncentive;
        extraSec = _roundMoney(math.max(0.0, eligible - minTarget));
        extraSecInc = _roundMoney(extraSec * (cfg.securedRatePct / 100.0));
      }
    } else if (cat == 'operations_head') {
      eligible = _roundMoney(unsec + sec);
      final hasVol = minTarget > 0 ? eligible >= minTarget : eligible > 0;
      final hasBoth = !cfg.requireBothSecuredUnsecured || (unsec > 0 && sec > 0);
      if (hasVol && !hasBoth) {
        requireBothMissing = true;
      }
      targetMet = hasVol && hasBoth;
      if (targetMet) {
        bumper = cfg.bumperIncentive;
        final totalExcess = _roundMoney(math.max(0.0, eligible - minTarget));
        final hasOverride = extraUnsecuredOverride != null || extraSecuredOverride != null;
        if (hasOverride) {
          final rawU = math.max(0.0, _roundMoney(extraUnsecuredOverride ?? 0));
          final rawS = math.max(0.0, _roundMoney(extraSecuredOverride ?? 0));
          if (rawU + rawS <= totalExcess + 0.01) {
            extraUnsec = rawU;
            extraSec = rawS;
          } else {
            final sum = rawU + rawS;
            extraUnsec = sum > 0 ? _roundMoney(totalExcess * (rawU / sum)) : 0;
            extraSec = _roundMoney(math.max(0.0, totalExcess - extraUnsec));
          }
        } else if (totalExcess > 0 && eligible > 0) {
          extraUnsec = _roundMoney(totalExcess * (unsec / eligible));
          extraSec = _roundMoney(math.max(0.0, totalExcess - extraUnsec));
        }
        extraUnsecInc = _roundMoney(extraUnsec * (cfg.unsecuredRatePct / 100.0));
        extraSecInc = _roundMoney(extraSec * (cfg.securedRatePct / 100.0));
      }
    }

    final extraInc = _roundMoney(extraUnsecInc + extraSecInc);
    final totalInc = _roundMoney(bumper + extraInc);

    return IncentivePreviewResult(
      category: cat,
      unsecuredDisbursement: unsec,
      securedDisbursement: sec,
      eligibleDisbursement: eligible,
      minTargetAmount: minTarget,
      salaryJustified: targetMet,
      requireBothMissing: requireBothMissing,
      bumperIncentive: bumper,
      extraUnsecuredDisbursement: extraUnsec,
      extraSecuredDisbursement: extraSec,
      extraUnsecuredIncentive: extraUnsecInc,
      extraSecuredIncentive: extraSecInc,
      extraIncentive: extraInc,
      totalIncentive: totalInc,
    );
  }
}
