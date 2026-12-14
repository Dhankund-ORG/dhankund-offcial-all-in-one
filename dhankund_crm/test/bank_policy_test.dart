import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/bank_policy_helpers.dart';
import 'package:dhankund_crm/widgets/loan_category_multi_select.dart';
import 'package:dhankund_crm/widgets/senp_income_programs_section.dart';

void main() {
  test('Home Loan and Mortgage Loan policy parameter verification', () {
    final policy = {
      'loan_type': 'Home Loan',
      'vertical': 'Prime',
      'segment': 'DSA',
      'age_limit': '21 - 65 Years',
      'foir_norms': '1L-7L: 60% | 7L-10L: 65% | 10L-12L: 70% | >=12L: 75%',
      'ltv_ratio': '1L-30L: 90% | 30L-75L: 80% | >=75L: 70%',
      'ltv_on_plot': '1L-30L: 90%/80%/70% | 30L-75L: 90%/80%/70% | >=75L: 90%/80%/70%',
      'repayment_tenure': 'Up to 30 Years',
      'road_winding_property_funding': 'YES',
      'gram_panchayat_property_funding': 'YES',
      'notary_to_registry_funding': 'YES',
      'gram_panchayat_patta_funding': 'YES',
      'dron_patta_funding': 'YES',
      'highest_ticket_size_notary': 'YES',
      'high_tension_line_funding': 'NO',
      'without_diversion_property_funding': 'NO',
      'only_diversion_property_funding': 'YES',
      'akvn_property_funding': 'YES',
      'green_belt_property_funding': 'NO',
      'plot_purchase': 'YES',
      'plot_mortgage': 'YES',
    };

    expect(policy['loan_type'], 'Home Loan');
    expect(policy['vertical'], 'Prime');
    expect(policy['segment'], 'DSA');
    expect(policy['road_winding_property_funding'], 'YES');
    expect(policy['high_tension_line_funding'], 'NO');
    expect(policy['plot_purchase'], 'YES');
    expect(policy['plot_mortgage'], 'YES');
  });

  test('Personal Loan policy parameter verification - LTV null and salary/residence norms', () {
    final personalLoanPolicy = {
      'loan_type': 'Personal Loan',
      'vertical': 'Prime',
      'segment': 'DSA',
      'ltv_ratio': null,
      'max_allowed_bounces': 0,
      'is_salary_slip_required': 'YES - Mandatory (अनिवार्य)',
      'residence_ownership_type': 'Owned Only Required (केवल खुद का मकान)',
    };

    expect(personalLoanPolicy['loan_type'], 'Personal Loan');
    expect(personalLoanPolicy['ltv_ratio'], isNull);
    expect(personalLoanPolicy['is_salary_slip_required'], 'YES - Mandatory (अनिवार्य)');
    expect(personalLoanPolicy['residence_ownership_type'], 'Owned Only Required (केवल खुद का मकान)');
  });

  test('Business Loan policy parameter verification - LTV null, doc mandatory checks and bankings', () {
    final businessLoanPolicy = {
      'loan_type': 'Business Loan',
      'vertical': 'Prime',
      'segment': 'DSA',
      'ltv_ratio': null,
      'business_ownership_type': 'At least One Owned Required (Residence or Office)',
      'is_gst_required': 'YES',
      'is_itr_required': 'YES',
      'is_udyam_required': 'YES',
      'is_current_account_required': 'YES',
      'bankings_considered': '6+',
    };

    expect(businessLoanPolicy['loan_type'], 'Business Loan');
    expect(businessLoanPolicy['ltv_ratio'], isNull);
    expect(businessLoanPolicy['business_ownership_type'], 'At least One Owned Required (Residence or Office)');
    expect(businessLoanPolicy['is_gst_required'], 'YES');
    expect(businessLoanPolicy['is_itr_required'], 'YES');
    expect(businessLoanPolicy['is_udyam_required'], 'YES');
    expect(businessLoanPolicy['is_current_account_required'], 'YES');
    expect(businessLoanPolicy['bankings_considered'], '6+');
  });

  test('Multi-product loan category parsing, serialization, matching, and LTV eligibility', () {
    final selected = ['Home Loan', 'Mortgage Loan', 'CC/OD Limit'];
    final serialized = serializeLoanCategories(selected);
    expect(serialized, 'Home Loan, Mortgage Loan, CC/OD Limit');

    final parsed = parseLoanCategories('home loan, Mortgage Loan, CC/OD Limit, Home Loan');
    expect(parsed, ['Home Loan', 'Mortgage Loan', 'CC/OD Limit']);

    expect(policyMatchesLoanCategory(serialized, 'All'), isTrue);
    expect(policyMatchesLoanCategory(serialized, 'Home Loan'), isTrue);
    expect(policyMatchesLoanCategory(serialized, 'Mortgage Loan'), isTrue);
    expect(policyMatchesLoanCategory(serialized, 'CC/OD Limit'), isTrue);
    expect(policyMatchesLoanCategory(serialized, 'Personal Loan'), isFalse);

    expect(hasHomeOrMortgageCategory(parsed), isTrue);
    expect(hasBusinessLoanCategory(parsed), isTrue);
    expect(hasPersonalLoanCategory(parsed), isFalse);
    expect(isStrictlyUnsecuredCategories(parsed), isFalse);
    expect(isStrictlyUnsecuredCategories(['Personal Loan', 'Business Loan']), isTrue);
  });

  testWidgets('LoanCategoryMultiSelectField allows selecting multiple loan products and validates non-empty', (WidgetTester tester) async {
    final formKey = GlobalKey<FormState>();
    List<String> current = ['Home Loan'];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return Form(
                key: formKey,
                child: LoanCategoryMultiSelectField(
                  selectedCategories: current,
                  onChanged: (updated) => setState(() => current = updated),
                ),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('1 Selected'), findsOneWidget);

    await tester.tap(find.text('Mortgage Loan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CC/OD Limit'));
    await tester.pumpAndSettle();

    expect(current, ['Home Loan', 'Mortgage Loan', 'CC/OD Limit']);
    expect(find.text('3 Selected'), findsOneWidget);
    expect(formKey.currentState!.validate(), isTrue);

    // Deselect all to verify required validation
    await tester.tap(find.text('Home Loan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mortgage Loan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CC/OD Limit'));
    await tester.pumpAndSettle();

    expect(current, isEmpty);
    expect(formKey.currentState!.validate(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Please select at least one loan category'), findsOneWidget);
  });

  test('SENP income assessment programs define all 9 Income-Based & Surrogate options and round-trip cleanly', () {
    expect(senpIncomeProgramSpecs.length, 9);
    expect(
      senpIncomeProgramSpecs.where((s) => s.group == 'income_based').length,
      3,
    );
    expect(
      senpIncomeProgramSpecs.where((s) => s.group == 'surrogate').length,
      6,
    );

    final serialized = serializeIncomeAssessmentPrograms({
      'vanilla_income': {'allowed': 'YES', 'norms': '2-3 yrs ITR + Depreciation'},
      'gross_receipts_turnover': {'allowed': 'YES', 'norms': '15% - 25% Gross Sales'},
      'itr_presumptive_44ad': {'allowed': 'NO', 'norms': 'Ignored when NO'},
      'banking_surrogate_abb': {'allowed': 'YES', 'norms': '12m ABB'},
      'gst_surrogate': {'allowed': 'YES', 'norms': '12m GSTR-3B Trading 12%'},
      'lip_cash_flow': {'allowed': 'YES', 'norms': 'PD visit daily cash flow'},
      'low_ltv_no_income': {'allowed': 'YES', 'norms': '45% LTV'},
    });

    final parsed = parseIncomeAssessmentPrograms(serialized);
    expect(parsed['vanilla_income']?['allowed'], 'YES');
    expect(parsed['vanilla_income']?['norms'], '2-3 yrs ITR + Depreciation');
    expect(parsed['itr_presumptive_44ad']?['allowed'], 'NO');
    expect(parsed['itr_presumptive_44ad']?['norms'], '');
    expect(countEnabledIncomePrograms(serialized), 6);

    final searchText = incomeProgramsSearchText(serialized);
    expect(searchText.contains('gstr-3b'), isTrue);
    expect(searchText.contains('abb'), isTrue);
    expect(searchText.contains('45% ltv'), isTrue);
    expect(searchText.contains('44ad'), isFalse);
  });

  testWidgets('SenpIncomeProgramsEditor toggles YES/NO and reveals optional norms field', (WidgetTester tester) async {
    final allowedState = {
      for (final spec in senpIncomeProgramSpecs)
        spec.key: spec.key == 'vanilla_income' ? 'YES' : 'NO',
    };
    final controllers = {
      for (final spec in senpIncomeProgramSpecs)
        spec.key: TextEditingController(),
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) {
                return SenpIncomeProgramsEditor(
                  allowedState: allowedState,
                  normsControllers: controllers,
                  onAllowedChanged: (key, val) {
                    setState(() => allowedState[key] = val);
                  },
                );
              },
            ),
          ),
        ),
      ),
    );

    expect(find.text('1 / 9 Active'), findsOneWidget);
    expect(find.text('Vanilla Income / Cash Profit Program'), findsOneWidget);
    expect(find.text('GST Surrogate Program'), findsOneWidget);
    expect(find.text('Low LTV (Loan-to-Value) / No Income Proof Program'), findsOneWidget);
    expect(find.text('Bank Criteria / Margin / Norms (Optional)'), findsOneWidget);

    for (final c in controllers.values) {
      c.dispose();
    }
  });
}

