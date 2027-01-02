import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/utils/incentive_calculator.dart';

void main() {
  group('IncentiveCalculator designation mapping', () {
    test('maps all 5 current Dhankund employees accurately by designation', () {
      expect(
        IncentiveCalculator.inferCategory(
          designation: 'Operations Head',
          employeeId: 'staff_mayank',
        ),
        'operations_head',
      );
      expect(
        IncentiveCalculator.inferCategory(
          designation: 'Customer Support Manager',
          employeeId: 'staff_anil',
        ),
        'marketing_support',
      );
      expect(
        IncentiveCalculator.inferCategory(
          designation: 'Marketing / Business Development Manager',
          employeeId: 'staff_pawan',
        ),
        'marketing_support',
      );
      expect(
        IncentiveCalculator.inferCategory(
          designation: 'Telecalling / Relationship Manager',
          employeeId: 'staff_divya',
        ),
        'telecaller',
      );
      expect(
        IncentiveCalculator.inferCategory(
          designation: 'Telecalling / Relationship Manager',
          employeeId: 'staff_preeti',
        ),
        'telecaller',
      );
    });
  });

  group('IncentiveCalculator official poster examples', () {
    test('Telecalling Team: ₹30L PL+BL gives ₹3,000 bumper + ₹10,500 extra = ₹13,500 (+₹13k = ₹26,500)', () {
      final res = IncentiveCalculator.calculate(
        category: 'telecaller',
        unsecuredDisbursement: 3000000,
      );
      expect(res.salaryJustified, isTrue);
      expect(res.bumperIncentive, 3000);
      expect(res.extraIncentive, 10500);
      expect(res.totalIncentive, 13500);
      expect(13000 + res.totalIncentive, 26500);
    });

    test('Operations Head: ₹5Cr (2.5Cr Unsec + 2.5Cr Sec) gives ₹3,000 + ₹17,500 + ₹5,000 = ₹25,500 (+₹13k = ₹38,500)', () {
      final res = IncentiveCalculator.calculate(
        category: 'operations_head',
        unsecuredDisbursement: 25000000,
        securedDisbursement: 25000000,
      );
      expect(res.salaryJustified, isTrue);
      expect(res.bumperIncentive, 3000);
      expect(res.extraUnsecuredIncentive, 17500);
      expect(res.extraSecuredIncentive, 5000);
      expect(res.extraIncentive, 22500);
      expect(res.totalIncentive, 25500);
      expect(13000 + res.totalIncentive, 38500);
    });

    test('Marketing & Customer Support: ₹2Cr HL+LAP gives ₹3,000 bumper + ₹30,000 extra = ₹33,000 (+₹13k = ₹46,000)', () {
      final res = IncentiveCalculator.calculate(
        category: 'marketing_support',
        securedDisbursement: 20000000,
      );
      expect(res.salaryJustified, isTrue);
      expect(res.bumperIncentive, 3000);
      expect(res.extraIncentive, 30000);
      expect(res.totalIncentive, 33000);
      expect(13000 + res.totalIncentive, 46000);
    });

    test('Below minimum target returns ₹0 incentive and salaryJustified = false', () {
      final res = IncentiveCalculator.calculate(
        category: 'marketing_support',
        securedDisbursement: 4000000,
      );
      expect(res.salaryJustified, isFalse);
      expect(res.bumperIncentive, 0);
      expect(res.extraIncentive, 0);
      expect(res.totalIncentive, 0);
    });
  });
}
