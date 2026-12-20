import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../cloudflare_r2_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/partner_id_badge.dart';
import '../../widgets/document_actions.dart';
import '../../widgets/secure_delete_dialog.dart';
import '../../utils/responsive_utils.dart';

class RegistrationsPage extends StatefulWidget {
  const RegistrationsPage({super.key});

  @override
  State<RegistrationsPage> createState() => _RegistrationsPageState();
}

class _RegistrationsPageState extends State<RegistrationsPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _apiService = ApiService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = false;
  bool _isExporting = false;
  List<Map<String, dynamic>> _registrations = [];
  List<Map<String, dynamic>> _allRegisteredUsers = [];
  Map<String, dynamic> _summary = {};
  String _filterStatus = 'pending'; // 'pending', 'approved', 'rejected', 'all'
  String _allUsersRoleFilter = 'All';
  String _searchQuery = '';
  bool _showPendingPopup = true;

  static const List<String> _editableRoles = ['dsa', 'banker', 'connector', 'partner', 'customer'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(_handleTabSelection);
    _loadSummary();
    _loadCurrentTab();
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabSelection);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleTabSelection() {
    if (_tabController.indexIsChanging) return;
    _loadCurrentTab();
  }

  bool get _isTotalUsersTab => _tabController.index == 4;

  String get _currentRoleType {
    switch (_tabController.index) {
      case 0:
        return 'DSA';
      case 1:
        return 'Banker';
      case 2:
        return 'Partner';
      case 3:
        return 'Customer';
      case 4:
      default:
        return 'All';
    }
  }

  int _loadRequestId = 0;

  Future<void> _loadSummary() async {
    try {
      final sum = await _apiService.fetchRegistrationSummary();
      if (!mounted) return;
      setState(() => _summary = sum);
    } catch (_) {}
  }

  Future<void> _loadCurrentTab() async {
    final tabIdx = _tabController.index;
    final role = _currentRoleType;
    final requestId = ++_loadRequestId;
    setState(() => _isLoading = true);
    try {
      if (tabIdx == 4) {
        final users = await _apiService.fetchKycBankUsers();
        if (!mounted || requestId != _loadRequestId) return;
        final appUsers = users.where((u) {
          final r = (u['role'] ?? '').toString().trim().toLowerCase();
          return r != 'admin' && r != 'staff';
        }).toList();
        setState(() {
          _allRegisteredUsers = appUsers;
          _isLoading = false;
        });
      } else {
        final list = await _apiService.fetchRegistrations(role);
        if (!mounted || requestId != _loadRequestId || role != _currentRoleType) return;
        setState(() {
          _registrations = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching registrations: $e');
      if (!mounted || requestId != _loadRequestId) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([_loadSummary(), _loadCurrentTab()]);
  }

  Future<void> _downloadRegisteredUsersExcel() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final url = await _apiService.createRegisteredUsersExportUrl();
      if (!mounted) return;
      await openDocumentLink(context, url);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Excel file download started for all registered users!'),
            backgroundColor: AppTheme.emeraldGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Excel download failed: $e'), backgroundColor: AppTheme.rubyRed),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  List<Map<String, dynamic>> get _filteredRegistrations {
    final q = _searchQuery.trim().toLowerCase();
    return _registrations.where((reg) {
      if (_filterStatus != 'all') {
        final status = reg['status']?.toString().toLowerCase() ?? 'pending';
        if (status != _filterStatus) return false;
      }
      if (q.isNotEmpty) {
        final hay = [
          reg['name'],
          reg['email'],
          reg['mobile'],
          reg['company'],
          reg['role'],
          extractPartnerId(reg),
        ].map((v) => (v ?? '').toString().toLowerCase()).join(' ');
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  List<Map<String, dynamic>> get _filteredAllUsers {
    final q = _searchQuery.trim().toLowerCase();
    return _allRegisteredUsers.where((u) {
      if (_allUsersRoleFilter != 'All') {
        final role = (u['role'] ?? '').toString().trim().toLowerCase();
        if (_allUsersRoleFilter == 'Partner') {
          if (!['partner', 'connector', 'builder', 'broker'].contains(role)) return false;
        } else if (role != _allUsersRoleFilter.toLowerCase()) {
          return false;
        }
      }
      if (q.isNotEmpty) {
        final hay = [
          u['name'],
          u['email'],
          u['mobile'],
          u['company'],
          u['role'],
          extractPartnerId(u),
        ].map((v) => (v ?? '').toString().toLowerCase()).join(' ');
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _handleApproval({
    required Map<String, dynamic> reg,
    required String status,
  }) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    setState(() => _isLoading = true);

    try {
      final docId = reg['id'] ?? '';
      final uid = reg['uid'] ?? '';
      final role = reg['role'] ?? _currentRoleType;

      final Map<String, dynamic> userDetails = {
        'name': reg['name'],
        'email': reg['email'],
        'mobile': reg['mobile'],
        'gender': reg['gender'],
        'company': reg['company'],
        'address': reg['address'] ?? reg['officeAddress'],
        'officeAddress': reg['officeAddress'],
        'currentExp': reg['currentExp'],
        'totalExp': reg['totalExp'],
        'segment': reg['segment'],
        'profession': reg['profession'],
        'managerName': reg['managerName'],
        'managerMobile': reg['managerMobile'],
        'areaManagerName': reg['areaManagerName'],
        'areaManagerMobile': reg['areaManagerMobile'],
        'nomineeName': reg['nomineeName'],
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

      await _refreshAll();
    } catch (e) {
      debugPrint('Error updating registration status: $e');
      if (mounted) setState(() => _isLoading = false);
      scaffoldMessenger.showSnackBar(
        const SnackBar(
          content: Text('Failed to update registration status.'),
          backgroundColor: AppTheme.rubyRed,
        ),
      );
    }
  }

  /// Allows ONLY Admin (role == 'admin') to add a new DSA, Banker, Connector, or Customer
  /// directly from CRM B2B Registrations with all role-specific details.
  Future<void> _showAddNewRegistrationDialog() async {
    if (!ApiClient.isAdmin) return;

    String selectedRole = 'dsa';
    if (_tabController.index == 1) selectedRole = 'banker';
    if (_tabController.index == 2) selectedRole = 'connector';
    if (_tabController.index == 3) selectedRole = 'customer';

    String selectedStatus = 'approved';
    String selectedGender = 'Male';

    final nameCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final altMobileCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    final dobCtrl = TextEditingController();
    final panCtrl = TextEditingController();
    final companyCtrl = TextEditingController();
    final segmentCtrl = TextEditingController();
    final currentExpCtrl = TextEditingController();
    final totalExpCtrl = TextEditingController();
    final professionCtrl = TextEditingController();
    final partnerNameCtrl = TextEditingController();
    final partnerMobileCtrl = TextEditingController();
    final managerNameCtrl = TextEditingController();
    final managerMobileCtrl = TextEditingController();
    final areaManagerNameCtrl = TextEditingController();
    final areaManagerMobileCtrl = TextEditingController();
    final nomineeCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final officeAddrCtrl = TextEditingController();
    final aboutCtrl = TextEditingController();

    String? idCardUrl;
    String? idCardLabel;
    String? gumastaUrl;
    String? gumastaLabel;
    bool uploadingDoc = false;
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final isB2b = selectedRole != 'customer';
          final isBanker = selectedRole == 'banker';
          final isDsa = selectedRole == 'dsa';

          Future<void> pickAndUploadDoc({required bool isIdCard}) async {
            final file = await FilePicker.pickFile(
              type: FileType.custom,
              allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
            );
            if (file == null) return;
            setDlg(() => uploadingDoc = true);
            try {
              final bytes = await file.readAsBytes();
              final prefix = isIdCard ? 'banker_ids' : 'dsa_gumasta';
              final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
              final key = '$prefix/${DateTime.now().millisecondsSinceEpoch}_$safeName';
              final url = await _r2Service.uploadDocument(key, bytes);
              if (url != null) {
                setDlg(() {
                  if (isIdCard) {
                    idCardUrl = url;
                    idCardLabel = file.name;
                  } else {
                    gumastaUrl = url;
                    gumastaLabel = file.name;
                  }
                });
              }
            } finally {
              setDlg(() => uploadingDoc = false);
            }
          }

          return AlertDialog(
            backgroundColor: AppTheme.obsidianMedium,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.person_add_alt_1, color: AppTheme.royalGold),
                const SizedBox(width: 8),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Add New DSA / Banker / Connector / Customer',
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      Text(
                        'Admin-only registration — syncs immediately to CRM, App & Partner Portal.',
                        style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: saving ? null : () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                ),
              ],
            ),
            content: SizedBox(
              width: ResponsiveUtils.dialogWidth(ctx, 680),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: selectedRole,
                            dropdownColor: AppTheme.obsidianMedium,
                            decoration: const InputDecoration(
                              labelText: 'Category / Role *',
                              prefixIcon: Icon(Icons.badge_outlined, size: 18),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'dsa', child: Text('DSA (Direct Sales Agent)')),
                              DropdownMenuItem(value: 'banker', child: Text('Banker')),
                              DropdownMenuItem(value: 'connector', child: Text('Connector')),
                              DropdownMenuItem(value: 'customer', child: Text('Customer')),
                            ],
                            onChanged: (v) => setDlg(() => selectedRole = v ?? 'dsa'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: selectedStatus,
                            dropdownColor: AppTheme.obsidianMedium,
                            decoration: const InputDecoration(
                              labelText: 'Status',
                              prefixIcon: Icon(Icons.verified_outlined, size: 18),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'approved', child: Text('Approved (Active)')),
                              DropdownMenuItem(value: 'pending', child: Text('Pending Approval')),
                            ],
                            onChanged: (v) => setDlg(() => selectedStatus = v ?? 'approved'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name *'))),
                        const SizedBox(width: 12),
                        Expanded(child: TextField(controller: mobileCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile Number *'))),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: emailCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email ID (for Login)'))),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: passwordCtrl,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Login Password (Optional, min 6 chars)',
                              hintText: 'Leave blank if user will reset via OTP',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: selectedGender,
                            dropdownColor: AppTheme.obsidianMedium,
                            decoration: const InputDecoration(labelText: 'Gender'),
                            items: const [
                              DropdownMenuItem(value: 'Male', child: Text('Male')),
                              DropdownMenuItem(value: 'Female', child: Text('Female')),
                              DropdownMenuItem(value: 'Other', child: Text('Other')),
                            ],
                            onChanged: (v) => setDlg(() => selectedGender = v ?? 'Male'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: TextField(controller: dobCtrl, decoration: const InputDecoration(labelText: 'DOB (YYYY-MM-DD)'))),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: panCtrl, decoration: const InputDecoration(labelText: 'PAN Number'))),
                        const SizedBox(width: 12),
                        Expanded(child: TextField(controller: altMobileCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Alternate Mobile'))),
                      ],
                    ),
                    if (isB2b) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: companyCtrl,
                              decoration: InputDecoration(labelText: isBanker ? 'Bank / NBFC Name' : 'Company / Firm Name'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: TextField(controller: segmentCtrl, decoration: const InputDecoration(labelText: 'Segment (HL/LAP/PL/BL)'))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: TextField(controller: currentExpCtrl, decoration: const InputDecoration(labelText: 'Current Experience'))),
                          const SizedBox(width: 12),
                          Expanded(child: TextField(controller: totalExpCtrl, decoration: const InputDecoration(labelText: 'Total Experience'))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: TextField(controller: partnerNameCtrl, decoration: const InputDecoration(labelText: 'Partner / Co-Owner Name'))),
                          const SizedBox(width: 12),
                          Expanded(child: TextField(controller: partnerMobileCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Partner Mobile'))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: TextField(controller: managerNameCtrl, decoration: const InputDecoration(labelText: 'L1 Manager Name'))),
                          const SizedBox(width: 12),
                          Expanded(child: TextField(controller: managerMobileCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'L1 Manager Mobile'))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: TextField(controller: areaManagerNameCtrl, decoration: const InputDecoration(labelText: 'L2 Area Manager Name'))),
                          const SizedBox(width: 12),
                          Expanded(child: TextField(controller: areaManagerMobileCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'L2 Area Manager Mobile'))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: uploadingDoc ? null : () => pickAndUploadDoc(isIdCard: true),
                            icon: const Icon(Icons.badge_outlined, size: 16),
                            label: Text(idCardLabel != null ? 'ID Card: $idCardLabel' : 'Upload ID Card (Optional)'),
                          ),
                          if (isDsa || selectedRole == 'connector')
                            OutlinedButton.icon(
                              onPressed: uploadingDoc ? null : () => pickAndUploadDoc(isIdCard: false),
                              icon: const Icon(Icons.storefront_outlined, size: 16),
                              label: Text(gumastaLabel != null ? 'Gumasta: $gumastaLabel' : 'Upload Gumasta / Shop Doc'),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: professionCtrl, decoration: const InputDecoration(labelText: 'Profession / Occupation'))),
                        const SizedBox(width: 12),
                        Expanded(child: TextField(controller: nomineeCtrl, decoration: const InputDecoration(labelText: 'Nominee Name'))),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(controller: addressCtrl, decoration: const InputDecoration(labelText: 'Residential / Primary Address')),
                    const SizedBox(height: 10),
                    TextField(controller: officeAddrCtrl, decoration: const InputDecoration(labelText: 'Office / Branch Address')),
                    const SizedBox(height: 10),
                    TextField(controller: aboutCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'About / Notes')),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton.icon(
                onPressed: (saving || uploadingDoc)
                    ? null
                    : () async {
                        final name = nameCtrl.text.trim();
                        final mobile = mobileCtrl.text.trim();
                        if (name.isEmpty || mobile.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Full Name and Mobile Number are required.'), backgroundColor: AppTheme.rubyRed),
                          );
                          return;
                        }
                        setDlg(() => saving = true);
                        try {
                          final res = await _apiService.createAdminRegistration({
                            'role': selectedRole,
                            'status': selectedStatus,
                            'name': name,
                            'mobile': mobile,
                            'alternateMobile': altMobileCtrl.text.trim(),
                            'email': emailCtrl.text.trim(),
                            if (passwordCtrl.text.trim().isNotEmpty) 'password': passwordCtrl.text.trim(),
                            'gender': selectedGender,
                            'dob': dobCtrl.text.trim(),
                            'panNumber': panCtrl.text.trim().toUpperCase(),
                            'company': companyCtrl.text.trim(),
                            'segment': segmentCtrl.text.trim(),
                            'currentExp': currentExpCtrl.text.trim(),
                            'totalExp': totalExpCtrl.text.trim(),
                            'profession': professionCtrl.text.trim(),
                            'partnerName': partnerNameCtrl.text.trim(),
                            'partnerMobile': partnerMobileCtrl.text.trim(),
                            'managerName': managerNameCtrl.text.trim(),
                            'managerMobile': managerMobileCtrl.text.trim(),
                            'areaManagerName': areaManagerNameCtrl.text.trim(),
                            'areaManagerMobile': areaManagerMobileCtrl.text.trim(),
                            'nomineeName': nomineeCtrl.text.trim(),
                            'address': addressCtrl.text.trim(),
                            'officeAddress': officeAddrCtrl.text.trim(),
                            'about': aboutCtrl.text.trim(),
                            if (idCardUrl != null) 'idCardUrl': idCardUrl,
                            if (gumastaUrl != null) 'gumastaUrl': gumastaUrl,
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            setState(() {
                              _filterStatus = selectedStatus;
                              if (selectedRole == 'dsa') _tabController.index = 0;
                              if (selectedRole == 'banker') _tabController.index = 1;
                              if (selectedRole == 'connector') _tabController.index = 2;
                              if (selectedRole == 'customer') _tabController.index = 3;
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('${selectedRole.toUpperCase()} added successfully! ID: ${res['partnerId'] ?? ''}'),
                                backgroundColor: AppTheme.emeraldGreen,
                              ),
                            );
                          }
                          await _refreshAll();
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Failed to add: $e'), backgroundColor: AppTheme.rubyRed),
                            );
                          }
                          if (ctx.mounted) setDlg(() => saving = false);
                        }
                      },
                icon: saving
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.person_add, size: 17),
                label: const Text('Add Registration'),
              ),
            ],
          );
        },
      ),
    );

    nameCtrl.dispose();
    mobileCtrl.dispose();
    altMobileCtrl.dispose();
    emailCtrl.dispose();
    passwordCtrl.dispose();
    dobCtrl.dispose();
    panCtrl.dispose();
    companyCtrl.dispose();
    segmentCtrl.dispose();
    currentExpCtrl.dispose();
    totalExpCtrl.dispose();
    professionCtrl.dispose();
    partnerNameCtrl.dispose();
    partnerMobileCtrl.dispose();
    managerNameCtrl.dispose();
    managerMobileCtrl.dispose();
    areaManagerNameCtrl.dispose();
    areaManagerMobileCtrl.dispose();
    nomineeCtrl.dispose();
    addressCtrl.dispose();
    officeAddrCtrl.dispose();
    aboutCtrl.dispose();
  }

  /// Allows Admin to edit ANY registration detail and fix wrongly chosen roles
  /// (DSA / Banker / Connector / Partner / Customer) synced to both registrations & users.
  Future<void> _showEditRegistrationDialog(Map<String, dynamic> reg) async {
    final docId = (reg['id'] ?? '').toString();
    if (docId.isEmpty) return;

    final rawRole = (reg['role'] ?? 'dsa').toString().trim().toLowerCase();
    String selectedRole = _editableRoles.contains(rawRole) ? rawRole : 'dsa';
    String selectedStatus = (reg['status'] ?? 'pending').toString().trim().toLowerCase();
    if (!['pending', 'approved', 'rejected'].contains(selectedStatus)) selectedStatus = 'pending';

    final nameCtrl = TextEditingController(text: (reg['name'] ?? '').toString());
    final mobileCtrl = TextEditingController(text: (reg['mobile'] ?? '').toString());
    final emailCtrl = TextEditingController(text: (reg['email'] ?? '').toString());
    final genderCtrl = TextEditingController(text: (reg['gender'] ?? '').toString());
    final companyCtrl = TextEditingController(text: (reg['company'] ?? '').toString());
    final currentExpCtrl = TextEditingController(text: (reg['currentExp'] ?? '').toString());
    final totalExpCtrl = TextEditingController(text: (reg['totalExp'] ?? '').toString());
    final segmentCtrl = TextEditingController(text: (reg['segment'] ?? '').toString());
    final professionCtrl = TextEditingController(text: (reg['profession'] ?? '').toString());
    final managerNameCtrl = TextEditingController(text: (reg['managerName'] ?? '').toString());
    final managerMobileCtrl = TextEditingController(text: (reg['managerMobile'] ?? '').toString());
    final areaManagerNameCtrl = TextEditingController(text: (reg['areaManagerName'] ?? '').toString());
    final areaManagerMobileCtrl = TextEditingController(text: (reg['areaManagerMobile'] ?? '').toString());
    final nomineeCtrl = TextEditingController(text: (reg['nomineeName'] ?? '').toString());
    final addressCtrl = TextEditingController(text: (reg['address'] ?? '').toString());
    final officeAddrCtrl = TextEditingController(text: (reg['officeAddress'] ?? '').toString());
    final aboutCtrl = TextEditingController(text: (reg['about'] ?? '').toString());
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.edit_note, color: AppTheme.royalGold),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Modify Registration & Role',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    ),
                    Text(
                      'Correct role (DSA / Banker / Connector / Customer) or update any registration field.',
                      style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(ctx, 640),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          value: selectedRole,
                          dropdownColor: AppTheme.obsidianMedium,
                          decoration: const InputDecoration(
                            labelText: 'Registration Role *',
                            prefixIcon: Icon(Icons.badge_outlined, size: 18),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'dsa', child: Text('DSA (Direct Sales Agent)')),
                            DropdownMenuItem(value: 'banker', child: Text('Banker')),
                            DropdownMenuItem(value: 'connector', child: Text('Connector')),
                            DropdownMenuItem(value: 'partner', child: Text('Partner')),
                            DropdownMenuItem(value: 'customer', child: Text('Customer')),
                          ],
                          onChanged: (v) => setDialogState(() => selectedRole = v ?? 'dsa'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          value: selectedStatus,
                          dropdownColor: AppTheme.obsidianMedium,
                          decoration: const InputDecoration(
                            labelText: 'Approval Status',
                            prefixIcon: Icon(Icons.flag_outlined, size: 18),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'pending', child: Text('Pending')),
                            DropdownMenuItem(value: 'approved', child: Text('Approved')),
                            DropdownMenuItem(value: 'rejected', child: Text('Rejected')),
                          ],
                          onChanged: (v) => setDialogState(() => selectedStatus = v ?? 'pending'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name *'))),
                      const SizedBox(width: 12),
                      Expanded(child: TextField(controller: mobileCtrl, decoration: const InputDecoration(labelText: 'Mobile No. *'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email ID'))),
                      const SizedBox(width: 12),
                      Expanded(child: TextField(controller: genderCtrl, decoration: const InputDecoration(labelText: 'Gender'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: companyCtrl, decoration: const InputDecoration(labelText: 'Company / Bank Name'))),
                      const SizedBox(width: 12),
                      Expanded(child: TextField(controller: segmentCtrl, decoration: const InputDecoration(labelText: 'Segment (HL/LAP/PL/BL)'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: currentExpCtrl, decoration: const InputDecoration(labelText: 'Current Experience'))),
                      const SizedBox(width: 12),
                      Expanded(child: TextField(controller: totalExpCtrl, decoration: const InputDecoration(labelText: 'Total Experience'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: professionCtrl, decoration: const InputDecoration(labelText: 'Profession'))),
                      const SizedBox(width: 12),
                      Expanded(child: TextField(controller: nomineeCtrl, decoration: const InputDecoration(labelText: 'Nominee Name'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: managerNameCtrl, decoration: const InputDecoration(labelText: 'L1 Manager Name'))),
                      const SizedBox(width: 12),
                      Expanded(child: TextField(controller: managerMobileCtrl, decoration: const InputDecoration(labelText: 'L1 Manager Mobile'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: areaManagerNameCtrl, decoration: const InputDecoration(labelText: 'L2 Area Manager Name'))),
                      const SizedBox(width: 12),
                      Expanded(child: TextField(controller: areaManagerMobileCtrl, decoration: const InputDecoration(labelText: 'L2 Area Manager Mobile'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: addressCtrl, decoration: const InputDecoration(labelText: 'Residential / Primary Address')),
                  const SizedBox(height: 10),
                  TextField(controller: officeAddrCtrl, decoration: const InputDecoration(labelText: 'Office / Branch Address')),
                  const SizedBox(height: 10),
                  TextField(controller: aboutCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'About / Profile Note')),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      try {
                        await _apiService.updateRegistrationDetails(docId, {
                          'role': selectedRole,
                          'status': selectedStatus,
                          'name': nameCtrl.text.trim(),
                          'mobile': mobileCtrl.text.trim(),
                          'email': emailCtrl.text.trim(),
                          'gender': genderCtrl.text.trim(),
                          'company': companyCtrl.text.trim(),
                          'currentExp': currentExpCtrl.text.trim(),
                          'totalExp': totalExpCtrl.text.trim(),
                          'segment': segmentCtrl.text.trim(),
                          'profession': professionCtrl.text.trim(),
                          'managerName': managerNameCtrl.text.trim(),
                          'managerMobile': managerMobileCtrl.text.trim(),
                          'areaManagerName': areaManagerNameCtrl.text.trim(),
                          'areaManagerMobile': areaManagerMobileCtrl.text.trim(),
                          'nomineeName': nomineeCtrl.text.trim(),
                          'address': addressCtrl.text.trim(),
                          'officeAddress': officeAddrCtrl.text.trim(),
                          'about': aboutCtrl.text.trim(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _refreshAll();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Registration updated & synced as ${selectedRole.toUpperCase()}!'),
                              backgroundColor: AppTheme.emeraldGreen,
                            ),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Update failed: $e'), backgroundColor: AppTheme.rubyRed),
                          );
                        }
                        if (ctx.mounted) setDialogState(() => saving = false);
                      }
                    },
              icon: saving
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.save, size: 17),
              label: const Text('Save & Sync User'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    mobileCtrl.dispose();
    emailCtrl.dispose();
    genderCtrl.dispose();
    companyCtrl.dispose();
    currentExpCtrl.dispose();
    totalExpCtrl.dispose();
    segmentCtrl.dispose();
    professionCtrl.dispose();
    managerNameCtrl.dispose();
    managerMobileCtrl.dispose();
    areaManagerNameCtrl.dispose();
    areaManagerMobileCtrl.dispose();
    nomineeCtrl.dispose();
    addressCtrl.dispose();
    officeAddrCtrl.dispose();
    aboutCtrl.dispose();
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
        Navigator.of(context).pop();
      }
      await _refreshAll();
    }
  }

  void _showRegistrationDetails(Map<String, dynamic> reg) {
    showDialog(
      context: context,
      builder: (dialogCtx) {
        final gumastaKey = (reg['gumastaUrl'] ?? '').toString().trim();
        final idCardKey = (reg['idCardUrl'] ?? '').toString().trim();
        final partnerId = extractPartnerId(reg);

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
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      reg['name'] ?? 'Registration Details',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    ),
                    PartnerIdBadge(partnerId: partnerId),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                onPressed: () => Navigator.of(dialogCtx).pop(),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(dialogCtx, 640),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildStatusChip(reg['status']),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: PolicyPalette.primaryBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: PolicyPalette.primaryBorder),
                        ),
                        child: Text(
                          'ROLE: ${(reg['role'] ?? _currentRoleType).toString().toUpperCase()}',
                          style: const TextStyle(color: PolicyPalette.primaryFg, fontWeight: FontWeight.bold, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildDetailRow('Email', (reg['email'] ?? 'N/A').toString()),
                  _buildDetailRow('Mobile', (reg['mobile'] ?? 'N/A').toString()),
                  _buildDetailRow('Gender', (reg['gender'] ?? 'N/A').toString()),
                  _buildDetailRow('Company / Bank', (reg['company'] ?? 'N/A').toString()),
                  _buildDetailRow('Primary Address', (reg['address'] ?? 'N/A').toString()),
                  _buildDetailRow('Office Address', (reg['officeAddress'] ?? 'N/A').toString()),
                  _buildDetailRow('Experience', '${reg['currentExp'] ?? 0} yrs current / ${reg['totalExp'] ?? 0} yrs total'),
                  _buildDetailRow('Segment', (reg['segment'] ?? 'N/A').toString()),
                  _buildDetailRow('Profession', (reg['profession'] ?? 'N/A').toString()),
                  if ((reg['partnerName'] ?? '').toString().isNotEmpty || (reg['partnerMobile'] ?? '').toString().isNotEmpty)
                    _buildDetailRow('Partner Info', '${reg['partnerName'] ?? ''} (${reg['partnerMobile'] ?? ''})'),
                  if ((reg['managerName'] ?? '').toString().isNotEmpty || (reg['managerMobile'] ?? '').toString().isNotEmpty)
                    _buildDetailRow('L1 Manager', '${reg['managerName'] ?? ''} (${reg['managerMobile'] ?? ''})'),
                  if ((reg['areaManagerName'] ?? '').toString().isNotEmpty || (reg['areaManagerMobile'] ?? '').toString().isNotEmpty)
                    _buildDetailRow('L2 Area Manager', '${reg['areaManagerName'] ?? ''} (${reg['areaManagerMobile'] ?? ''})'),
                  if ((reg['nomineeName'] ?? '').toString().isNotEmpty)
                    _buildDetailRow('Nominee Name', reg['nomineeName'].toString()),
                  const Divider(color: Color(0xFFE2E8F0), height: 22),
                  const Text('About / Bio:', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.royalGold)),
                  const SizedBox(height: 4),
                  Text(
                    (reg['about'] ?? '').toString().isNotEmpty ? reg['about'].toString() : 'No bio provided.',
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                  const Divider(color: Color(0xFFE2E8F0), height: 22),
                  if (idCardKey.isNotEmpty) ...[
                    _buildDocumentSection('Banker Identity / Work ID Card', idCardKey),
                    const SizedBox(height: 12),
                  ],
                  if (gumastaKey.isNotEmpty)
                    _buildDocumentSection('Gumasta / Business Certificate', gumastaKey),
                  if (idCardKey.isEmpty && gumastaKey.isEmpty)
                    const Text('No verification documents uploaded.', style: TextStyle(color: AppTheme.textSecondary)),
                ],
              ),
            ),
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(dialogCtx).pop();
                _showEditRegistrationDialog(reg);
              },
              icon: const Icon(Icons.edit_outlined, size: 17),
              label: const Text('Modify Details / Role'),
            ),
            if (ApiClient.isPrimaryAdmin)
              OutlinedButton.icon(
                onPressed: () => _handleDeleteUser(reg),
                icon: const Icon(Icons.delete_forever, size: 17),
                label: const Text('Delete'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.rubyRed,
                  side: const BorderSide(color: AppTheme.rubyRed),
                ),
              ),
            if (reg['status']?.toString().toLowerCase() == 'pending') ...[
              OutlinedButton(
                onPressed: () {
                  Navigator.of(dialogCtx).pop();
                  _handleApproval(reg: reg, status: 'rejected');
                },
                style: OutlinedButton.styleFrom(foregroundColor: AppTheme.rubyRed, side: const BorderSide(color: AppTheme.rubyRed)),
                child: const Text('Reject'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.of(dialogCtx).pop();
                  _handleApproval(reg: reg, status: 'approved');
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emeraldGreen, foregroundColor: Colors.white),
                child: const Text('Approve & Sync'),
              ),
            ] else
              ElevatedButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Close'),
              ),
          ],
        );
      },
    );
  }

  Widget _buildDocumentSection(String title, String docKey) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$title:', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.royalGold)),
        const SizedBox(height: 6),
        FutureBuilder<String?>(
          future: _r2Service.getBankerDocumentUrl(docKey),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.all(8.0),
                child: LinearProgressIndicator(color: AppTheme.royalGold),
              );
            }
            final url = snapshot.data;
            if (url == null) {
              return const Text('Could not load document.', style: TextStyle(color: AppTheme.rubyRed, fontSize: 12));
            }
            return Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: () => openDocumentLink(context, url),
                  icon: const Icon(Icons.open_in_new, size: 15),
                  label: const Text('Open Document'),
                ),
                OutlinedButton.icon(
                  onPressed: () => copyDocumentLink(context, url),
                  icon: const Icon(Icons.copy, size: 15),
                  label: const Text('Copy Link'),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildStatusChip(String? status) {
    Color bg = Colors.grey.shade100;
    Color fg = AppTheme.textSecondary;
    final stat = status?.toLowerCase() ?? 'pending';

    if (stat == 'approved') {
      bg = AppTheme.emeraldGreen.withOpacity(0.12);
      fg = AppTheme.emeraldGreen;
    } else if (stat == 'rejected') {
      bg = AppTheme.rubyRed.withOpacity(0.12);
      fg = AppTheme.rubyRed;
    } else if (stat == 'pending') {
      bg = Colors.amber.withOpacity(0.14);
      fg = Colors.amber.shade800;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withOpacity(0.35)),
      ),
      child: Text(
        stat.toUpperCase(),
        style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 10.5, letterSpacing: 0.4),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 145,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textSecondary, fontSize: 12.5),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? 'N/A' : value,
              style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabWithBadge(String title, int pendingCount) {
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title),
          if (pendingCount > 0) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.amber.shade700,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$pendingCount',
                style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalPending = (_summary['totalPending'] as num?)?.toInt() ?? 0;
    final totalUsersCount = (_summary['totalRegisteredUsers'] as num?)?.toInt() ?? _allRegisteredUsers.length;
    final pendingByRole = (_summary['pendingByRole'] is Map)
        ? (_summary['pendingByRole'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final pendingDsa = (pendingByRole['dsa'] as num?)?.toInt() ?? 0;
    final pendingBanker = (pendingByRole['banker'] as num?)?.toInt() ?? 0;
    final pendingPartner = (pendingByRole['partner'] as num?)?.toInt() ?? 0;
    final pendingCustomer = (pendingByRole['customer'] as num?)?.toInt() ?? 0;

    final isMobile = ResponsiveUtils.isMobile(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          isMobile ? 'Registrations' : 'B2B & Customer Registrations',
          style: TextStyle(fontSize: isMobile ? 16 : 20),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (ApiClient.isAdmin)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: ElevatedButton.icon(
                onPressed: _showAddNewRegistrationDialog,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.royalGold,
                  foregroundColor: Colors.black,
                  padding: isMobile
                      ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                      : null,
                ),
                icon: const Icon(Icons.person_add_alt_1, size: 17),
                label: Text(
                  isMobile ? 'Add New' : 'Add DSA / Banker / Connector / Customer',
                  style: isMobile ? const TextStyle(fontSize: 12) : null,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            child: ElevatedButton.icon(
              onPressed: _isExporting ? null : _downloadRegisteredUsersExcel,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.emeraldGreen,
                foregroundColor: Colors.white,
                padding: isMobile
                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                    : null,
              ),
              icon: _isExporting
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.download, size: 17),
              label: Text(
                _isExporting
                    ? (isMobile ? 'Exporting...' : 'Preparing Excel...')
                    : (isMobile ? 'Excel' : 'Export All Users (Excel)'),
                style: isMobile ? const TextStyle(fontSize: 12) : null,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: AppTheme.royalGold),
            tooltip: 'Refresh Registrations',
            onPressed: _refreshAll,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: AppTheme.royalGold,
          labelColor: AppTheme.royalGold,
          unselectedLabelColor: AppTheme.textSecondary,
          tabs: [
            _tabWithBadge('DSAs', pendingDsa),
            _tabWithBadge('Bankers', pendingBanker),
            _tabWithBadge('Partners / Connectors', pendingPartner),
            _tabWithBadge('Customers', pendingCustomer),
            Tab(text: 'Total Registered Users ($totalUsersCount)'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Numeric Pending Approval Popup Banner
          if (_showPendingPopup && totalPending > 0)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: PolicyPalette.cautionBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: PolicyPalette.cautionBorder, width: 1.3),
              ),
              child: Row(
                children: [
                  const Icon(Icons.notifications_active, color: PolicyPalette.cautionFg, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '$totalPending ${totalPending == 1 ? 'registration is' : 'registrations are'} pending for approval',
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: PolicyPalette.cautionFg),
                        ),
                        if (pendingDsa > 0) _pendingJumpChip('DSA: $pendingDsa', 0),
                        if (pendingBanker > 0) _pendingJumpChip('Banker: $pendingBanker', 1),
                        if (pendingPartner > 0) _pendingJumpChip('Partner: $pendingPartner', 2),
                        if (pendingCustomer > 0) _pendingJumpChip('Customer: $pendingCustomer', 3),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dismiss Popup',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    icon: const Icon(Icons.close, size: 17, color: PolicyPalette.cautionFg),
                    onPressed: () => setState(() => _showPendingPopup = false),
                  ),
                ],
              ),
            ),

          // Filter & Search Row
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: ResponsiveUtils.fieldWidth(context, 300),
                  child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      hintText: 'Search by name, Partner ID, mobile, email...',
                      prefixIcon: Icon(Icons.search, size: 18),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                ),
                if (!_isTotalUsersTab)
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
                      if (val != null) setState(() => _filterStatus = val);
                    },
                  )
                else
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      DropdownButton<String>(
                        value: _allUsersRoleFilter,
                        dropdownColor: AppTheme.obsidianMedium,
                        underline: const SizedBox(),
                        style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold),
                        items: const [
                          DropdownMenuItem(value: 'All', child: Text('Role: ALL USERS')),
                          DropdownMenuItem(value: 'DSA', child: Text('Role: DSA')),
                          DropdownMenuItem(value: 'Banker', child: Text('Role: BANKER')),
                          DropdownMenuItem(value: 'Partner', child: Text('Role: PARTNER / CONNECTOR')),
                          DropdownMenuItem(value: 'Customer', child: Text('Role: CUSTOMER')),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _allUsersRoleFilter = val);
                        },
                      ),
                      ElevatedButton.icon(
                        onPressed: _isExporting ? null : _downloadRegisteredUsersExcel,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.emeraldGreen,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.table_chart_outlined, size: 17),
                        label: const Text('Download Excel (.xlsx)'),
                      ),
                    ],
                  ),
              ],
            ),
          ),

          // Main List View
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
                : _isTotalUsersTab
                    ? _buildTotalRegisteredUsersList()
                    : _buildRoleRegistrationsList(),
          ),
        ],
      ),
    );
  }

  Widget _pendingJumpChip(String label, int tabIndex) {
    return ActionChip(
      backgroundColor: Colors.white,
      side: const BorderSide(color: PolicyPalette.cautionBorder),
      label: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: PolicyPalette.cautionFg)),
      onPressed: () {
        setState(() => _filterStatus = 'pending');
        _tabController.animateTo(tabIndex);
      },
    );
  }

  Widget _buildRoleRegistrationsList() {
    final items = _filteredRegistrations;
    if (items.isEmpty) {
      return Center(
        child: Text(
          'No ${_filterStatus.toUpperCase()} $_currentRoleType registrations found.',
          style: const TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final reg = items[index];
        return Card(
          color: AppTheme.obsidianMedium,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            title: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  reg['name'] ?? 'No Name Provided',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary, fontSize: 15.5),
                ),
                PartnerIdBadge(partnerId: extractPartnerId(reg)),
                if (reg['role'] != null)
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
              padding: const EdgeInsets.only(top: 6.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Email: ${reg['email'] ?? 'N/A'}  |  Mobile: ${reg['mobile'] ?? 'N/A'}', style: const TextStyle(fontSize: 12.5)),
                  const SizedBox(height: 3),
                  Text(
                    'Company: ${reg['company'] ?? 'N/A'}  |  Exp: ${reg['totalExp'] ?? '0'} yrs  |  Segment: ${reg['segment'] ?? 'N/A'}',
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildStatusChip(reg['status']),
                const SizedBox(width: 6),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 19, color: AppTheme.royalGold),
                  tooltip: 'Edit Details / Change Role',
                  onPressed: () => _showEditRegistrationDialog(reg),
                ),
                if (ApiClient.isPrimaryAdmin)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 19, color: AppTheme.rubyRed),
                    tooltip: 'Delete Registration',
                    onPressed: () => _handleDeleteUser(reg, closeDetailsDialog: false),
                  ),
                const Icon(Icons.arrow_forward_ios, size: 15, color: AppTheme.textSecondary),
              ],
            ),
            onTap: () => _showRegistrationDetails(reg),
          ),
        );
      },
    );
  }

  Widget _buildTotalRegisteredUsersList() {
    final users = _filteredAllUsers;
    if (users.isEmpty) {
      return const Center(
        child: Text('No registered mobile app users match the current filter.', style: TextStyle(color: AppTheme.textSecondary)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: users.length,
      itemBuilder: (context, index) {
        final u = users[index];
        final kycOk = u['kycCompleted'] == true;
        final bankOk = u['bankDetailsCompleted'] == true;
        return Card(
          color: AppTheme.obsidianMedium,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            title: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  (u['name'] ?? '').toString().trim().isNotEmpty ? u['name'].toString() : 'No Name',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary, fontSize: 15.5),
                ),
                PartnerIdBadge(partnerId: extractPartnerId(u)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: PolicyPalette.infoBg,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: PolicyPalette.infoBorder),
                  ),
                  child: Text(
                    (u['role'] ?? 'USER').toString().toUpperCase(),
                    style: const TextStyle(color: PolicyPalette.infoFg, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Mobile: ${u['mobile'] ?? 'N/A'}  •  Email: ${u['email'] ?? 'N/A'}  •  Company: ${u['company'] ?? 'N/A'}',
                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
            ),
            trailing: Wrap(
              spacing: 6,
              children: [
                _miniBadge(kycOk ? 'KYC Verified' : 'KYC Pending', kycOk),
                _miniBadge(bankOk ? 'Bank Verified' : 'Bank Pending', bankOk),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _miniBadge(String text, bool positive) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: positive ? PolicyPalette.positiveBg : PolicyPalette.cautionBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: positive ? PolicyPalette.positiveBorder : PolicyPalette.cautionBorder),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: positive ? PolicyPalette.positiveFg : PolicyPalette.cautionFg,
        ),
      ),
    );
  }
}
