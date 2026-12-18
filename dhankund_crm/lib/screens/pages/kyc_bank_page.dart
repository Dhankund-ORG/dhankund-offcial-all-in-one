import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../cloudflare_r2_service.dart';
import '../../daily_leads_helpers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/partner_id_badge.dart';
import '../../widgets/document_actions.dart';
import '../../widgets/secure_delete_dialog.dart';
import '../../utils/responsive_utils.dart';

class KycBankPage extends StatefulWidget {
  const KycBankPage({super.key});

  @override
  State<KycBankPage> createState() => _KycBankPageState();
}

class _KycBankPageState extends State<KycBankPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _apiService = ApiService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  bool _isLoading = false;
  String? _loadError;
  List<Map<String, dynamic>> _users = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadUsers();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final list = await _apiService.fetchKycBankUsers();
      if (!mounted) return;
      setState(() {
        _users = list;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading KYC/Bank users: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = e.toString();
      });
    }
  }

  bool _matchesSearch(Map<String, dynamic> u) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    final hay = [
      u['name'],
      u['customId'],
      u['partnerId'],
      u['mobile'],
      u['email'],
      u['role'],
      u['kycPan'],
      u['kycAadhaar'],
      u['bankName'],
      u['bankAccountHolder'],
      u['bankAccountNumber'],
      u['bankIfsc'],
    ].map((v) => (v ?? '').toString().toLowerCase()).join(' ');
    return hay.contains(q);
  }

  bool _hasKycDetails(Map<String, dynamic> u) {
    final pan = (u['kycPan'] ?? '').toString().trim();
    final aadhaar = (u['kycAadhaar'] ?? '').toString().trim();
    final doc = (u['kycDocUrl'] ?? '').toString().trim();
    return pan.isNotEmpty || aadhaar.isNotEmpty || doc.isNotEmpty;
  }

  bool _hasBankDetails(Map<String, dynamic> u) {
    final acc = (u['bankAccountNumber'] ?? '').toString().trim();
    final bank = (u['bankName'] ?? '').toString().trim();
    final ifsc = (u['bankIfsc'] ?? '').toString().trim();
    final proof = (u['bankProofUrl'] ?? '').toString().trim();
    return acc.isNotEmpty || bank.isNotEmpty || ifsc.isNotEmpty || proof.isNotEmpty;
  }

  bool _isInternalAdminUser(Map<String, dynamic> u) {
    final role = (u['role'] ?? '').toString().trim().toLowerCase();
    return role == 'admin' || role == 'staff';
  }

  List<Map<String, dynamic>> get _kycPendingUsers {
    return _users.where((u) {
      if (!_matchesSearch(u)) return false;
      final kycCompleted = u['kycCompleted'] == true;
      return !kycCompleted && _hasKycDetails(u);
    }).toList();
  }

  List<Map<String, dynamic>> get _kycVerifiedUsers {
    return _users.where((u) {
      if (!_matchesSearch(u)) return false;
      if (_isInternalAdminUser(u) && !_hasKycDetails(u)) return false;
      return u['kycCompleted'] == true;
    }).toList();
  }

  List<Map<String, dynamic>> get _bankPendingUsers {
    return _users.where((u) {
      if (!_matchesSearch(u)) return false;
      final bankCompleted = u['bankDetailsCompleted'] == true;
      return !bankCompleted && _hasBankDetails(u);
    }).toList();
  }

  List<Map<String, dynamic>> get _bankVerifiedUsers {
    return _users.where((u) {
      if (!_matchesSearch(u)) return false;
      if (_isInternalAdminUser(u) && !_hasBankDetails(u)) return false;
      return u['bankDetailsCompleted'] == true && _hasBankDetails(u);
    }).toList();
  }

  String _userId(Map<String, dynamic> u) => (u['uid'] ?? u['id'] ?? '').toString().trim();

  Future<void> _toggleKycVerification(
    String uid,
    bool completed, {
    String? kycPan,
    String? kycAadhaar,
    String? kycDocUrl,
  }) async {
    if (uid.isEmpty) return;
    setState(() => _isLoading = true);
    try {
      await _apiService.updateKycVerification(
        uid,
        completed,
        kycPan: kycPan,
        kycAadhaar: kycAadhaar,
        kycDocUrl: kycDocUrl,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            kycPan != null || kycAadhaar != null
                ? 'KYC details updated successfully!'
                : (completed ? 'KYC successfully verified!' : 'KYC status reset to pending review'),
          ),
          backgroundColor: completed ? AppTheme.emeraldGreen : const Color(0xFFB45309),
        ),
      );
      await _loadUsers();
    } catch (e) {
      debugPrint('Error updating KYC: $e');
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update KYC: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  Future<void> _toggleBankVerification(
    String uid,
    bool completed, {
    String? bankName,
    String? bankAccountHolder,
    String? bankAccountNumber,
    String? bankIfsc,
    String? bankProofUrl,
  }) async {
    if (uid.isEmpty) return;
    setState(() => _isLoading = true);
    try {
      await _apiService.updateBankVerification(
        uid,
        completed,
        bankName: bankName,
        bankAccountHolder: bankAccountHolder,
        bankAccountNumber: bankAccountNumber,
        bankIfsc: bankIfsc,
        bankProofUrl: bankProofUrl,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            bankName != null || bankAccountNumber != null
                ? 'Bank account details updated successfully!'
                : (completed ? 'Bank details successfully verified!' : 'Bank details reset to pending review'),
          ),
          backgroundColor: completed ? AppTheme.emeraldGreen : const Color(0xFFB45309),
        ),
      );
      await _loadUsers();
    } catch (e) {
      debugPrint('Error updating Bank details: $e');
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update bank details: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  Future<void> _showEditKycDialog(Map<String, dynamic> u) async {
    final panCtrl = TextEditingController(text: (u['kycPan'] ?? '').toString());
    final aadhaarCtrl = TextEditingController(text: (u['kycAadhaar'] ?? '').toString());
    bool markVerified = u['kycCompleted'] == true;
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Update KYC Details - ${u['name'] ?? 'Partner'}', style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold, fontSize: 16)),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(context, 440),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                    controller: panCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: 'PAN Number'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'PAN is required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: aadhaarCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Aadhaar Number'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Aadhaar is required' : null,
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mark KYC Verified', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                    value: markVerified,
                    activeColor: AppTheme.emeraldGreen,
                    onChanged: (v) => setDialogState(() => markVerified = v),
                  ),
                ],
              ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState?.validate() != true) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Save & Update'),
            ),
          ],
        ),
      ),
    );

    final newPan = panCtrl.text.trim().toUpperCase();
    final newAadhaar = aadhaarCtrl.text.trim();
    panCtrl.dispose();
    aadhaarCtrl.dispose();

    if (confirmed == true) {
      await _toggleKycVerification(
        _userId(u),
        markVerified,
        kycPan: newPan,
        kycAadhaar: newAadhaar,
      );
    }
  }

  Future<void> _showEditBankDialog(Map<String, dynamic> u) async {
    final bankNameCtrl = TextEditingController(text: (u['bankName'] ?? '').toString());
    final holderCtrl = TextEditingController(text: (u['bankAccountHolder'] ?? u['name'] ?? '').toString());
    final accNumCtrl = TextEditingController(text: (u['bankAccountNumber'] ?? '').toString());
    final ifscCtrl = TextEditingController(text: (u['bankIfsc'] ?? '').toString());
    bool markVerified = u['bankDetailsCompleted'] == true;
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Update Bank Account - ${u['name'] ?? 'Partner'}', style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold, fontSize: 16)),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(context, 460),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                    controller: bankNameCtrl,
                    decoration: const InputDecoration(labelText: 'Bank Name'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Bank name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: holderCtrl,
                    decoration: const InputDecoration(labelText: 'Account Holder Name'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Account holder name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: accNumCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Account Number'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Account number is required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: ifscCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: 'IFSC Code'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'IFSC code is required' : null,
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mark Bank Details Verified', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                    value: markVerified,
                    activeColor: AppTheme.emeraldGreen,
                    onChanged: (v) => setDialogState(() => markVerified = v),
                  ),
                ],
              ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState?.validate() != true) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Save & Update'),
            ),
          ],
        ),
      ),
    );

    final newBank = bankNameCtrl.text.trim();
    final newHolder = holderCtrl.text.trim();
    final newAcc = accNumCtrl.text.trim();
    final newIfsc = ifscCtrl.text.trim().toUpperCase();
    bankNameCtrl.dispose();
    holderCtrl.dispose();
    accNumCtrl.dispose();
    ifscCtrl.dispose();

    if (confirmed == true) {
      await _toggleBankVerification(
        _userId(u),
        markVerified,
        bankName: newBank,
        bankAccountHolder: newHolder,
        bankAccountNumber: newAcc,
        bankIfsc: newIfsc,
      );
    }
  }

  Future<void> _handleDeleteUser(Map<String, dynamic> user) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    final bool? success = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => SecureDeleteDialog(
        title: 'Delete User Account',
        content: 'Are you sure you want to completely delete ${user['name']}? This action cannot be undone.',
        onDeleteConfirmed: () async {
          await _apiService.deleteUserRecord(uid: _userId(user));
        },
      ),
    );

    if (success == true) {
      scaffoldMessenger.showSnackBar(
        const SnackBar(
          content: Text('User deleted securely.'),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );
      _loadUsers();
    }
  }

  Future<void> _showSendBackDialog(Map<String, dynamic> u, {required bool isKyc}) async {
    final uid = _userId(u);
    if (uid.isEmpty) return;
    final name = (u['name'] ?? 'Partner').toString();
    final reasonCtrl = TextEditingController();
    bool sending = false;

    final presets = isKyc
        ? const [
            'Uploaded KYC proof photo is blurry / unreadable. Please upload a clear document.',
            'PAN / Aadhaar number does not match the uploaded KYC proof.',
            'Please upload both clear front/back proof document for KYC verification.',
          ]
        : const [
            'Bank passbook / cancelled cheque proof is blurry or missing. Please re-upload.',
            'Account holder name, account number, or IFSC does not match the uploaded proof.',
            'Please upload a clear passbook front page or cancelled cheque with IFSC visible.',
          ];

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.reply_outlined, color: Colors.deepOrange),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isKyc ? 'Send Back KYC to $name' : 'Send Back Bank Details to $name',
                  style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                ),
              ),
              IconButton(
                onPressed: sending ? null : () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(context, 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Notify the user to upload corrected ${isKyc ? 'KYC details & proof' : 'Bank details & passbook/cheque proof'}.',
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: presets.map((p) {
                    return ActionChip(
                      label: Text(p, style: const TextStyle(fontSize: 11)),
                      onPressed: () => setDialogState(() => reasonCtrl.text = p),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Reason / Correction Instructions *',
                    hintText: 'Specify what details or proof the user needs to re-upload...',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: sending
                  ? null
                  : () async {
                      final reason = reasonCtrl.text.trim();
                      if (reason.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Please enter a reason before sending back.'),
                            backgroundColor: AppTheme.rubyRed,
                          ),
                        );
                        return;
                      }
                      setDialogState(() => sending = true);
                      try {
                        if (isKyc) {
                          await _apiService.sendBackKyc(uid, reason);
                        } else {
                          await _apiService.sendBackBank(uid, reason);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadUsers();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('${isKyc ? 'KYC' : 'Bank details'} sent back to $name for re-upload!'),
                              backgroundColor: Colors.deepOrange,
                            ),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Send Back failed: $e'), backgroundColor: AppTheme.rubyRed),
                          );
                        }
                        if (ctx.mounted) setDialogState(() => sending = false);
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepOrange,
                foregroundColor: Colors.white,
              ),
              icon: sending
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.send_and_archive, size: 16),
              label: Text(sending ? 'Sending...' : 'Send Back to User'),
            ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
  }

  void _showDocumentPreview(String docKey, String docTitle) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.description_outlined, color: AppTheme.royalGold),
              const SizedBox(width: 8),
              Expanded(child: Text(docTitle, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold))),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(context, 560),
            child: FutureBuilder<DocumentPreviewResult>(
              future: _r2Service.loadDocumentPreview(docKey),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 160,
                    child: Center(child: CircularProgressIndicator(color: AppTheme.royalGold)),
                  );
                }
                final result = snapshot.data;
                if (result == null || result.url.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      result?.error ?? 'Could not load this document (missing file, expired session or access denied).',
                      style: const TextStyle(color: AppTheme.rubyRed),
                    ),
                  );
                }

                final url = result.url;
                final hasImageBytes = result.isImage && result.bytes != null && result.bytes!.isNotEmpty;

                return SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasImageBytes)
                        Container(
                          constraints: const BoxConstraints(maxHeight: 380),
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: AppTheme.obsidianLight,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: InteractiveViewer(
                              minScale: 0.5,
                              maxScale: 4.0,
                              child: Image.memory(
                                result.bytes!,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => Image.network(
                                  url,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Text('Preview unavailable. Click Open Document below.'),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                      else if (result.isImage)
                        Container(
                          constraints: const BoxConstraints(maxHeight: 340),
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: AppTheme.obsidianLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Image.network(
                            url,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Padding(
                              padding: EdgeInsets.all(24),
                              child: Text('Preview unavailable. Click Open Document below.'),
                            ),
                          ),
                        )
                      else
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: AppTheme.obsidianLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            children: [
                              const Icon(Icons.picture_as_pdf_outlined, size: 56, color: AppTheme.royalGold),
                              const SizedBox(height: 8),
                              Text(
                                result.contentType.isNotEmpty ? 'File Type: ${result.contentType}' : 'Uploaded Proof Document',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Click "Open Document" below to view or download this proof file.',
                                style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      if (result.error != null) ...[
                        const SizedBox(height: 10),
                        Text(result.error!, style: const TextStyle(fontSize: 11.5, color: Colors.orange)),
                      ],
                      const SizedBox(height: 12),
                      Text('Document: $docKey', style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary), overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () => openDocumentLink(context, url),
                            icon: const Icon(Icons.open_in_new, size: 16),
                            label: const Text('Open / Download Proof'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.royalGold,
                              foregroundColor: Colors.white,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => copyDocumentLink(context, url),
                            icon: const Icon(Icons.copy, size: 16),
                            label: const Text('Copy Link'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveUtils.isMobile(context);
    final kycPendingCount = _kycPendingUsers.length;
    final bankPendingCount = _bankPendingUsers.length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          isMobile ? 'KYC & Bank Verification' : 'KYC & Bank Accounts Verification',
          style: TextStyle(fontSize: isMobile ? 16 : 20),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (isMobile)
            IconButton(
              tooltip: 'Refresh Latest',
              onPressed: _isLoading ? null : _loadUsers,
              icon: const Icon(Icons.refresh, color: AppTheme.royalGold),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: OutlinedButton.icon(
                onPressed: _isLoading ? null : _loadUsers,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Refresh Latest'),
              ),
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: isMobile,
          indicatorColor: AppTheme.royalGold,
          labelColor: AppTheme.royalGold,
          unselectedLabelColor: AppTheme.textSecondary,
          tabs: [
            Tab(text: 'KYC Verifications ($kycPendingCount Pending)'),
            Tab(text: 'Bank Linkings ($bankPendingCount Pending)'),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: const InputDecoration(
                hintText: 'Search by name, mobile, email, PAN, bank or account number...',
                prefixIcon: Icon(Icons.search, color: AppTheme.royalGold),
              ),
            ),
          ),
          if (_loadError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECDD3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: AppTheme.rubyRed, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text('Error loading users: $_loadError', style: const TextStyle(color: AppTheme.rubyRed, fontSize: 12))),
                    TextButton(onPressed: _loadUsers, child: const Text('Retry')),
                  ],
                ),
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildKycTab(),
                      _buildBankTab(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, int count, Color color) {
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(fontWeight: FontWeight.bold, color: color, letterSpacing: 0.5, fontSize: 13),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(0.3)),
          ),
          child: Text('$count', style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11)),
        ),
      ],
    );
  }

  Widget _buildKycTab() {
    final pending = _kycPendingUsers;
    final verified = _kycVerifiedUsers;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildSectionHeader('PENDING KYC VERIFICATION', pending.length, const Color(0xFFB45309)),
        const SizedBox(height: 12),
        if (pending.isEmpty)
          Card(
            color: AppTheme.obsidianMedium,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            child: const Padding(
              padding: EdgeInsets.all(16.0),
              child: Text('No users with pending KYC details submitted.', style: TextStyle(color: AppTheme.textSecondary)),
            ),
          )
        else
          ...pending.map((u) => _buildKycCard(u, false)),

        const SizedBox(height: 28),
        _buildSectionHeader('VERIFIED KYC PARTNERS', verified.length, const Color(0xFF047857)),
        const SizedBox(height: 12),
        if (verified.isEmpty)
          const Text('No verified KYC users found.', style: TextStyle(color: AppTheme.textSecondary))
        else
          ...verified.map((u) => _buildKycCard(u, true)),
      ],
    );
  }

  Widget _buildBankTab() {
    final pending = _bankPendingUsers;
    final verified = _bankVerifiedUsers;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildSectionHeader('PENDING BANK LINKING VERIFICATION', pending.length, const Color(0xFFB45309)),
        const SizedBox(height: 12),
        if (pending.isEmpty)
          Card(
            color: AppTheme.obsidianMedium,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            child: const Padding(
              padding: EdgeInsets.all(16.0),
              child: Text('No users with pending bank details submitted.', style: TextStyle(color: AppTheme.textSecondary)),
            ),
          )
        else
          ...pending.map((u) => _buildBankCard(u, false)),

        const SizedBox(height: 28),
        _buildSectionHeader('VERIFIED BANK ACCOUNTS', verified.length, const Color(0xFF047857)),
        const SizedBox(height: 12),
        if (verified.isEmpty)
          const Text('No verified bank accounts found.', style: TextStyle(color: AppTheme.textSecondary))
        else
          ...verified.map((u) => _buildBankCard(u, true)),
      ],
    );
  }

  Widget _buildKycCard(Map<String, dynamic> u, bool isVerified) {
    final pan = (u['kycPan'] ?? '').toString().trim().isNotEmpty ? u['kycPan'].toString().toUpperCase() : 'N/A';
    final aadhaar = (u['kycAadhaar'] ?? '').toString().trim().isNotEmpty ? u['kycAadhaar'].toString() : 'N/A';
    final rawKycDoc = (u['kycDocUrl'] ?? '').toString().trim();
    final String? docUrl = rawKycDoc.isEmpty ? null : rawKycDoc;
    final updatedLabel = formatDateTimeShort(u['updatedAt'] ?? u['createdAt']);
    final bankLinked = u['bankDetailsCompleted'] == true;

    return Card(
      color: AppTheme.obsidianMedium,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isVerified ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            (u['name'] ?? '').toString().trim().isNotEmpty ? u['name'].toString() : 'No Name',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                          ),
                          PartnerIdBadge(partnerId: extractPartnerId(u)),
                          _statusPill(
                            isVerified
                                ? 'KYC Verified'
                                : ((u['kycStatus'] ?? '').toString() == 'sent_back' ? 'Sent Back' : 'Pending Review'),
                            isVerified
                                ? const Color(0xFF047857)
                                : ((u['kycStatus'] ?? '').toString() == 'sent_back' ? Colors.deepOrange.shade800 : const Color(0xFFB45309)),
                            isVerified
                                ? const Color(0xFFECFDF5)
                                : ((u['kycStatus'] ?? '').toString() == 'sent_back' ? const Color(0xFFFFF7ED) : const Color(0xFFFFFBEB)),
                          ),
                          if (bankLinked)
                            _statusPill('Bank Linked', const Color(0xFF1D4ED8), const Color(0xFFEFF6FF)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Role: ${(u['role'] ?? 'DSA').toString().toUpperCase()}  •  Mobile: ${u['mobile'] ?? 'N/A'}  •  Updated: $updatedLabel',
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _showEditKycDialog(u),
                      icon: const Icon(Icons.edit_outlined, size: 15),
                      label: const Text('Update'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _showSendBackDialog(u, isKyc: true),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.deepOrange.shade700,
                        side: BorderSide(color: Colors.deepOrange.shade300),
                      ),
                      icon: const Icon(Icons.reply_outlined, size: 15),
                      label: const Text('Send Back'),
                    ),
                    if (!isVerified)
                      ElevatedButton.icon(
                        onPressed: () => _toggleKycVerification(_userId(u), true),
                        icon: const Icon(Icons.verified_outlined, size: 16),
                        label: const Text('Verify KYC'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.emeraldGreen,
                          foregroundColor: Colors.white,
                        ),
                      )
                    else
                      OutlinedButton(
                        onPressed: () => _toggleKycVerification(_userId(u), false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.rubyRed,
                          side: const BorderSide(color: AppTheme.rubyRed),
                        ),
                        child: const Text('Revoke'),
                      ),
                    if (ApiClient.isPrimaryAdmin)
                      IconButton(
                        icon: const Icon(Icons.delete_forever, color: AppTheme.rubyRed),
                        tooltip: 'Delete User',
                        onPressed: () => _handleDeleteUser(u),
                      ),
                  ],
                ),
              ],
            ),
            const Divider(color: Color(0xFFE2E8F0), height: 24),
            Row(
              children: [
                Expanded(child: _buildValueColumn('PAN NUMBER', pan)),
                Expanded(child: _buildValueColumn('AADHAAR CARD', aadhaar)),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: docUrl == null
                          ? null
                          : () => _showDocumentPreview(docUrl, 'KYC Document Proof'),
                      icon: const Icon(Icons.remove_red_eye, size: 14),
                      label: Text(docUrl == null ? 'No Proof Uploaded' : 'View Proof File'),
                    ),
                  ),
                ),
              ],
            ),
            if ((u['kycSendBackReason'] ?? '').toString().trim().isNotEmpty && !isVerified) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.deepOrange.shade200),
                ),
                child: Text(
                  'Sent Back Remark: ${u['kycSendBackReason']}',
                  style: TextStyle(fontSize: 12, color: Colors.deepOrange.shade900, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBankCard(Map<String, dynamic> u, bool isVerified) {
    final bank = (u['bankName'] ?? '').toString().trim().isNotEmpty ? u['bankName'].toString() : 'N/A';
    final accHolder = (u['bankAccountHolder'] ?? '').toString().trim().isNotEmpty ? u['bankAccountHolder'].toString() : 'N/A';
    final accNum = (u['bankAccountNumber'] ?? '').toString().trim().isNotEmpty ? u['bankAccountNumber'].toString() : 'N/A';
    final ifsc = (u['bankIfsc'] ?? '').toString().trim().isNotEmpty ? u['bankIfsc'].toString().toUpperCase() : 'N/A';
    final rawBankDoc = (u['bankProofUrl'] ?? '').toString().trim();
    final String? docUrl = rawBankDoc.isEmpty ? null : rawBankDoc;
    final updatedLabel = formatDateTimeShort(u['updatedAt'] ?? u['createdAt']);
    final kycVerified = u['kycCompleted'] == true;

    return Card(
      color: AppTheme.obsidianMedium,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isVerified ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            (u['name'] ?? '').toString().trim().isNotEmpty ? u['name'].toString() : 'No Name',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                          ),
                          PartnerIdBadge(partnerId: extractPartnerId(u)),
                          _statusPill(
                            isVerified
                                ? 'Bank Verified'
                                : ((u['bankStatus'] ?? '').toString() == 'sent_back' ? 'Sent Back' : 'Pending Review'),
                            isVerified
                                ? const Color(0xFF047857)
                                : ((u['bankStatus'] ?? '').toString() == 'sent_back' ? Colors.deepOrange.shade800 : const Color(0xFFB45309)),
                            isVerified
                                ? const Color(0xFFECFDF5)
                                : ((u['bankStatus'] ?? '').toString() == 'sent_back' ? const Color(0xFFFFF7ED) : const Color(0xFFFFFBEB)),
                          ),
                          if (kycVerified)
                            _statusPill('KYC Verified', const Color(0xFF1D4ED8), const Color(0xFFEFF6FF)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Role: ${(u['role'] ?? 'DSA').toString().toUpperCase()}  •  Mobile: ${u['mobile'] ?? 'N/A'}  •  Updated: $updatedLabel',
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _showEditBankDialog(u),
                      icon: const Icon(Icons.edit_outlined, size: 15),
                      label: const Text('Update'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _showSendBackDialog(u, isKyc: false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.deepOrange.shade700,
                        side: BorderSide(color: Colors.deepOrange.shade300),
                      ),
                      icon: const Icon(Icons.reply_outlined, size: 15),
                      label: const Text('Send Back'),
                    ),
                    if (!isVerified)
                      ElevatedButton.icon(
                        onPressed: () => _toggleBankVerification(_userId(u), true),
                        icon: const Icon(Icons.verified_outlined, size: 16),
                        label: const Text('Verify Bank'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.emeraldGreen,
                          foregroundColor: Colors.white,
                        ),
                      )
                    else
                      OutlinedButton(
                        onPressed: () => _toggleBankVerification(_userId(u), false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.rubyRed,
                          side: const BorderSide(color: AppTheme.rubyRed),
                        ),
                        child: const Text('Revoke'),
                      ),
                    if (ApiClient.isPrimaryAdmin)
                      IconButton(
                        icon: const Icon(Icons.delete_forever, color: AppTheme.rubyRed),
                        tooltip: 'Delete User',
                        onPressed: () => _handleDeleteUser(u),
                      ),
                  ],
                ),
              ],
            ),
            const Divider(color: Color(0xFFE2E8F0), height: 24),
            Row(
              children: [
                Expanded(child: _buildValueColumn('BANK NAME', bank)),
                Expanded(child: _buildValueColumn('A/C HOLDER', accHolder)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _buildValueColumn('ACCOUNT NUMBER', accNum)),
                Expanded(child: _buildValueColumn('IFSC CODE', ifsc)),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: docUrl == null
                          ? null
                          : () => _showDocumentPreview(docUrl, 'Bank Account Proof'),
                      icon: const Icon(Icons.remove_red_eye, size: 14),
                      label: Text(docUrl == null ? 'No Proof Uploaded' : 'View Passbook Proof'),
                    ),
                  ),
                ),
              ],
            ),
            if ((u['bankSendBackReason'] ?? '').toString().trim().isNotEmpty && !isVerified) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.deepOrange.shade200),
                ),
                child: Text(
                  'Sent Back Remark: ${u['bankSendBackReason']}',
                  style: TextStyle(fontSize: 12, color: Colors.deepOrange.shade900, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusPill(String label, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withOpacity(0.25)),
      ),
      child: Text(label, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }

  Widget _buildValueColumn(String title, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textSecondary, fontSize: 10),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
        ),
      ],
    );
  }
}
