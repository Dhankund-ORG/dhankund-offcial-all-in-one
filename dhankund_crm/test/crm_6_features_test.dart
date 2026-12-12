import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/widgets/partner_id_badge.dart';
import 'package:dhankund_crm/screens/pages/daily_lead_detail_page.dart';

void main() {
  group('Partner ID & Lead Detail Greeting helpers', () {
    test('extractPartnerId resolves partnerId, customId, and role-specific partner keys', () {
      expect(extractPartnerId({'partnerId': 'DK-PTR-123456'}), 'DK-PTR-123456');
      expect(extractPartnerId({'custom_id': 'CUST-654321'}), 'CUST-654321');
      expect(
        extractPartnerId({'uploaded_by_partner_id': 'DK-PTR-998877'}, extraKeys: ['uploaded_by_partner_id']),
        'DK-PTR-998877',
      );
      expect(extractPartnerId({}), '');
    });

    test('normalizeWhatsAppPhone converts 10-digit Indian mobile numbers cleanly', () {
      expect(normalizeWhatsAppPhone('9876543210'), '919876543210');
      expect(normalizeWhatsAppPhone('+91 98765-43210'), '919876543210');
      expect(normalizeWhatsAppPhone('09876543210'), '919876543210');
    });

    test('buildFirstTimeGreetingMessage personalizes customer name, loan type, amount, and advisor', () {
      final msg = buildFirstTimeGreetingMessage(
        customerName: 'Ramesh Verma',
        loanType: 'Home Loan',
        loanAmount: '2500000',
        executiveName: 'Mayank',
      );
      expect(msg.contains('Ramesh Verma'), isTrue);
      expect(msg.contains('Home Loan'), isTrue);
      expect(msg.contains('₹25,00,000/-'), isTrue);
      expect(msg.contains('Mayank'), isTrue);
      expect(msg.contains('Dhankund Global Private Limited'), isTrue);
    });
  });
}
