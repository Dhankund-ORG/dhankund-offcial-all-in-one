// Referral payout rule: a percentage of the referred loan amount, on a rising
// slab. Mirrors worker/referrals.js so the ledger summary, the per-row reward
// and the overview API agree. Keep both lists in step when the slabs change.
const List<({double min, double rate})> kReferralPayoutSlabs = [
  (min: 10000001, rate: 0.0050), // 0.50%
  (min: 5000001, rate: 0.0045), // 0.45%
  (min: 2000001, rate: 0.0040), // 0.40%
  (min: 1000001, rate: 0.0035), // 0.35%
  (min: 1, rate: 0.0030), // 0.30%
];

/// Commission owed for a referred loan of [amount] rupees.
///
/// Anything that is not a positive number (a WhatsApp note, an empty form
/// field) earns nothing instead of throwing.
double referralPayout(Object? amount) {
  final value = amount is num
      ? amount.toDouble()
      : double.tryParse((amount ?? '').toString().replaceAll('/-', '').replaceAll(RegExp(r'[\s,₹]'), '')) ?? 0;
  if (value <= 0) return 0;
  for (final slab in kReferralPayoutSlabs) {
    if (value >= slab.min) return value * slab.rate;
  }
  return 0;
}
