import 'package:flutter/material.dart';
import 'package:my_flutter_app/services/api_service.dart';
import 'package:my_flutter_app/presentation/shared/file_upload_widget.dart';

class MyEarningsScreen extends StatefulWidget {
  const MyEarningsScreen({super.key});
  @override
  State<MyEarningsScreen> createState() => _MyEarningsScreenState();
}

class _MyEarningsScreenState extends State<MyEarningsScreen> {
  final _api = ApiService();
  Map<String, dynamic> _userData = {};
  List<Map<String, dynamic>> _referrals = [];
  bool _isLoading = true;

  final _panController = TextEditingController();
  final _aadhaarController = TextEditingController();
  final _holderNameController = TextEditingController();
  final _bankNameController = TextEditingController();
  final _accountNoController = TextEditingController();
  final _ifscController = TextEditingController();

  @override
  void initState() { super.initState(); _loadData(); }
  @override
  void dispose() { _panController.dispose(); _aadhaarController.dispose(); _holderNameController.dispose(); _bankNameController.dispose(); _accountNoController.dispose(); _ifscController.dispose(); super.dispose(); }

  Future<void> _loadData() async {
    try {
      final profile = await _api.fetchMyProfile();
      final referrals = await _api.fetchMyReferrals();
      if (mounted) setState(() { _userData = profile; _referrals = referrals; _isLoading = false; });
    } catch (e) { if (mounted) setState(() => _isLoading = false); }
  }

  void _showKYCBottomSheet(BuildContext context) {
    _panController.text = (_userData['kycPan'] ?? '').toString();
    _aadhaarController.text = (_userData['kycAadhaar'] ?? '').toString();
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;
    String? localKycDocUrl = _userData['kycDocUrl'];
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.transparent, builder: (context) => StatefulBuilder(builder: (context, setModalState) => Container(
      padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      child: Form(key: formKey, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(child: Container(width: 50, height: 5, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)))),
        const SizedBox(height: 24), const Text('KYC Details', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF4A3AFF))),
        const SizedBox(height: 8), const Text('Submit your identity details; an admin verifies them before payouts unlock.', style: TextStyle(color: Colors.grey, fontSize: 13)),
        const SizedBox(height: 16),
        if ((_userData['kycSendBackReason'] ?? '').toString().trim().isNotEmpty && _userData['kycCompleted'] != true) ...[
          Container(width: double.infinity, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.red.shade200)), child: Row(children: [const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 20), const SizedBox(width: 8), Expanded(child: Text('Sent Back by Admin: ${_userData['kycSendBackReason']} — Please re-upload correct details & proof.', style: TextStyle(color: Colors.red.shade900, fontSize: 12, fontWeight: FontWeight.w600)))])),
          const SizedBox(height: 16),
        ] else if ((_userData['kycPan'] ?? '').toString().isNotEmpty) ...[
          Container(width: double.infinity, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(10)), child: const Row(children: [Icon(Icons.hourglass_top, color: Colors.orange, size: 18), SizedBox(width: 8), Expanded(child: Text('Details already submitted — awaiting admin verification.', style: TextStyle(color: Colors.black87, fontSize: 12)))])),
          const SizedBox(height: 16),
        ],
        const Text('PAN Card Number *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)), const SizedBox(height: 8),
        TextFormField(controller: _panController, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(hintText: 'Enter 10-digit PAN (e.g. ABCDE1234F)', prefixIcon: const Icon(Icons.credit_card_outlined), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), validator: (val) { if (val == null || val.trim().isEmpty) return 'PAN number is required'; if (!RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]{1}$').hasMatch(val.trim().toUpperCase())) return 'Invalid PAN Card Number format'; return null; }),
        const SizedBox(height: 16), const Text('Aadhaar Card Number *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)), const SizedBox(height: 8),
        TextFormField(controller: _aadhaarController, keyboardType: TextInputType.number, decoration: InputDecoration(hintText: 'Enter 12-digit Aadhaar Card Number', prefixIcon: const Icon(Icons.fingerprint), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), validator: (val) { if (val == null || val.trim().isEmpty) return 'Aadhaar number is required'; if (!RegExp(r'^[0-9]{12}$').hasMatch(val.trim())) return 'Invalid Aadhaar (must be exactly 12 digits)'; return null; }),
        const SizedBox(height: 16),
        if (localKycDocUrl != null && localKycDocUrl!.isNotEmpty) ...[Row(children: [const Icon(Icons.check_circle, color: Colors.green, size: 20), const SizedBox(width: 8), Expanded(child: Text('Document uploaded previously', style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.bold, fontSize: 13)))]), const SizedBox(height: 12)],
        FileUploadWidget(label: 'Upload KYC Document (Aadhaar / PAN) *', storagePath: 'kyc_documents', onUploadComplete: (url) => setModalState(() => localKycDocUrl = url)),
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, height: 56, child: ElevatedButton(
          onPressed: isSaving ? null : () async {
            if (!formKey.currentState!.validate()) return;
            if (localKycDocUrl == null || localKycDocUrl!.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please upload your KYC document (Aadhaar / PAN) to submit.'), backgroundColor: Colors.redAccent)); return; }
            setModalState(() => isSaving = true);
            try {
              final result = await _api.submitKyc(pan: _panController.text.trim().toUpperCase(), aadhaar: _aadhaarController.text.trim(), docUrl: localKycDocUrl ?? '');
              final wasReset = result['verificationReset'] == true;
              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(wasReset
                    ? 'KYC details changed. An admin must verify them again.'
                    : 'KYC details submitted. An admin will verify them.')));
                _loadData();
              }
            } catch (e) { setModalState(() => isSaving = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error updating KYC. ' + friendlyErrorMessage(e)))); }
          },
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4A3AFF), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          child: isSaving ? const CircularProgressIndicator(color: Colors.white) : const Text('Submit for Verification', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
        )),
      ]))),
    )));
  }

  void _showBankDetailsBottomSheet(BuildContext context) {
    _holderNameController.text = (_userData['bankAccountHolder'] ?? _userData['name'] ?? '').toString();
    _bankNameController.text = (_userData['bankName'] ?? '').toString();
    _accountNoController.text = (_userData['bankAccountNumber'] ?? '').toString();
    _ifscController.text = (_userData['bankIfsc'] ?? '').toString();
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;
    String? localBankProofUrl = _userData['bankProofUrl'];
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.transparent, builder: (context) => StatefulBuilder(builder: (context, setModalState) => Container(
      padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      child: Form(key: formKey, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(child: Container(width: 50, height: 5, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)))),
        const SizedBox(height: 24), const Text('Bank Account Details', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF4A3AFF))),
        const SizedBox(height: 8), const Text('Provide your bank details to enable direct commission transfers.', style: TextStyle(color: Colors.grey, fontSize: 13)),
        if ((_userData['bankSendBackReason'] ?? '').toString().trim().isNotEmpty && _userData['bankDetailsCompleted'] != true) ...[
          const SizedBox(height: 12),
          Container(width: double.infinity, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.red.shade200)), child: Row(children: [const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 20), const SizedBox(width: 8), Expanded(child: Text('Sent Back by Admin: ${_userData['bankSendBackReason']} — Please update details & upload valid proof.', style: TextStyle(color: Colors.red.shade900, fontSize: 12, fontWeight: FontWeight.w600)))])),
        ],
        const SizedBox(height: 20), const Text('Account Holder Name *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)), const SizedBox(height: 8),
        TextFormField(controller: _holderNameController, decoration: InputDecoration(hintText: 'Enter name as in passbook', prefixIcon: const Icon(Icons.person_outline), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), validator: (val) => (val == null || val.trim().isEmpty) ? 'Name is required' : null),
        const SizedBox(height: 16), const Text('Bank Name *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)), const SizedBox(height: 8),
        TextFormField(controller: _bankNameController, decoration: InputDecoration(hintText: 'e.g. State Bank of India', prefixIcon: const Icon(Icons.account_balance), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), validator: (val) => (val == null || val.trim().isEmpty) ? 'Bank name is required' : null),
        const SizedBox(height: 16), const Text('Account Number *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)), const SizedBox(height: 8),
        TextFormField(controller: _accountNoController, keyboardType: TextInputType.number, decoration: InputDecoration(hintText: 'Enter account number', prefixIcon: const Icon(Icons.numbers), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), validator: (val) => (val == null || val.trim().isEmpty) ? 'Account number is required' : null),
        const SizedBox(height: 16), const Text('IFSC Code *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)), const SizedBox(height: 8),
        TextFormField(controller: _ifscController, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(hintText: 'Enter 11-digit IFSC (e.g. SBIN0001234)', prefixIcon: const Icon(Icons.code), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), validator: (val) { if (val == null || val.trim().isEmpty) return 'IFSC code is required'; if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(val.trim().toUpperCase())) return 'Invalid IFSC Code format'; return null; }),
        const SizedBox(height: 16),
        if (localBankProofUrl != null && localBankProofUrl!.isNotEmpty) ...[Row(children: [const Icon(Icons.check_circle, color: Colors.green, size: 20), const SizedBox(width: 8), Expanded(child: Text('Bank proof uploaded previously', style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.bold, fontSize: 13)))]), const SizedBox(height: 12)],
        FileUploadWidget(label: 'Upload Bank Proof (Optional) - Passbook / Cheque', storagePath: 'bank_proofs', onUploadComplete: (url) => setModalState(() => localBankProofUrl = url)),
        const SizedBox(height: 28),
        SizedBox(width: double.infinity, height: 56, child: ElevatedButton(
          onPressed: isSaving ? null : () async {
            if (!formKey.currentState!.validate()) return;
            setModalState(() => isSaving = true);
            try {
              await _api.submitBank(holderName: _holderNameController.text.trim(), bankName: _bankNameController.text.trim(), accountNumber: _accountNoController.text.trim(), ifsc: _ifscController.text.trim().toUpperCase(), proofUrl: localBankProofUrl ?? '');
              if (context.mounted) { Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bank details submitted for admin verification.'))); _loadData(); }
            } catch (e) { setModalState(() => isSaving = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error linking bank. ' + friendlyErrorMessage(e)))); }
          },
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4A3AFF), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          child: isSaving ? const CircularProgressIndicator(color: Colors.white) : const Text('Link Account', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
        )),
      ]))),
    )));
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(backgroundColor: Color(0xFFF3F5F9), body: Center(child: CircularProgressIndicator(color: Color(0xFF4A3AFF))));
    final kycCompleted = _userData['kycCompleted'] == true;
    final kycSubmitted = !kycCompleted && ((_userData['kycPan'] ?? '').toString().isNotEmpty || (_userData['kycDocUrl'] ?? '').toString().isNotEmpty);
    final bankDetailsCompleted = _userData['bankDetailsCompleted'] == true;
    final bankSubmitted = !bankDetailsCompleted && ((_userData['bankAccountNumber'] ?? '').toString().isNotEmpty || (_userData['bankName'] ?? '').toString().isNotEmpty);
    final tasksCompleted = kycCompleted && bankDetailsCompleted;
    int earnedCount = 0; int inProcessCount = 0; List<Map<String, dynamic>> payoutList = [];
    for (var r in _referrals) {
      final status = (r['status'] ?? 'Invited').toString().toLowerCase();
      // Referrals carry no commission amount: the payout is decided after the
      // loan is disbursed, so show the status and never invent an amount.
      final name = (r['friend_name'] ?? 'Friend').toString();
      final loanType = (r['loan_type'] ?? 'Loan').toString();
      if (status == 'earned') { earnedCount++; payoutList.add({'name': name, 'loan_type': loanType, 'status': 'Disbursed', 'color': Colors.green}); }
      else if (status == 'approved') { inProcessCount++; payoutList.add({'name': name, 'loan_type': loanType, 'status': 'In process', 'color': Colors.orange}); }
    }
    return Scaffold(
      backgroundColor: const Color(0xFFF3F5F9),
      body: SafeArea(child: SingleChildScrollView(physics: const BouncingScrollPhysics(), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('My Earnings', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1A1D1F))),
        const SizedBox(height: 6), Text('Manage your profile setup and monitor referral payouts.', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
        const SizedBox(height: 20),
        Container(width: double.infinity, padding: const EdgeInsets.all(24), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF4A3AFF), Color(0xFF6C5DD3)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: const Color(0xFF4A3AFF).withOpacity(0.3), blurRadius: 20, offset: const Offset(0, 8))]), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('REFERRAL PAYOUTS', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1)),
          const SizedBox(height: 8), const Text('Credited after disbursal', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10), const Text('Commission is calculated once the referred loan is disbursed, as per the lender policy for that case.', style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.4)),
          const SizedBox(height: 16), const Divider(color: Colors.white24, height: 1), const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Disbursed Referrals', style: TextStyle(color: Colors.white70, fontSize: 11)), const SizedBox(height: 4), Text('$earnedCount', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold))]),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [const Text('In Process', style: TextStyle(color: Colors.white70, fontSize: 11)), const SizedBox(height: 4), Text('$inProcessCount', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold))]),
          ]),
        ])),
        const SizedBox(height: 28),
        _buildTaskCard(
          title: '1. KYC Verification',
          subtitle: kycCompleted
              ? 'PAN: ${_userData['kycPan'] ?? ''} • Verified by admin${(_userData['kycDocUrl'] != null && _userData['kycDocUrl'].toString().isNotEmpty) ? ' • Document uploaded' : ''}'
              : ((_userData['kycSendBackReason'] ?? '').toString().trim().isNotEmpty)
                  ? 'Action Required (Sent Back): ${_userData['kycSendBackReason']}'
                  : kycSubmitted
                      ? 'Details submitted • Awaiting admin verification'
                      : 'Submit PAN, Aadhaar and a document for admin verification.',
          icon: Icons.verified_user_outlined,
          isDone: kycCompleted,
          isPending: kycSubmitted && (_userData['kycSendBackReason'] ?? '').toString().trim().isEmpty,
          onTap: () => _showKYCBottomSheet(context),
        ),
        const SizedBox(height: 16),
        _buildTaskCard(
          title: '2. Add Bank Account Details',
          subtitle: bankDetailsCompleted
              ? '${_userData['bankName'] ?? ''} • A/C ****${(_userData['bankAccountNumber'] ?? '').toString().substring((_userData['bankAccountNumber'] ?? '').toString().length > 4 ? (_userData['bankAccountNumber'] ?? '').toString().length - 4 : 0)}${(_userData['bankProofUrl'] != null && _userData['bankProofUrl'].toString().isNotEmpty) ? ' • Bank proof uploaded' : ''}'
              : ((_userData['bankSendBackReason'] ?? '').toString().trim().isNotEmpty)
                  ? 'Action Required (Sent Back): ${_userData['bankSendBackReason']}'
                  : bankSubmitted
                      ? '${_userData['bankName'] ?? 'Bank details'} submitted • Awaiting admin verification'
                      : 'Provide banking details for direct payouts.',
          icon: Icons.account_balance_outlined,
          isDone: bankDetailsCompleted,
          isPending: bankSubmitted && (_userData['bankSendBackReason'] ?? '').toString().trim().isEmpty,
          onTap: () => _showBankDetailsBottomSheet(context),
        ),
        const SizedBox(height: 32),
        const Text('REFERRAL LEDGER', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1)),
        const SizedBox(height: 16),
        if (!tasksCompleted) Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey.shade200)), child: Column(children: [Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.orange.shade50, shape: BoxShape.circle), child: const Icon(Icons.lock_outline, color: Colors.orange, size: 36)), const SizedBox(height: 16), const Text('Ledger Inactive', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87)), const SizedBox(height: 8), Text('Please complete KYC verification and add your Bank Account details above to activate your payout logs.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade500, fontSize: 13, height: 1.4))]))
        else if (payoutList.isEmpty) Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 32), alignment: Alignment.center, child: Text('No referral commission payouts generated yet.', style: TextStyle(color: Colors.grey.shade500, fontSize: 13)))
        else ListView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: payoutList.length, itemBuilder: (context, index) { final payout = payoutList[index]; return Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10)]), child: Row(children: [Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: (payout['color'] as Color).withOpacity(0.1), shape: BoxShape.circle), child: Icon(Icons.wallet, color: payout['color'], size: 22)), const SizedBox(width: 16), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(payout['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)), const SizedBox(height: 4), Text(payout['loan_type'], style: const TextStyle(color: Colors.grey, fontSize: 12))])), Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: (payout['color'] as Color).withOpacity(0.1), borderRadius: BorderRadius.circular(20)), child: Text(payout['status'], style: TextStyle(color: payout['color'], fontSize: 10, fontWeight: FontWeight.bold)))]), ])); }),
      ]))),
    );
  }

  Widget _buildTaskCard({required String title, required String subtitle, required IconData icon, required bool isDone, bool isPending = false, required VoidCallback onTap}) {
    return InkWell(onTap: onTap, borderRadius: BorderRadius.circular(20), child: Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: isDone ? const Color(0xFF27AE60).withOpacity(0.2) : Colors.grey.shade200, width: isDone ? 1.5 : 1), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8, offset: const Offset(0, 2))]), child: Row(children: [
      Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: isDone ? const Color(0xFF27AE60).withOpacity(0.1) : const Color(0xFF4A3AFF).withOpacity(0.05), borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: isDone ? const Color(0xFF27AE60) : const Color(0xFF4A3AFF), size: 24)),
      const SizedBox(width: 16), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1A1D1F))), const SizedBox(height: 4), Text(subtitle, style: TextStyle(color: Colors.grey.shade500, fontSize: 12, height: 1.3))])),
      const SizedBox(width: 12), Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: isDone ? const Color(0xFF27AE60).withOpacity(0.1) : (isPending ? Colors.orange.withOpacity(0.12) : const Color(0xFFE2E8F0)), borderRadius: BorderRadius.circular(20)), child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (isDone) ...[const Icon(Icons.check, size: 14, color: Color(0xFF27AE60)), const SizedBox(width: 4), const Text('Verified', style: TextStyle(color: Color(0xFF27AE60), fontSize: 11, fontWeight: FontWeight.bold))]
        else if (isPending) ...[const Icon(Icons.hourglass_top, size: 14, color: Colors.orange), const SizedBox(width: 4), const Text('In review', style: TextStyle(color: Colors.orange, fontSize: 11, fontWeight: FontWeight.bold))]
        else ...[const Text('Setup', style: TextStyle(color: Color(0xFF4A3AFF), fontSize: 11, fontWeight: FontWeight.bold)), const SizedBox(width: 2), const Icon(Icons.chevron_right, size: 14, color: Color(0xFF4A3AFF))],
      ])),
    ])));
  }
}
