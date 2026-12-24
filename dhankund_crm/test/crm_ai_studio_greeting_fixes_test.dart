import 'package:dhankund_crm/screens/pages/daily_lead_detail_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('buildFirstTimeGreetingMessage includes employee allotted mobile and default app download link', () {
    final msg = buildFirstTimeGreetingMessage(
      customerName: 'Rohan Sharma',
      loanType: 'Home Loan',
      loanAmount: '2500000',
      executiveName: 'Mayank',
      executiveMobile: '9876543210',
    );

    expect(msg, contains('Rohan Sharma'));
    expect(msg, contains('Home Loan'));
    expect(msg, contains('Mayank'));
    expect(msg, contains('Direct Mobile: 9876543210'));
    expect(msg, contains(kDefaultGreetingAppDownloadLink));
    expect(msg, contains('https://www.dhankund.com'));
  });

  test('buildFirstTimeGreetingMessage uses custom edited app download link when provided', () {
    final msg = buildFirstTimeGreetingMessage(
      customerName: 'Priya Verma',
      loanType: 'Mortgage Loan',
      executiveName: 'Divya',
      executiveMobile: '9988776655',
      appDownloadLink: 'https://www.dhankund.com/partner',
    );

    expect(msg, contains('Direct Mobile: 9988776655'));
    expect(msg, contains('https://www.dhankund.com/partner'));
    expect(msg, isNot(contains(kDefaultGreetingAppDownloadLink)));
  });

  test('buildFirstTimeGreetingMessage omits Direct Mobile line when no mobile allotted', () {
    final msg = buildFirstTimeGreetingMessage(
      customerName: 'Amit Patel',
      executiveName: 'Anil',
      executiveMobile: '',
    );

    expect(msg, contains('Anil'));
    expect(msg, isNot(contains('Direct Mobile:')));
    expect(msg, contains(kDefaultGreetingAppDownloadLink));
  });
}
