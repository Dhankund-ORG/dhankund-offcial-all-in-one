import 'package:flutter/material.dart';
import '../bank_policy_helpers.dart';
import '../theme/app_theme.dart';

class LoanCategoryMultiSelectField extends StatelessWidget {
  final List<String> selectedCategories;
  final ValueChanged<List<String>> onChanged;
  final String label;
  final List<String> options;

  const LoanCategoryMultiSelectField({
    super.key,
    required this.selectedCategories,
    required this.onChanged,
    this.label = 'Loan Category (Select One or Multiple) *',
    this.options = bankPolicyLoanCategories,
  });

  @override
  Widget build(BuildContext context) {
    final allOptions = <String>[
      ...options,
      ...selectedCategories.where(
        (c) => !options.any((o) => o.toLowerCase() == c.toLowerCase()),
      ),
    ];

    return FormField<List<String>>(
      initialValue: selectedCategories,
      validator: (_) => selectedCategories.isEmpty
          ? 'Please select at least one loan category'
          : null,
      builder: (field) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                if (selectedCategories.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.royalGold.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.royalGold.withOpacity(0.35)),
                    ),
                    child: Text(
                      '${selectedCategories.length} Selected',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.royalGold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.03),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: field.hasError
                      ? AppTheme.rubyRed
                      : Colors.black.withOpacity(0.12),
                ),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: allOptions.map((category) {
                  final isSelected = selectedCategories.any(
                    (c) => c.toLowerCase() == category.toLowerCase(),
                  );
                  return FilterChip(
                    label: Text(
                      category,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected ? AppTheme.royalGold : AppTheme.textPrimary,
                      ),
                    ),
                    selected: isSelected,
                    checkmarkColor: AppTheme.royalGold,
                    selectedColor: AppTheme.royalGold.withOpacity(0.16),
                    backgroundColor: AppTheme.obsidianLight.withOpacity(0.4),
                    side: BorderSide(
                      color: isSelected
                          ? AppTheme.royalGold
                          : Colors.black.withOpacity(0.12),
                    ),
                    onSelected: (selected) {
                      final updated = List<String>.from(selectedCategories);
                      if (selected) {
                        if (!updated.any((c) => c.toLowerCase() == category.toLowerCase())) {
                          updated.add(category);
                        }
                      } else {
                        updated.removeWhere((c) => c.toLowerCase() == category.toLowerCase());
                      }
                      field.didChange(updated);
                      onChanged(updated);
                    },
                  );
                }).toList(),
              ),
            ),
            if (field.hasError) ...[
              const SizedBox(height: 6),
              Text(
                field.errorText!,
                style: const TextStyle(color: AppTheme.rubyRed, fontSize: 11),
              ),
            ],
          ],
        );
      },
    );
  }
}
