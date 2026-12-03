import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/referral_payout.dart';

void main() {
  group('referralPayout', () {
    test('ignores empty, non-numeric and non-positive amounts', () {
      expect(referralPayout(null), 0);
      expect(referralPayout(''), 0);
      expect(referralPayout('Message: call me back'), 0);
      expect(referralPayout(-500000), 0);
      expect(referralPayout(0), 0);
    });

    test('applies the lower slab to amounts at or below the first boundary', () {
      expect(referralPayout(500000), 500000 * 0.0030);
      expect(referralPayout('5,00,000'), 500000 * 0.0030);
      expect(referralPayout(1000000), 1000000 * 0.0030);
    });

    test('steps up the slab at each boundary', () {
      expect(referralPayout(1000001), 1000001 * 0.0035);
      expect(referralPayout(2000001), 2000001 * 0.0040);
      expect(referralPayout(5000001), 5000001 * 0.0045);
      expect(referralPayout(10000001), 10000001 * 0.0050);
      expect(referralPayout(50000000), 50000000 * 0.0050);
    });

    test('a 40 lakh referral does not earn a flat 5,000', () {
      final payout = referralPayout(4000000);
      expect(payout, 4000000 * 0.0040);
      expect(payout, isNot(5000));
    });
  });
}
