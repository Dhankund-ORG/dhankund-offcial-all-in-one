import 'package:flutter_test/flutter_test.dart';
import 'package:dhankund_crm/widgets/custom_chart.dart';
import 'package:dhankund_crm/cloudflare_r2_service.dart';

void main() {
  group('Overview Chart & R2 Proof Key Helpers', () {
    test('computeChartCeiling scales cleanly for small and large registration counts', () {
      expect(computeChartCeiling([0, 0, 0, 0, 0, 0]), 4.0);
      expect(computeChartCeiling([0, 1, 2, 3, 2, 1]), 4.0);
      expect(computeChartCeiling([1, 3, 5, 7, 4, 6]), 8.0);
      expect(computeChartCeiling([2, 8, 15, 19, 10, 12]), 20.0);
      expect(computeChartCeiling([10, 45, 82, 60, 30, 50]), 100.0);
    });

    test('CloudflareR2Service.extractR2Key normalizes keys, strips query strings, and preserves external URLs', () {
      final r2 = CloudflareR2Service();
      expect(r2.extractR2Key('kyc_documents/pan_123.jpg'), 'kyc_documents/pan_123.jpg');
      expect(
        r2.extractR2Key('/api/v1/download/kyc_documents%2Fpan_123.jpg?exp=1700000&sig=abc'),
        'kyc_documents/pan_123.jpg',
      );
      expect(
        r2.extractR2Key('https://api.dhankund.com/api/v1/download/bank_proofs%2Fpassbook.png?exp=99&sig=xyz'),
        'bank_proofs/passbook.png',
      );
      expect(
        r2.extractR2Key('https://cdn.example.com/public/doc.pdf'),
        isNull,
      );
    });
  });
}
