import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/api_service.dart';

void main() {
  group('CRM Primary Admin Delete Permission', () {
    tearDown(() {
      ApiClient.currentUserRole = null;
      ApiClient.currentUserEmail = null;
    });

    test('only dhankundloans@gmail.com with admin role is primary admin', () {
      ApiClient.currentUserRole = 'admin';
      ApiClient.currentUserEmail = 'dhankundloans@gmail.com';
      expect(ApiClient.isPrimaryAdmin, isTrue);

      ApiClient.currentUserEmail = 'DHANKUNDLOANS@GMAIL.COM';
      expect(ApiClient.isPrimaryAdmin, isTrue);
    });

    test('staff users cannot see lead delete controls', () {
      for (final email in const [
        'Mayank@dhankund.com',
        'Anil@dhankund.com',
        'Pawan@dhankund.com',
        'Divya@dhankund.com',
        'Preeti@dhankund.com',
      ]) {
        ApiClient.currentUserRole = 'staff';
        ApiClient.currentUserEmail = email;
        expect(ApiClient.isPrimaryAdmin, isFalse, reason: '$email must not be primary admin');
      }
    });
  });
}
