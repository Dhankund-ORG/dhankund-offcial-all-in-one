import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/utils/indian_currency.dart';
import 'package:dhankund_crm/utils/loan_form_helpers.dart';

void main() {
  group('Indian currency formatting & input formatter', () {
    test('formats amounts with Indian comma grouping and /- suffix', () {
      expect(formatIndianAmount(300000), '₹3,00,000/-');
      expect(formatIndianAmount('300000', showSymbol: false), '3,00,000/-');
      expect(formatIndianAmount(1250000), '₹12,50,000/-');
      expect(formatIndianAmount(10000000), '₹1,00,00,000/-');
      expect(formatIndianAmount(999), '₹999/-');
      expect(formatIndianAmount(0), '₹0/-');
      expect(formatIndianAmount(''), '—');
      expect(formatIndianAmount(null), '—');
    });

    test('pre-fills and strips Indian formatted inputs cleanly', () {
      expect(formatIndianInput('300000'), '3,00,000');
      expect(formatIndianInput('₹12,50,000/-'), '12,50,000');
      expect(stripIndianCommas('₹3,00,000/-'), '300000');
      expect(parseIndianAmount('3,00,000'), 300000.0);
    });

    test('IndianNumberInputFormatter inserts commas while typing', () {
      const formatter = IndianNumberInputFormatter();
      final res = formatter.formatEditUpdate(
        const TextEditingValue(text: '30000'),
        const TextEditingValue(
          text: '300000',
          selection: TextSelection.collapsed(offset: 6),
        ),
      );
      expect(res.text, '3,00,000');
      expect(res.selection.baseOffset, 8);
    });
  });

  group('Loan pipeline conditional options & document rules', () {
    test('shows occupation income options for all loans EXCEPT Personal Loan & Business Loan', () {
      expect(requiresOccupationIncomeOptions('Personal Loan'), isFalse);
      expect(requiresOccupationIncomeOptions('Business Loan'), isFalse);
      expect(requiresOccupationIncomeOptions('Home Loan'), isTrue);
      expect(requiresOccupationIncomeOptions('Mortgage Loan'), isTrue);
      expect(requiresOccupationIncomeOptions('Car Loan'), isTrue);
      expect(requiresOccupationIncomeOptions('Commercial Vehicle Loan'), isTrue);
      expect(requiresOccupationIncomeOptions('Credit Card'), isTrue);
      expect(requiresOccupationIncomeOptions('CC/OD Limit'), isTrue);
    });

    test('removes Property Papers for Personal Loan, Business Loan, and Credit Card only', () {
      expect(requiresPropertyPapers('Personal Loan'), isFalse);
      expect(requiresPropertyPapers('Business Loan'), isFalse);
      expect(requiresPropertyPapers('Credit Card'), isFalse);
      expect(requiresPropertyPapers('Home Loan'), isTrue);
      expect(requiresPropertyPapers('Mortgage Loan'), isTrue);
      expect(requiresPropertyPapers('Car Loan'), isTrue);
      expect(requiresPropertyPapers('Commercial Vehicle Loan'), isTrue);
      expect(requiresPropertyPapers('CC/OD Limit'), isTrue);
    });

    test('includes and normalizes new Loan Pipeline filter statuses', () {
      expect(kLoanLeadStatuses, contains('Disbursed but query pending'));
      expect(kLoanLeadStatuses, contains('Partially Disbursed'));
      expect(kLoanLeadStatuses, contains('Customer Not interested'));

      expect(
        normalizeLoanLeadStatus('disbursed but query pending'),
        'Disbursed but query pending',
      );
      expect(
        normalizeLoanLeadStatus('  Partially Disbursed  '),
        'Partially Disbursed',
      );
      expect(
        normalizeLoanLeadStatus('CUSTOMER NOT INTERESTED'),
        'Customer Not interested',
      );
      expect(normalizeLoanLeadStatus('Approved'), 'Sanctioned');
      expect(normalizeLoanLeadStatus(null), 'Pending Details');
    });
  });
}
