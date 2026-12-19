import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/screens/dashboard_layout.dart';
import 'package:dhankund_crm/screens/pages/loan_lead_form_page.dart';
import 'package:dhankund_crm/theme/app_theme.dart';
import 'package:dhankund_crm/theme/crm_theme_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    CrmThemeController.current.value = CrmThemes.corporateIndigo;
  });

  group('CRM 5-Theme System & Patterns', () {
    test('Defines 5 distinct themes with 5 unique background patterns', () {
      expect(CrmThemes.all.length, 5);
      final ids = CrmThemes.all.map((t) => t.id).toSet();
      final patterns = CrmThemes.all.map((t) => t.pattern).toSet();
      expect(ids.length, 5);
      expect(patterns.length, 5);
      expect(CrmThemes.byId('royal_emerald').name, 'Royal Emerald Finance');
      expect(CrmThemes.byId('unknown_id').id, CrmThemes.corporateIndigo.id);
    });

    testWidgets('Theme switcher dialog switches theme live on DashboardLayout', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ValueListenableBuilder<CrmThemePreset>(
          valueListenable: CrmThemeController.current,
          builder: (_, preset, __) => MaterialApp(
            theme: AppTheme.buildThemeData(preset),
            home: const DashboardLayout(
              user: {'id': 'u1', 'name': 'Admin', 'email': 'info@dhankund.com', 'role': 'admin'},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Theme'), findsOneWidget);
      await tester.tap(find.text('Theme'));
      await tester.pumpAndSettle();

      expect(find.text('CRM Theme & Pattern'), findsOneWidget);
      expect(find.text('Royal Emerald Finance'), findsOneWidget);
      expect(find.text('Imperial Gold & Ivory'), findsOneWidget);
      expect(find.text('Midnight Sapphire'), findsOneWidget);
      expect(find.text('Crimson Velvet Rose'), findsOneWidget);

      await tester.tap(find.text('Royal Emerald Finance'));
      await tester.pumpAndSettle();
      expect(CrmThemeController.current.value.id, 'royal_emerald');

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('LoanLeadFormPage Referrer Change & Multi-Company Simultaneous Login', () {
    testWidgets('Shows Change Referrer control and dynamic Multi-Company Login cards', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final existingLead = <String, dynamic>{
        'id': 'loan_1',
        'lead_id': '2612191000000001',
        'loan_type': 'Home Loan',
        'full_name': 'Suresh Kumar',
        'mobile_number': '9876543210',
        'loan_amount': '2500000',
        'status': 'Login done',
        'referrer_id': 'u_dsa_1',
        'referrer_name': 'Rajesh DSA (dsa)',
        'login_company_name': 'HDFC Bank',
        'bank_executive_name': 'Amit Verma',
        'is_multi_company_login': false,
        'additional_company_logins': const [],
      };

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.themeData,
          home: LoanLeadFormPage(existingLead: existingLead),
        ),
      );
      await tester.pump();

      // Verify Referrer display & Change Referrer button exist
      expect(find.text('Rajesh DSA (dsa)'), findsOneWidget);
      expect(find.text('Change Referrer'), findsOneWidget);

      // Scroll down to Simultaneous Multi-Company Login toggle
      final toggleFinder = find.text('Simultaneous Multi-Company Login (2+ Companies/Banks)?');
      await tester.scrollUntilVisible(toggleFinder, 300, scrollable: find.byType(Scrollable).first);
      expect(toggleFinder, findsOneWidget);

      // Enable Simultaneous Multi-Company Login -> auto-adds Company #1
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();
      expect(find.text('Additional Login Company #1'), findsOneWidget);

      // Add a second simultaneous login company
      final addAnotherFinder = find.text('Add Another Login Company');
      await tester.scrollUntilVisible(addAnotherFinder, 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(addAnotherFinder);
      await tester.pumpAndSettle();
      expect(find.text('Additional Login Company #2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
