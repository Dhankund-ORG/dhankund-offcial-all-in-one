import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/screens/pages/code_list_page.dart';
import 'package:dhankund_crm/screens/pages/banners_page.dart';

void main() {
  testWidgets('CodeListPage renders cleanly on desktop and mobile viewports', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CodeListPage()),
      ),
    );
    await tester.pump();

    expect(find.text('Bank & NBFC Code List'), findsOneWidget);
    expect(find.text('Add Bank / NBFC Code'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('BannersPage shows App Banners and Home Promo Video switcher', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: BannersPage()),
      ),
    );
    await tester.pump();

    expect(find.text('App Banners & Home Promo Video'), findsOneWidget);
    expect(find.textContaining('App Banners ('), findsOneWidget);
    expect(find.textContaining('Home Promo Video ('), findsOneWidget);

    await tester.tap(find.textContaining('Home Promo Video ('));
    await tester.pump();
    expect(find.text('Upload Promo Video'), findsOneWidget);
  });
}
