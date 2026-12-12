import 'package:flutter/material.dart';

import '../bank_policy_helpers.dart';

/// Extracts the Partner / Customer ID from any user, registration, loan,
/// referral, policy, community post, or shared-file record returned by the API.
String extractPartnerId(Map<String, dynamic> record, {List<String>? extraKeys}) {
  final keys = <String>[
    if (extraKeys != null) ...extraKeys,
    'partnerId',
    'partner_id',
    'customId',
    'custom_id',
    'customerId',
    'customer_id',
    'referrer_partner_id',
    'applicant_partner_id',
    'uploaded_by_partner_id',
    'banker_partner_id',
    'customer_partner_id',
  ];
  for (final k in keys) {
    final val = (record[k] ?? '').toString().trim();
    if (val.isNotEmpty) return val;
  }
  return '';
}

/// Compact pill showing the mobile app user's Partner ID (e.g. DK-PTR-123456 or
/// CUST-123456) right beside their name across all CRM screens.
class PartnerIdBadge extends StatelessWidget {
  final String? partnerId;
  final double fontSize;

  const PartnerIdBadge({
    super.key,
    required this.partnerId,
    this.fontSize = 10.5,
  });

  @override
  Widget build(BuildContext context) {
    final id = (partnerId ?? '').trim();
    if (id.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: PolicyPalette.primaryBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: PolicyPalette.primaryBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.badge_outlined, size: fontSize + 1.5, color: PolicyPalette.primaryFg),
          const SizedBox(width: 4),
          Text(
            id,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.bold,
              color: PolicyPalette.primaryFg,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
