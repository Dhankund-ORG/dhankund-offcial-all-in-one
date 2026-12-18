import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/screens/dashboard_layout.dart';
import 'package:dhankund_crm/screens/login_screen.dart';
import 'package:dhankund_crm/theme/app_theme.dart';
import 'package:dhankund_crm/utils/responsive_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ResponsiveUtils breakpoints and dimensions', () {
    testWidgets('Mobile viewport (375x812) caps dialogs and fields safely', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late bool isMobile;
      late bool isDesktop;
      late double dialogW;
      late double fieldW;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              isMobile = ResponsiveUtils.isMobile(context);
              isDesktop = ResponsiveUtils.isDesktop(context);
              dialogW = ResponsiveUtils.dialogWidth(context, 780);
              fieldW = ResponsiveUtils.fieldWidth(context, 280);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(isMobile, isTrue);
      expect(isDesktop, isFalse);
      expect(dialogW, lessThanOrEqualTo(375 - 56));
      expect(dialogW, greaterThanOrEqualTo(240));
      expect(fieldW, lessThanOrEqualTo(375 - 64));
      expect(fieldW, greaterThanOrEqualTo(180));
    });

    testWidgets('Desktop viewport (1440x900) preserves exact desktop widths', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late bool isMobile;
      late bool isDesktop;
      late double dialogW;
      late double fieldW;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              isMobile = ResponsiveUtils.isMobile(context);
              isDesktop = ResponsiveUtils.isDesktop(context);
              dialogW = ResponsiveUtils.dialogWidth(context, 780);
              fieldW = ResponsiveUtils.fieldWidth(context, 280);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(isMobile, isFalse);
      expect(isDesktop, isTrue);
      expect(dialogW, 780);
      expect(fieldW, 280);
    });
  });

  group('LoginScreen responsive rendering', () {
    testWidgets('Renders cleanly without overflow on mobile Chrome size (375x812)', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.themeData,
          home: const LoginScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('Dhankund CRM'), findsOneWidget);
      expect(find.text('LOGIN'), findsOneWidget);
      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);

      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pump();
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('DashboardLayout desktop vs mobile behavior', () {
    const sampleUser = {
      'id': 'u_test_1',
      'name': 'Test Staff',
      'email': 'staff@dhankund.com',
      'role': 'staff',
    };

    testWidgets('Desktop (1440x900) keeps permanent sidebar and hides mobile bottom bar', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.themeData,
          home: const DashboardLayout(user: sampleUser),
        ),
      );
      await tester.pump();

      expect(find.text('DHANKUND'), findsOneWidget);
      expect(find.text('SECURE CHANNEL'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Mobile (375x812) shows bottom nav with Daily Leads and opens Drawer via More', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.themeData,
          home: const DashboardLayout(user: sampleUser),
        ),
      );
      await tester.pump();

      // Mobile hides permanent desktop sidebar and shows compact header + bottom nav
      expect(find.text('SECURE CHANNEL'), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('Daily Leads'), findsOneWidget);
      expect(find.text('Loans'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);

      // Tap Daily Leads in mobile bottom navigation bar
      await tester.tap(find.text('Daily Leads'));
      await tester.pump();
      expect(find.text('Daily Leads'), findsWidgets);

      // Tap More to open the full CRM drawer menu
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('DHANKUND'), findsOneWidget);
      expect(find.text('Banker Policies'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Web mobile Chrome configuration', () {
    test('web/index.html declares responsive mobile viewport meta tag', () {
      final html = File('web/index.html').readAsStringSync();
      expect(html, contains('name="viewport"'));
      expect(html, contains('width=device-width'));
      expect(html, contains('initial-scale=1.0'));
      expect(html, contains('viewport-fit=cover'));
    });

    test('web/manifest.json defines Dhankund CRM branding and flexible orientation', () {
      final manifest = File('web/manifest.json').readAsStringSync();
      expect(manifest, contains('"name": "Dhankund CRM"'));
      expect(manifest, contains('"orientation": "any"'));
    });
  });
}
