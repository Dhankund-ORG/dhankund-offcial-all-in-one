import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../cloudflare_r2_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/document_actions.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/secure_delete_dialog.dart';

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
  List<Map<String, dynamic>> _users = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);
    try {
      final list = await _apiService.fetchKycBankUsers();
      setState(() {
        _users = list;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint("Error loading KYC/Bank users: $e");
      setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _kycPendingUsers {
    return _users.where((u) {
      final matchesSearch = u['name']?.toString().toLowerCase().contains(_searchQuery.toLowerCase()) ?? false;
      final kycCompleted = u['kycCompleted'] == true;
      final hasKycDetails = (u['kycPan'] != null && u['kycPan'].toString().isNotEmpty) ||
                            (u['kycAadhaar'] != null && u['kycAadhaar'].toString().isNotEmpty);
      return matchesSearch && !kycCompleted && hasKycDetails;
    }).toList();
  }

  List<Map<String, dynamic>> get _bankPendingUsers {
    return _users.where((u) {
      final matchesSearch = u['name']?.toString().toLowerCase().contains(_searchQuery.toLowerCase()) ?? false;
      final bankCompleted = u['bankDetailsCompleted'] == true;
      final hasBankDetails = (u['bankAccountNumber'] != null && u['bankAccountNumber'].toString().isNotEmpty);
      return matchesSearch && !bankCompleted && hasBankDetails;
    }).toList();
  }

  List<Map<String, dynamic>> get _allVerifiedUsers {
    return _users.where((u) {
      final matchesSearch = u['name']?.toString().toLowerCase().contains(_searchQuery.toLowerCase()) ?? false;
      final kycCompleted = u['kycCompleted'] == true;
      final bankCompleted = u['bankDetailsCompleted'] == true;
      return matchesSearch && kycCompleted && bankCompleted;
    }).toList();
  }

  Future<void> _toggleKycVerification(String uid, bool completed) async {
    setState(() => _isLoading = true);
    try {
      await _apiService.updateKycVerification(uid, completed);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(completed ? 'KYC successfully verified!' : 'KYC status reset to unverified'),
          backgroundColor: completed ? AppTheme.emeraldGreen : Colors.amber,
        ),
      );
      _loadUsers();
    } catch (e) {
      debugPrint("Error updating KYC: $e");
      setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleBankVerification(String uid, bool completed) async {
    setState(() => _isLoading = true);
    try {
      await _apiService.updateBankVerification(uid, completed);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(completed ? 'Bank details successfully verified!' : 'Bank details reset to unverified'),
          backgroundColor: completed ? AppTheme.emeraldGreen : Colors.amber,
        ),
      );
      _loadUsers();
    } catch (e) {
      debugPrint("Error updating Bank details: $e");
      setState(() => _isLoading = false);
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
          final uid = user['uid'] ?? user['id'] ?? '';
          await _apiService.deleteUserRecord(uid: uid);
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

  void _showDocumentPreview(String docKey, String docTitle) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          title: Text(docTitle, style: const TextStyle(color: AppTheme.textPrimary)),
          content: FutureBuilder<String?>(
            future: _r2Service.getBankerDocumentUrl(docKey),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(
                  height: 100,
                  child: Center(child: CircularProgressIndicator(color: AppTheme.royalGold)),
                );
              }
              final url = snapshot.data;
              if (url == null) {
                return const Text('Could not load this document (missing file, expired session or access denied).');
              }
              
              final isImage = docKey.toLowerCase().endsWith('.png') || 
                              docKey.toLowerCase().endsWith('.jpg') || 
                              docKey.toLowerCase().endsWith('.jpeg');

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isImage)
                    Image.network(
                      url,
                      height: 250,
                      fit: BoxFit.contain,
                      errorBuilder: (c, e, s) => const Text('Preview unavailable. Use Open Document.'),
                    )
                  else
                    const Icon(Icons.description, size: 64, color: AppTheme.royalGold),
                  const SizedBox(height: 16),
                  Text('Document key: $docKey', style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => openDocumentLink(context, url),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: const Text('Open Document'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.royalGold,
                          foregroundColor: Colors.black,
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
              );
            },
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            )
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('KYC & Bank Account gates'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.royalGold,
          labelColor: AppTheme.royalGold,
          unselectedLabelColor: AppTheme.textSecondary,
          tabs: const [
            Tab(text: 'KYC Verifications'),
            Tab(text: 'Bank Linkings'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Search & Metrics Row
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: const InputDecoration(
                hintText: 'Search user by name...',
                prefixIcon: Icon(Icons.search, color: AppTheme.royalGold),
              ),
            ),
          ),

          // Main View
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
                : TabBarView(
                    controller: _tabController,
                    children: [
                      // TAB 1: KYC Verification Gate
                      _buildKycTab(),

                      // TAB 2: Bank Linkage Verification Gate
                      _buildBankTab(),
                    ],
                  ),
          )
        ],
      ),
    );
  }

  Widget _buildKycTab() {
    final list = _kycPendingUsers;
    final allVerified = _allVerifiedUsers;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'PENDING KYC VERIFICATION',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.amber, letterSpacing: 0.5),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          const Card(
            color: Colors.white10,
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: Text('No users with pending KYC details submitted.'),
            ),
          )
        else
          ...list.map((u) => _buildKycCard(u, false)),

        const SizedBox(height: 32),
        const Text(
          'FULLY VERIFIED PARTNERS (KYC & BANK CONNECTED)',
          style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.emeraldGreen, letterSpacing: 0.5),
        ),
        const SizedBox(height: 12),
        if (allVerified.isEmpty)
          const Text('No fully verified users found.')
        else
          ...allVerified.map((u) => _buildKycCard(u, true)),
      ],
    );
  }

  Widget _buildBankTab() {
    final list = _bankPendingUsers;
    final allVerified = _allVerifiedUsers;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'PENDING BANK LINKING VERIFICATION',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.amber, letterSpacing: 0.5),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          const Card(
            color: Colors.white10,
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: Text('No users with pending bank details submitted.'),
            ),
          )
        else
          ...list.map((u) => _buildBankCard(u, false)),

        const SizedBox(height: 32),
        const Text(
          'FULLY VERIFIED BANKING PARTNERS',
          style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.emeraldGreen, letterSpacing: 0.5),
        ),
        const SizedBox(height: 12),
        if (allVerified.isEmpty)
          const Text('No verified bank partners found.')
        else
          ...allVerified.map((u) => _buildBankCard(u, true)),
      ],
    );
  }

  Widget _buildKycCard(Map<String, dynamic> u, bool isVerified) {
    final pan = u['kycPan']?.toString().toUpperCase() ?? 'N/A';
    final aadhaar = u['kycAadhaar'] ?? 'N/A';
    final rawKycDoc = u['kycDocUrl']?.toString().trim() ?? '';
    final String? docUrl = rawKycDoc.isEmpty ? null : rawKycDoc;

    return Card(
      color: AppTheme.obsidianMedium,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: isVerified ? AppTheme.emeraldGreen.withOpacity(0.35) : Colors.amber.withOpacity(0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      u['name'] ?? 'No Name',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Role: ${u['role'] ?? 'DSA'}  |  Mobile: ${u['mobile'] ?? 'N/A'}',
                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
                Row(
                  children: [
                    isVerified
                        ? const Icon(Icons.verified, color: AppTheme.emeraldGreen)
                        : ElevatedButton(
                            onPressed: () => _toggleKycVerification(u['uid'] ?? '', true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.royalGold,
                              foregroundColor: AppTheme.obsidianDark,
                            ),
                            child: const Text('Verify KYC'),
                          ),
                    if (ApiClient.isPrimaryAdmin) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.delete_forever, color: AppTheme.rubyRed),
                        tooltip: 'Delete User',
                        onPressed: () => _handleDeleteUser(u),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const Divider(color: Colors.white10, height: 24),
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
                      label: const Text('Proof File'),
                    ),
                  ),
                ),
              ],
            ),
            if (isVerified) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => _toggleKycVerification(u['uid'] ?? '', false),
                style: OutlinedButton.styleFrom(foregroundColor: AppTheme.rubyRed, side: const BorderSide(color: AppTheme.rubyRed)),
                child: const Text('Revoke Verification'),
              ),
            ]
          ],
        ),
      ),
    );
  }

  Widget _buildBankCard(Map<String, dynamic> u, bool isVerified) {
    final bank = u['bankName'] ?? 'N/A';
    final accHolder = u['bankAccountHolder'] ?? 'N/A';
    final accNum = u['bankAccountNumber'] ?? 'N/A';
    final ifsc = u['bankIfsc']?.toString().toUpperCase() ?? 'N/A';
    final rawBankDoc = u['bankProofUrl']?.toString().trim() ?? '';
    final String? docUrl = rawBankDoc.isEmpty ? null : rawBankDoc;

    return Card(
      color: AppTheme.obsidianMedium,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: isVerified ? AppTheme.emeraldGreen.withOpacity(0.35) : Colors.amber.withOpacity(0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      u['name'] ?? 'No Name',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Role: ${u['role'] ?? 'DSA'}  |  Mobile: ${u['mobile'] ?? 'N/A'}',
                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
                Row(
                  children: [
                    isVerified
                        ? const Icon(Icons.verified, color: AppTheme.emeraldGreen)
                        : ElevatedButton(
                            onPressed: () => _toggleBankVerification(u['uid'] ?? '', true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.royalGold,
                              foregroundColor: AppTheme.obsidianDark,
                            ),
                            child: const Text('Verify Bank Details'),
                          ),
                    if (ApiClient.isPrimaryAdmin) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.delete_forever, color: AppTheme.rubyRed),
                        tooltip: 'Delete User',
                        onPressed: () => _handleDeleteUser(u),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const Divider(color: Colors.white10, height: 24),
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
                      label: const Text('Passbook Proof'),
                    ),
                  ),
                ),
              ],
            ),
            if (isVerified) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => _toggleBankVerification(u['uid'] ?? '', false),
                style: OutlinedButton.styleFrom(foregroundColor: AppTheme.rubyRed, side: const BorderSide(color: AppTheme.rubyRed)),
                child: const Text('Revoke Verification'),
              ),
            ]
          ],
        ),
      ),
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
          style: const TextStyle(fontWeight: FontWeight.w500, color: AppTheme.textPrimary),
        ),
      ],
    );
  }
}
