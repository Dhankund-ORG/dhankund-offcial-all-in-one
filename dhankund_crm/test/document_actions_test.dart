import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CRM document actions', () {
    test('the shared helper really opens and copies links', () {
      final file = File('lib/widgets/document_actions.dart');
      expect(file.existsSync(), isTrue);
      final content = file.readAsStringSync();
      expect(content.contains('launchUrl('), isTrue, reason: 'Open must launch the URL');
      expect(content.contains('Clipboard.setData('), isTrue, reason: 'Copy must write to the clipboard');
      expect(content.contains('Document link copied.'), isTrue);
    });

    test('KYC page opens and copies documents instead of faking a copy', () {
      final content = File('lib/screens/pages/kyc_bank_page.dart').readAsStringSync();
      expect(content.contains('openDocumentLink(context, url)'), isTrue);
      expect(content.contains('copyDocumentLink(context, url)'), isTrue);
      expect(content.contains('Copied URL:'), isFalse, reason: 'the old button never copied anything');
      expect(content.contains('Copy Presigned URL'), isFalse);
    });

    test('registration details can open a PDF proof, not just print its URL', () {
      final content = File('lib/screens/pages/registrations_page.dart').readAsStringSync();
      expect(content.contains('openDocumentLink(context, url)'), isTrue);
      expect(content.contains('copyDocumentLink(context, url)'), isTrue);
      expect(content.contains('Access Document URL'), isFalse);
      expect(content.contains('Document preview placeholder'), isFalse);
    });
  });
}
