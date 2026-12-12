import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../cloudflare_r2_service.dart';
import '../../daily_leads_helpers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/partner_id_badge.dart';
import '../../widgets/document_actions.dart';
import '../../widgets/glass_card.dart';

class ShareFilesWithBankersPage extends StatefulWidget {
  const ShareFilesWithBankersPage({super.key});

  @override
  State<ShareFilesWithBankersPage> createState() => _ShareFilesWithBankersPageState();
}

class _ShareFilesWithBankersPageState extends State<ShareFilesWithBankersPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _api = ApiService();
  final CloudflareR2Service _r2 = CloudflareR2Service();

  bool _isLoading = true;
  bool _isForwarding = false;
  bool _isUploadingFile = false;
  String? _error;

  List<Map<String, dynamic>> _sharedFiles = [];
  List<Map<String, dynamic>> _loans = [];
  List<Map<String, dynamic>> _matchingBankers = [];

  // Search / filters
  String _loanSearch = '';
  String _bankerSearch = '';
  bool _onlyMatchedBankers = false;
  String _historySearch = '';

  // Selected loan & attached files
  String? _selectedLoanId;
  List<Map<String, String>> _availableFiles = [];
  String? _selectedFileUrl;

  // Multi-banker selection (banker_id -> banker map)
  final Map<String, Map<String, dynamic>> _selectedBankers = {};

  // Form Fields
  final _formKey = GlobalKey<FormState>();
  final _leadIdController = TextEditingController();
  final _customerNameController = TextEditingController();
  final _customerMobileController = TextEditingController();
  final _customerEmailController = TextEditingController();
  final _loanAmountController = TextEditingController();
  final _cibilController = TextEditingController();
  final _incomeController = TextEditingController();
  final _cityController = TextEditingController();
  final _docUrlController = TextEditingController();
  final _policyNotesController = TextEditingController();

  String _selectedLoanType = 'Personal Loan';
  String _selectedEmployment = 'Salaried';

  final List<String> _loanTypes = [
    'Personal Loan',
    'Business Loan',
    'Home Loan',
    'Mortgage Loan',
    'Car Loan',
    'Commercial Vehicle Loan',
    'CC/OD Limit',
    'Auto Loan',
    'Education Loan',
  ];

  final List<String> _employmentTypes = [
    'Salaried',
    'Self-Employed Professional',
    'Self-Employed Business',
    'Non-Salaried / Informal',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _leadIdController.dispose();
    _customerNameController.dispose();
    _customerMobileController.dispose();
    _customerEmailController.dispose();
    _loanAmountController.dispose();
    _cibilController.dispose();
    _incomeController.dispose();
    _cityController.dispose();
    _docUrlController.dispose();
    _policyNotesController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final shared = await _api.fetchCrmBankerSharedFiles();
      final loans = await _api.fetchLoanApplications();
      if (!mounted) return;
      setState(() {
        _sharedFiles = shared;
        _loans = loans;
        _isLoading = false;
      });
      await _fetchMatchingBankers();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _fetchMatchingBankers() async {
    try {
      final amt = double.tryParse(_loanAmountController.text.replaceAll(',', ''));
      final cibil = int.tryParse(_cibilController.text.trim());
      final res = await _api.fetchBankersMatchingPolicy(
        loanType: _selectedLoanType,
        loanAmount: amt,
        cibil: cibil,
      );
      if (!mounted) return;
      setState(() {
        _matchingBankers = res;
        final validIds = res.map((b) => (b['banker_id'] ?? '').toString()).toSet();
        _selectedBankers.removeWhere((k, _) => !validIds.contains(k));
      });
    } catch (e) {
      debugPrint('Matching bankers error: $e');
    }
  }

  List<Map<String, String>> _extractLoanDocuments(Map<String, dynamic> loan) {
    bool isLink(String value) =>
        value.startsWith('http://') ||
        value.startsWith('https://') ||
        value.contains('/api/v1/download/');

    final List<Map<String, String>> out = [];
    final Set<String> seen = {};

    void addDoc(String label, String url) {
      final clean = url.trim();
      if (clean.isEmpty || clean == 'Uploading...' || !isLink(clean)) return;
      if (seen.add(clean)) {
        out.add({'label': label, 'url': clean});
      }
    }

    final documents = loan['applicant_documents'];
    if (documents is Map) {
      for (final entry in documents.entries) {
        final rawKey = entry.key.toString();
        final niceLabel = rawKey
            .replaceAll('_', ' ')
            .split(' ')
            .where((w) => w.isNotEmpty)
            .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
            .join(' ');
        final val = entry.value;
        if (val is String) {
          addDoc(niceLabel, val);
        } else if (val is List) {
          for (int i = 0; i < val.length; i++) {
            addDoc('$niceLabel ${i + 1}', val[i]?.toString() ?? '');
          }
        }
      }
    }
    final direct = (loan['document_url'] ?? '').toString().trim();
    if (direct.isNotEmpty) {
      addDoc('Primary Loan Document', direct);
    }
    return out;
  }

  void _populateFromExistingLoan(Map<String, dynamic> loan) {
    final docs = _extractLoanDocuments(loan);
    setState(() {
      _selectedLoanId = (loan['id'] ?? loan['lead_id'] ?? '').toString();
      _leadIdController.text = (loan['lead_id'] ?? loan['id'] ?? '').toString();
      _customerNameController.text = (loan['full_name'] ?? loan['name'] ?? '').toString();
      _customerMobileController.text = (loan['mobile_number'] ?? loan['mobile'] ?? '').toString();
      _customerEmailController.text = (loan['email'] ?? '').toString();
      final amt = loan['loan_amount'] ?? '';
      _loanAmountController.text = amt.toString().replaceAll(RegExp(r'[^0-9.]'), '');
      _cibilController.text = (loan['applicant_cibil'] ?? '').toString();
      _incomeController.text = (loan['salary'] ?? loan['turnover'] ?? '').toString();
      _cityController.text = (loan['current_address'] ?? '').toString();

      _availableFiles = docs;
      _selectedFileUrl = docs.isNotEmpty ? docs.first['url'] : null;
      _docUrlController.text = _selectedFileUrl ?? '';

      final lt = (loan['loan_type'] ?? '').toString();
      if (_loanTypes.any((t) => t.toLowerCase() == lt.toLowerCase())) {
        _selectedLoanType = _loanTypes.firstWhere((t) => t.toLowerCase() == lt.toLowerCase());
      }
    });
    _fetchMatchingBankers();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Selected Lead ${_leadIdController.text} (${docs.length} ${docs.length == 1 ? 'file' : 'files'} found)',
        ),
        backgroundColor: AppTheme.emeraldGreen,
      ),
    );
  }

  Future<void> _uploadCustomFile() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'doc', 'docx', 'xls', 'xlsx'],
      );
      if (file == null) return;
      setState(() => _isUploadingFile = true);
      final bytes = await file.readAsBytes();
      final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final key = 'banker_shared_uploads/${DateTime.now().millisecondsSinceEpoch}_$safeName';
      final uploadedUrl = await _r2.uploadDocument(key, bytes);
      if (!mounted) return;
      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        setState(() => _isUploadingFile = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File upload failed. Check file size (max 25 MB) and format.'),
            backgroundColor: AppTheme.rubyRed,
          ),
        );
        return;
      }
      setState(() {
        _availableFiles = [
          {'label': 'Uploaded: ${file.name}', 'url': uploadedUrl},
          ..._availableFiles,
        ];
        _selectedFileUrl = uploadedUrl;
        _docUrlController.text = uploadedUrl;
        _isUploadingFile = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('File "${file.name}" uploaded and attached!'),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingFile = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Upload error: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  Future<void> _openOrPreviewDocument(String rawUrl, {String title = 'Customer Document'}) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return;
    String? resolved;
    // Signed links already carry ?exp=&sig=; resolve against API base URL directly.
    if (trimmed.contains('sig=') && trimmed.contains('exp=')) {
      resolved = ApiClient.resolveMediaUrl(trimmed);
    } else if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      if (trimmed.contains('/api/v1/download/')) {
        resolved = await _r2.getBankerDocumentUrl(trimmed) ?? trimmed;
      } else {
        resolved = trimmed;
      }
    } else {
      resolved = await _r2.getBankerDocumentUrl(trimmed) ?? ApiClient.resolveMediaUrl(trimmed);
    }

    if (!mounted) return;
    if (resolved == null || resolved.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open document link (file missing or unauthorized).'),
          backgroundColor: AppTheme.rubyRed,
        ),
      );
      return;
    }

    final cleanPath = trimmed.split('?').first.toLowerCase();
    final isImage = cleanPath.endsWith('.png') ||
        cleanPath.endsWith('.jpg') ||
        cleanPath.endsWith('.jpeg') ||
        cleanPath.endsWith('.webp');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.obsidianMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold, fontSize: 16)),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isImage)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 280),
                    width: double.infinity,
                    color: PolicyPalette.subtleSurface,
                    child: Image.network(
                      resolved!,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Image preview unavailable. Use "Open Document" below.', style: TextStyle(color: AppTheme.textSecondary)),
                      ),
                    ),
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: PolicyPalette.subtleSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: PolicyPalette.cardBorder),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.description_outlined, size: 36, color: PolicyPalette.primaryFg),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Document ready. Click "Open Document" to view or download in a new tab.',
                          style: TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              Text('File path: $trimmed', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11), maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () => copyDocumentLink(context, resolved!),
            icon: const Icon(Icons.copy, size: 15),
            label: const Text('Copy Link'),
          ),
          ElevatedButton.icon(
            onPressed: () => openDocumentLink(context, resolved!),
            icon: const Icon(Icons.open_in_new, size: 15),
            label: const Text('Open Document'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _forwardFileToBankers() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedBankers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one Banker to send this customer file.'),
          backgroundColor: AppTheme.rubyRed,
        ),
      );
      return;
    }

    setState(() => _isForwarding = true);
    try {
      final docToSend = _docUrlController.text.trim().isNotEmpty
          ? _docUrlController.text.trim()
          : (_selectedFileUrl ?? '');
      int sentCount = 0;

      for (final banker in _selectedBankers.values) {
        final matchedPolicies = List<Map<String, dynamic>>.from(banker['matching_policies'] ?? []);
        final payload = {
          'banker_id': banker['banker_id'],
          'banker_name': banker['banker_name'],
          'banker_email': banker['banker_email'],
          'banker_mobile': banker['banker_mobile'],
          'bank_name': banker['bank_name'],
          'lead_id': _leadIdController.text.trim(),
          'customer_name': _customerNameController.text.trim(),
          'customer_mobile': _customerMobileController.text.trim(),
          'customer_email': _customerEmailController.text.trim(),
          'loan_type': _selectedLoanType,
          'loan_amount': double.tryParse(_loanAmountController.text.replaceAll(',', '')) ?? 0,
          'cibil_score': int.tryParse(_cibilController.text.trim()),
          'monthly_income': double.tryParse(_incomeController.text.replaceAll(',', '')),
          'employment_type': _selectedEmployment,
          'city': _cityController.text.trim(),
          'document_url': docToSend,
          'matched_policy_id': matchedPolicies.isNotEmpty ? matchedPolicies.first['id'] : null,
          'policy_notes': _policyNotesController.text.trim(),
          'status': 'New',
        };
        await _api.shareFileWithBanker(payload);
        sentCount += 1;
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Lead file ${_leadIdController.text.trim()} sent to $sentCount ${sentCount == 1 ? 'banker' : 'bankers'} successfully!',
          ),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );

      // Reset form and switch to History tab
      _formKey.currentState?.reset();
      _selectedLoanId = null;
      _availableFiles = [];
      _selectedFileUrl = null;
      _selectedBankers.clear();
      _leadIdController.clear();
      _customerNameController.clear();
      _customerMobileController.clear();
      _customerEmailController.clear();
      _loanAmountController.clear();
      _cibilController.clear();
      _incomeController.clear();
      _cityController.clear();
      _docUrlController.clear();
      _policyNotesController.clear();

      await _loadData();
      if (!mounted) return;
      _tabController.animateTo(1);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to send file: $e'), backgroundColor: AppTheme.rubyRed),
      );
    } finally {
      if (mounted) setState(() => _isForwarding = false);
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'new':
        return PolicyPalette.cautionFg;
      case 'in review':
      case 'in progress':
        return PolicyPalette.infoFg;
      case 'sanctioned':
      case 'approved':
        return PolicyPalette.positiveFg;
      case 'disbursed':
        return const Color(0xFF0F766E);
      case 'rejected':
        return PolicyPalette.negativeFg;
      default:
        return AppTheme.textSecondary;
    }
  }

  String _formatCurrency(dynamic amount) {
    if (amount == null) return '₹0/-';
    final num val = (amount is num) ? amount : (num.tryParse(amount.toString().replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0);
    final int intVal = val.round();
    final String s = intVal.abs().toString();
    if (s.length <= 3) return '₹$s/-';
    final String lastThree = s.substring(s.length - 3);
    String otherNumbers = s.substring(0, s.length - 3);
    final List<String> parts = [];
    while (otherNumbers.length > 2) {
      parts.insert(0, otherNumbers.substring(otherNumbers.length - 2));
      otherNumbers = otherNumbers.substring(0, otherNumbers.length - 2);
    }
    if (otherNumbers.isNotEmpty) parts.insert(0, otherNumbers);
    return '₹${parts.join(',')},$lastThree/-';
  }

  List<Map<String, dynamic>> get _filteredLoans {
    final q = _loanSearch.trim().toLowerCase();
    if (q.isEmpty) return _loans;
    return _loans.where((l) {
      final hay = [
        l['lead_id'],
        l['id'],
        l['full_name'],
        l['name'],
        l['mobile_number'],
        l['loan_type'],
        l['status'],
      ].map((v) => (v ?? '').toString().toLowerCase()).join(' ');
      return hay.contains(q);
    }).toList();
  }

  List<Map<String, dynamic>> get _filteredBankers {
    final q = _bankerSearch.trim().toLowerCase();
    return _matchingBankers.where((b) {
      if (_onlyMatchedBankers && b['is_policy_matched'] != true) return false;
      if (q.isEmpty) return true;
      final hay = [
        b['banker_name'],
        b['bank_name'],
        b['banker_mobile'],
        b['banker_email'],
      ].map((v) => (v ?? '').toString().toLowerCase()).join(' ');
      return hay.contains(q);
    }).toList();
  }

  List<Map<String, dynamic>> get _filteredHistory {
    final q = _historySearch.trim().toLowerCase();
    if (q.isEmpty) return _sharedFiles;
    return _sharedFiles.where((item) {
      final hay = [
        item['lead_id'],
        item['customer_name'],
        item['customer_mobile'],
        item['banker_name'],
        item['bank_name'],
        item['loan_type'],
        item['status'],
      ].map((v) => (v ?? '').toString().toLowerCase()).join(' ');
      return hay.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Share Files with Bankers'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: OutlinedButton.icon(
              onPressed: _isLoading ? null : _loadData,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Refresh'),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.royalGold,
          labelColor: AppTheme.royalGold,
          unselectedLabelColor: AppTheme.textSecondary,
          tabs: [
            Tab(icon: const Icon(Icons.forward_to_inbox), text: 'Select & Send Customer Files (${_loans.length} Leads)'),
            Tab(icon: const Icon(Icons.history), text: 'Shared Files History (${_sharedFiles.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, color: AppTheme.rubyRed, size: 48),
                      const SizedBox(height: 12),
                      Text('Error: $_error', style: const TextStyle(color: AppTheme.rubyRed)),
                      const SizedBox(height: 16),
                      ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
                    ],
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildForwardFileTab(),
                    _buildHistoryTab(),
                  ],
                ),
    );
  }

  Widget _buildForwardFileTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 1000;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // STEP 1: Visible Customer Loan Files Browser
              _buildLoanFilesBrowserCard(),
              const SizedBox(height: 20),

              // STEP 2 & 3: Customer File Details + Select Bankers to Send
              isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: _buildCustomerLeadForm()),
                        const SizedBox(width: 20),
                        Expanded(flex: 5, child: _buildSuitableBankersSection()),
                      ],
                    )
                  : Column(
                      children: [
                        _buildCustomerLeadForm(),
                        const SizedBox(height: 20),
                        _buildSuitableBankersSection(),
                      ],
                    ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLoanFilesBrowserCard() {
    final loans = _filteredLoans;
    return GlassCard(
      padding: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: PolicyPalette.primaryBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.folder_open_outlined, color: PolicyPalette.primaryFg, size: 20),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Step 1: Select Customer Loan File from Pipeline',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppTheme.textPrimary),
                    ),
                    Text(
                      'Click any customer lead below to load their details and view all attached customer documents.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 260,
                child: TextField(
                  onChanged: (v) => setState(() => _loanSearch = v),
                  decoration: const InputDecoration(
                    hintText: 'Search lead ID, name, mobile...',
                    prefixIcon: Icon(Icons.search, size: 18),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (loans.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: PolicyPalette.subtleSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: PolicyPalette.cardBorder),
              ),
              child: const Text(
                'No loan applications match your search. You can also fill customer details manually below.',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
              ),
            )
          else
            SizedBox(
              height: 128,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: loans.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final loan = loans[index];
                  final id = (loan['id'] ?? loan['lead_id'] ?? '').toString();
                  final leadId = (loan['lead_id'] ?? loan['id'] ?? '').toString();
                  final name = (loan['full_name'] ?? loan['name'] ?? 'Applicant').toString();
                  final type = (loan['loan_type'] ?? 'Loan').toString();
                  final docs = _extractLoanDocuments(loan);
                  final isSelected = _selectedLoanId == id;

                  return InkWell(
                    onTap: () => _populateFromExistingLoan(loan),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 255,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isSelected ? PolicyPalette.primaryBg : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected ? AppTheme.royalGold : PolicyPalette.cardBorder,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppTheme.textPrimary),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: docs.isNotEmpty ? PolicyPalette.positiveBg : PolicyPalette.neutralBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: docs.isNotEmpty ? PolicyPalette.positiveBorder : PolicyPalette.neutralBorder),
                                ),
                                child: Text(
                                  '${docs.length} ${docs.length == 1 ? 'File' : 'Files'}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: docs.isNotEmpty ? PolicyPalette.positiveFg : AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$type • ${_formatCurrency(loan['loan_amount'])}',
                            style: const TextStyle(fontSize: 11.5, color: PolicyPalette.primaryFg, fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Lead: $leadId',
                            style: const TextStyle(fontSize: 10.5, color: AppTheme.textSecondary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const Spacer(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Mobile: ${loan['mobile_number'] ?? 'N/A'}',
                                style: const TextStyle(fontSize: 10.5, color: AppTheme.textSecondary),
                              ),
                              Text(
                                isSelected ? 'Selected' : 'Select →',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected ? PolicyPalette.positiveFg : AppTheme.royalGold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCustomerLeadForm() {
    return GlassCard(
      padding: 22,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Step 2: Customer Details & Attached Files',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: PolicyPalette.primaryFg),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _leadIdController,
                    decoration: const InputDecoration(labelText: 'Lead ID *', hintText: 'e.g. 2911261545123456'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Lead ID required' : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _selectedLoanType,
                    decoration: const InputDecoration(labelText: 'Loan Type'),
                    dropdownColor: AppTheme.obsidianMedium,
                    items: _loanTypes.map((t) => DropdownMenuItem(value: t, child: Text(t, style: const TextStyle(fontSize: 13)))).toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _selectedLoanType = v);
                        _fetchMatchingBankers();
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _customerNameController,
                    decoration: const InputDecoration(labelText: 'Customer Full Name *', hintText: 'e.g. Ramesh Sharma'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Customer name required' : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _customerMobileController,
                    decoration: const InputDecoration(labelText: 'Customer Mobile *', hintText: '10-digit mobile'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Mobile required' : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _loanAmountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Loan Amount (₹) *', hintText: 'e.g. 1500000'),
                    onChanged: (_) => _fetchMatchingBankers(),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Amount required' : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _cibilController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'CIBIL Score', hintText: 'e.g. 750'),
                    onChanged: (_) => _fetchMatchingBankers(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _selectedEmployment,
                    decoration: const InputDecoration(labelText: 'Employment Type'),
                    dropdownColor: AppTheme.obsidianMedium,
                    items: _employmentTypes.map((t) => DropdownMenuItem(value: t, child: Text(t, style: const TextStyle(fontSize: 12)))).toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedEmployment = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _cityController,
                    decoration: const InputDecoration(labelText: 'City / Location', hintText: 'e.g. Indore'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Visible Customer Documents & Direct Upload Box
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PolicyPalette.subtleSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: PolicyPalette.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.attach_file, size: 18, color: PolicyPalette.primaryFg),
                          SizedBox(width: 6),
                          Text(
                            'Customer Files to Send',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textPrimary),
                          ),
                        ],
                      ),
                      ElevatedButton.icon(
                        onPressed: _isUploadingFile ? null : _uploadCustomFile,
                        icon: _isUploadingFile
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.cloud_upload_outlined, size: 16),
                        label: Text(_isUploadingFile ? 'Uploading...' : 'Upload File'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_availableFiles.isEmpty)
                    const Text(
                      'No attached files yet. Select a customer lead above or click "Upload File" to attach a PDF/image for the banker.',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    )
                  else
                    ..._availableFiles.map((doc) {
                      final url = doc['url'] ?? '';
                      final label = doc['label'] ?? 'Document';
                      final isChosen = _selectedFileUrl == url;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: isChosen ? PolicyPalette.primaryBg : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: isChosen ? AppTheme.royalGold : PolicyPalette.cardBorder),
                        ),
                        child: Row(
                          children: [
                            Radio<String>(
                              value: url,
                              groupValue: _selectedFileUrl,
                              activeColor: AppTheme.royalGold,
                              onChanged: (v) {
                                setState(() {
                                  _selectedFileUrl = v;
                                  _docUrlController.text = v ?? '';
                                });
                              },
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: AppTheme.textPrimary)),
                                  Text(url.split('/').last, style: const TextStyle(fontSize: 10.5, color: AppTheme.textSecondary), overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _openOrPreviewDocument(url, title: label),
                              icon: const Icon(Icons.visibility_outlined, size: 14),
                              label: const Text('View', style: TextStyle(fontSize: 11)),
                              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                            ),
                          ],
                        ),
                      );
                    }),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _docUrlController,
                    decoration: const InputDecoration(
                      labelText: 'Selected File Link (Auto-filled or Paste R2 URL)',
                      hintText: '/api/v1/download/... or https://...',
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _policyNotesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes for Banker (Suitability / Special Remarks)',
                hintText: 'e.g. Salary credited in HDFC bank, CIBIL 760, ready for login',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuitableBankersSection() {
    final bankers = _filteredBankers;
    final matchedTotal = _matchingBankers.where((b) => b['is_policy_matched'] == true).length;

    return GlassCard(
      padding: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Step 3: Select Banker(s) & Send File',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: PolicyPalette.primaryFg),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: PolicyPalette.positiveBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PolicyPalette.positiveBorder),
                ),
                child: Text(
                  '$matchedTotal Policy Matched',
                  style: const TextStyle(color: PolicyPalette.positiveFg, fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Select one or more registered bankers below to forward the customer file directly to their app:',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 12),

          // Banker Search + Filter Row
          Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _bankerSearch = v),
                  decoration: const InputDecoration(
                    hintText: 'Search banker by name, bank, or mobile...',
                    prefixIcon: Icon(Icons.search, size: 18),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Matched Only', style: TextStyle(fontSize: 11.5)),
                selected: _onlyMatchedBankers,
                selectedColor: PolicyPalette.positiveBg,
                checkmarkColor: PolicyPalette.positiveFg,
                onSelected: (v) => setState(() => _onlyMatchedBankers = v),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (bankers.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: PolicyPalette.subtleSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: PolicyPalette.cardBorder),
              ),
              alignment: Alignment.center,
              child: Text(
                _matchingBankers.isEmpty
                    ? 'No active bankers registered in the system yet.'
                    : 'No bankers match the current filter. Turn off "Matched Only" to view all ${_matchingBankers.length} registered bankers.',
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
                textAlign: TextAlign.center,
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: bankers.length,
                itemBuilder: (context, index) {
                  final banker = bankers[index];
                  final bankerId = (banker['banker_id'] ?? '').toString();
                  final isSelected = _selectedBankers.containsKey(bankerId);
                  final isMatched = banker['is_policy_matched'] == true;
                  final policies = List<Map<String, dynamic>>.from(banker['matching_policies'] ?? []);

                  void toggleSelect() {
                    setState(() {
                      if (isSelected) {
                        _selectedBankers.remove(bankerId);
                      } else {
                        _selectedBankers[bankerId] = banker;
                      }
                    });
                  }

                  return Card(
                    elevation: 0,
                    color: isSelected
                        ? PolicyPalette.primaryBg
                        : (isMatched ? Colors.white : PolicyPalette.subtleSurface),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: isSelected
                            ? AppTheme.royalGold
                            : (isMatched ? PolicyPalette.positiveBorder : PolicyPalette.cardBorder),
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    margin: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: toggleSelect,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Checkbox(
                              value: isSelected,
                              activeColor: AppTheme.royalGold,
                              onChanged: (_) => toggleSelect(),
                            ),
                            const SizedBox(width: 6),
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
                                        (banker['banker_name'] ?? 'Banker').toString(),
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textPrimary),
                                      ),
                                      PartnerIdBadge(partnerId: extractPartnerId(banker)),
                                      if (isMatched)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: PolicyPalette.positiveBg,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: PolicyPalette.positiveBorder),
                                          ),
                                          child: const Text(
                                            'Policy Match',
                                            style: TextStyle(color: PolicyPalette.positiveFg, fontSize: 10, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${banker['bank_name'] ?? 'Bank'}  •  Mobile: ${banker['banker_mobile'] ?? 'N/A'}',
                                    style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
                                  ),
                                  if (policies.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: policies.map((p) {
                                        return Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: PolicyPalette.neutralBg,
                                            borderRadius: BorderRadius.circular(5),
                                            border: Border.all(color: PolicyPalette.neutralBorder),
                                          ),
                                          child: Text(
                                            '${p['loan_type'] ?? ''} • CIBIL ${p['min_cibil'] ?? 'N/A'}${p['roi'] != null && p['roi'].toString().isNotEmpty ? ' • ROI ${p['roi']}' : ''}',
                                            style: const TextStyle(fontSize: 10, color: PolicyPalette.neutralFg, fontWeight: FontWeight.w600),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _selectedBankers.isNotEmpty ? AppTheme.emeraldGreen : AppTheme.royalGold,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _isForwarding ? null : _forwardFileToBankers,
              icon: _isForwarding
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.send),
              label: Text(
                _isForwarding
                    ? 'Sending File to Banker(s)...'
                    : (_selectedBankers.isEmpty
                        ? 'Select Banker(s) Above to Send File'
                        : (_selectedBankers.length == 1
                            ? 'Send File to ${_selectedBankers.values.first['banker_name']} (${_selectedBankers.values.first['bank_name']})'
                            : 'Send File to ${_selectedBankers.length} Selected Bankers')),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab() {
    final items = _filteredHistory;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          TextField(
            onChanged: (v) => setState(() => _historySearch = v),
            decoration: const InputDecoration(
              hintText: 'Search shared files by Lead ID, customer, banker, bank, or status...',
              prefixIcon: Icon(Icons.search, color: AppTheme.royalGold),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.folder_shared_outlined, size: 64, color: AppTheme.royalGold.withOpacity(0.35)),
                        const SizedBox(height: 16),
                        const Text(
                          'No Customer Files Forwarded to Bankers Yet',
                          style: TextStyle(color: AppTheme.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Use the "Select & Send Customer Files" tab to forward customer leads to registered bankers.',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final leadId = (item['lead_id'] ?? '').toString();
                      final custName = (item['customer_name'] ?? 'Customer').toString();
                      final custMobile = (item['customer_mobile'] ?? '').toString();
                      final bankerName = (item['banker_name'] ?? 'Banker').toString();
                      final bankName = (item['bank_name'] ?? 'Bank').toString();
                      final loanType = (item['loan_type'] ?? 'Loan').toString();
                      final amount = item['loan_amount'];
                      final status = (item['status'] ?? 'New').toString();
                      final statusColor = _getStatusColor(status);
                      final remarks = (item['banker_remarks'] ?? '').toString().trim();
                      final docUrl = (item['document_url'] ?? '').toString().trim();
                      final sharedAt = formatDateTimeShort(item['created_at']);

                      return Card(
                        elevation: 0,
                        color: AppTheme.obsidianMedium,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: PolicyPalette.cardBorder),
                        ),
                        margin: const EdgeInsets.only(bottom: 14),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: PolicyPalette.primaryBg,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: PolicyPalette.primaryBorder),
                                        ),
                                        child: Text('Lead ID: $leadId', style: const TextStyle(color: PolicyPalette.primaryFg, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ),
                                      Text('Shared: $sharedAt', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11.5)),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: statusColor.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: statusColor.withOpacity(0.35)),
                                    ),
                                    child: Text(status, style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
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
                                            Text(custName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary)),
                                            PartnerIdBadge(partnerId: extractPartnerId(item, extraKeys: ['customer_partner_id'])),
                                          ],
                                        ),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 2,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            Text('Customer Mobile: $custMobile  •  Banker: $bankerName ($bankName)', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                                            PartnerIdBadge(partnerId: extractPartnerId(item, extraKeys: ['banker_partner_id']), fontSize: 9.5),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(_formatCurrency(amount), style: const TextStyle(color: PolicyPalette.positiveFg, fontWeight: FontWeight.bold, fontSize: 16)),
                                        Text(loanType, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(color: PolicyPalette.cardBorder, height: 22),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        const Icon(Icons.account_balance, color: PolicyPalette.primaryFg, size: 16),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Assigned Banker: $bankerName ($bankName)',
                                            style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (docUrl.isNotEmpty)
                                    OutlinedButton.icon(
                                      onPressed: () => _openOrPreviewDocument(docUrl, title: '$custName - Forwarded Document'),
                                      icon: const Icon(Icons.attachment, size: 16),
                                      label: const Text('View / Open Document'),
                                    ),
                                ],
                              ),
                              if (remarks.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: PolicyPalette.subtleSurface,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: PolicyPalette.cardBorder),
                                  ),
                                  child: Text(
                                    'Banker Feedback / Remarks: $remarks',
                                    style: const TextStyle(color: AppTheme.textPrimary, fontSize: 12),
                                  ),
                                ),
                              ],
                            ],
                          ),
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
