import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_flutter_app/services/app_locale_controller.dart';
import 'package:my_flutter_app/presentation/shared/about_us_screen.dart';
import 'package:my_flutter_app/presentation/shared/code_list_screen.dart';
import 'package:my_flutter_app/presentation/shared/ai_loan_chatbot_sheet.dart';
import 'package:my_flutter_app/presentation/shared/my_profile_screen.dart';
import 'package:my_flutter_app/presentation/customer_app/loan_documents_widget.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppLocaleController.setLanguage('en');
  });

  test('formatPartnerSinceDate outputs DD-MM-YYYY format', () {
    expect(formatPartnerSinceDate('2026-04-09T10:30:00Z'), '09-04-2026');
    expect(formatPartnerSinceDate('2025-12-01'), '01-12-2025');
    expect(formatPartnerSinceDate(''), '--');
  });

  test('AppLocaleController switches between English and Hindi', () async {
    expect(AppLocaleController.isHindi, isFalse);
    expect(AppLocaleController.tr('my_profile'), 'My Profile');

    await AppLocaleController.setLanguage('hi');
    expect(AppLocaleController.isHindi, isTrue);
    expect(AppLocaleController.tr('my_profile'), 'मेरी प्रोफ़ाइल');
    expect(AppLocaleController.tr('code_list'), 'कोड लिस्ट (बैंक / NBFC)');

    await AppLocaleController.setLanguage('en');
    expect(AppLocaleController.isHindi, isFalse);
  });

  test('requiredDocumentsForLoanType provides tailored checklists for all 8 loan categories', () {
    const categories = [
      'Personal Loan',
      'Business Loan',
      'Home Loan',
      'Mortgage Loan',
      'Credit Card',
      'Commercial Vehicle',
      'Car Loan',
      'Loan Transfer',
    ];
    for (final cat in categories) {
      final docs = requiredDocumentsForLoanType(cat);
      expect(docs.length, greaterThanOrEqualTo(3), reason: '$cat must have document items');
      for (final d in docs) {
        expect(d.titleEn.trim(), isNotEmpty);
        expect(d.titleHi.trim(), isNotEmpty);
      }
    }
  });

  testWidgets('LoanRequiredDocumentsCard expands to display documents in English & Hindi', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LoanRequiredDocumentsCard(loanType: 'Personal Loan'),
          ),
        ),
      ),
    );

    expect(find.text('Required Documents (Personal Loan)'), findsOneWidget);
    await tester.tap(find.text('Required Documents (Personal Loan)'));
    await tester.pumpAndSettle();
    expect(find.text('Latest 3 Months Salary Slips'), findsOneWidget);

    await AppLocaleController.setLanguage('hi');
    await tester.pumpAndSettle();
    expect(find.text('पिछले 3 माह की सैलरी स्लिप'), findsOneWidget);
  });

  testWidgets('AboutUsScreen displays both Dhankund Loan Services and Dhankund Global Private Limited', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AboutUsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Dhankund Loan Services'), findsOneWidget);
    expect(find.text('Dhankund Global Private Limited'), findsOneWidget);
  });

  testWidgets('CodeListScreen displays and searches CRM-synced Bank/NBFC codes', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CodeListScreen(
          initialCodes: [
            {
              'id': '1',
              'bank_name': 'HDFC Bank',
              'code': 'DHN-HDFC-101',
              'product_type': 'PL / BL',
              'branch_city': 'Indore',
            },
            {
              'id': '2',
              'bank_name': 'Bajaj Finserv',
              'code': 'DHN-BAJAJ-202',
              'product_type': 'BL / LAP',
              'branch_city': 'MP',
            },
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('HDFC Bank'), findsOneWidget);
    expect(find.text('DHN-HDFC-101'), findsOneWidget);
    expect(find.text('Bajaj Finserv'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Bajaj');
    await tester.pump();
    expect(find.text('Bajaj Finserv'), findsOneWidget);
    expect(find.text('HDFC Bank'), findsNothing);
  });

  testWidgets('AiLoanChatbotSheet renders greeting, quick prompts, and input field', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AiLoanChatbotSheet()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dhankund AI Loan Assistant'), findsOneWidget);
    expect(find.text('Personal Loan required documents?'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });
}
