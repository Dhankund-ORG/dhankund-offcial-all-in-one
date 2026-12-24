// Referral payout rule: a percentage of the referred loan amount, on a rising
// slab. The CRM shows the same table (dhankund_crm/lib/referral_payout.dart), so
// an admin sees one number in the overview and the same number on the referral
// ledger. Keep the two lists in step when the slabs change.
export const REFERRAL_PAYOUT_SLABS = [
  { min: 10000001, rate: 0.0050 }, // 0.50%
  { min: 5000001, rate: 0.0045 }, // 0.45%
  { min: 2000001, rate: 0.0040 }, // 0.40%
  { min: 1000001, rate: 0.0035 }, // 0.35%
  { min: 1, rate: 0.0030 }, // 0.30%
];

// Amounts arrive as free text (a form field, a WhatsApp note), so anything that
// is not a positive number earns nothing instead of throwing.
export function referralPayout(amount) {
  const raw = typeof amount === 'number' ? amount : Number(String(amount == null ? '' : amount).replace(/[\s,₹]/g, ''));
  const value = Number.isFinite(raw) ? raw : 0;
  if (value <= 0) return 0;
  for (const slab of REFERRAL_PAYOUT_SLABS) {
    if (value >= slab.min) return value * slab.rate;
  }
  return 0;
}

// Same rule as SQL, so the overview totals stay a single round trip instead of
// loading every referral row into the Worker. Only the fixed slab constants and
// allowlisted status names are interpolated, never user input.
const ALLOWED_PAYOUT_STATUSES = new Set([
  'invited',
  'approved',
  'sanctioned',
  'disbursed',
  'earned',
  'rejected',
  'converted to pipeline',
]);

export function referralPayoutSumSql(statusOrList) {
  const statuses = (Array.isArray(statusOrList) ? statusOrList : [statusOrList])
    .map(function (s) { return String(s || '').trim().toLowerCase(); })
    .filter(function (s) { return ALLOWED_PAYOUT_STATUSES.has(s); });
  if (!statuses.length) return '0';
  const amount = "CAST(REPLACE(COALESCE(estimated_amount, ''), ',', '') AS REAL)";
  let payout = '0';
  for (let i = REFERRAL_PAYOUT_SLABS.length - 1; i >= 0; i -= 1) {
    const slab = REFERRAL_PAYOUT_SLABS[i];
    payout = `CASE WHEN ${amount} >= ${slab.min} THEN ${amount} * ${slab.rate.toFixed(4)} ELSE ${payout} END`;
  }
  const condition = statuses.length === 1
    ? `lower(status) = '${statuses[0]}'`
    : `lower(status) IN (${statuses.map(function (s) { return `'${s}'`; }).join(', ')})`;
  return `COALESCE(SUM(CASE WHEN ${condition} THEN (${payout}) ELSE 0 END), 0)`;
}
