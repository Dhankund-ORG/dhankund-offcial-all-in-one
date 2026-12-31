import 'package:flutter/material.dart';

const List<String> dailyLeadLoanTypes = [
  'Personal Loan',
  'Business Loan',
  'Home Loan',
  'Mortgage Loan',
  'Loan Against Property (LAP)',
  'Car Loan',
  'Commercial Vehicle Loan',
  'Credit Card',
  'CC/OD Limit',
  'Other',
];

const List<String> dailyLeadStatuses = [
  'New',
  'Follow-up',
  'Interested',
  'Not Interested',
  'Converted',
];

double parseDailyLeadAmount(dynamic raw) {
  if (raw == null) return 0.0;
  final clean = raw.toString().replaceAll(RegExp(r'[^0-9.]'), '');
  return double.tryParse(clean) ?? 0.0;
}

/// Classifies a lead's next follow-up timestamp relative to [now].
/// Returns one of: 'none', 'overdue', 'today', 'upcoming'.
String classifyFollowupBucket(dynamic rawIso, {DateTime? now}) {
  final str = (rawIso ?? '').toString().trim();
  if (str.isEmpty) return 'none';
  final parsed = DateTime.tryParse(str);
  if (parsed == null) return 'none';
  final local = parsed.toLocal();
  final ref = (now ?? DateTime.now()).toLocal();
  final todayStart = DateTime(ref.year, ref.month, ref.day);
  final todayEnd = DateTime(ref.year, ref.month, ref.day, 23, 59, 59, 999);

  if (local.isBefore(ref)) return 'overdue';
  if (!local.isBefore(todayStart) && !local.isAfter(todayEnd)) return 'today';
  return 'upcoming';
}

List<Map<String, dynamic>> filterDailyLeads(
  List<Map<String, dynamic>> leads, {
  String searchQuery = '',
  String status = 'All',
  String loanType = 'All',
  String followupFilter = 'All',
  String amountRange = 'All',
  String assignedTo = 'All',
  DateTimeRange? dateRange,
  bool onlyWithAttachments = false,
  DateTime? now,
}) {
  final q = searchQuery.trim().toLowerCase();
  return leads.where((lead) {
    final leadStatus = (lead['status'] ?? 'New').toString().trim();
    if (status != 'All' && leadStatus.toLowerCase() != status.toLowerCase()) {
      return false;
    }

    if (loanType != 'All') {
      final lt = (lead['loan_type'] ?? '').toString().trim().toLowerCase();
      if (lt != loanType.toLowerCase()) return false;
    }

    if (assignedTo != 'All') {
      final assignedVal = (lead['assigned_to'] ?? '').toString().trim();
      if (assignedTo == 'Unassigned') {
        if (assignedVal.isNotEmpty) return false;
      } else if (assignedVal.toLowerCase() != assignedTo.toLowerCase()) {
        return false;
      }
    }

    if (q.isNotEmpty) {
      final hay = [
        lead['name'],
        lead['mobile_no'],
        lead['alternate_mobile_no'],
        lead['referred_by'],
        lead['description'],
        lead['lead_id'],
        lead['loan_type'],
        lead['created_by_name'],
        lead['assigned_to_name'],
      ].map((e) => (e ?? '').toString().toLowerCase()).join(' ');
      if (!hay.contains(q)) return false;
    }

    if (followupFilter != 'All') {
      final bucket = classifyFollowupBucket(lead['next_followup_at'], now: now);
      if (followupFilter == 'Overdue' && bucket != 'overdue') return false;
      if (followupFilter == 'Today' && bucket != 'today') return false;
      if (followupFilter == 'Upcoming' && bucket != 'upcoming') return false;
      if (followupFilter == 'No Follow-up' && bucket != 'none') return false;
    }

    if (amountRange != 'All') {
      final amt = parseDailyLeadAmount(lead['loan_amount']);
      if (amountRange == '< 5L' && amt >= 500000) return false;
      if (amountRange == '5L - 15L' && (amt < 500000 || amt > 1500000)) return false;
      if (amountRange == '15L - 50L' && (amt < 1500000 || amt > 5000000)) return false;
      if (amountRange == '> 50L' && amt <= 5000000) return false;
    }

    if (dateRange != null) {
      final created = DateTime.tryParse((lead['created_at'] ?? '').toString());
      if (created == null) return false;
      final local = created.toLocal();
      final start = DateTime(dateRange.start.year, dateRange.start.month, dateRange.start.day);
      final end = DateTime(dateRange.end.year, dateRange.end.month, dateRange.end.day, 23, 59, 59, 999);
      if (local.isBefore(start) || local.isAfter(end)) return false;
    }

    if (onlyWithAttachments) {
      final atts = lead['attachments'];
      if (atts is! List || atts.isEmpty) return false;
    }

    return true;
  }).toList();
}

String formatDateTimeShort(dynamic rawIso) {
  final str = (rawIso ?? '').toString().trim();
  if (str.isEmpty) return 'Not set';
  final dt = DateTime.tryParse(str);
  if (dt == null) return str;
  final l = dt.toLocal();
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final hour12 = l.hour % 12 == 0 ? 12 : l.hour % 12;
  final ampm = l.hour >= 12 ? 'PM' : 'AM';
  final min = l.minute.toString().padLeft(2, '0');
  return '${l.day} ${months[l.month - 1]} ${l.year}, $hour12:$min $ampm';
}

/// Computes an equal round-robin distribution count per selected employee ID.
Map<String, int> computeRoundRobinDistribution(int totalLeads, List<String> employeeIds) {
  final result = <String, int>{};
  if (totalLeads <= 0 || employeeIds.isEmpty) return result;
  for (final id in employeeIds) {
    result[id] = 0;
  }
  for (int i = 0; i < totalLeads; i++) {
    final empId = employeeIds[i % employeeIds.length];
    result[empId] = (result[empId] ?? 0) + 1;
  }
  return result;
}

/// Formats INR rupee values cleanly (e.g. ₹25.0L, ₹1.5Cr, ₹50,000).
String formatRupeeCompact(num amount) {
  final v = amount.toDouble();
  if (v <= 0) return '₹0';
  if (v >= 10000000) {
    return '₹${(v / 10000000).toStringAsFixed(2)} Cr';
  }
  if (v >= 100000) {
    return '₹${(v / 100000).toStringAsFixed(2)} L';
  }
  final rounded = v.round().toString();
  return '₹$rounded';
}
