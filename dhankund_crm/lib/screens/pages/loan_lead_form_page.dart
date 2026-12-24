import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api_service.dart';
import '../../cloudflare_r2_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/indian_currency.dart';
import '../../utils/loan_form_helpers.dart';
import '../../utils/responsive_utils.dart';
import 'loan_financial_fetch_page.dart';

/// Page 1 of the full-screen Loan Pipeline Lead editor / creator.
/// Replaces the previous AlertDialog popup so admins/staff can comfortably
/// edit Applicant & Co-Applicant details, upload documents, and proceed to
/// Step 2 (Financial Fetch — CIBIL Score, Bank Statement, ITR).
class LoanLeadFormPage extends StatefulWidget {
  final Map<String, dynamic>? existingLead;

  const LoanLeadFormPage({super.key, this.existingLead});

  @override
  State<LoanLeadFormPage> createState() => _LoanLeadFormPageState();
}

class _LoanLeadFormPageState extends State<LoanLeadFormPage> {
  final ApiService _apiService = ApiService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  bool _saving = false;
  late String? _currentLeadId;
  late String? _currentDocId;

  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _mobileController;
  late final TextEditingController _amountController;
  late final TextEditingController _salaryController;
  late final TextEditingController _turnoverController;
  late final TextEditingController _spouseNameController;
  late final TextEditingController _panController;
  late final TextEditingController _aadhaarController;
  late final TextEditingController _fatherNameController;
  late final TextEditingController _motherNameController;
  late final TextEditingController _officialEmailController;
  late final TextEditingController _currentAddressController;
  late final TextEditingController _officeAddressController;
  late final TextEditingController _ref1NameController;
  late final TextEditingController _ref1MobileController;
  late final TextEditingController _ref1AddressController;
  late final TextEditingController _ref2NameController;
  late final TextEditingController _ref2MobileController;
  late final TextEditingController _ref2AddressController;
  late final TextEditingController _loginCompanyController;
  late final TextEditingController _bankExecutiveController;
  late final TextEditingController _rejectionReasonController;

  late String _loanType;
  late String _maritalStatus;
  late String _occupation;
  late String _status;
  late String _gender;
  int? _applicantCibil;

  // Conditional occupation-based options (for all loan types except Personal & Business Loan)
  late String _salarySlip3mAvailable;
  late String _itr3yAvailable;
  late String _modeOfSalary;
  late String _modeOfIncome;

  late Map<String, dynamic> _applicantDocs;
  late List<Map<String, dynamic>> _coApplicants;
  final List<Map<String, TextEditingController>> _coAppControllers = [];
  late Map<String, dynamic> _financialVerifications;

  // Referrer selection (editable in Edit Lead & Add Lead)
  String? _selectedReferrerId;
  String _selectedReferrerName = 'Direct Application';
  bool _referrerChanged = false;
  List<Map<String, String>> _referrerOptions = [];
  bool _loadingReferrers = false;

  // Multi-company simultaneous login details (2+ banks/companies)
  bool _isMultiCompanyLogin = false;
  final List<Map<String, dynamic>> _additionalLogins = [];
  final List<Map<String, TextEditingController>> _additionalLoginCtrls = [];

  bool get _isEditMode => _currentDocId != null && _currentDocId!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingLead;
    _currentDocId = existing?['id']?.toString();
    _currentLeadId = existing?['lead_id']?.toString();

    _nameController = TextEditingController(text: existing?['full_name']?.toString() ?? '');
    _emailController = TextEditingController(text: existing?['email']?.toString() ?? '');
    _mobileController = TextEditingController(text: existing?['mobile_number']?.toString() ?? '');
    _amountController = TextEditingController(text: formatIndianInput(existing?['loan_amount']));
    _salaryController = TextEditingController(text: formatIndianInput(existing?['salary']));
    _turnoverController = TextEditingController(text: formatIndianInput(existing?['turnover']));

    _spouseNameController = TextEditingController(text: existing?['spouse_name']?.toString() ?? '');
    _panController = TextEditingController(text: existing?['pan_number']?.toString() ?? '');
    _aadhaarController = TextEditingController(text: existing?['aadhaar_number']?.toString() ?? '');
    _fatherNameController = TextEditingController(text: existing?['father_name']?.toString() ?? '');
    _motherNameController = TextEditingController(text: existing?['mother_name']?.toString() ?? '');
    _officialEmailController = TextEditingController(text: existing?['official_email']?.toString() ?? '');
    _currentAddressController = TextEditingController(text: existing?['current_address']?.toString() ?? '');
    _officeAddressController = TextEditingController(text: existing?['office_address']?.toString() ?? '');

    _ref1NameController = TextEditingController(text: existing?['ref1_name']?.toString() ?? '');
    _ref1MobileController = TextEditingController(text: existing?['ref1_mobile']?.toString() ?? '');
    _ref1AddressController = TextEditingController(text: existing?['ref1_address']?.toString() ?? '');
    _ref2NameController = TextEditingController(text: existing?['ref2_name']?.toString() ?? '');
    _ref2MobileController = TextEditingController(text: existing?['ref2_mobile']?.toString() ?? '');
    _ref2AddressController = TextEditingController(text: existing?['ref2_address']?.toString() ?? '');

    _loginCompanyController = TextEditingController(text: existing?['login_company_name']?.toString() ?? '');
    _bankExecutiveController = TextEditingController(text: existing?['bank_executive_name']?.toString() ?? '');
    _rejectionReasonController = TextEditingController(text: existing?['rejection_reason']?.toString() ?? '');

    final rawType = existing?['loan_type']?.toString() ?? 'Personal Loan';
    _loanType = kLoanPipelineTypes.contains(rawType) ? rawType : 'Personal Loan';
    _maritalStatus = (existing?['marital_status']?.toString() == 'Married') ? 'Married' : 'Single';
    _occupation = safeLoanOccupation(existing?['occupation']);
    _status = normalizeLoanLeadStatus(existing?['status']?.toString());
    _gender = (existing?['gender']?.toString() == 'Female') ? 'Female' : 'Male';
    _applicantCibil = (existing?['applicant_cibil'] as num?)?.toInt();

    _salarySlip3mAvailable = safeOption(existing?['salary_slip_3m_available'], kYesNoOptions, 'Yes');
    _itr3yAvailable = safeOption(existing?['itr_3y_available'], kYesNoOptions, 'Yes');
    _modeOfSalary = safeOption(existing?['mode_of_salary'], kModeOfSalaryOptions, 'Account');
    _modeOfIncome = safeOption(existing?['mode_of_income'], kModeOfIncomeOptions, 'Account');

    _applicantDocs = Map<String, dynamic>.from(existing?['applicant_documents'] ?? {});
    _financialVerifications = existing?['financial_verifications'] is Map
        ? Map<String, dynamic>.from(existing!['financial_verifications'] as Map)
        : <String, dynamic>{};

    _coApplicants = List<Map<String, dynamic>>.from(
      (existing?['co_applicants'] as List?)?.map((x) => Map<String, dynamic>.from(x as Map)) ?? [],
    );

    for (final coApp in _coApplicants) {
      coApp['salary_slip_3m_available'] = safeOption(coApp['salary_slip_3m_available'], kYesNoOptions, 'Yes');
      coApp['itr_3y_available'] = safeOption(coApp['itr_3y_available'], kYesNoOptions, 'Yes');
      coApp['mode_of_salary'] = safeOption(coApp['mode_of_salary'], kModeOfSalaryOptions, 'Account');
      coApp['mode_of_income'] = safeOption(coApp['mode_of_income'], kModeOfIncomeOptions, 'Account');
      _coAppControllers.add(_makeCoAppControllers(coApp));
    }

    // Initialize referrer state
    final rawRefId = existing?['referrer_id']?.toString().trim();
    _selectedReferrerId = (rawRefId != null && rawRefId.isNotEmpty) ? rawRefId : null;
    final rawRefName = existing?['referrer_name']?.toString().trim();
    _selectedReferrerName = (rawRefName != null && rawRefName.isNotEmpty)
        ? rawRefName
        : 'Direct Application';

    // Initialize multi-company simultaneous logins
    final rawExtras = existing?['additional_company_logins'];
    if (rawExtras is List) {
      for (final item in rawExtras) {
        if (item is Map) {
          final m = Map<String, dynamic>.from(item);
          m['status'] = normalizeLoanLeadStatus(m['status']?.toString());
          _additionalLogins.add(m);
          _additionalLoginCtrls.add(_makeAdditionalLoginControllers(m));
        }
      }
    }
    _isMultiCompanyLogin = existing?['is_multi_company_login'] == true ||
        existing?['is_multi_company_login'] == 1 ||
        _additionalLogins.isNotEmpty;

    _loadReferrerOptions();
  }

  Map<String, TextEditingController> _makeAdditionalLoginControllers([Map<String, dynamic>? item]) {
    return {
      'company_name': TextEditingController(text: item?['company_name']?.toString() ?? ''),
      'executive_name': TextEditingController(text: item?['executive_name']?.toString() ?? ''),
      'executive_mobile': TextEditingController(text: item?['executive_mobile']?.toString() ?? ''),
      'application_no': TextEditingController(text: item?['application_no']?.toString() ?? ''),
      'login_date': TextEditingController(text: item?['login_date']?.toString() ?? ''),
      'remarks': TextEditingController(text: item?['remarks']?.toString() ?? ''),
    };
  }

  Future<void> _loadReferrerOptions() async {
    setState(() => _loadingReferrers = true);
    try {
      final users = await _apiService.fetchKycBankUsers();
      if (!mounted) return;
      final built = <Map<String, String>>[
        {'id': '', 'name': 'Direct Application', 'role': 'Direct', 'mobile': '', 'customId': '', 'label': 'Direct Application (No Referrer)'},
        {'id': 'website', 'name': 'Website Lead (Contact Us)', 'role': 'Website', 'mobile': '', 'customId': '', 'label': 'Website Lead (Contact Us)'},
        {'id': 'whatsapp', 'name': 'WhatsApp Lead', 'role': 'WhatsApp', 'mobile': '', 'customId': '', 'label': 'WhatsApp Lead'},
        {'id': 'admin', 'name': 'Admin Referral', 'role': 'Admin', 'mobile': '', 'customId': '', 'label': 'Admin Referral'},
      ];
      for (final u in users) {
        final id = (u['id'] ?? '').toString().trim();
        if (id.isEmpty) continue;
        final role = (u['role'] ?? '').toString().trim();
        if (role.toLowerCase() == 'admin' || role.toLowerCase() == 'staff') continue;
        final name = (u['name'] ?? u['email'] ?? id).toString().trim();
        final mobile = (u['mobile'] ?? '').toString().trim();
        final customId = (u['customId'] ?? u['custom_id'] ?? u['partnerId'] ?? '').toString().trim();
        final roleLabel = role.isNotEmpty ? role : 'User';
        final label = '$name ($roleLabel)${customId.isNotEmpty ? ' • $customId' : ''}${mobile.isNotEmpty ? ' • $mobile' : ''}';
        built.add({
          'id': id,
          'name': '$name ($roleLabel)',
          'role': roleLabel,
          'mobile': mobile,
          'customId': customId,
          'label': label,
        });
      }
      setState(() => _referrerOptions = built);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingReferrers = false);
    }
  }

  Future<void> _showReferrerPickerDialog() async {
    if (_referrerOptions.isEmpty && !_loadingReferrers) {
      await _loadReferrerOptions();
    }
    if (!mounted) return;
    final searchCtrl = TextEditingController();
    String query = '';

    final picked = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setPickerState) {
          final q = query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? _referrerOptions
              : _referrerOptions.where((opt) {
                  return (opt['label'] ?? '').toLowerCase().contains(q) ||
                      (opt['name'] ?? '').toLowerCase().contains(q) ||
                      (opt['role'] ?? '').toLowerCase().contains(q) ||
                      (opt['mobile'] ?? '').toLowerCase().contains(q) ||
                      (opt['customId'] ?? '').toLowerCase().contains(q);
                }).toList();

          return AlertDialog(
            backgroundColor: AppTheme.obsidianMedium,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.person_search, color: AppTheme.royalGold, size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Change Lead Referrer',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            content: SizedBox(
              width: ResponsiveUtils.dialogWidth(ctx, 480),
              height: 420,
              child: Column(
                children: [
                  TextField(
                    controller: searchCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: 'Search by name, Partner ID, role, or mobile...',
                      prefixIcon: const Icon(Icons.search, size: 19),
                      suffixIcon: query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                searchCtrl.clear();
                                setPickerState(() => query = '');
                              },
                            )
                          : null,
                      isDense: true,
                    ),
                    onChanged: (v) => setPickerState(() => query = v),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(
                            child: Text('No matching referrer found.', style: TextStyle(color: AppTheme.textSecondary)),
                          )
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFE2E8F0)),
                            itemBuilder: (_, idx) {
                              final item = filtered[idx];
                              final isCur = (item['id'] ?? '') == (_selectedReferrerId ?? '');
                              return ListTile(
                                dense: true,
                                selected: isCur,
                                selectedTileColor: AppTheme.royalGold.withOpacity(0.08),
                                title: Text(
                                  item['label'] ?? '',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: isCur ? FontWeight.bold : FontWeight.w500,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                trailing: isCur ? const Icon(Icons.check_circle, color: AppTheme.royalGold, size: 18) : null,
                                onTap: () => Navigator.of(ctx).pop(item),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    searchCtrl.dispose();

    if (picked != null && mounted) {
      setState(() {
        final id = (picked['id'] ?? '').trim();
        _selectedReferrerId = id.isEmpty ? null : id;
        _selectedReferrerName = (picked['name'] ?? 'Direct Application').trim();
        _referrerChanged = true;
      });
    }
  }

  void _addAdditionalCompanyLogin() {
    setState(() {
      final entry = <String, dynamic>{
        'company_name': '',
        'executive_name': '',
        'executive_mobile': '',
        'application_no': '',
        'login_date': '',
        'status': 'Login done',
        'remarks': '',
      };
      _additionalLogins.add(entry);
      _additionalLoginCtrls.add(_makeAdditionalLoginControllers(entry));
    });
  }

  void _removeAdditionalCompanyLogin(int idx) {
    setState(() {
      for (final c in _additionalLoginCtrls[idx].values) {
        c.dispose();
      }
      _additionalLoginCtrls.removeAt(idx);
      _additionalLogins.removeAt(idx);
    });
  }

  Map<String, TextEditingController> _makeCoAppControllers([Map<String, dynamic>? coApp]) {
    return {
      'name': TextEditingController(text: coApp?['full_name']?.toString() ?? ''),
      'pan_number': TextEditingController(text: coApp?['pan_number']?.toString() ?? ''),
      'aadhaar_number': TextEditingController(text: coApp?['aadhaar_number']?.toString() ?? ''),
      'father_name': TextEditingController(text: coApp?['father_name']?.toString() ?? ''),
      'mother_name': TextEditingController(text: coApp?['mother_name']?.toString() ?? ''),
      'spouse_name': TextEditingController(text: coApp?['spouse_name']?.toString() ?? ''),
      'mobile_number': TextEditingController(text: coApp?['mobile_number']?.toString() ?? ''),
      'personal_email': TextEditingController(text: coApp?['personal_email']?.toString() ?? ''),
      'official_email': TextEditingController(text: coApp?['official_email']?.toString() ?? ''),
      'current_address': TextEditingController(text: coApp?['current_address']?.toString() ?? ''),
      'office_address': TextEditingController(text: coApp?['office_address']?.toString() ?? ''),
    };
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _mobileController.dispose();
    _amountController.dispose();
    _salaryController.dispose();
    _turnoverController.dispose();
    _spouseNameController.dispose();
    _panController.dispose();
    _aadhaarController.dispose();
    _fatherNameController.dispose();
    _motherNameController.dispose();
    _officialEmailController.dispose();
    _currentAddressController.dispose();
    _officeAddressController.dispose();
    _ref1NameController.dispose();
    _ref1MobileController.dispose();
    _ref1AddressController.dispose();
    _ref2NameController.dispose();
    _ref2MobileController.dispose();
    _ref2AddressController.dispose();
    _loginCompanyController.dispose();
    _bankExecutiveController.dispose();
    _rejectionReasonController.dispose();
    for (final map in _coAppControllers) {
      for (final ctrl in map.values) {
        ctrl.dispose();
      }
    }
    for (final map in _additionalLoginCtrls) {
      for (final ctrl in map.values) {
        ctrl.dispose();
      }
    }
    super.dispose();
  }

  bool _isDocumentLink(String value) {
    return value.startsWith('http://') ||
        value.startsWith('https://') ||
        value.contains('/api/v1/download/');
  }

  String _documentDisplayName(String value) {
    if (value.isEmpty) return '';
    if (!_isDocumentLink(value)) return value;
    var name = value.split('?').first;
    const marker = '/api/v1/download/';
    final index = name.indexOf(marker);
    if (index >= 0) name = name.substring(index + marker.length);
    try {
      name = Uri.decodeComponent(name);
    } catch (_) {}
    return name.split('/').last;
  }

  Future<void> _openDocument(String storedValue) async {
    if (storedValue.isEmpty) return;
    try {
      String? url;
      if (storedValue.startsWith('http://') || storedValue.startsWith('https://')) {
        url = storedValue;
      } else if (_isDocumentLink(storedValue)) {
        url = await _r2Service.getBankerDocumentUrl(storedValue);
      }
      if (url == null || url.isEmpty) {
        _toast('Could not open this document.', error: true);
        return;
      }
      final uri = Uri.parse(url);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        _toast('Could not open this document.', error: true);
      }
    } catch (e) {
      _toast('Could not open this document: $e', error: true);
    }
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? AppTheme.rubyRed : AppTheme.emeraldGreen,
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppTheme.royalGold,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          Divider(color: Colors.black.withOpacity(0.1), height: 1),
        ],
      ),
    );
  }

  Widget _buildOccupationIncomeOptions({
    required String occupation,
    required String salarySlip3m,
    required String itr3y,
    required String modeOfSalary,
    required String modeOfIncome,
    required ValueChanged<String> onSalarySlipChanged,
    required ValueChanged<String> onItr3yChanged,
    required ValueChanged<String> onModeOfSalaryChanged,
    required ValueChanged<String> onModeOfIncomeChanged,
  }) {
    if (!requiresOccupationIncomeOptions(_loanType)) {
      return const SizedBox.shrink();
    }

    if (occupation == 'Salaried') {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.royalGold.withOpacity(0.05),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.royalGold.withOpacity(0.25)),
          ),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: safeOption(salarySlip3m, kYesNoOptions, 'Yes'),
                  dropdownColor: AppTheme.obsidianMedium,
                  decoration: const InputDecoration(
                    labelText: 'Is Last 3 Month Salary Slip Available *',
                  ),
                  items: kYesNoOptions
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) onSalarySlipChanged(v);
                  },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: safeOption(modeOfSalary, kModeOfSalaryOptions, 'Account'),
                  dropdownColor: AppTheme.obsidianMedium,
                  decoration: const InputDecoration(
                    labelText: 'Mode of Salary *',
                  ),
                  items: kModeOfSalaryOptions
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) onModeOfSalaryChanged(v);
                  },
                ),
              ),
            ],
          ),
        ),
      );
    }

    // SENP or SEP
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.royalGold.withOpacity(0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.royalGold.withOpacity(0.25)),
        ),
        child: Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                value: safeOption(itr3y, kYesNoOptions, 'Yes'),
                dropdownColor: AppTheme.obsidianMedium,
                decoration: const InputDecoration(
                  labelText: 'Is Last 3 Years ITR Available *',
                ),
                items: kYesNoOptions
                    .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) onItr3yChanged(v);
                },
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                value: safeOption(modeOfIncome, kModeOfIncomeOptions, 'Account'),
                dropdownColor: AppTheme.obsidianMedium,
                decoration: const InputDecoration(
                  labelText: 'Mode of Income *',
                ),
                items: kModeOfIncomeOptions
                    .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) onModeOfIncomeChanged(v);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDocumentRow(
    String docLabel,
    String docKey,
    Map<String, dynamic> docMap,
  ) {
    final storedValue = docMap[docKey]?.toString() ?? '';
    final isLoading = storedValue == 'Uploading...';
    final isUploaded = storedValue.isNotEmpty && !isLoading;
    final fileName = _documentDisplayName(storedValue);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              docLabel,
              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13, color: AppTheme.textPrimary),
            ),
          ),
          Row(
            children: [
              if (isLoading) ...[
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.royalGold),
                ),
                const SizedBox(width: 8),
                const Text('Uploading...', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                const SizedBox(width: 8),
              ] else if (isUploaded) ...[
                const Icon(Icons.check_circle, color: AppTheme.emeraldGreen, size: 18),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Text(
                    fileName,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppTheme.emeraldGreen, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
                if (_isDocumentLink(storedValue))
                  IconButton(
                    icon: const Icon(Icons.open_in_new, color: AppTheme.royalGold, size: 18),
                    tooltip: 'View document',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => _openDocument(storedValue),
                  ),
                const SizedBox(width: 8),
              ] else ...[
                const Text('Not Uploaded', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                const SizedBox(width: 8),
              ],
              ElevatedButton(
                onPressed: isLoading
                    ? null
                    : () async {
                        final result = await FilePicker.pickFile(type: FileType.any);
                        if (result != null) {
                          setState(() => docMap[docKey] = 'Uploading...');
                          final fileBytes = await result.readAsBytes();
                          final uploadedUrl = await _r2Service.uploadDocument(result.name, fileBytes);
                          if (!mounted) return;
                          setState(() {
                            if (uploadedUrl != null) {
                              docMap[docKey] = uploadedUrl;
                            } else {
                              docMap.remove(docKey);
                              _toast('Failed to upload document', error: true);
                            }
                          });
                        }
                      },
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  backgroundColor: isUploaded ? Colors.grey.shade200 : AppTheme.royalGold,
                  foregroundColor: isUploaded ? Colors.black87 : Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                child: Text(
                  isUploaded ? 'Re-upload' : 'Upload',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCoApplicantBlock(int index) {
    final coApp = _coApplicants[index];
    final controllers = _coAppControllers[index];
    final incomeConsidered = (coApp['income_considered'] ?? 'YES').toString();
    final maritalStatus = (coApp['marital_status'] ?? 'Single').toString();
    final safeOccupation = safeLoanOccupation(coApp['occupation']);
    final gender = (coApp['gender'] ?? 'Male').toString();
    final coDocs = (coApp['documents'] is Map)
        ? (coApp['documents'] as Map).cast<String, dynamic>()
        : (coApp['documents'] = <String, dynamic>{});

    return Container(
      margin: const EdgeInsets.only(top: 16, bottom: 8),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.obsidianLight.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'CO-APPLICANT ${index + 1} DETAILS',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppTheme.royalGold),
              ),
              IconButton(
                icon: const Icon(Icons.delete, color: AppTheme.rubyRed, size: 20),
                tooltip: 'Remove Co-applicant',
                onPressed: () {
                  setState(() {
                    for (final c in _coAppControllers[index].values) {
                      c.dispose();
                    }
                    _coApplicants.removeAt(index);
                    _coAppControllers.removeAt(index);
                  });
                },
              ),
            ],
          ),
          const Divider(height: 16),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: incomeConsidered == 'NO' ? 'NO' : 'YES',
                  dropdownColor: AppTheme.obsidianMedium,
                  decoration: const InputDecoration(labelText: 'Income Considered *'),
                  items: const [
                    DropdownMenuItem(value: 'YES', child: Text('YES')),
                    DropdownMenuItem(value: 'NO', child: Text('NO')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => coApp['income_considered'] = val);
                  },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextFormField(
                  controller: controllers['name'],
                  decoration: const InputDecoration(labelText: 'Co-applicant Full Name *'),
                  validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: controllers['father_name'],
                  decoration: const InputDecoration(labelText: "Father's Name"),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextFormField(
                  controller: controllers['mother_name'],
                  decoration: const InputDecoration(labelText: "Mother's Name"),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: gender == 'Female' ? 'Female' : 'Male',
                  dropdownColor: AppTheme.obsidianMedium,
                  decoration: const InputDecoration(labelText: 'Gender *'),
                  items: const [
                    DropdownMenuItem(value: 'Male', child: Text('Male')),
                    DropdownMenuItem(value: 'Female', child: Text('Female')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => coApp['gender'] = val);
                  },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: maritalStatus == 'Married' ? 'Married' : 'Single',
                  dropdownColor: AppTheme.obsidianMedium,
                  decoration: const InputDecoration(labelText: 'Marital Status'),
                  items: const [
                    DropdownMenuItem(value: 'Single', child: Text('Single')),
                    DropdownMenuItem(value: 'Married', child: Text('Married')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => coApp['marital_status'] = val);
                  },
                ),
              ),
            ],
          ),
          if (maritalStatus == 'Married') ...[
            const SizedBox(height: 16),
            TextFormField(
              controller: controllers['spouse_name'],
              decoration: const InputDecoration(labelText: 'Spouse Name *'),
              validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: controllers['pan_number'],
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'PAN Card Number *',
                    hintText: 'e.g. ABCDE1234F',
                    prefixIcon: Icon(Icons.credit_card, size: 18),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextFormField(
                  controller: controllers['aadhaar_number'],
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Aadhaar Card Number *',
                    hintText: '12-digit Aadhaar Number',
                    prefixIcon: Icon(Icons.badge_outlined, size: 18),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: controllers['mobile_number'],
                  decoration: const InputDecoration(labelText: 'Mobile Number *'),
                  validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: safeOccupation,
                  dropdownColor: AppTheme.obsidianMedium,
                  decoration: const InputDecoration(labelText: 'Occupation'),
                  items: const [
                    DropdownMenuItem(value: 'Salaried', child: Text('Salaried')),
                    DropdownMenuItem(value: 'SENP', child: Text('Self Employed Non-Professional (SENP)')),
                    DropdownMenuItem(value: 'SEP', child: Text('Self Employed Professional (SEP)')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => coApp['occupation'] = val);
                  },
                ),
              ),
            ],
          ),
          // Conditional Salary Slip / ITR & Mode of Salary / Mode of Income for Co-Applicant
          _buildOccupationIncomeOptions(
            occupation: safeOccupation,
            salarySlip3m: (coApp['salary_slip_3m_available'] ?? 'Yes').toString(),
            itr3y: (coApp['itr_3y_available'] ?? 'Yes').toString(),
            modeOfSalary: (coApp['mode_of_salary'] ?? 'Account').toString(),
            modeOfIncome: (coApp['mode_of_income'] ?? 'Account').toString(),
            onSalarySlipChanged: (v) => setState(() => coApp['salary_slip_3m_available'] = v),
            onItr3yChanged: (v) => setState(() => coApp['itr_3y_available'] = v),
            onModeOfSalaryChanged: (v) => setState(() => coApp['mode_of_salary'] = v),
            onModeOfIncomeChanged: (v) => setState(() => coApp['mode_of_income'] = v),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: controllers['personal_email'],
                  decoration: const InputDecoration(labelText: 'Personal Mail ID'),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextFormField(
                  controller: controllers['official_email'],
                  decoration: const InputDecoration(labelText: 'Official Mail ID'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: controllers['current_address'],
                  decoration: const InputDecoration(labelText: 'Current Address'),
                  maxLines: 2,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextFormField(
                  controller: controllers['office_address'],
                  decoration: const InputDecoration(labelText: 'Office Address'),
                  maxLines: 2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Co-Applicant ${index + 1} Documents',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 8),
          _buildDocumentRow('Live Passport size photo *', 'passport_photo', coDocs),
          _buildDocumentRow(incomeConsidered == 'YES' ? 'PAN Card *' : 'Pan card/Voter card *', 'pan_card', coDocs),
          _buildDocumentRow('Aadhar card *', 'aadhar_card', coDocs),
          _buildDocumentRow('Additional Address Proof (Electricity Bill/Rent agreement/Aadhaar Correction) *', 'additional_address_proof', coDocs),
          if (incomeConsidered == 'YES') ...[
            if (safeOccupation == 'Salaried') ...[
              _buildDocumentRow('Last 3 Month Salary Slip *', 'salary_slips', coDocs),
              _buildDocumentRow('Job vintage proof *', 'job_vintage_proof', coDocs),
            ] else if (safeOccupation == 'SENP' || safeOccupation == 'SEP') ...[
              _buildDocumentRow('Last 3 Years ITR *', 'itr_3_years', coDocs),
              _buildDocumentRow('Business Proof *', 'business_proof', coDocs),
              _buildDocumentRow('Udyam Aadhar *', 'udyam_aadhar', coDocs),
              _buildDocumentRow('GST Registration / Addl Business Proof *', 'additional_business_proof', coDocs),
              _buildDocumentRow('Firm audit report last 3 years *', 'firm_audit_report', coDocs),
            ],
            if (requiresPropertyPapers(_loanType))
              _buildDocumentRow('Property Papers *', 'property_papers', coDocs),
          ],
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _collectCoApplicantsPayload() {
    final showIncomeOpts = requiresOccupationIncomeOptions(_loanType);
    final List<Map<String, dynamic>> result = [];
    for (int i = 0; i < _coApplicants.length; i++) {
      final copy = Map<String, dynamic>.from(_coApplicants[i]);
      final occ = safeLoanOccupation(copy['occupation']);
      copy['full_name'] = _coAppControllers[i]['name']!.text.trim();
      copy['pan_number'] = _coAppControllers[i]['pan_number']!.text.trim();
      copy['aadhaar_number'] = _coAppControllers[i]['aadhaar_number']!.text.trim();
      copy['father_name'] = _coAppControllers[i]['father_name']!.text.trim();
      copy['mother_name'] = _coAppControllers[i]['mother_name']!.text.trim();
      copy['spouse_name'] = copy['marital_status'] == 'Married'
          ? _coAppControllers[i]['spouse_name']!.text.trim()
          : null;
      copy['mobile_number'] = _coAppControllers[i]['mobile_number']!.text.trim();
      copy['personal_email'] = _coAppControllers[i]['personal_email']!.text.trim();
      copy['official_email'] = _coAppControllers[i]['official_email']!.text.trim();
      copy['current_address'] = _coAppControllers[i]['current_address']!.text.trim();
      copy['office_address'] = _coAppControllers[i]['office_address']!.text.trim();
      copy['occupation'] = occ;

      if (showIncomeOpts) {
        if (occ == 'Salaried') {
          copy['salary_slip_3m_available'] = safeOption(copy['salary_slip_3m_available'], kYesNoOptions, 'Yes');
          copy['mode_of_salary'] = safeOption(copy['mode_of_salary'], kModeOfSalaryOptions, 'Account');
          copy['itr_3y_available'] = null;
          copy['mode_of_income'] = null;
        } else {
          copy['itr_3y_available'] = safeOption(copy['itr_3y_available'], kYesNoOptions, 'Yes');
          copy['mode_of_income'] = safeOption(copy['mode_of_income'], kModeOfIncomeOptions, 'Account');
          copy['salary_slip_3m_available'] = null;
          copy['mode_of_salary'] = null;
        }
      } else {
        copy['salary_slip_3m_available'] = null;
        copy['itr_3y_available'] = null;
        copy['mode_of_salary'] = null;
        copy['mode_of_income'] = null;
      }

      result.add(copy);
    }
    return result;
  }

  Future<void> _saveLead({required bool goToFinancialFetch}) async {
    if (!_formKey.currentState!.validate()) return;
    if (_saving) return;

    final fullName = _nameController.text.trim();
    final mobileNumber = _mobileController.text.trim();
    final email = _emailController.text.trim();
    final loanAmount = stripIndianCommas(_amountController.text.trim());
    final salary = stripIndianCommas(_salaryController.text.trim());
    final turnover = stripIndianCommas(_turnoverController.text.trim());
    final spouseName = _spouseNameController.text.trim();
    final panNumber = _panController.text.trim();
    final aadhaarNumber = _aadhaarController.text.trim();
    final fatherName = _fatherNameController.text.trim();
    final motherName = _motherNameController.text.trim();
    final officialEmail = _officialEmailController.text.trim();
    final currentAddress = _currentAddressController.text.trim();
    final officeAddress = _officeAddressController.text.trim();
    final ref1Name = _ref1NameController.text.trim();
    final ref1Mobile = _ref1MobileController.text.trim();
    final ref1Address = _ref1AddressController.text.trim();
    final ref2Name = _ref2NameController.text.trim();
    final ref2Mobile = _ref2MobileController.text.trim();
    final ref2Address = _ref2AddressController.text.trim();
    final loginCompanyName = _loginCompanyController.text.trim();
    final bankExecutiveName = _bankExecutiveController.text.trim();

    final showIncomeOpts = requiresOccupationIncomeOptions(_loanType);
    final String? salarySlipVal = (showIncomeOpts && _occupation == 'Salaried') ? _salarySlip3mAvailable : null;
    final String? modeOfSalaryVal = (showIncomeOpts && _occupation == 'Salaried') ? _modeOfSalary : null;
    final String? itr3yVal = (showIncomeOpts && (_occupation == 'SENP' || _occupation == 'SEP')) ? _itr3yAvailable : null;
    final String? modeOfIncomeVal = (showIncomeOpts && (_occupation == 'SENP' || _occupation == 'SEP')) ? _modeOfIncome : null;

    final coAppsPayload = _collectCoApplicantsPayload();

    setState(() => _saving = true);
    try {
      String savedDocId = _currentDocId ?? '';
      String savedLeadId = _currentLeadId ?? '';

      final additionalLoginsPayload = <Map<String, dynamic>>[];
      if (_isMultiCompanyLogin) {
        for (int i = 0; i < _additionalLogins.length; i++) {
          final ctrls = _additionalLoginCtrls[i];
          final comp = ctrls['company_name']!.text.trim();
          final exec = ctrls['executive_name']!.text.trim();
          final mob = ctrls['executive_mobile']!.text.trim();
          final appNo = ctrls['application_no']!.text.trim();
          final loginDate = ctrls['login_date']!.text.trim();
          final remarks = ctrls['remarks']!.text.trim();
          if (comp.isEmpty && exec.isEmpty && appNo.isEmpty) continue;
          additionalLoginsPayload.add({
            'company_name': comp,
            'executive_name': exec,
            'executive_mobile': mob,
            'application_no': appNo,
            'login_date': loginDate,
            'status': _additionalLogins[i]['status'] ?? 'Login done',
            'remarks': remarks,
          });
        }
      }

      if (_isEditMode) {
        await _apiService.updateLoanApplication(
          docId: _currentDocId!,
          loanType: _loanType,
          fullName: fullName,
          mobileNumber: mobileNumber,
          email: email,
          loanAmount: loanAmount,
          salary: _loanType == 'Personal Loan' ? (salary.isNotEmpty ? salary : null) : null,
          turnover: _loanType == 'Business Loan' ? (turnover.isNotEmpty ? turnover : null) : null,
          fatherName: fatherName.isNotEmpty ? fatherName : null,
          motherName: motherName.isNotEmpty ? motherName : null,
          maritalStatus: _maritalStatus,
          spouseName: _maritalStatus == 'Married' ? (spouseName.isNotEmpty ? spouseName : null) : null,
          occupation: _occupation,
          personalEmail: email.isNotEmpty ? email : null,
          officialEmail: officialEmail.isNotEmpty ? officialEmail : null,
          currentAddress: currentAddress.isNotEmpty ? currentAddress : null,
          officeAddress: officeAddress.isNotEmpty ? officeAddress : null,
          ref1Name: ref1Name.isNotEmpty ? ref1Name : null,
          ref1Mobile: ref1Mobile.isNotEmpty ? ref1Mobile : null,
          ref1Address: ref1Address.isNotEmpty ? ref1Address : null,
          ref2Name: ref2Name.isNotEmpty ? ref2Name : null,
          ref2Mobile: ref2Mobile.isNotEmpty ? ref2Mobile : null,
          ref2Address: ref2Address.isNotEmpty ? ref2Address : null,
          applicantDocuments: _applicantDocs,
          coApplicants: coAppsPayload,
          status: _status,
          loginCompanyName: loginCompanyName.isNotEmpty ? loginCompanyName : null,
          bankExecutiveName: bankExecutiveName.isNotEmpty ? bankExecutiveName : null,
          isMultiCompanyLogin: _isMultiCompanyLogin && additionalLoginsPayload.isNotEmpty,
          additionalCompanyLogins: additionalLoginsPayload,
          gender: _gender,
          applicantCibil: _applicantCibil,
          panNumber: panNumber.isNotEmpty ? panNumber : null,
          aadhaarNumber: aadhaarNumber.isNotEmpty ? aadhaarNumber : null,
          referrerId: _referrerChanged ? _selectedReferrerId : null,
          referrerName: _referrerChanged ? _selectedReferrerName : null,
          updateReferrer: _referrerChanged,
          salarySlip3mAvailable: salarySlipVal,
          itr3yAvailable: itr3yVal,
          modeOfSalary: modeOfSalaryVal,
          modeOfIncome: modeOfIncomeVal,
          rejectionReason: _status.toLowerCase() == 'rejected'
              ? _rejectionReasonController.text.trim()
              : '',
        );
      } else {
        final created = await _apiService.createLoanApplication(
          loanType: _loanType,
          fullName: fullName,
          mobileNumber: mobileNumber,
          email: email,
          loanAmount: loanAmount,
          salary: _loanType == 'Personal Loan' ? (salary.isNotEmpty ? salary : null) : null,
          turnover: _loanType == 'Business Loan' ? (turnover.isNotEmpty ? turnover : null) : null,
          fatherName: fatherName.isNotEmpty ? fatherName : null,
          motherName: motherName.isNotEmpty ? motherName : null,
          maritalStatus: _maritalStatus,
          spouseName: _maritalStatus == 'Married' ? (spouseName.isNotEmpty ? spouseName : null) : null,
          occupation: _occupation,
          personalEmail: email.isNotEmpty ? email : null,
          officialEmail: officialEmail.isNotEmpty ? officialEmail : null,
          currentAddress: currentAddress.isNotEmpty ? currentAddress : null,
          officeAddress: officeAddress.isNotEmpty ? officeAddress : null,
          ref1Name: ref1Name.isNotEmpty ? ref1Name : null,
          ref1Mobile: ref1Mobile.isNotEmpty ? ref1Mobile : null,
          ref1Address: ref1Address.isNotEmpty ? ref1Address : null,
          ref2Name: ref2Name.isNotEmpty ? ref2Name : null,
          ref2Mobile: ref2Mobile.isNotEmpty ? ref2Mobile : null,
          ref2Address: ref2Address.isNotEmpty ? ref2Address : null,
          applicantDocuments: _applicantDocs,
          coApplicants: coAppsPayload,
          status: _status,
          loginCompanyName: loginCompanyName.isNotEmpty ? loginCompanyName : null,
          bankExecutiveName: bankExecutiveName.isNotEmpty ? bankExecutiveName : null,
          isMultiCompanyLogin: _isMultiCompanyLogin && additionalLoginsPayload.isNotEmpty,
          additionalCompanyLogins: additionalLoginsPayload,
          gender: _gender,
          applicantCibil: _applicantCibil,
          panNumber: panNumber.isNotEmpty ? panNumber : null,
          aadhaarNumber: aadhaarNumber.isNotEmpty ? aadhaarNumber : null,
          referrerId: _selectedReferrerId,
          referrerName: _selectedReferrerName,
          salarySlip3mAvailable: salarySlipVal,
          itr3yAvailable: itr3yVal,
          modeOfSalary: modeOfSalaryVal,
          modeOfIncome: modeOfIncomeVal,
          rejectionReason: _status.toLowerCase() == 'rejected'
              ? _rejectionReasonController.text.trim()
              : '',
        );
        savedDocId = (created['id'] ?? '').toString();
        savedLeadId = (created['lead_id'] ?? '').toString();
        _currentDocId = savedDocId;
        _currentLeadId = savedLeadId;
      }

      if (!mounted) return;
      _toast(_isEditMode ? 'Lead details saved!' : 'New loan lead created!');

      if (goToFinancialFetch && savedDocId.isNotEmpty) {
        final snapshot = <String, dynamic>{
          'id': savedDocId,
          'lead_id': savedLeadId.isNotEmpty ? savedLeadId : savedDocId,
          'loan_type': _loanType,
          'loan_amount': loanAmount,
          'full_name': fullName,
          'pan_number': panNumber,
          'mobile_number': mobileNumber,
          'occupation': _occupation,
          'applicant_cibil': _applicantCibil,
          'co_applicants': coAppsPayload,
          'financial_verifications': _financialVerifications,
        };
        final finished = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => LoanFinancialFetchPage(
              loanId: savedDocId,
              leadSnapshot: snapshot,
            ),
          ),
        );
        if (finished == true && mounted) {
          Navigator.of(context).pop(true);
        }
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      _toast('Could not save lead: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final referrerName = _selectedReferrerName;
    final isMobile = ResponsiveUtils.isMobile(context);

    return Scaffold(
      backgroundColor: AppTheme.obsidianDark,
      appBar: AppBar(
        backgroundColor: AppTheme.obsidianMedium,
        elevation: 0.5,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back, color: AppTheme.textPrimary),
          onPressed: () => Navigator.of(context).pop(false),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isEditMode ? 'Edit Lead Details' : 'Add New Loan Lead',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: isMobile ? 16 : 18, color: AppTheme.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              _isEditMode && (_currentLeadId ?? '').isNotEmpty
                  ? 'Step 1 of 2 • LEAD ID: $_currentLeadId • Referrer: $referrerName'
                  : 'Step 1 of 2 • Enter Applicant, Documents & Co-Applicant Details',
              style: const TextStyle(fontSize: 11.5, color: AppTheme.royalGold, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        // On mobile Chrome, move Save Lead / Next to a SafeArea bottom bar so Back never collides with Save Lead.
        actions: isMobile
            ? null
            : [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : () => _saveLead(goToFinancialFetch: false),
                    icon: const Icon(Icons.save_outlined, size: 17),
                    label: Text(_isEditMode ? 'Save Lead' : 'Create Lead'),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                  child: ElevatedButton.icon(
                    onPressed: _saving ? null : () => _saveLead(goToFinancialFetch: true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.royalGold,
                      foregroundColor: Colors.white,
                    ),
                    icon: _saving
                        ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.arrow_forward, size: 17),
                    label: const Text('Next: Fetch CIBIL / Bank / ITR'),
                  ),
                ),
              ],
      ),
      bottomNavigationBar: isMobile
          ? SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: const BoxDecoration(
                  color: AppTheme.obsidianMedium,
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => _saveLead(goToFinancialFetch: false),
                        icon: const Icon(Icons.save_outlined, size: 16),
                        label: Text(_isEditMode ? 'Save Lead' : 'Create Lead'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _saving ? null : () => _saveLead(goToFinancialFetch: true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.royalGold,
                          foregroundColor: Colors.white,
                        ),
                        icon: _saving
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.arrow_forward, size: 16),
                        label: const Text('Next: Fetch'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: SingleChildScrollView(
        padding: EdgeInsets.all(isMobile ? 12 : 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Step Progress Header
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppTheme.royalGold.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.royalGold.withOpacity(0.25)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.looks_one, color: AppTheme.royalGold, size: 20),
                          const SizedBox(width: 8),
                          const Text(
                            'Page 1: Lead, Income & Documents',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textPrimary),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12),
                            child: Icon(Icons.arrow_forward, size: 16, color: AppTheme.textSecondary),
                          ),
                          const Icon(Icons.looks_two_outlined, color: AppTheme.textSecondary, size: 20),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Page 2: Fetch CIBIL Score, Fetch Bank Statement & Fetch ITR (Applicant + Co-Applicants)',
                              style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // SECTION 1: Loan Details & Lead Referrer
                    _buildSectionHeader('Loan Details & Lead Referrer'),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: AppTheme.royalGold.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.royalGold.withOpacity(0.25)),
                      ),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.person_pin_outlined, color: AppTheme.royalGold, size: 22),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'LEAD REFERRER (DSA / BANKER / CONNECTOR / DIRECT)',
                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.textSecondary),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _selectedReferrerName,
                                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          OutlinedButton.icon(
                            onPressed: _loadingReferrers ? null : _showReferrerPickerDialog,
                            icon: _loadingReferrers
                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.swap_horiz, size: 17),
                            label: const Text('Change Referrer'),
                          ),
                        ],
                      ),
                    ),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _loanType,
                      dropdownColor: AppTheme.obsidianMedium,
                      decoration: const InputDecoration(labelText: 'Loan Type *'),
                      items: kLoanPipelineTypes
                          .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _loanType = val);
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _amountController,
                            keyboardType: TextInputType.number,
                            inputFormatters: const [IndianNumberInputFormatter()],
                            decoration: const InputDecoration(
                              labelText: 'Requested Loan Amount (₹) *',
                              hintText: 'e.g. 3,00,000',
                            ),
                            validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _loanType == 'Personal Loan'
                              ? TextFormField(
                                  controller: _salaryController,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: const [IndianNumberInputFormatter()],
                                  decoration: const InputDecoration(
                                    labelText: 'Monthly Income / Salary (₹)',
                                    hintText: 'e.g. 75,000',
                                  ),
                                )
                              : _loanType == 'Business Loan'
                                  ? TextFormField(
                                      controller: _turnoverController,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: const [IndianNumberInputFormatter()],
                                      decoration: const InputDecoration(
                                        labelText: 'Annual Turnover (₹)',
                                        hintText: 'e.g. 50,00,000',
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                        ),
                      ],
                    ),

                    // SECTION 2: Applicant Personal Information
                    _buildSectionHeader('Applicant Personal Information'),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _nameController,
                            decoration: const InputDecoration(labelText: 'Applicant Full Name *'),
                            validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            value: _occupation,
                            dropdownColor: AppTheme.obsidianMedium,
                            decoration: const InputDecoration(labelText: 'Occupation'),
                            items: const [
                              DropdownMenuItem(value: 'Salaried', child: Text('Salaried')),
                              DropdownMenuItem(value: 'SENP', child: Text('Self Employed Non-Professional (SENP)')),
                              DropdownMenuItem(value: 'SEP', child: Text('Self Employed Professional (SEP)')),
                            ],
                            onChanged: (val) {
                              if (val != null) setState(() => _occupation = val);
                            },
                          ),
                        ),
                      ],
                    ),

                    // NEW Conditional Options for all loan types EXCEPT Personal Loan & Business Loan
                    _buildOccupationIncomeOptions(
                      occupation: _occupation,
                      salarySlip3m: _salarySlip3mAvailable,
                      itr3y: _itr3yAvailable,
                      modeOfSalary: _modeOfSalary,
                      modeOfIncome: _modeOfIncome,
                      onSalarySlipChanged: (v) => setState(() => _salarySlip3mAvailable = v),
                      onItr3yChanged: (v) => setState(() => _itr3yAvailable = v),
                      onModeOfSalaryChanged: (v) => setState(() => _modeOfSalary = v),
                      onModeOfIncomeChanged: (v) => setState(() => _modeOfIncome = v),
                    ),

                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _panController,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Applicant PAN Card Number *',
                              hintText: 'e.g. ABCDE1234F',
                              prefixIcon: Icon(Icons.credit_card, size: 18),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: _aadhaarController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Applicant Aadhaar Card Number *',
                              hintText: '12-digit Aadhaar Number',
                              prefixIcon: Icon(Icons.badge_outlined, size: 18),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _fatherNameController,
                            decoration: const InputDecoration(labelText: "Father's Name"),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: _motherNameController,
                            decoration: const InputDecoration(labelText: "Mother's Name"),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            value: _gender,
                            dropdownColor: AppTheme.obsidianMedium,
                            decoration: const InputDecoration(labelText: 'Gender *'),
                            items: const [
                              DropdownMenuItem(value: 'Male', child: Text('Male')),
                              DropdownMenuItem(value: 'Female', child: Text('Female')),
                            ],
                            onChanged: (val) {
                              if (val != null) setState(() => _gender = val);
                            },
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            value: _maritalStatus,
                            dropdownColor: AppTheme.obsidianMedium,
                            decoration: const InputDecoration(labelText: 'Marital Status'),
                            items: const [
                              DropdownMenuItem(value: 'Single', child: Text('Single')),
                              DropdownMenuItem(value: 'Married', child: Text('Married')),
                            ],
                            onChanged: (val) {
                              if (val != null) setState(() => _maritalStatus = val);
                            },
                          ),
                        ),
                      ],
                    ),
                    if (_maritalStatus == 'Married') ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _spouseNameController,
                        decoration: const InputDecoration(labelText: 'Spouse Name *'),
                        validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                      ),
                    ],

                    // SECTION 3: Contact Details
                    _buildSectionHeader('Contact Details'),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _mobileController,
                            decoration: const InputDecoration(labelText: 'Mobile Number *'),
                            validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: _emailController,
                            decoration: const InputDecoration(labelText: 'Personal Mail ID'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _officialEmailController,
                            decoration: const InputDecoration(labelText: 'Official Mail ID'),
                          ),
                        ),
                        const SizedBox(width: 16),
                        const Expanded(child: SizedBox.shrink()),
                      ],
                    ),

                    // SECTION 4: Address Information
                    _buildSectionHeader('Address Information'),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _currentAddressController,
                            decoration: const InputDecoration(labelText: 'Current Address'),
                            maxLines: 2,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: _officeAddressController,
                            decoration: const InputDecoration(labelText: 'Office Address'),
                            maxLines: 2,
                          ),
                        ),
                      ],
                    ),

                    // SECTION 5: Reference Detail 1
                    _buildSectionHeader('Reference Detail 1'),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _ref1NameController,
                            decoration: const InputDecoration(labelText: 'Reference 1 Name'),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: _ref1MobileController,
                            decoration: const InputDecoration(labelText: 'Reference 1 Mobile'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _ref1AddressController,
                      decoration: const InputDecoration(labelText: 'Reference 1 Address'),
                      maxLines: 2,
                    ),

                    // SECTION 6: Reference Detail 2
                    _buildSectionHeader('Reference Detail 2'),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _ref2NameController,
                            decoration: const InputDecoration(labelText: 'Reference 2 Name'),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: _ref2MobileController,
                            decoration: const InputDecoration(labelText: 'Reference 2 Mobile'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _ref2AddressController,
                      decoration: const InputDecoration(labelText: 'Reference 2 Address'),
                      maxLines: 2,
                    ),

                    // SECTION 7: Required Documents for Primary Applicant
                    _buildSectionHeader('Required Documents'),
                    _buildDocumentRow('Live Passport size photo *', 'passport_photo', _applicantDocs),
                    _buildDocumentRow('PAN Card *', 'pan_card', _applicantDocs),
                    _buildDocumentRow('Aadhar card *', 'aadhar_card', _applicantDocs),
                    _buildDocumentRow(
                      'Additional Address Proof (Electricity Bill/Rent agreement/Aadhaar Correction) *',
                      'additional_address_proof',
                      _applicantDocs,
                    ),
                    if (_occupation == 'Salaried') ...[
                      _buildDocumentRow('Last 3 Month Salary Slip *', 'salary_slips', _applicantDocs),
                      _buildDocumentRow('Job vintage proof *', 'job_vintage_proof', _applicantDocs),
                    ] else if (_occupation == 'SENP' || _occupation == 'SEP') ...[
                      _buildDocumentRow('Last 3 Years ITR *', 'itr_3_years', _applicantDocs),
                      _buildDocumentRow('Business Proof *', 'business_proof', _applicantDocs),
                      _buildDocumentRow('Udyam Aadhar *', 'udyam_aadhar', _applicantDocs),
                      _buildDocumentRow('GST Registration / Addl Business Proof *', 'additional_business_proof', _applicantDocs),
                      _buildDocumentRow('Firm audit report last 3 years *', 'firm_audit_report', _applicantDocs),
                    ],
                    if (requiresPropertyPapers(_loanType))
                      _buildDocumentRow('Property Papers *', 'property_papers', _applicantDocs),

                    // Dynamic Co-Applicants
                    if (_coApplicants.isNotEmpty) ...[
                      for (int i = 0; i < _coApplicants.length; i++) _buildCoApplicantBlock(i),
                    ],

                    if (_coApplicants.length < 3) ...[
                      const SizedBox(height: 16),
                      Center(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            setState(() {
                              _coApplicants.add({
                                'income_considered': 'YES',
                                'marital_status': 'Single',
                                'occupation': 'Salaried',
                                'gender': 'Male',
                                'salary_slip_3m_available': 'Yes',
                                'itr_3y_available': 'Yes',
                                'mode_of_salary': 'Account',
                                'mode_of_income': 'Account',
                                'documents': <String, dynamic>{},
                              });
                              _coAppControllers.add(_makeCoAppControllers());
                            });
                          },
                          icon: const Icon(Icons.add),
                          label: Text(
                            _coApplicants.isEmpty
                                ? 'Add Co-Applicant'
                                : _coApplicants.length == 1
                                    ? 'Add Second Co-Applicant'
                                    : 'Add Third Co-Applicant',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],

                    // SECTION 8: Application Status & Bank Login
                    _buildSectionHeader('Application Status & Bank Login'),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _status,
                      dropdownColor: AppTheme.obsidianMedium,
                      decoration: const InputDecoration(
                        labelText: 'Lead Status / Action',
                        helperText: 'Select "Login done" when documents are complete and filed to banks/NBFCs.',
                        helperStyle: TextStyle(color: AppTheme.textSecondary),
                      ),
                      items: kLoanLeadStatuses
                          .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _status = val);
                      },
                    ),
                    if (_status.toLowerCase() == 'rejected') ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _rejectionReasonController,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: 'Rejection Reason *',
                          hintText: 'e.g. Low CIBIL, High FOIR, Document mismatch, Negative Property...',
                          alignLabelWithHint: true,
                          prefixIcon: const Icon(Icons.cancel_outlined, color: AppTheme.rubyRed),
                          filled: true,
                          fillColor: AppTheme.rubyRed.withOpacity(0.05),
                        ),
                        validator: (val) {
                          if (_status.toLowerCase() == 'rejected' && (val == null || val.trim().isEmpty)) {
                            return 'Please mention the reason for rejection';
                          }
                          return null;
                        },
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _loginCompanyController,
                            decoration: const InputDecoration(
                              labelText: 'Primary Login Bank / Company Name',
                              hintText: 'e.g. HDFC Bank, SBI',
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: _bankExecutiveController,
                            decoration: const InputDecoration(
                              labelText: 'Primary Bank Executive Name',
                              hintText: 'e.g. Amit Verma',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Simultaneous Multi-Company Login (2+ Banks / Companies)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _isMultiCompanyLogin
                            ? AppTheme.royalGold.withOpacity(0.05)
                            : AppTheme.obsidianLight,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _isMultiCompanyLogin
                              ? AppTheme.royalGold.withOpacity(0.32)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Material(
                            type: MaterialType.transparency,
                            child: SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: _isMultiCompanyLogin,
                              activeColor: AppTheme.royalGold,
                              title: const Text(
                                'Simultaneous Multi-Company Login (2+ Companies/Banks)?',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textPrimary),
                              ),
                              subtitle: const Text(
                                'क्या यह फ़ाइल २ या अधिक अलग-अलग बैंकों/कंपनियों में एक साथ लॉगिन की गई है? हाँ होने पर सभी अतिरिक्त कंपनियों का विवरण जोड़ें।',
                                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                              ),
                              onChanged: (val) {
                                setState(() {
                                  _isMultiCompanyLogin = val;
                                  if (val && _additionalLogins.isEmpty) {
                                    _addAdditionalCompanyLogin();
                                  }
                                });
                              },
                            ),
                          ),
                          if (_isMultiCompanyLogin) ...[
                            const Divider(height: 20),
                            ...List.generate(_additionalLogins.length, (idx) {
                              final ctrls = _additionalLoginCtrls[idx];
                              final statusVal = normalizeLoanLeadStatus(_additionalLogins[idx]['status']?.toString());
                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Additional Login Company #${idx + 1}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: AppTheme.royalGold,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Remove Company',
                                          icon: const Icon(Icons.delete_outline, color: AppTheme.rubyRed, size: 19),
                                          onPressed: () => _removeAdditionalCompanyLogin(idx),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 12,
                                      children: [
                                        SizedBox(
                                          width: ResponsiveUtils.fieldWidth(context, 260),
                                          child: TextFormField(
                                            controller: ctrls['company_name'],
                                            decoration: const InputDecoration(
                                              labelText: 'Bank / NBFC / Company Name *',
                                              hintText: 'e.g. ICICI Bank, Bajaj Finance',
                                              isDense: true,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: ResponsiveUtils.fieldWidth(context, 220),
                                          child: TextFormField(
                                            controller: ctrls['executive_name'],
                                            decoration: const InputDecoration(
                                              labelText: 'Bank Executive Name',
                                              hintText: 'e.g. Rahul Sharma',
                                              isDense: true,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: ResponsiveUtils.fieldWidth(context, 180),
                                          child: TextFormField(
                                            controller: ctrls['executive_mobile'],
                                            keyboardType: TextInputType.phone,
                                            decoration: const InputDecoration(
                                              labelText: 'Executive Mobile',
                                              isDense: true,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: ResponsiveUtils.fieldWidth(context, 190),
                                          child: TextFormField(
                                            controller: ctrls['application_no'],
                                            decoration: const InputDecoration(
                                              labelText: 'Application / Login No.',
                                              isDense: true,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: ResponsiveUtils.fieldWidth(context, 160),
                                          child: TextFormField(
                                            controller: ctrls['login_date'],
                                            decoration: const InputDecoration(
                                              labelText: 'Login Date',
                                              hintText: 'DD/MM/YYYY',
                                              isDense: true,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: ResponsiveUtils.fieldWidth(context, 210),
                                          child: DropdownButtonFormField<String>(
                                            isExpanded: true,
                                            value: statusVal,
                                            decoration: const InputDecoration(
                                              labelText: 'Company Login Status',
                                              isDense: true,
                                            ),
                                            items: kLoanLeadStatuses
                                                .map((s) => DropdownMenuItem(value: s, child: Text(s, overflow: TextOverflow.ellipsis)))
                                                .toList(),
                                            onChanged: (v) {
                                              if (v != null) {
                                                setState(() => _additionalLogins[idx]['status'] = v);
                                              }
                                            },
                                          ),
                                        ),
                                        SizedBox(
                                          width: ResponsiveUtils.fieldWidth(context, 360),
                                          child: TextFormField(
                                            controller: ctrls['remarks'],
                                            decoration: const InputDecoration(
                                              labelText: 'Remarks / Query Details',
                                              isDense: true,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }),
                            OutlinedButton.icon(
                              onPressed: _addAdditionalCompanyLogin,
                              icon: const Icon(Icons.add_business_outlined, size: 18),
                              label: const Text('Add Another Login Company'),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    const Divider(),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        OutlinedButton(
                          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                          child: const Text('Cancel'),
                        ),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _saving ? null : () => _saveLead(goToFinancialFetch: false),
                              icon: const Icon(Icons.save_outlined, size: 18),
                              label: Text(_isEditMode ? 'Save Changes' : 'Save Lead'),
                            ),
                            ElevatedButton.icon(
                              onPressed: _saving ? null : () => _saveLead(goToFinancialFetch: true),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.royalGold,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                              ),
                              icon: _saving
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Icon(Icons.arrow_forward, size: 18),
                              label: const Text('Save & Next → Fetch CIBIL, Bank Statement & ITR'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
