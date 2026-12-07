import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_flutter_app/presentation/shared/my_profile_screen.dart';
import 'package:my_flutter_app/presentation/shared/my_loan_dashboard_screen.dart';
import 'package:my_flutter_app/presentation/shared/root_wrapper.dart';
import 'package:my_flutter_app/presentation/shared/new_home_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/banker_new_customers_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/dsa_form_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/banker_form_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/builder_broker_form_screen.dart';
import 'package:my_flutter_app/presentation/customer_app/personal_loan_form_screen.dart';
import 'package:my_flutter_app/presentation/partner_app/referral_dashboard_screen.dart';
import 'package:my_flutter_app/services/api_service.dart';

void main() {
  group('Profile, Role Identification & Banners Validation', () {
    test('Customer Unique ID generation logic', () {
      const mobile = '9876543210';
      const role = 'Customer';
      final isCustomer = role.toLowerCase().contains('customer');
      final suffix = (mobile.length >= 6) ? mobile.substring(mobile.length - 6) : '100234';
      final customId = isCustomer ? ('CUST-$suffix') : ('DK-PTR-$suffix');

      expect(customId, 'CUST-543210');
      expect(isCustomer, isTrue);
    });

    test('Partner/Banker/DSA Unique ID generation logic', () {
      const mobile = '9123456789';
      const role = 'DSA';
      final isCustomer = role.toLowerCase().contains('customer');
      final suffix = (mobile.length >= 6) ? mobile.substring(mobile.length - 6) : '100234';
      final customId = isCustomer ? ('CUST-$suffix') : ('DK-PTR-$suffix');

      expect(customId, 'DK-PTR-456789');
      expect(isCustomer, isFalse);
    });

    test('Status 24-hour expiration calculation logic', () {
      final now = DateTime.now();
      final freshStatusTime = now.subtract(const Duration(hours: 4));
      final expiredStatusTime = now.subtract(const Duration(hours: 25));

      final isFreshActive = now.difference(freshStatusTime).inHours < 24;
      final isExpiredActive = now.difference(expiredStatusTime).inHours < 24;

      expect(isFreshActive, isTrue);
      expect(isExpiredActive, isFalse);
    });

    test('Insurance Application Payload validation', () {
      final payload = {
        'insurance_type': 'Health Insurance',
        'name': 'Rahul Sharma',
        'dob': '15-08-1992',
        'mobile_number': '9876543210',
        'email': 'rahul.sharma@example.com',
        'address': 'Plot 45, Scheme 78, Vijay Nagar, Indore',
        'yearly_income': '750000',
        'dependents': '3',
        'occupation': 'Salaried',
      };

      expect(payload['insurance_type'], 'Health Insurance');
      expect(payload['mobile_number']!.length, 10);
      expect(payload['email']!.contains('@'), isTrue);
      expect(int.parse(payload['yearly_income']!), greaterThan(0));
    });

    test('Lead ID format consistency', () {
      final dt = DateTime(2026, 11, 2, 14, 30);
      final dd = dt.day.toString().padLeft(2, '0');
      final mm = dt.month.toString().padLeft(2, '0');
      final yy = dt.year.toString().substring(2);
      final hh = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      const seq = '000001';
      final leadId = '$dd$mm$yy$hh$min$seq';

      expect(leadId, '0211261430000001');
      expect(leadId.length, 16);
    });

    test('ApiClient.isTokenExpiredOrExpiring detects expired and valid JWTs', () {
      String makeJwt(int expSeconds) {
        final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}')).replaceAll('=', '');
        final payload = base64Url.encode(utf8.encode('{"sub":"u1","exp":$expSeconds}')).replaceAll('=', '');
        return '$header.$payload.sig';
      }
      final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      expect(ApiClient.isTokenExpiredOrExpiring(makeJwt(nowSec - 60)), isTrue);
      expect(ApiClient.isTokenExpiredOrExpiring(makeJwt(nowSec + 60)), isTrue); // within 5m buffer
      expect(ApiClient.isTokenExpiredOrExpiring(makeJwt(nowSec + 3600)), isFalse);
      expect(ApiClient.isTokenExpiredOrExpiring(null), isTrue);
    });

    testWidgets('ImageCropScreen renders preview and edit controls without ParentDataWidget error', (WidgetTester tester) async {
      // Minimal valid 1x1 PNG
      final pngBytes = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
        0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
        0x42, 0x60, 0x82,
      ]);

      await tester.pumpWidget(MaterialApp(home: ImageCropScreen(initialBytes: pngBytes)));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Crop & Edit Photo'), findsOneWidget);
      expect(find.text('Rotate -90°'), findsOneWidget);
      expect(find.text('Rotate +90°'), findsOneWidget);
      expect(find.text('Flip'), findsOneWidget);
      expect(find.text('Reset'), findsOneWidget);
      expect(find.text('Crop & Upload Profile Photo'), findsOneWidget);
    });

    test('Indian Currency comma formatting validation', () {
      String formatIndian(num amount) {
        final int val = amount.round();
        final String s = val.abs().toString();
        if (s.length <= 3) return '$s/-';
        final String lastThree = s.substring(s.length - 3);
        String otherNumbers = s.substring(0, s.length - 3);
        final List<String> parts = [];
        while (otherNumbers.length > 2) {
          parts.insert(0, otherNumbers.substring(otherNumbers.length - 2));
          otherNumbers = otherNumbers.substring(0, otherNumbers.length - 2);
        }
        if (otherNumbers.isNotEmpty) parts.insert(0, otherNumbers);
        return '${parts.join(',')},$lastThree/-';
      }

      expect(formatIndian(100000), '1,00,000/-');
      expect(formatIndian(2500000), '25,00,000/-');
      expect(formatIndian(50000), '50,000/-');
      expect(formatIndian(10000000), '1,00,00,000/-');
    });

    test('Banker Shared File payload structure validation', () {
      final payload = {
        'banker_id': 'banker_123',
        'banker_name': 'Ankit Verma',
        'bank_name': 'HDFC Bank',
        'lead_id': '2911261545123456',
        'customer_name': 'Vijay Kumar',
        'customer_mobile': '9876543210',
        'loan_type': 'Personal Loan',
        'loan_amount': 1500000,
        'cibil_score': 760,
        'status': 'New',
      };

      expect(payload['lead_id'], matches(r'^\d{16}$'));
      expect(payload['status'], 'New');
      expect(payload['loan_amount'], 1500000);
      expect(payload['cibil_score'], greaterThanOrEqualTo(750));
    });

    test('Social Wall Comment payload validation', () {
      final comment = {
        'id': 'cmt_123',
        'uid': 'user_456',
        'name': 'Praveen',
        'role': 'Banker',
        'text': 'Great update for loan disbursements!',
        'timestamp': DateTime.now().toIso8601String(),
      };

      expect(comment['text'], isNotEmpty);
      expect(comment['role'], 'Banker');
    });

    test('isBankerRole identifies banker roles and excludes non-bankers', () {
      expect(isBankerRole(profile: {'role': 'Banker'}), isTrue);
      expect(isBankerRole(profile: {'role': 'banker'}), isTrue);
      expect(isBankerRole(profile: {'partnerType': 'Bank Employee'}), isTrue);
      expect(isBankerRole(cachedRole: 'Banker'), isTrue);
      expect(isBankerRole(profile: {'role': 'DSA'}), isFalse);
      expect(isBankerRole(profile: {'role': 'Customer'}), isFalse);
      expect(isBankerRole(profile: {'role': 'Partner'}), isFalse);
      expect(isBankerRole(profile: {'role': 'Admin'}), isFalse);
    });

    testWidgets('BankerFreshFilesPopup renders forwarded files and allows processing status update', (WidgetTester tester) async {
      String? updatedId;
      String? updatedStatus;
      String? updatedRemarks;
      bool onUpdatedCalled = false;

      final sampleFiles = [
        {
          'id': 'bsf_001',
          'lead_id': '0712261430000001',
          'customer_name': 'Ramesh Verma',
          'customer_mobile': '9876543210',
          'loan_type': 'Business Loan',
          'loan_amount': 2500000,
          'cibil_score': 780,
          'employment_type': 'Self Employed',
          'city': 'Indore',
          'document_url': 'https://api.dhankund.com/api/v1/download/sample.pdf',
          'policy_notes': 'Matches HDFC Business Loan policy',
          'status': 'New',
        },
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BankerFreshFilesPopup(
              fetchFilesOverride: () async => sampleFiles,
              updateStatusOverride: (id, status, {remarks}) async {
                updatedId = id;
                updatedStatus = status;
                updatedRemarks = remarks;
              },
              onUpdated: () => onUpdatedCalled = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Fetch Fresh Files from Dhankund'), findsOneWidget);
      expect(find.text('Ramesh Verma'), findsOneWidget);
      expect(find.text('Lead: 0712261430000001'), findsOneWidget);
      expect(find.text('Business Loan'), findsOneWidget);
      expect(find.text('View Documents'), findsOneWidget);
      expect(find.text('Process / Update'), findsOneWidget);

      await tester.tap(find.text('Process / Update'));
      await tester.pumpAndSettle();

      expect(find.text('Process File & Update Status'), findsOneWidget);
      await tester.tap(find.text('In Review').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Logged in bank portal');
      await tester.tap(find.text('Save & Update'));
      await tester.pumpAndSettle();

      expect(updatedId, 'bsf_001');
      expect(updatedStatus, 'In Review');
      expect(updatedRemarks, 'Logged in bank portal');
      expect(onUpdatedCalled, isTrue);
    });

    testWidgets('Loan application header shows Dhankund Global Private Limited branding', (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: PersonalLoanFormScreen()));
      await tester.pump();
      expect(find.text('Dhankund Global Private Limited'), findsOneWidget);
      expect(find.text('Dhankund Loan Services'), findsNothing);
    });

    testWidgets('ReferralDashboardScreen does not render duplicate inner My Referrals AppBar', (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: ReferralDashboardScreen()));
      await tester.pump();
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('My Referrals'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    test('resolvePostAuthDestination routes incomplete B2B signups to onboarding forms and completed profiles to home', () {
      expect(resolvePostAuthDestination({'role': 'dsa', 'profileCompleted': false}, 'dsa'), isA<DsaFormScreen>());
      expect(resolvePostAuthDestination({'role': 'banker', 'profileCompleted': false}, 'banker'), isA<BankerFormScreen>());
      expect(resolvePostAuthDestination({'role': 'connector', 'profileCompleted': false}, 'connector'), isA<BuilderBrokerFormScreen>());
      expect(resolvePostAuthDestination({'role': 'dsa', 'profileCompleted': true}, 'dsa'), isA<NewHomeScreen>());
      expect(resolvePostAuthDestination({'role': 'customer', 'profileCompleted': false}, 'customer'), isA<NewHomeScreen>());
    });
  });
}
