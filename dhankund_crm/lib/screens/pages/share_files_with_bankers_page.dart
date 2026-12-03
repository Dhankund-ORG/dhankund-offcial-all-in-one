import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/app_theme.dart';
import '../../api_service.dart';
import '../../widgets/glass_card.dart';

class ShareFilesWithBankersPage extends StatefulWidget {
  const ShareFilesWithBankersPage({super.key});

  @override
  State<ShareFilesWithBankersPage> createState() => _ShareFilesWithBankersPageState();
}

class _ShareFilesWithBankersPageState extends State<ShareFilesWithBankersPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _api = ApiService();

  bool _isLoading = true;
  bool _isForwarding = false;
  String? _error;

  List<Map<String, dynamic>> _sharedFiles = [];
  List<Map<String, dynamic>> _loans = [];
  List<Map<String, dynamic>> _matchingBankers = [];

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
  Map<String, dynamic>? _selectedBanker;

  final List<String> _loanTypes = [
    'Personal Loan',
    'Business Loan',
    'Home Loan',
    'Mortgage Loan',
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
    setState(() => _isLoading = true);
    try {
      final shared = await _api.fetchCrmBankerSharedFiles();
      final loans = await _api.fetchLoanApplications();
      setState(() {
        _sharedFiles = shared;
        _loans = loans;
        _isLoading = false;
      });
      _fetchMatchingBankers();
    } catch (e) {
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
      setState(() {
        _matchingBankers = res;
        if (_selectedBanker != null) {
          final stillValid = res.any((b) => b['banker_id'] == _selectedBanker!['banker_id']);
          if (!stillValid) _selectedBanker = null;
        }
      });
    } catch (e) {
      debugPrint('Matching bankers error: $e');
    }
  }

  String? _leadDocumentUrl(Map<String, dynamic> loan) {
    bool isLink(String value) =>
        value.startsWith('http://') || value.startsWith('https://') || value.contains('/api/v1/download/');
    final documents = loan['applicant_documents'];
    if (documents is Map) {
      for (final value in documents.values) {
        final candidate = value?.toString() ?? '';
        if (candidate.isEmpty || candidate == 'Uploading...') continue;
        if (isLink(candidate)) return candidate;
      }
    }
    final direct = (loan['document_url'] ?? '').toString().trim();
    return isLink(direct) ? direct : null;
  }

  void _populateFromExistingLoan(Map<String, dynamic> loan) {
    setState(() {
      _leadIdController.text = (loan['lead_id'] ?? loan['id'] ?? '').toString();
      _customerNameController.text = (loan['full_name'] ?? loan['name'] ?? '').toString();
      _customerMobileController.text = (loan['mobile_number'] ?? loan['mobile'] ?? '').toString();
      _customerEmailController.text = (loan['email'] ?? '').toString();
      final amt = loan['loan_amount'] ?? '';
      _loanAmountController.text = amt.toString().replaceAll(RegExp(r'[^0-9.]'), '');
      _cibilController.text = (loan['applicant_cibil'] ?? '').toString();
      _incomeController.text = (loan['salary'] ?? loan['turnover'] ?? '').toString();
      _cityController.text = (loan['current_address'] ?? '').toString();
      _docUrlController.text = _leadDocumentUrl(loan) ?? '';

      final lt = (loan['loan_type'] ?? '').toString();
      if (_loanTypes.any((t) => t.toLowerCase() == lt.toLowerCase())) {
        _selectedLoanType = _loanTypes.firstWhere((t) => t.toLowerCase() == lt.toLowerCase());
      }
    });
    _fetchMatchingBankers();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Populated details from Lead: ${_leadIdController.text}'),
        backgroundColor: AppTheme.emeraldGreen,
      ),
    );
  }

  Future<void> _forwardFileToBanker() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedBanker == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a suitable Banker to forward this file.'),
          backgroundColor: AppTheme.rubyRed,
        ),
      );
      return;
    }

    setState(() => _isForwarding = true);
    try {
      final payload = {
        'banker_id': _selectedBanker!['banker_id'],
        'banker_name': _selectedBanker!['banker_name'],
        'banker_email': _selectedBanker!['banker_email'],
        'banker_mobile': _selectedBanker!['banker_mobile'],
        'bank_name': _selectedBanker!['bank_name'],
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
        'document_url': _docUrlController.text.trim(),
        'policy_notes': _policyNotesController.text.trim(),
        'status': 'New',
      };

      await _api.shareFileWithBanker(payload);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lead file ${payload['lead_id']} forwarded to ${_selectedBanker!['banker_name']} (${_selectedBanker!['bank_name']}) successfully!'),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );

      // Reset Form & Switch to History
      _formKey.currentState?.reset();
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
      _selectedBanker = null;

      await _loadData();
      if (!mounted) return;
      _tabController.animateTo(1);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to forward file: $e'), backgroundColor: AppTheme.rubyRed),
      );
    } finally {
      if (mounted) setState(() => _isForwarding = false);
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'new':
        return const Color(0xFFF59E0B);
      case 'in review':
      case 'in progress':
        return Colors.blue;
      case 'sanctioned':
      case 'approved':
        return AppTheme.emeraldGreen;
      case 'disbursed':
        return const Color(0xFF16A085);
      case 'rejected':
        return AppTheme.rubyRed;
      default:
        return AppTheme.textSecondary;
    }
  }

  String _formatCurrency(dynamic amount) {
    if (amount == null) return '₹0/-';
    final num val = (amount is num) ? amount : (num.tryParse(amount.toString()) ?? 0);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('SHARE FILES WITH BANKERS'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.royalGold,
          labelColor: AppTheme.royalGold,
          unselectedLabelColor: AppTheme.textSecondary,
          tabs: [
            const Tab(icon: Icon(Icons.forward_to_inbox), text: 'Forward Customer Lead File'),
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
          final isWide = constraints.maxWidth > 950;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Lead auto-picker header
              GlassCard(
                padding: 16,
                child: Row(
                  children: [
                    const Icon(Icons.auto_awesome, color: AppTheme.royalGold, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Quick Select from Existing Loan Applications', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.royalGold, fontSize: 14)),
                          Text('Choose an active application to auto-populate all customer fields', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    DropdownButton<String>(
                      hint: const Text('Select Lead Application', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                      dropdownColor: AppTheme.obsidianMedium,
                      underline: const SizedBox.shrink(),
                      items: _loans.take(30).map((l) {
                        final id = (l['lead_id'] ?? l['id'] ?? '').toString();
                        final name = (l['full_name'] ?? l['name'] ?? 'Applicant').toString();
                        final type = (l['loan_type'] ?? 'Loan').toString();
                        return DropdownMenuItem<String>(
                          value: id,
                          child: Text('$id - $name ($type)', style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          final match = _loans.firstWhere((l) => (l['lead_id'] ?? l['id']).toString() == val);
                          _populateFromExistingLoan(match);
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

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

  Widget _buildCustomerLeadForm() {
    return GlassCard(
      padding: 24,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Customer Lead & Financial Details',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.royalGold),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _leadIdController,
                    decoration: const InputDecoration(labelText: 'Lead ID', hintText: 'e.g. 2911261545123456'),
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
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _customerNameController,
                    decoration: const InputDecoration(labelText: 'Customer Full Name', hintText: 'e.g. Ramesh Sharma'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Customer name required' : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _customerMobileController,
                    decoration: const InputDecoration(labelText: 'Customer Mobile', hintText: '10-digit mobile'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Mobile required' : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _loanAmountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Loan Amount (₹)', hintText: 'e.g. 1500000'),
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
            const SizedBox(height: 14),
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
            const SizedBox(height: 14),
            TextFormField(
              controller: _docUrlController,
              decoration: const InputDecoration(labelText: 'Document URL (R2 / Cloudflare Link)', hintText: 'https://...'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _policyNotesController,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Notes for Banker (Suitability / Special Remarks)', hintText: 'e.g. Salary credited in HDFC bank, CIBIL 760, no delays'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuitableBankersSection() {
    return GlassCard(
      padding: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Policy-Matched Bankers',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.royalGold),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.royalGold.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_matchingBankers.where((b) => b['is_policy_matched'] == true).length} Matched',
                  style: const TextStyle(color: AppTheme.royalGold, fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Select the banker whose bank policy best matches this lead file:',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 16),

          if (_matchingBankers.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              alignment: Alignment.center,
              child: const Text('No active bankers registered in the system.', style: TextStyle(color: AppTheme.textSecondary)),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _matchingBankers.length,
              itemBuilder: (context, index) {
                final banker = _matchingBankers[index];
                final isSelected = _selectedBanker?['banker_id'] == banker['banker_id'];
                final isMatched = banker['is_policy_matched'] == true;
                final policies = List<Map<String, dynamic>>.from(banker['matching_policies'] ?? []);

                return Card(
                  color: isSelected
                      ? AppTheme.royalGold.withOpacity(0.2)
                      : (isMatched ? AppTheme.obsidianMedium : AppTheme.obsidianLight.withOpacity(0.5)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isSelected
                          ? AppTheme.royalGold
                          : (isMatched ? AppTheme.emeraldGreen.withOpacity(0.4) : Colors.white12),
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() => _selectedBanker = banker);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Radio<String>(
                            value: banker['banker_id'].toString(),
                            groupValue: _selectedBanker?['banker_id']?.toString(),
                            activeColor: AppTheme.royalGold,
                            onChanged: (_) {
                              setState(() => _selectedBanker = banker);
                            },
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      banker['banker_name'] ?? 'Banker',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textPrimary),
                                    ),
                                    const SizedBox(width: 8),
                                    if (isMatched)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.emeraldGreen.withOpacity(0.2),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Text('Policy Match', style: TextStyle(color: AppTheme.emeraldGreen, fontSize: 10, fontWeight: FontWeight.bold)),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${banker['bank_name'] ?? 'Bank'} • Mobile: ${banker['banker_mobile'] ?? 'N/A'}',
                                  style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                                ),
                                if (policies.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    children: policies.map((p) {
                                      return Chip(
                                        backgroundColor: AppTheme.obsidianDark,
                                        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        label: Text(
                                          '${p['loan_type'] ?? ''} | Min CIBIL: ${p['min_cibil'] ?? 'N/A'}',
                                          style: const TextStyle(fontSize: 10, color: AppTheme.royalGold),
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

          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.royalGold,
                foregroundColor: AppTheme.obsidianDark,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _isForwarding ? null : _forwardFileToBanker,
              icon: _isForwarding
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
                  : const Icon(Icons.send),
              label: Text(
                _isForwarding
                    ? 'Forwarding File...'
                    : (_selectedBanker != null
                        ? 'Forward File to ${_selectedBanker!['banker_name']} (${_selectedBanker!['bank_name']})'
                        : 'Select Banker to Forward'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab() {
    if (_sharedFiles.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.folder_shared_outlined, size: 64, color: AppTheme.royalGold.withOpacity(0.3)),
            const SizedBox(height: 16),
            const Text('No Customer Files Forwarded to Bankers Yet', style: TextStyle(color: AppTheme.royalGold, fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('Use the Forward form to send suitable customer files to registered bankers.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: _sharedFiles.length,
      itemBuilder: (context, index) {
        final item = _sharedFiles[index];
        final leadId = item['lead_id'] ?? '';
        final custName = item['customer_name'] ?? 'Customer';
        final custMobile = item['customer_mobile'] ?? '';
        final bankerName = item['banker_name'] ?? 'Banker';
        final bankName = item['bank_name'] ?? 'Bank';
        final loanType = item['loan_type'] ?? 'Loan';
        final amount = item['loan_amount'];
        final status = (item['status'] ?? 'New').toString();
        final statusColor = _getStatusColor(status);
        final remarks = item['banker_remarks'] ?? '';
        final docUrl = item['document_url'] ?? '';

        return Card(
          color: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AppTheme.royalGold.withOpacity(0.15)),
          ),
          margin: const EdgeInsets.only(bottom: 16),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.royalGold.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('Lead ID: $leadId', style: const TextStyle(color: AppTheme.royalGold, fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: statusColor.withOpacity(0.4)),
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
                          Text(custName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary)),
                          Text('Customer Mobile: $custMobile', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(_formatCurrency(amount), style: const TextStyle(color: AppTheme.emeraldGreen, fontWeight: FontWeight.bold, fontSize: 16)),
                          Text(loanType, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(color: Colors.white10, height: 20),
                Row(
                  children: [
                    const Icon(Icons.account_balance, color: AppTheme.royalGold, size: 16),
                    const SizedBox(width: 8),
                    Text('Assigned Banker: $bankerName ($bankName)', style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w500)),
                  ],
                ),
                if (remarks.toString().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.obsidianDark,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('Banker Feedback / Remarks: $remarks', style: const TextStyle(color: AppTheme.royalGold, fontSize: 12)),
                  ),
                ],
                if (docUrl.toString().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () => _viewDocument(docUrl.toString()),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.attachment, color: AppTheme.emeraldGreen, size: 16),
                        SizedBox(width: 6),
                        Text('View Forwarded Customer Documents', style: TextStyle(color: AppTheme.emeraldGreen, fontSize: 12, decoration: TextDecoration.underline)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _viewDocument(String docUrl) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.obsidianMedium,
        title: const Text('Forwarded Document', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold, fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Document URL:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
            const SizedBox(height: 6),
            SelectableText(
              docUrl,
              style: const TextStyle(color: AppTheme.royalGold, fontSize: 13, decoration: TextDecoration.underline),
            ),
            const SizedBox(height: 16),
            if (docUrl.toLowerCase().endsWith('.png') ||
                docUrl.toLowerCase().endsWith('.jpg') ||
                docUrl.toLowerCase().endsWith('.jpeg') ||
                docUrl.toLowerCase().endsWith('.webp'))
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 250),
                  child: Image.network(
                    docUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Text('Could not render image preview.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy URL'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: docUrl));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Document link copied!')));
            },
          ),
          TextButton(
            child: const Text('Close'),
            onPressed: () => Navigator.pop(ctx),
          ),
        ],
      ),
    );
  }
}
