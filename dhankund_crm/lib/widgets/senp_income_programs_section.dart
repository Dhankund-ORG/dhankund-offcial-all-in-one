import 'package:flutter/material.dart';
import '../bank_policy_helpers.dart';
import '../theme/app_theme.dart';

/// Interactive editor section for the 9 SENP Income Calculation & Surrogate
/// Programs (exclusively for Home Loan & Mortgage Loan policies).
class SenpIncomeProgramsEditor extends StatelessWidget {
  final Map<String, String> allowedState;
  final Map<String, TextEditingController> normsControllers;
  final void Function(String key, String allowed) onAllowedChanged;

  const SenpIncomeProgramsEditor({
    super.key,
    required this.allowedState,
    required this.normsControllers,
    required this.onAllowedChanged,
  });

  @override
  Widget build(BuildContext context) {
    final incomeBasedSpecs =
        senpIncomeProgramSpecs.where((s) => s.group == 'income_based').toList();
    final surrogateSpecs =
        senpIncomeProgramSpecs.where((s) => s.group == 'surrogate').toList();
    final activeCount =
        allowedState.values.where((v) => v.toUpperCase() == 'YES').length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolicyPalette.subtleSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PolicyPalette.primaryBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calculate_outlined,
                  color: PolicyPalette.primaryFg, size: 18),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'SENP INCOME CALCULATION & SURROGATE PROGRAMS (होम एवं मॉर्टगेज लोन आय गणना प्रोग्राम)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: PolicyPalette.primaryFg,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: PolicyPalette.primaryBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PolicyPalette.primaryBorder),
                ),
                child: Text(
                  '$activeCount / ${senpIncomeProgramSpecs.length} Active',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: PolicyPalette.primaryFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Select YES for each SENP income eligibility method supported by this bank (Home Loan / Mortgage Loan only). Add optional bank-specific percentage / criteria when YES.',
            style: TextStyle(fontSize: 10.5, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 14),
          _buildGroupHeader(
            icon: Icons.receipt_long_outlined,
            title:
                '1. INCOME-BASED / FINANCIAL PROGRAMS (इनकम-बेस्ड प्रोग्राम — प्रॉपर ITR एवं ऑडिटेड फाइनेंशियल्स)',
            color: PolicyPalette.infoFg,
          ),
          const SizedBox(height: 8),
          ...incomeBasedSpecs.map(_buildProgramTile),
          const SizedBox(height: 14),
          _buildGroupHeader(
            icon: Icons.account_balance_wallet_outlined,
            title:
                '2. SURROGATE PROGRAMS (सरोगेट प्रोग्राम — बिना पूरे फाइनेंशियल पेपर्स के वैकल्पिक आकलन)',
            color: PolicyPalette.positiveFg,
          ),
          const SizedBox(height: 8),
          ...surrogateSpecs.map(_buildProgramTile),
        ],
      ),
    );
  }

  Widget _buildGroupHeader({
    required IconData icon,
    required String title,
    required Color color,
  }) {
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProgramTile(SenpIncomeProgramSpec spec) {
    final isYes = (allowedState[spec.key] ?? 'NO').toUpperCase() == 'YES';
    final controller = normsControllers[spec.key];

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isYes ? Colors.white : PolicyPalette.neutralBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isYes ? PolicyPalette.positiveBorder : PolicyPalette.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      spec.title,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      spec.hindiLabel,
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isYes
                      ? AppTheme.emeraldGreen.withValues(alpha: 0.14)
                      : AppTheme.rubyRed.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isYes
                        ? AppTheme.emeraldGreen.withValues(alpha: 0.45)
                        : AppTheme.rubyRed.withValues(alpha: 0.4),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: isYes ? 'YES' : 'NO',
                    dropdownColor: AppTheme.obsidianMedium,
                    isDense: true,
                    items: const [
                      DropdownMenuItem(
                        value: 'YES',
                        child: Text(
                          'YES',
                          style: TextStyle(
                            color: AppTheme.emeraldGreen,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'NO',
                        child: Text(
                          'NO',
                          style: TextStyle(
                            color: AppTheme.rubyRed,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) onAllowedChanged(spec.key, val);
                    },
                  ),
                ),
              ),
            ],
          ),
          if (isYes && controller != null) ...[
            const SizedBox(height: 8),
            TextFormField(
              controller: controller,
              style: const TextStyle(fontSize: 11.5, color: AppTheme.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                labelText: 'Bank Criteria / Margin / Norms (Optional)',
                hintText: spec.normHint,
                hintStyle:
                    const TextStyle(fontSize: 10.5, color: AppTheme.textSecondary),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Read-only display section for the 9 SENP Income Calculation & Surrogate
/// Programs shown inside policy detail dialogs and App Uploaded Policy review cards.
class SenpIncomeProgramsViewer extends StatelessWidget {
  final dynamic rawPrograms;

  const SenpIncomeProgramsViewer({super.key, required this.rawPrograms});

  @override
  Widget build(BuildContext context) {
    final parsed = parseIncomeAssessmentPrograms(rawPrograms);
    final enabledCount =
        parsed.values.where((v) => v['allowed'] == 'YES').length;
    final incomeBasedSpecs =
        senpIncomeProgramSpecs.where((s) => s.group == 'income_based').toList();
    final surrogateSpecs =
        senpIncomeProgramSpecs.where((s) => s.group == 'surrogate').toList();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PolicyPalette.subtleSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PolicyPalette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calculate_outlined,
                  color: PolicyPalette.primaryFg, size: 16),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'SENP INCOME CALCULATION & SURROGATE PROGRAMS (HL / MORTGAGE)',
                  style: TextStyle(
                    color: PolicyPalette.primaryFg,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: enabledCount > 0
                      ? PolicyPalette.positiveBg
                      : PolicyPalette.neutralBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: enabledCount > 0
                        ? PolicyPalette.positiveBorder
                        : PolicyPalette.neutralBorder,
                  ),
                ),
                child: Text(
                  '$enabledCount / ${senpIncomeProgramSpecs.length} Active',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: enabledCount > 0
                        ? PolicyPalette.positiveFg
                        : PolicyPalette.neutralMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            '1. Income-Based / Financial Programs (इनकम-बेस्ड प्रोग्राम)',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: PolicyPalette.infoFg,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: incomeBasedSpecs
                .map((s) => _buildProgramChip(s, parsed[s.key]))
                .toList(),
          ),
          const SizedBox(height: 10),
          const Text(
            '2. Surrogate Programs (सरोगेट प्रोग्राम)',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: PolicyPalette.positiveFg,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: surrogateSpecs
                .map((s) => _buildProgramChip(s, parsed[s.key]))
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildProgramChip(
      SenpIncomeProgramSpec spec, Map<String, String>? entry) {
    final isYes = (entry?['allowed'] ?? 'NO').toUpperCase() == 'YES';
    final norms = (entry?['norms'] ?? '').trim();

    return Container(
      width: 225,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: isYes
            ? AppTheme.emeraldGreen.withValues(alpha: 0.08)
            : AppTheme.rubyRed.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isYes
              ? AppTheme.emeraldGreen.withValues(alpha: 0.35)
              : AppTheme.rubyRed.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  spec.shortLabel,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isYes
                      ? AppTheme.emeraldGreen.withValues(alpha: 0.2)
                      : AppTheme.rubyRed.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  isYes ? 'YES' : 'NO',
                  style: TextStyle(
                    color: isYes ? AppTheme.emeraldGreen : AppTheme.rubyRed,
                    fontWeight: FontWeight.bold,
                    fontSize: 9,
                  ),
                ),
              ),
            ],
          ),
          if (isYes && norms.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              norms,
              style: const TextStyle(
                color: PolicyPalette.neutralMuted,
                fontSize: 9.5,
                height: 1.25,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}
