import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../api_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/indian_currency.dart';
import '../../utils/loan_form_helpers.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/partner_id_badge.dart';
import '../../widgets/secure_delete_dialog.dart';
import 'loan_financial_fetch_page.dart';
import 'loan_lead_form_page.dart';

class LoansPage extends StatefulWidget {
  const LoansPage({super.key});

  @override
  State<LoansPage> createState() => _LoansPageState();
}

class _LoansPageState extends State<LoansPage> {
  final ApiService _apiService = ApiService();
  bool _isLoading = false;
  List<Map<String, dynamic>> _applications = [];
  String _selectedFilter = 'All'; // 'All', 'Pending', 'Approved', 'Rejected'

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedSegment = 'All';
  String _selectedAmountRange = 'All';
  DateTimeRange? _selectedDateRange;
  bool _mobileFiltersExpanded = false;

  @override
  void initState() {
    super.initState();
    _loadApplications();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadApplications() async {
    setState(() => _isLoading = true);
    try {
      final list = await _apiService.fetchLoanApplications();
      setState(() {
        _applications = list;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint("Error fetching loan applications: $e");
      setState(() => _isLoading = false);
    }
  }

  String _resolveLeadId(Map<String, dynamic> app) {
    final lid = (app['lead_id'] ?? app['leadId'] ?? '').toString().trim();
    if (lid.isNotEmpty && lid != 'null') return lid;
    return (app['id'] ?? '').toString();
  }

  String _resolveReferrerName(Map<String, dynamic> app) {
    final name = (app['referrer_name'] ?? app['referrerName'] ?? '').toString().trim();
    if (name.isNotEmpty && name != 'null') return name;
    final rid = (app['referrer_id'] ?? '').toString().trim().toLowerCase();
    if (rid == 'website') return 'Website Lead (Contact Us)';
    if (rid == 'whatsapp') return 'WhatsApp Lead';
    if (rid == 'admin') return 'Admin Referral';
    if (rid.isNotEmpty) return rid;
    return 'Direct Application';
  }

  double _parseAmount(dynamic amountStr) {
    if (amountStr == null) return 0.0;
    final clean = amountStr.toString().replaceAll(RegExp(r'[^0-9.]'), '');
    return double.tryParse(clean) ?? 0.0;
  }

  List<Map<String, dynamic>> get _filteredApplications {
    return _applications.where((app) {
      // 1. Status Filter
      if (_selectedFilter != 'All') {
        final normStatus = _normalizeStatus(app['status']?.toString());
        if (_selectedFilter == 'All Active') {
          final lower = normStatus.toLowerCase();
          if (lower == 'rejected' ||
              lower == 'disbursed' ||
              lower == 'customer not interested') {
            return false;
          }
        } else {
          if (normStatus.toLowerCase() != _selectedFilter.toLowerCase()) return false;
        }
      }

      // 2. Search Query Filter
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final name = (app['full_name'] ?? '').toString().toLowerCase();
        final phone = (app['mobile_number'] ?? '').toString().toLowerCase();
        final email = (app['email'] ?? '').toString().toLowerCase();
        final id = (app['id'] ?? '').toString().toLowerCase();
        final leadId = _resolveLeadId(app).toLowerCase();
        final referrerName = _resolveReferrerName(app).toLowerCase();
        if (!name.contains(query) &&
            !phone.contains(query) &&
            !email.contains(query) &&
            !id.contains(query) &&
            !leadId.contains(query) &&
            !referrerName.contains(query)) {
          return false;
        }
      }

      // 3. Segment Filter
      if (_selectedSegment != 'All') {
        final type = (app['loan_type'] ?? '').toString().toLowerCase();
        if (type != _selectedSegment.toLowerCase()) return false;
      }

      // 4. Amount Filter
      if (_selectedAmountRange != 'All') {
        final amount = _parseAmount(app['loan_amount']);
        if (_selectedAmountRange == '< 5L' && amount >= 500000) return false;
        if (_selectedAmountRange == '5L - 15L' && (amount < 500000 || amount > 1500000)) return false;
        if (_selectedAmountRange == '15L - 50L' && (amount < 1500000 || amount > 5000000)) return false;
        if (_selectedAmountRange == '> 50L' && amount <= 5000000) return false;
      }

      // 5. Date Filter
      if (_selectedDateRange != null) {
        final timestamp = app['submitted_at'];
        if (timestamp == null) return false;
        final date = DateTime.tryParse(timestamp.toString());
        if (date == null) return false;
        
        final start = DateTime(_selectedDateRange!.start.year, _selectedDateRange!.start.month, _selectedDateRange!.start.day);
        final end = DateTime(_selectedDateRange!.end.year, _selectedDateRange!.end.month, _selectedDateRange!.end.day, 23, 59, 59);
        if (date.isBefore(start) || date.isAfter(end)) return false;
      }

      return true;
    }).toList();
  }

  static const List<String> _quickRejectionReasons = [
    'Low CIBIL Score',
    'High FOIR / Insufficient Income',
    'Incomplete / Invalid Documents',
    'Negative Property / Legal Issue',
    'Multiple EMI Bounces',
    'Pincode / Geo-Limit Not Approved',
    'Customer Profile / Policy Mismatch',
  ];

  Future<String?> _showRejectionReasonDialog({
    required String applicantName,
    String initialReason = '',
  }) async {
    final reasonCtrl = TextEditingController(text: initialReason);
    String? errorText;

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.cancel_outlined, color: AppTheme.rubyRed),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Rejection Reason — $applicantName',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(ctx, 480),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Select or type the reason why this loan lead is being marked Rejected:',
                    style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _quickRejectionReasons.map((chip) {
                      return ActionChip(
                        label: Text(chip, style: const TextStyle(fontSize: 11.5)),
                        onPressed: () {
                          final cur = reasonCtrl.text.trim();
                          setDialogState(() {
                            reasonCtrl.text = cur.isEmpty ? chip : '$cur; $chip';
                            errorText = null;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 3,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Rejection Reason *',
                      hintText: 'Enter detailed rejection reason...',
                      errorText: errorText,
                      alignLabelWithHint: true,
                      filled: true,
                      fillColor: AppTheme.obsidianLight,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onChanged: (_) {
                      if (errorText != null) setDialogState(() => errorText = null);
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: () {
                final trimmed = reasonCtrl.text.trim();
                if (trimmed.isEmpty) {
                  setDialogState(() => errorText = 'Please mention the rejection reason.');
                  return;
                }
                Navigator.of(ctx).pop(trimmed);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.rubyRed,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.check, size: 16),
              label: const Text('Confirm Reject'),
            ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
    return result;
  }

  Future<void> _updateStatus(
    String docId,
    String newStatus, {
    String applicantName = 'Loan Lead',
    String currentReason = '',
  }) async {
    String? rejectionReason;
    if (newStatus.toLowerCase() == 'rejected') {
      final picked = await _showRejectionReasonDialog(
        applicantName: applicantName,
        initialReason: currentReason,
      );
      if (picked == null) return;
      rejectionReason = picked;
    }

    setState(() => _isLoading = true);
    try {
      await _apiService.updateLoanStatus(
        docId,
        newStatus,
        rejectionReason: rejectionReason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            rejectionReason != null && rejectionReason.isNotEmpty
                ? 'Loan marked Rejected ($rejectionReason)'
                : 'Loan application status updated to $newStatus!',
          ),
          backgroundColor: (newStatus == 'Approved' || newStatus == 'Disbursed')
              ? AppTheme.emeraldGreen
              : ((newStatus == 'Rejected' || newStatus == 'Customer Not interested')
                  ? AppTheme.rubyRed
                  : Colors.amber),
        ),
      );
      _loadApplications();
    } catch (e) {
      debugPrint("Error updating loan application: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteLoan(Map<String, dynamic> app) async {
    final id = (app['id'] ?? '').toString();
    if (id.isEmpty) return;
    final name = (app['full_name'] ?? 'Loan Lead').toString();
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SecureDeleteDialog(
        title: 'Delete Loan Pipeline Lead',
        content: 'Are you sure you want to permanently delete the loan lead for "$name"? This action cannot be undone.',
        onDeleteConfirmed: () async {
          await _apiService.deleteLoanApplication(id);
        },
      ),
    );
    if (deleted == true && mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Loan pipeline lead deleted securely.'),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );
      _loadApplications();
    }
  }

  bool _isDocumentLink(String value) {
    return value.startsWith('http://') ||
        value.startsWith('https://') ||
        value.contains('/api/v1/download/');
  }

  String? _firstDocumentUrl(dynamic documents) {
    if (documents is! Map) return null;
    for (final value in documents.values) {
      final candidate = value?.toString() ?? '';
      if (candidate.isEmpty || candidate == 'Uploading...') continue;
      if (_isDocumentLink(candidate)) return candidate;
    }
    return null;
  }

  Future<void> _openLeadFormPage({Map<String, dynamic>? existingLead}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => LoanLeadFormPage(existingLead: existingLead),
      ),
    );
    if (saved == true && mounted) {
      await _loadApplications();
    }
  }

  Future<void> _openFinancialFetchPage(Map<String, dynamic> lead) async {
    final id = (lead['id'] ?? '').toString();
    if (id.isEmpty) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => LoanFinancialFetchPage(
          loanId: id,
          leadSnapshot: lead,
        ),
      ),
    );
    if (saved == true && mounted) {
      await _loadApplications();
    }
  }

  void _showSendFileDialog(Map<String, dynamic> lead) {
    final emailController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isSending = false;
    String currentStep = "";
    double progress = 0.0;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: AppTheme.obsidianMedium,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.black.withOpacity(0.08)),
              ),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Forward File to Banker',
                    style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              content: SizedBox(
                width: ResponsiveUtils.dialogWidth(context, 450),
                child: isSending
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 24),
                          CircularProgressIndicator(
                            value: progress == 1.0 ? null : progress,
                            color: AppTheme.royalGold,
                          ),
                          const SizedBox(height: 24),
                          Text(
                            currentStep,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          LinearProgressIndicator(
                            value: progress,
                            backgroundColor: Colors.white10,
                            color: AppTheme.royalGold,
                          ),
                          const SizedBox(height: 24),
                        ],
                      )
                    : Form(
                        key: formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Forwarding file for: ${lead['full_name'] ?? 'Applicant'}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.royalGold),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: emailController,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: "Banker's registered email *",
                                hintText: "banker account email",
                                prefixIcon: Icon(Icons.email, size: 20),
                              ),
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) return 'Email is required';
                                if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(val.trim())) {
                                  return 'Enter a valid email address';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 20),
                            const Text(
                              'FILES & DETAILS INCLUDED:',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.textSecondary),
                            ),
                            const SizedBox(height: 8),
                            _buildIncludeRow(Icons.check_circle_outline, 'Applicant Loan Details'),
                            _buildIncludeRow(Icons.check_circle_outline, 'Co-Applicants Details (if applicable)'),
                            _buildIncludeRow(Icons.description_outlined, 'Identity & PAN Cards'),
                            _buildIncludeRow(Icons.folder_shared_outlined, 'Uploaded Assets & Income Proofs'),
                          ],
                        ),
                      ),
              ),
              actions: isSending
                  ? []
                  : [
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                      ElevatedButton.icon(
                        onPressed: () async {
                          if (!formKey.currentState!.validate()) return;
                          final email = emailController.text.trim();
                          
                          setDialogState(() {
                            isSending = true;
                            currentStep = "Gathering lead information...";
                            progress = 0.1;
                          });

                          setDialogState(() {
                            currentStep = "Looking up the banker account...";
                            progress = 0.4;
                          });

                          try {
                            final bankers = await _apiService.fetchBankersMatchingPolicy(
                              loanType: lead['loan_type']?.toString(),
                              loanAmount: num.tryParse(
                                '${lead['loan_amount'] ?? ''}'.replaceAll(',', ''),
                              ),
                              cibil: (lead['applicant_cibil'] as num?)?.toInt(),
                            );
                            final matches = bankers.where((b) {
                              return (b['banker_email'] ?? '')
                                      .toString()
                                      .trim()
                                      .toLowerCase() ==
                                  email.toLowerCase();
                            }).toList();
                            if (matches.isEmpty) {
                              throw ApiException(
                                'No registered banker uses $email. Pick an existing banker on the "Share Files with Bankers" page.',
                              );
                            }
                            final banker = matches.first;

                            setDialogState(() {
                              currentStep =
                                  "Forwarding the lead file to ${banker['banker_name']}...";
                              progress = 0.8;
                            });

                            await _apiService.shareFileWithBanker({
                              'banker_id': banker['banker_id'],
                              'banker_name': banker['banker_name'],
                              'banker_email': banker['banker_email'],
                              'banker_mobile': banker['banker_mobile'],
                              'bank_name': banker['bank_name'],
                              'lead_id': lead['id'],
                              'customer_name': lead['full_name'] ?? '',
                              'customer_mobile': lead['mobile_number'] ?? '',
                              'customer_email': lead['email'] ?? '',
                              'loan_type': lead['loan_type'] ?? 'Personal Loan',
                              'loan_amount': num.tryParse(
                                    '${lead['loan_amount'] ?? ''}'.replaceAll(',', ''),
                                  ) ??
                                  0,
                              'cibil_score': (lead['applicant_cibil'] as num?)?.toInt(),
                              'document_url': _firstDocumentUrl(lead['applicant_documents']) ??
                                  (_isDocumentLink((lead['document_url'] ?? '').toString())
                                      ? lead['document_url']
                                      : null),
                              'status': 'New',
                            });

                            if (!context.mounted) return;
                            Navigator.of(context).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'File forwarded to ${banker['banker_name']} (${banker['bank_name']}).',
                                ),
                                backgroundColor: AppTheme.emeraldGreen,
                              ),
                            );
                          } catch (e) {
                            if (!context.mounted) return;
                            setDialogState(() {
                              isSending = false;
                              currentStep = '';
                              progress = 0;
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Could not forward the file: $e'),
                                backgroundColor: AppTheme.rubyRed,
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.send_rounded),
                        label: const Text('Forward'),
                      ),
                    ],
            );
          },
        );
      },
    );
  }

  Widget _buildIncludeRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppTheme.royalGold),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(fontSize: 13, color: AppTheme.textPrimary),
          ),
        ],
      ),
    );
  }

  String _normalizeStatus(String? status) => normalizeLoanLeadStatus(status);

  Color _getStatusColor(String? status) {
    switch (_normalizeStatus(status).toLowerCase()) {
      case 'pending details':
        return Colors.orange;
      case 'login done':
        return Colors.blue;
      case 'sanctioned':
        return Colors.indigo;
      case 'partially disbursed':
        return Colors.teal;
      case 'disbursed but query pending':
        return Colors.deepOrange;
      case 'disbursed':
        return AppTheme.emeraldGreen;
      case 'customer not interested':
        return Colors.blueGrey;
      case 'rejected':
        return AppTheme.rubyRed;
      default:
        return Colors.amber;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveUtils.isMobile(context);
    final showFilters = !isMobile || _mobileFiltersExpanded;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: isMobile
          ? null
          : AppBar(
              backgroundColor: Colors.transparent,
              title: const Text('Customer Loan Pipelines'),
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: _loadApplications,
                ),
                const SizedBox(width: 16),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openLeadFormPage(),
        backgroundColor: AppTheme.royalGold,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(
          isMobile ? 'New Lead' : 'Add New Lead',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          // Filter Tabs & Summary Row
          Padding(
            padding: EdgeInsets.fromLTRB(
              isMobile ? 12.0 : 16.0,
              isMobile ? 10.0 : 16.0,
              isMobile ? 12.0 : 16.0,
              isMobile ? 6.0 : 16.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      'All',
                      'All Active',
                      ...kLoanLeadStatuses,
                    ].map((filter) {
                      final isSelected = _selectedFilter == filter;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: ChoiceChip(
                          label: Text(filter),
                          selected: isSelected,
                          selectedColor: AppTheme.royalGold,
                          labelStyle: TextStyle(
                            color: isSelected ? AppTheme.obsidianDark : AppTheme.textPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (selected) {
                            if (selected) {
                              setState(() {
                                _selectedFilter = filter;
                              });
                            }
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (isMobile)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => setState(() => _mobileFiltersExpanded = !_mobileFiltersExpanded),
                            icon: Icon(
                              _mobileFiltersExpanded ? Icons.filter_list_off : Icons.filter_list,
                              size: 16,
                            ),
                            label: Text(
                              _mobileFiltersExpanded ? 'Hide Filters' : 'Filters',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Refresh',
                            constraints: const BoxConstraints(),
                            padding: const EdgeInsets.all(6),
                            icon: const Icon(Icons.refresh, size: 18, color: AppTheme.royalGold),
                            onPressed: _loadApplications,
                          ),
                        ],
                      )
                    else
                      const SizedBox(),
                    Flexible(
                      child: Text(
                        'Showing ${_filteredApplications.length} applications',
                        style: const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w500, fontSize: 12.5),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Search & Filter Panel
          if (showFilters)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: isMobile ? 12.0 : 16.0, vertical: 6.0),
            child: Container(
              padding: EdgeInsets.all(isMobile ? 12.0 : 16.0),
              decoration: AppTheme.glassDecoration(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Search box
                      SizedBox(
                        width: ResponsiveUtils.fieldWidth(context, 280),
                        child: TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            hintText: 'Search by Lead ID, name, referrer, phone...',
                            prefixIcon: const Icon(Icons.search, size: 20, color: AppTheme.textSecondary),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            fillColor: AppTheme.obsidianLight,
                            filled: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onChanged: (val) {
                            setState(() {
                              _searchQuery = val;
                            });
                          },
                        ),
                      ),
                      // Segment Filter Dropdown
                      SizedBox(
                        width: ResponsiveUtils.fieldWidth(context, 220),
                        child: DropdownButtonFormField<String>(
  isExpanded: true,
                          value: _selectedSegment,
                          dropdownColor: AppTheme.obsidianMedium,
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.filter_alt_outlined, size: 20, color: AppTheme.textSecondary),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            fillColor: AppTheme.obsidianLight,
                            filled: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'All', child: Text('All Segments')),
                            DropdownMenuItem(value: 'Personal Loan', child: Text('Personal Loan')),
                            DropdownMenuItem(value: 'Business Loan', child: Text('Business Loan')),
                            DropdownMenuItem(value: 'Home Loan', child: Text('Home Loan')),
                            DropdownMenuItem(value: 'Mortgage Loan', child: Text('Mortgage Loan')),
                            DropdownMenuItem(value: 'Car Loan', child: Text('Car Loan')),
                            DropdownMenuItem(value: 'Commercial Vehicle Loan', child: Text('Commercial Vehicle Loan')),
                            DropdownMenuItem(value: 'Credit Card', child: Text('Credit Card')),
                            DropdownMenuItem(value: 'CC/OD Limit', child: Text('CC/OD Limit')),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _selectedSegment = val;
                              });
                            }
                          },
                        ),
                      ),
                      // Amount Filter Dropdown
                      SizedBox(
                        width: ResponsiveUtils.fieldWidth(context, 200),
                        child: DropdownButtonFormField<String>(
  isExpanded: true,
                          value: _selectedAmountRange,
                          dropdownColor: AppTheme.obsidianMedium,
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.currency_rupee_outlined, size: 20, color: AppTheme.textSecondary),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            fillColor: AppTheme.obsidianLight,
                            filled: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'All', child: Text('All Amounts')),
                            DropdownMenuItem(value: '< 5L', child: Text('Under ₹5 Lakh')),
                            DropdownMenuItem(value: '5L - 15L', child: Text('₹5L - ₹15 Lakh')),
                            DropdownMenuItem(value: '15L - 50L', child: Text('₹15L - ₹50 Lakh')),
                            DropdownMenuItem(value: '> 50L', child: Text('Above ₹50 Lakh')),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _selectedAmountRange = val;
                              });
                            }
                          },
                        ),
                      ),
                      // Date range picker button
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                            initialDateRange: _selectedDateRange,
                            builder: (context, child) {
                              return Theme(
                                data: ThemeData.light().copyWith(
                                  colorScheme: const ColorScheme.light(
                                    primary: AppTheme.royalGold,
                                    onPrimary: Colors.white,
                                    surface: Colors.white,
                                    onSurface: AppTheme.textPrimary,
                                  ),
                                ),
                                child: child!,
                              );
                            },
                          );
                          if (picked != null) {
                            setState(() {
                              _selectedDateRange = picked;
                            });
                          }
                        },
                        icon: const Icon(Icons.date_range, size: 16),
                        label: Text(
                          _selectedDateRange == null
                              ? 'Filter by Date'
                              : '${_selectedDateRange!.start.day}/${_selectedDateRange!.start.month}/${_selectedDateRange!.start.year} - ${_selectedDateRange!.end.day}/${_selectedDateRange!.end.month}/${_selectedDateRange!.end.year}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          side: BorderSide(color: AppTheme.royalGold.withOpacity(0.5)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      if (_selectedDateRange != null)
                        IconButton(
                          icon: const Icon(Icons.clear, color: AppTheme.rubyRed),
                          onPressed: () {
                            setState(() {
                              _selectedDateRange = null;
                            });
                          },
                          tooltip: 'Clear Date Filter',
                        ),
                      if (_searchQuery.isNotEmpty ||
                          _selectedSegment != 'All' ||
                          _selectedAmountRange != 'All' ||
                          _selectedDateRange != null)
                        TextButton.icon(
                          onPressed: () {
                            setState(() {
                              _searchController.clear();
                              _searchQuery = '';
                              _selectedSegment = 'All';
                              _selectedAmountRange = 'All';
                              _selectedDateRange = null;
                            });
                          },
                          icon: const Icon(Icons.refresh, size: 16, color: AppTheme.rubyRed),
                          label: const Text(
                            'Reset Filters',
                            style: TextStyle(color: AppTheme.rubyRed, fontWeight: FontWeight.bold),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Main pipeline list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
                : _filteredApplications.isEmpty
                    ? const Center(
                        child: Text(
                          'No loan applications match this filter.',
                          style: TextStyle(color: AppTheme.textSecondary),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: _filteredApplications.length,
                        itemBuilder: (context, index) {
                          final app = _filteredApplications[index];
                          final status = app['status']?.toString() ?? 'Pending';
                          final statusColor = _getStatusColor(status);
                          final isPersonal = app['loan_type']?.toString().toLowerCase().contains('personal') ?? false;
                          final isBusiness = app['loan_type']?.toString().toLowerCase().contains('business') ?? false;
                          final leadId = _resolveLeadId(app);
                          final referrerName = _resolveReferrerName(app);

                          final actionsRow = Wrap(
                            spacing: 4,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.fact_check_outlined, color: AppTheme.emeraldGreen, size: 20),
                                onPressed: () => _openFinancialFetchPage(app),
                                tooltip: 'Fetch CIBIL, Bank Statement & ITR',
                              ),
                              IconButton(
                                icon: const Icon(Icons.mail_outline, color: AppTheme.royalGold, size: 20),
                                onPressed: () => _showSendFileDialog(app),
                                tooltip: 'Forward file to banker',
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit, color: AppTheme.textSecondary, size: 20),
                                onPressed: () => _openLeadFormPage(existingLead: app),
                                tooltip: 'Edit Lead Details (Full Page)',
                              ),
                              if (ApiClient.isPrimaryAdmin)
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: AppTheme.rubyRed, size: 20),
                                  onPressed: () => _deleteLoan(app),
                                  tooltip: 'Delete Lead',
                                ),
                              DropdownButton<String>(
                                value: _normalizeStatus(status),
                                dropdownColor: AppTheme.obsidianMedium,
                                style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: isMobile ? 12.5 : 14),
                                underline: Container(
                                  height: 1,
                                  color: statusColor.withOpacity(0.5),
                                ),
                                items: kLoanLeadStatuses
                                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                                    .toList(),
                                onChanged: (newVal) {
                                  if (newVal != null && newVal != _normalizeStatus(status)) {
                                    _updateStatus(
                                      app['id'],
                                      newVal,
                                      applicantName: (app['full_name'] ?? 'Loan Lead').toString(),
                                      currentReason: (app['rejection_reason'] ?? '').toString(),
                                    );
                                  }
                                },
                              ),
                            ],
                          );

                          final applicantDetails = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('APPLICANT NAME', style: TextStyle(fontSize: 10, color: AppTheme.textSecondary, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(app['full_name'] ?? 'N/A', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                  PartnerIdBadge(partnerId: (app['applicant_partner_id'] ?? '').toString()),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Icon(Icons.person_pin_outlined, size: 15, color: AppTheme.royalGold),
                                  Text(
                                    'Referrer: $referrerName',
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppTheme.royalGold),
                                  ),
                                  PartnerIdBadge(partnerId: (app['referrer_partner_id'] ?? '').toString()),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text('Phone: ${app['mobile_number'] ?? 'N/A'}'),
                              const SizedBox(height: 8),
                              Text('Login Bank/Company: ${app['login_company_name'] ?? 'N/A'}', style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.royalGold)),
                              Text('Bank Executive: ${app['bank_executive_name'] ?? 'N/A'}', style: const TextStyle(fontWeight: FontWeight.w500)),
                              if (app['is_multi_company_login'] == true &&
                                  app['additional_company_logins'] is List &&
                                  (app['additional_company_logins'] as List).isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: AppTheme.royalGold.withOpacity(0.07),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: AppTheme.royalGold.withOpacity(0.28)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.account_tree_outlined, size: 14, color: AppTheme.royalGold),
                                          const SizedBox(width: 5),
                                          Text(
                                            'Multi-Company Login (+${(app['additional_company_logins'] as List).length} more)',
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.royalGold),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      ...(app['additional_company_logins'] as List).whereType<Map>().map((entry) {
                                        final comp = (entry['company_name'] ?? '').toString().trim();
                                        final exec = (entry['executive_name'] ?? '').toString().trim();
                                        final st = (entry['status'] ?? '').toString().trim();
                                        return Text(
                                          '• ${comp.isEmpty ? 'Company' : comp}${exec.isNotEmpty ? ' ($exec)' : ''}${st.isNotEmpty ? ' — $st' : ''}',
                                          style: const TextStyle(fontSize: 11.5, color: AppTheme.textPrimary),
                                        );
                                      }),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          );

                          final amountDetails = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('REQUESTED AMOUNT', style: TextStyle(fontSize: 10, color: AppTheme.textSecondary, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              Text(
                                formatIndianAmount(app['loan_amount'] ?? '0'),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: AppTheme.royalGold),
                              ),
                              if (isPersonal && app['salary'] != null && app['salary'].toString().trim().isNotEmpty) ...[
                                const SizedBox(height: 10),
                                const Text('MONTHLY SALARY', style: TextStyle(fontSize: 10, color: AppTheme.textSecondary, fontWeight: FontWeight.bold)),
                                Text(formatIndianAmount(app['salary']), style: const TextStyle(fontWeight: FontWeight.w600)),
                              ],
                              if (isBusiness && app['turnover'] != null && app['turnover'].toString().trim().isNotEmpty) ...[
                                const SizedBox(height: 10),
                                const Text('ANNUAL TURNOVER', style: TextStyle(fontSize: 10, color: AppTheme.textSecondary, fontWeight: FontWeight.bold)),
                                Text(formatIndianAmount(app['turnover']), style: const TextStyle(fontWeight: FontWeight.w600)),
                              ],
                              if (_normalizeStatus(status).toLowerCase() == 'rejected') ...[
                                const SizedBox(height: 12),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppTheme.rubyRed.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: AppTheme.rubyRed.withOpacity(0.35)),
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Icon(Icons.info_outline, size: 16, color: AppTheme.rubyRed),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              'REJECTION REASON',
                                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.rubyRed),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              (app['rejection_reason'] ?? '').toString().trim().isNotEmpty
                                                  ? app['rejection_reason'].toString().trim()
                                                  : 'No reason mentioned yet — click edit to add.',
                                              style: const TextStyle(fontSize: 12.5, color: AppTheme.textPrimary, fontWeight: FontWeight.w500),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Edit Rejection Reason',
                                        constraints: const BoxConstraints(),
                                        padding: const EdgeInsets.all(4),
                                        icon: const Icon(Icons.edit_outlined, size: 16, color: AppTheme.rubyRed),
                                        onPressed: () => _updateStatus(
                                          app['id'],
                                          'Rejected',
                                          applicantName: (app['full_name'] ?? 'Loan Lead').toString(),
                                          currentReason: (app['rejection_reason'] ?? '').toString(),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          );

                          return Card(
                            color: AppTheme.obsidianMedium,
                            margin: const EdgeInsets.only(bottom: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(isMobile ? 14.0 : 20.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                              decoration: BoxDecoration(
                                                color: AppTheme.royalGold.withOpacity(0.1),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: AppTheme.royalGold.withOpacity(0.3)),
                                              ),
                                              child: Text(
                                                app['loan_type']?.toString().toUpperCase() ?? 'LOAN',
                                                style: const TextStyle(
                                                  color: AppTheme.royalGold,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 11,
                                                  letterSpacing: 0.5,
                                                ),
                                              ),
                                            ),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF4A3AFF).withOpacity(0.1),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: const Color(0xFF4A3AFF).withOpacity(0.3)),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(Icons.tag, size: 13, color: Color(0xFF4A3AFF)),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'LEAD ID: $leadId',
                                                    style: const TextStyle(
                                                      color: Color(0xFF4A3AFF),
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 12,
                                                      letterSpacing: 0.4,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  InkWell(
                                                    onTap: () {
                                                      Clipboard.setData(ClipboardData(text: leadId));
                                                      ScaffoldMessenger.of(context).showSnackBar(
                                                        SnackBar(
                                                          content: Text('Lead ID $leadId copied!'),
                                                          duration: const Duration(seconds: 1),
                                                        ),
                                                      );
                                                    },
                                                    child: const Icon(Icons.copy, size: 13, color: Color(0xFF4A3AFF)),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (app['applicant_cibil'] != null)
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: (app['applicant_cibil'] as num).toInt() >= 700 ? AppTheme.emeraldGreen.withOpacity(0.1) : Colors.orange.withOpacity(0.1),
                                                  borderRadius: BorderRadius.circular(4),
                                                  border: Border.all(color: (app['applicant_cibil'] as num).toInt() >= 700 ? AppTheme.emeraldGreen : Colors.orange),
                                                ),
                                                child: Text('APP CIBIL: ${app['applicant_cibil']}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: (app['applicant_cibil'] as num).toInt() >= 700 ? AppTheme.emeraldGreen : Colors.orange)),
                                              ),
                                            if (app['co_applicants'] != null && (app['co_applicants'] as List).isNotEmpty)
                                              ...(app['co_applicants'] as List).asMap().entries.where((e) => e.value['cibil'] != null).map((e) {
                                                int cibil = (e.value['cibil'] as num).toInt();
                                                return Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: cibil >= 700 ? AppTheme.emeraldGreen.withOpacity(0.1) : Colors.orange.withOpacity(0.1),
                                                    borderRadius: BorderRadius.circular(4),
                                                    border: Border.all(color: cibil >= 700 ? AppTheme.emeraldGreen : Colors.orange),
                                                  ),
                                                  child: Text('CO-APP ${e.key + 1} CIBIL: $cibil', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: cibil >= 700 ? AppTheme.emeraldGreen : Colors.orange)),
                                                );
                                              }).toList(),
                                          ],
                                        ),
                                      ),
                                      if (!isMobile) actionsRow,
                                    ],
                                  ),
                                  if (isMobile) ...[
                                    const SizedBox(height: 8),
                                    actionsRow,
                                  ],
                                  const Divider(color: Color(0xFFE2E8F0), height: 22),
                                  if (isMobile)
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        applicantDetails,
                                        const SizedBox(height: 12),
                                        amountDetails,
                                      ],
                                    )
                                  else
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(flex: 2, child: applicantDetails),
                                        Expanded(flex: 2, child: amountDetails),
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
}
