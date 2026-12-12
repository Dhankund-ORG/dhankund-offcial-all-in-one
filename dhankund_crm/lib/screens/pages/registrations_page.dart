import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../cloudflare_r2_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/partner_id_badge.dart';
import '../../widgets/document_actions.dart';
import '../../widgets/secure_delete_dialog.dart';

class RegistrationsPage extends StatefulWidget {
  const RegistrationsPage({super.key});

  @override
  State<RegistrationsPage> createState() => _RegistrationsPageState();
}

class _RegistrationsPageState extends State<RegistrationsPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _apiService = ApiService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  bool _isLoading = false;
  List<Map<String, dynamic>> _registrations = [];
  String _filterStatus = 'pending'; // 'pending', 'approved', 'rejected', 'all'

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_handleTabSelection);
    _loadRegistrations();
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabSelection);
    _tabController.dispose();
    super.dispose();
  }

  void _handleTabSelection() {
    if (_tabController.indexIsChanging) return;
    _loadRegistrations();
  }

  String get _currentRoleType {
    switch (_tabController.index) {
      case 0:
        return 'DSA';
      case 1:
        return 'Banker';
      case 2:
      default:
        return 'Partner';
    }
  }

  int _loadRequestId = 0;

  Future<void> _loadRegistrations() async {
    final role = _currentRoleType;
    final requestId = ++_loadRequestId;
    setState(() => _isLoading = true);
    try {
      final list = await _apiService.fetchRegistrations(role);
      // Ignore a response that belongs to a tab the user already left,
      // otherwise a slow DSA response can overwrite the Banker list.
      if (!mounted ||
          requestId != _loadRequestId ||
          role != _currentRoleType) {
        return;
      }
      setState(() {
        _registrations = list;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint("Error fetching registrations: $e");
      if (!mounted || requestId != _loadRequestId) return;
      setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredRegistrations {
    if (_filterStatus == 'all') {
      return _registrations;
    }
    return _registrations.where((reg) {
      final status = reg['status']?.toString().toLowerCase() ?? 'pending';
      return status == _filterStatus;
    }).toList();
  }

  Future<void> _handleApproval({
    required Map<String, dynamic> reg,
    required String status,
  }) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    setState(() => _isLoading = true);

    try {
      final collection = reg['_source_collection'] ?? '';
      final docId = reg['id'] ?? '';
      final uid = reg['uid'] ?? '';
      final role = reg['role'] ?? _currentRoleType; // e.g. Builder/Broker or DSA/Banker

      // Prepare user profile sync payload
      final Map<String, dynamic> userDetails = {
        'name': reg['name'],
        'email': reg['email'],
        'mobile': reg['mobile'],
        'gender': reg['gender'],
        'company': reg['company'],
        'address': reg['address'] ?? reg['officeAddress'],
        'currentExp': reg['currentExp'],
        'totalExp': reg['totalExp'],
        'segment': reg['segment'],
        'profession': reg['profession'],
        'about': reg['about'],
      };

      await _apiService.updateRegistrationStatus(
        docId: docId,
        uid: uid,
        status: status,
        role: role,
        userDetails: userDetails,
      );

      scaffoldMessenger.showSnackBar(
        SnackBar(
          content: Text('Registration successfully marked as ${status.toUpperCase()}'),
          backgroundColor: status == 'approved' ? AppTheme.emeraldGreen : AppTheme.rubyRed,
        ),
      );

      _loadRegistrations();
    } catch (e) {
      debugPrint("Error updating registration status: $e");
      scaffoldMessenger.showSnackBar(
        const SnackBar(
          content: Text('Failed to update registration status.'),
          backgroundColor: AppTheme.rubyRed,
        ),
      );
    }
  }

  Future<void> _handleDeleteUser(Map<String, dynamic> reg, {bool closeDetailsDialog = true}) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    
    final bool? success = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => SecureDeleteDialog(
        title: 'Delete Registration',
        content: 'Are you sure you want to completely delete ${reg['name']}? This will remove their registration and any synced user account permanently. This action cannot be undone.',
        onDeleteConfirmed: () async {
          final collection = reg['_source_collection'];
          final docId = reg['id'];
          final uid = reg['uid'] ?? '';
          
          await _apiService.deleteUserRecord(
            uid: uid,
            collection: collection,
            docId: docId,
          );
        },
      ),
    );

    if (success == true) {
      scaffoldMessenger.showSnackBar(
        const SnackBar(
          content: Text('User and registration deleted securely.'),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );
      if (closeDetailsDialog && mounted) {
        Navigator.of(context).pop(); // Close the detail dialog
      }
      _loadRegistrations(); // Refresh list
    }
  }

  void _showRegistrationDetails(Map<String, dynamic> reg) {
    showDialog(
      context: context,
      builder: (context) {
        String documentField = '';
        String documentName = 'Document Proof';
        if (_currentRoleType == 'DSA') {
          documentField = 'gumastaUrl';
          documentName = 'Gumasta Certificate';
        } else if (_currentRoleType == 'Banker') {
          documentField = 'idCardUrl';
          documentName = 'Identity / Work ID Card';
        } else {
          documentField = 'gumastaUrl'; // default fallbacks
        }

        final rawDocument = reg[documentField]?.toString().trim() ?? '';
        final String? documentKey = rawDocument.isEmpty ? null : rawDocument;

        return AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.white.withOpacity(0.08)),
          ),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  reg['name'] ?? 'Registration Details',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          content: SizedBox(
            width: 600,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildStatusChip(reg['status']),
                  const SizedBox(height: 16),
                  _buildDetailRow('Email', reg['email'] ?? 'N/A'),
                  _buildDetailRow('Mobile', reg['mobile'] ?? 'N/A'),
                  _buildDetailRow('Gender', reg['gender'] ?? 'N/A'),
                  _buildDetailRow('Company', reg['company'] ?? 'N/A'),
                  _buildDetailRow('Address', reg['address'] ?? reg['officeAddress'] ?? 'N/A'),
                  _buildDetailRow('Experience', '${reg['currentExp'] ?? 0} yrs current / ${reg['totalExp'] ?? 0} yrs total'),
                  _buildDetailRow('Segment', reg['segment'] ?? 'N/A'),
                  _buildDetailRow('Profession Style', reg['profession'] ?? 'N/A'),
                  if (_currentRoleType == 'Partner') _buildDetailRow('Role Type', reg['role'] ?? 'N/A'),
                  const Divider(color: Colors.white10, height: 24),
                  const Text('About / Bio:', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.goldAccent)),
                  const SizedBox(height: 4),
                  Text(
                    reg['about'] ?? 'No bio provided.',
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                  const Divider(color: Colors.white10, height: 24),
                  
                  // Document Proof Section
                  Text('$documentName:', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.goldAccent)),
                  const SizedBox(height: 8),
                  if (documentKey == null)
                    const Text(
                      'No document uploaded.',
                      style: TextStyle(color: AppTheme.textSecondary),
                    )
                  else
                  FutureBuilder<String?>(
                    future: _r2Service.getBankerDocumentUrl(documentKey),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator(color: AppTheme.royalGold));
                      }
                      final url = snapshot.data;
                      if (url == null) {
                        return const Text(
                          'Could not load the document (missing file, expired session or access denied).',
                          style: TextStyle(color: AppTheme.rubyRed),
                        );
                      }
                      
                      final isImage = documentKey.toLowerCase().endsWith('.png') || 
                                      documentKey.toLowerCase().endsWith('.jpg') || 
                                      documentKey.toLowerCase().endsWith('.jpeg');
                      
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isImage)
                            Container(
                              height: 180,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  url,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) {
                                    return const Center(
                                      child: Text(
                                        'Preview unavailable. Use Open Document.',
                                        style: TextStyle(color: AppTheme.textSecondary),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            )
                          else
                            ListTile(
                              leading: const Icon(Icons.insert_drive_file, color: AppTheme.royalGold),
                              title: Text(documentKey),
                              subtitle: const Text('Tap to open the document'),
                              trailing: const Icon(Icons.open_in_new, size: 16, color: AppTheme.royalGold),
                              onTap: () => openDocumentLink(context, url),
                            ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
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
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.royalGold,
                                  side: const BorderSide(color: AppTheme.royalGold),
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (ApiClient.isPrimaryAdmin) ...[
              OutlinedButton.icon(
                onPressed: () => _handleDeleteUser(reg),
                icon: const Icon(Icons.delete_forever, size: 18),
                label: const Text('Delete User'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.rubyRed, 
                  side: const BorderSide(color: AppTheme.rubyRed, width: 1.5),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (reg['status']?.toString().toLowerCase() == 'pending') ...[
              OutlinedButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  _handleApproval(reg: reg, status: 'rejected');
                },
                style: OutlinedButton.styleFrom(foregroundColor: AppTheme.rubyRed, side: const BorderSide(color: AppTheme.rubyRed)),
                child: const Text('Reject'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  _handleApproval(reg: reg, status: 'approved');
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emeraldGreen, foregroundColor: Colors.white),
                child: const Text('Approve & Sync Profile'),
              ),
            ] else ...[
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ]
          ],
        );
      },
    );
  }

  Widget _buildStatusChip(String? status) {
    Color bg = Colors.white10;
    Color fg = AppTheme.textSecondary;
    final stat = status?.toLowerCase() ?? 'pending';

    if (stat == 'approved') {
      bg = AppTheme.emeraldGreen.withOpacity(0.1);
      fg = AppTheme.emeraldGreen;
    } else if (stat == 'rejected') {
      bg = AppTheme.rubyRed.withOpacity(0.1);
      fg = AppTheme.rubyRed;
    } else if (stat == 'pending') {
      bg = Colors.amber.withOpacity(0.1);
      fg = Colors.amber;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withOpacity(0.3)),
      ),
      child: Text(
        stat.toUpperCase(),
        style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 11, letterSpacing: 0.5),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: AppTheme.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Registration Verifications'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppTheme.royalGold),
            tooltip: 'Refresh Registrations',
            onPressed: _loadRegistrations,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.royalGold,
          labelColor: AppTheme.royalGold,
          unselectedLabelColor: AppTheme.textSecondary,
          tabs: const [
            Tab(text: 'DSAs (Direct Sales)'),
            Tab(text: 'Bankers (Financial)'),
            Tab(text: 'Partners / Connectors'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Filter Row
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'List of $_currentRoleType Registrations',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                DropdownButton<String>(
                  value: _filterStatus,
                  dropdownColor: AppTheme.obsidianMedium,
                  underline: const SizedBox(),
                  style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold),
                  items: const [
                    DropdownMenuItem(value: 'pending', child: Text('Filter: PENDING')),
                    DropdownMenuItem(value: 'approved', child: Text('Filter: APPROVED')),
                    DropdownMenuItem(value: 'rejected', child: Text('Filter: REJECTED')),
                    DropdownMenuItem(value: 'all', child: Text('Filter: ALL')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _filterStatus = val;
                      });
                    }
                  },
                ),
              ],
            ),
          ),

          // Main List View
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
                : _filteredRegistrations.isEmpty
                    ? Center(
                        child: Text(
                          'No ${_filterStatus.toUpperCase()} registrations found.',
                          style: const TextStyle(color: AppTheme.textSecondary),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: _filteredRegistrations.length,
                        itemBuilder: (context, index) {
                          final reg = _filteredRegistrations[index];
                          return Card(
                            color: AppTheme.obsidianMedium,
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                              title: Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    reg['name'] ?? 'No Name Provided',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary, fontSize: 16),
                                  ),
                                  PartnerIdBadge(partnerId: extractPartnerId(reg)),
                                  if (_currentRoleType == 'Partner' && reg['role'] != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppTheme.royalGold.withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        reg['role'].toString().toUpperCase(),
                                        style: const TextStyle(color: AppTheme.royalGold, fontSize: 10, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                ],
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 8.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Email: ${reg['email'] ?? 'N/A'}  |  Mobile: ${reg['mobile'] ?? 'N/A'}'),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Company: ${reg['company'] ?? 'N/A'}  |  Exp: ${reg['totalExp'] ?? '0'} yrs total',
                                      style: const TextStyle(color: AppTheme.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildStatusChip(reg['status']),
                                  if (ApiClient.isPrimaryAdmin) ...[
                                    const SizedBox(width: 8),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, size: 19, color: AppTheme.rubyRed),
                                      tooltip: 'Delete Registration',
                                      onPressed: () => _handleDeleteUser(reg, closeDetailsDialog: false),
                                    ),
                                  ],
                                  const SizedBox(width: 8),
                                  const Icon(Icons.arrow_forward_ios, size: 16, color: AppTheme.textSecondary),
                                ],
                              ),
                              onTap: () => _showRegistrationDetails(reg),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
