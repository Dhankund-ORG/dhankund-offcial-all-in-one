import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/daily_leads_helpers.dart';

void main() {
  group('Daily Leads helpers', () {
    test('parseDailyLeadAmount extracts numeric values cleanly', () {
      expect(parseDailyLeadAmount('15,00,000'), 1500000);
      expect(parseDailyLeadAmount('₹ 500000'), 500000);
      expect(parseDailyLeadAmount(null), 0);
      expect(parseDailyLeadAmount(''), 0);
    });

    test('classifyFollowupBucket distinguishes overdue, today, upcoming, and none', () {
      final now = DateTime(2026, 12, 7, 14, 0);
      expect(classifyFollowupBucket(null, now: now), 'none');
      expect(classifyFollowupBucket('', now: now), 'none');
      expect(
        classifyFollowupBucket(DateTime(2026, 12, 7, 10, 0).toUtc().toIso8601String(), now: now),
        'overdue',
      );
      expect(
        classifyFollowupBucket(DateTime(2026, 12, 7, 18, 0).toUtc().toIso8601String(), now: now),
        'today',
      );
      expect(
        classifyFollowupBucket(DateTime(2026, 12, 9, 11, 0).toUtc().toIso8601String(), now: now),
        'upcoming',
      );
    });

    test('filterDailyLeads applies search, status, loan type, follow-up, amount, and attachment filters', () {
      final now = DateTime(2026, 12, 7, 14, 0);
      final leads = <Map<String, dynamic>>[
        {
          'id': '1',
          'name': 'Ramesh Sharma',
          'mobile_no': '9876543210',
          'loan_amount': '1200000',
          'loan_type': 'Business Loan',
          'referred_by': 'Amit DSA',
          'status': 'Follow-up',
          'next_followup_at': DateTime(2026, 12, 7, 17, 0).toUtc().toIso8601String(),
          'attachments': [
            {'kind': 'call_recording', 'name': 'call.mp3', 'url': '/api/v1/download/daily_leads/call.mp3'},
          ],
          'created_at': DateTime(2026, 12, 7, 9, 0).toUtc().toIso8601String(),
        },
        {
          'id': '2',
          'name': 'Priya Patel',
          'mobile_no': '9123456789',
          'loan_amount': '300000',
          'loan_type': 'Personal Loan',
          'referred_by': 'Direct',
          'status': 'Converted',
          'next_followup_at': null,
          'attachments': [],
          'created_at': DateTime(2026, 12, 1, 9, 0).toUtc().toIso8601String(),
        },
      ];

      expect(filterDailyLeads(leads, searchQuery: 'ramesh', now: now).length, 1);
      expect(filterDailyLeads(leads, status: 'Converted', now: now).single['id'], '2');
      expect(filterDailyLeads(leads, loanType: 'Business Loan', now: now).single['id'], '1');
      expect(filterDailyLeads(leads, followupFilter: 'Today', now: now).single['id'], '1');
      expect(filterDailyLeads(leads, amountRange: '5L - 15L', now: now).single['id'], '1');
      expect(filterDailyLeads(leads, onlyWithAttachments: true, now: now).single['id'], '1');
      expect(
        filterDailyLeads(
          leads,
          dateRange: DateTimeRange(start: DateTime(2026, 12, 6), end: DateTime(2026, 12, 7)),
          now: now,
        ).single['id'],
        '1',
      );
    });

    test('filterDailyLeads filters by assigned employee and searches assignee name and alternate mobile', () {
      final leads = <Map<String, dynamic>>[
        {'id': '1', 'name': 'Lead A', 'mobile_no': '9876543210', 'alternate_mobile_no': '9000011111', 'assigned_to': 'staff_mayank', 'assigned_to_name': 'Mayank'},
        {'id': '2', 'name': 'Lead B', 'mobile_no': '9876543211', 'alternate_mobile_no': '', 'assigned_to': 'staff_divya', 'assigned_to_name': 'Divya'},
        {'id': '3', 'name': 'Lead C', 'mobile_no': '9876543212', 'assigned_to': null, 'assigned_to_name': null},
      ];

      expect(filterDailyLeads(leads, assignedTo: 'staff_mayank').single['id'], '1');
      expect(filterDailyLeads(leads, assignedTo: 'Unassigned').single['id'], '3');
      expect(filterDailyLeads(leads, searchQuery: 'divya').single['id'], '2');
      expect(filterDailyLeads(leads, searchQuery: '9000011111').single['id'], '1');
    });

    test('computeRoundRobinDistribution splits leads evenly across 5 CRM employees', () {
      final staff = ['staff_mayank', 'staff_anil', 'staff_pawan', 'staff_divya', 'staff_preeti'];
      final dist = computeRoundRobinDistribution(12, staff);
      expect(dist['staff_mayank'], 3);
      expect(dist['staff_anil'], 3);
      expect(dist['staff_pawan'], 2);
      expect(dist['staff_divya'], 2);
      expect(dist['staff_preeti'], 2);
      expect(computeRoundRobinDistribution(0, staff), isEmpty);
    });

    test('formatRupeeCompact formats rupees, lakhs, and crores', () {
      expect(formatRupeeCompact(0), '₹0');
      expect(formatRupeeCompact(50000), '₹50000');
      expect(formatRupeeCompact(2500000), '₹25.00 L');
      expect(formatRupeeCompact(15000000), '₹1.50 Cr');
    });
  });
}
