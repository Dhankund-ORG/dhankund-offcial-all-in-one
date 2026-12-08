import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/api_service.dart';
import 'package:dhankund_crm/bank_policy_helpers.dart';
import 'package:dhankund_crm/widgets/banner_image_editor_dialog.dart';

void main() {
  test('computeBankPolicySummary dynamically computes banks, max LTV, M-profile coverage, and ticket range', () {
    final policies = [
      {
        'bank_name': 'HDFC Bank',
        'loan_type': 'Home Loan, Mortgage Loan',
        'vertical': 'Prime',
        'product_type': 'Prime',
        'segment': 'DSA',
        'ltv_ratio': '1L-30L: 90% | 30L-75L: 80%',
        'm_profile_allowed': 'YES',
        'min_ticket_size': '₹1,00,000',
        'max_ticket_size': '₹5 Cr',
      },
      {
        'bank_name': 'ICICI Bank',
        'loan_type': 'Personal Loan',
        'vertical': 'Affordable',
        'product_type': 'Affordable',
        'segment': 'Connector',
        'ltv_ratio': null,
        'm_profile_allowed': 'NO',
        'min_ticket_size': '₹50K',
        'max_ticket_size': '₹40 Lakh',
      },
      {
        'bank_name': 'hdfc bank ',
        'loan_type': 'Mortgage Loan',
        'vertical': 'Prime',
        'product_type': 'Prime',
        'segment': 'Direct',
        'ltv_ratio': 'Up to 85% LTV',
        'm_profile_allowed': 'YES',
        'min_ticket_size': '₹5 Lakh',
        'max_ticket_size': '₹10 Cr',
      },
    ];

    final summary = computeBankPolicySummary(policies);
    expect(summary.totalPolicies, 3);
    expect(summary.activeBanksCount, 2); // HDFC Bank deduplicated case-insensitively
    expect(summary.activeBanksLabel, '2 Banks');
    expect(summary.maxPropertyLtvPercent, 90.0);
    expect(summary.maxLtvLabel, 'Up to 90% LTV');
    expect(summary.securedPoliciesCount, 2);
    expect(summary.mProfileSupportedCount, 2);
    expect(summary.mProfileLabel, '2 / 3 Policies');
    expect(summary.minTicketRupees, 50000.0);
    expect(summary.maxTicketRupees, 100000000.0);
    expect(summary.ticketRangeLabel, '₹50K to ₹10 Cr');
  });

  test('computeBankPolicySummary handles empty policy list gracefully', () {
    final summary = computeBankPolicySummary(const []);
    expect(summary.activeBanksCount, 0);
    expect(summary.activeBanksLabel, '0 Banks');
    expect(summary.maxLtvLabel, 'N/A');
    expect(summary.mProfileLabel, '0 / 0 Policies');
    expect(summary.ticketRangeLabel, 'N/A');
  });

  test('policyMatchesProductTier and policyMatchesChannelSegment filter accurately', () {
    final policy = {
      'product_type': 'Prime',
      'vertical': 'Prime',
      'segment': 'DSA',
    };

    expect(policyMatchesProductTier(policy, 'All'), isTrue);
    expect(policyMatchesProductTier(policy, 'Prime'), isTrue);
    expect(policyMatchesProductTier(policy, 'Affordable'), isFalse);

    expect(policyMatchesChannelSegment(policy, 'All'), isTrue);
    expect(policyMatchesChannelSegment(policy, 'DSA'), isTrue);
    expect(policyMatchesChannelSegment(policy, 'Connector'), isFalse);
  });

  test('ApiClient.resolveMediaUrl normalizes full URLs, relative download paths, and bare R2 keys', () {
    ApiClient.baseUrl = 'https://api.dhankund.com';

    expect(ApiClient.resolveMediaUrl(null), isNull);
    expect(ApiClient.resolveMediaUrl('   '), isNull);
    expect(
      ApiClient.resolveMediaUrl('https://api.dhankund.com/api/v1/download/banners%2F1.png'),
      'https://api.dhankund.com/api/v1/download/banners%2F1.png',
    );
    expect(
      ApiClient.resolveMediaUrl('/api/v1/download/banners%2F1.png'),
      'https://api.dhankund.com/api/v1/download/banners%2F1.png',
    );
    expect(
      ApiClient.resolveMediaUrl('banners/123_banner.png'),
      'https://api.dhankund.com/api/v1/download/banners%2F123_banner.png',
    );
  });

  test('Banner aspect presets include mobile app 2.5:1 standard banner size', () {
    expect(bannerAspectPresets.first.aspectRatio, 2.5);
    expect(bannerAspectPresets.first.outputWidth, 1200);
    expect(bannerAspectPresets.first.outputHeight, 480);
  });
}
