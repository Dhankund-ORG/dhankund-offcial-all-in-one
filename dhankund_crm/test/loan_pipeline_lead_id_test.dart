import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CRM Loan Pipeline Lead ID & Referrer resolution', () {
    String resolveLeadId(Map<String, dynamic> app) {
      final lid = (app['lead_id'] ?? app['leadId'] ?? '').toString().trim();
      if (lid.isNotEmpty && lid != 'null') return lid;
      return (app['id'] ?? '').toString();
    }

    String resolveReferrerName(Map<String, dynamic> app) {
      final name = (app['referrer_name'] ?? app['referrerName'] ?? '').toString().trim();
      if (name.isNotEmpty && name != 'null') return name;
      final rid = (app['referrer_id'] ?? '').toString().trim().toLowerCase();
      if (rid == 'website') return 'Website Lead (Contact Us)';
      if (rid == 'whatsapp') return 'WhatsApp Lead';
      if (rid == 'admin') return 'Admin Referral';
      if (rid.isNotEmpty) return rid;
      return 'Direct Application';
    }

    test('prefers 16-digit lead_id matching mobile app referral pattern over UUID id', () {
      final app = {
        'id': 'f47ac10b-58cc-4372-a567-0e02b2c3d479',
        'lead_id': '2911260620000001',
        'referrer_id': 'user_123',
        'referrer_name': 'Rahul Sharma (DSA)',
      };
      expect(resolveLeadId(app), '2911260620000001');
      expect(resolveLeadId(app).length, 16);
      expect(resolveReferrerName(app), 'Rahul Sharma (DSA)');
    });

    test('maps special referrer_id sources cleanly when referrer_name is absent', () {
      expect(resolveReferrerName({'referrer_id': 'website'}), 'Website Lead (Contact Us)');
      expect(resolveReferrerName({'referrer_id': 'whatsapp'}), 'WhatsApp Lead');
      expect(resolveReferrerName({'referrer_id': 'admin'}), 'Admin Referral');
      expect(resolveReferrerName({}), 'Direct Application');
    });
  });
}
