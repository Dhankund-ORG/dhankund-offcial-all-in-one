import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../../theme/app_theme.dart';
import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../cloudflare_r2_service.dart';
import '../../widgets/loan_category_multi_select.dart';
import '../../widgets/senp_income_programs_section.dart';
import '../../widgets/secure_delete_dialog.dart';
import '../../utils/responsive_utils.dart';

class BankerPoliciesPage extends StatefulWidget {
  const BankerPoliciesPage({super.key});

  @override
  State<BankerPoliciesPage> createState() => _BankerPoliciesPageState();
}

class _BankerPoliciesPageState extends State<BankerPoliciesPage> {
  final ApiService _apiService = ApiService();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _policies = [];
  bool _isLoading = true;
  bool _filtersExpanded = true;
  bool _showBackToFiltersBtn = false;
  String _selectedLoanType = 'All';
  String _selectedProductType = 'All';
  String _selectedVertical = 'All';
  String _searchQuery = '';

  final List<String> _loanTypeFilters = [
    'All',
    ...bankPolicyLoanCategories,
  ];

  final List<String> _productTypeFilters = [
    'All',
    'Prime',
    'Affordable',
    'Informal',
  ];

  final List<String> _verticalFilters = [
    'All',
    'DSA',
    'Connector',
    'Direct',
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _loadPolicies();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final show = _scrollController.offset > 220;
    if (show != _showBackToFiltersBtn) {
      setState(() => _showBackToFiltersBtn = show);
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPolicies() async {
    setState(() => _isLoading = true);
    final data = await _apiService.fetchBankPolicies();
    if (mounted) {
      setState(() {
        _policies = data;
        _isLoading = false;
      });
    }
  }

  Future<void> _deletePolicy(Map<String, dynamic> policy) async {
    final id = (policy['id'] ?? '').toString();
    if (id.isEmpty) return;
    final bankName = (policy['bank_name'] ?? 'Bank Policy').toString();
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SecureDeleteDialog(
        title: 'Delete Banker Policy',
        content: 'Are you sure you want to permanently delete the policy for "$bankName"? This action cannot be undone.',
        onDeleteConfirmed: () async {
          await _apiService.deleteBankPolicy(id);
        },
      ),
    );
    if (deleted == true && mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Banker policy deleted securely.'),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );
      _loadPolicies();
    }
  }

  List<Map<String, dynamic>> get _filteredPolicies {
    return _policies.where((p) {
      final matchesType = policyMatchesLoanCategory(p['loan_type'], _selectedLoanType);
      final matchesProduct = policyMatchesProductTier(p, _selectedProductType);
      final matchesVertical = policyMatchesChannelSegment(p, _selectedVertical);
      final matchesSearch = _searchQuery.isEmpty ||
          (p['bank_name']?.toString().toLowerCase().contains(_searchQuery.toLowerCase()) ?? false) ||
          (p['loan_type']?.toString().toLowerCase().contains(_searchQuery.toLowerCase()) ?? false) ||
          (p['banker_name']?.toString().toLowerCase().contains(_searchQuery.toLowerCase()) ?? false) ||
          (p['office_address']?.toString().toLowerCase().contains(_searchQuery.toLowerCase()) ?? false) ||
          (p['l1_manager_name']?.toString().toLowerCase().contains(_searchQuery.toLowerCase()) ?? false) ||
          (p['l2_manager_name']?.toString().toLowerCase().contains(_searchQuery.toLowerCase()) ?? false) ||
          (p['approved_pincodes']?.toString().toLowerCase().contains(_searchQuery.toLowerCase()) ?? false) ||
          (p['special_features']?.toString().toLowerCase().contains(_searchQuery.toLowerCase()) ?? false) ||
          incomeProgramsSearchText(p['income_assessment_programs']).contains(_searchQuery.toLowerCase());
      return matchesType && matchesProduct && matchesVertical && matchesSearch;
    }).toList();
  }

  void _showPolicyDialog({Map<String, dynamic>? existingPolicy}) {
    final isEdit = existingPolicy != null;
    final formKey = GlobalKey<FormState>();

    final bankNameController = TextEditingController(text: existingPolicy?['bank_name'] ?? '');
    final bankerNameController = TextEditingController(text: existingPolicy?['banker_name'] ?? '');
    final bankerMobileController = TextEditingController(text: existingPolicy?['banker_mobile'] ?? '');
    final officeAddressController = TextEditingController(text: existingPolicy?['office_address'] ?? '');
    
    // L1 & L2 Managers
    final l1NameController = TextEditingController(text: existingPolicy?['l1_manager_name'] ?? '');
    final l1MobileController = TextEditingController(text: existingPolicy?['l1_manager_mobile'] ?? '');
    final l2NameController = TextEditingController(text: existingPolicy?['l2_manager_name'] ?? '');
    final l2MobileController = TextEditingController(text: existingPolicy?['l2_manager_mobile'] ?? '');

    // Underwriting & Parameters
    final minCibilController = TextEditingController(text: (existingPolicy?['min_cibil'] ?? 700).toString());
    final minIncomeController = TextEditingController(text: existingPolicy?['min_income'] ?? '₹25,000 / mo');
    final minTicketSizeController = TextEditingController(text: existingPolicy?['min_ticket_size'] ?? '₹1,00,000');
    final maxTicketSizeController = TextEditingController(text: existingPolicy?['max_ticket_size'] ?? (existingPolicy?['max_loan_amount'] ?? '₹50,00,000'));
    final ltvRatioController = TextEditingController(text: existingPolicy?['ltv_ratio'] ?? 'Up to 90% LTV');
    final maxBouncesController = TextEditingController(text: (existingPolicy?['max_allowed_bounces'] ?? 0).toString());
    final geoRadiusController = TextEditingController(text: existingPolicy?['geo_radius'] ?? '50 km radius');
    final approvedPincodesController = TextEditingController(text: existingPolicy?['approved_pincodes'] ?? '');
    final loginFeeController = TextEditingController(text: existingPolicy?['login_fee'] ?? 'Nil');
    String? onePagerPolicyUrl = existingPolicy?['one_pager_policy_url']?.toString();
    bool isUploadingOnePager = false;

    Future<void> pickExcelPincodes() async {
      try {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['xlsx', 'xls', 'csv', 'txt'],
        );
        if (file != null) {
          final bytes = await file.readAsBytes();
          if (bytes.isNotEmpty) {
            final matches = await _apiService.parsePincodesFromFile(bytes);
            if (matches.isNotEmpty) {
              final currentText = approvedPincodesController.text.trim();
              final existingPins = currentText.isNotEmpty
                  ? currentText.split(RegExp(r'[\s,]+')).where((p) => p.isNotEmpty).toSet()
                  : <String>{};
              existingPins.addAll(matches);
              approvedPincodesController.text = existingPins.join(', ');
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Extracted and added ${matches.length} approved pincodes from file!'),
                    backgroundColor: AppTheme.emeraldGreen,
                  ),
                );
              }
            } else {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('No 6-digit pin codes found in the selected file.'),
                    backgroundColor: Colors.orange,
                  ),
                );
              }
            }
          }
        }
      } catch (err) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('File reading error: $err'), backgroundColor: Colors.red),
          );
        }
      }
    }
    final interestRateController = TextEditingController(text: existingPolicy?['interest_rate'] ?? '10.50% - 13.50%');
    final processingFeeController = TextEditingController(text: existingPolicy?['processing_fee'] ?? '1.00%');
    final tatController = TextEditingController(text: existingPolicy?['tat_days'] ?? '3 Days');
    final specialFeaturesController = TextEditingController(text: existingPolicy?['special_features'] ?? '');

    List<String> selectedLoanTypes = existingPolicy != null
        ? parseLoanCategories(existingPolicy['loan_type'])
        : ['Personal Loan'];
    if (selectedLoanTypes.isEmpty) {
      selectedLoanTypes = ['Personal Loan'];
    }
    String vertical = existingPolicy?['vertical'] ?? existingPolicy?['product_type'] ?? 'Prime';
    if (!['Prime', 'Affordable', 'Informal'].contains(vertical)) {
      vertical = 'Prime';
    }
    String productType = vertical;
    String segment = existingPolicy?['segment'] ?? (['DSA', 'Connector', 'Direct'].contains(existingPolicy?['vertical']) ? existingPolicy!['vertical'] : 'DSA');
    String mProfileAllowed = existingPolicy?['m_profile_allowed'] ?? 'YES';

    // Home Loan & Mortgage Loan Exclusive Controllers
    final ageLimitController = TextEditingController(text: existingPolicy?['age_limit'] ?? '21 - 65 Years');
    final foirNormsController = TextEditingController(
      text: existingPolicy?['foir_norms'] ?? '1L-7L: 60% | 7L-10L: 65% | 10L-12L: 70% | >=12L: 75%',
    );
    final existingObligationsController = TextEditingController(
      text: existingPolicy?['existing_obligations'] ?? 'Deducted from net income (>6 months EMI balance counted)',
    );
    final employmentStabilityController = TextEditingController(
      text: existingPolicy?['employment_stability'] ?? 'Min 2 yrs total experience / 1 yr current company',
    );
    final ltvOnPlotController = TextEditingController(
      text: existingPolicy?['ltv_on_plot'] ?? '1L-30L: 90% | 30L-75L: 80% | >=75L: 70%',
    );
    final repaymentTenureController = TextEditingController(
      text: existingPolicy?['repayment_tenure'] ?? 'Up to 30 Years (HL) / 20 Years (LAP)',
    );

    // 13 Property & Collateral Funding Options (YES / NO)
    String roadWindingProperty = existingPolicy?['road_winding_property_funding'] ?? 'YES';
    String gramPanchayatProperty = existingPolicy?['gram_panchayat_property_funding'] ?? 'YES';
    String notaryToRegistry = existingPolicy?['notary_to_registry_funding'] ?? 'YES';
    String gramPanchayatPatta = existingPolicy?['gram_panchayat_patta_funding'] ?? 'YES';
    String dronPatta = existingPolicy?['dron_patta_funding'] ?? 'YES';
    String highestTicketSizeNotary = existingPolicy?['highest_ticket_size_notary'] ?? 'YES';
    String highTensionLine = existingPolicy?['high_tension_line_funding'] ?? 'NO';
    String withoutDiversion = existingPolicy?['without_diversion_property_funding'] ?? 'NO';
    String onlyDiversion = existingPolicy?['only_diversion_property_funding'] ?? 'YES';
    String akvnProperty = existingPolicy?['akvn_property_funding'] ?? 'YES';
    String greenBeltProperty = existingPolicy?['green_belt_property_funding'] ?? 'NO';
    String plotPurchase = existingPolicy?['plot_purchase'] ?? 'YES';
    String plotMortgage = existingPolicy?['plot_mortgage'] ?? 'YES';

    // Home Loan & Mortgage Loan Exclusive: 9 SENP Income Calculation & Surrogate Programs
    final initialIncomePrograms = parseIncomeAssessmentPrograms(
      existingPolicy?['income_assessment_programs'],
      useDefaultsIfEmpty: !isEdit,
    );
    final Map<String, String> incomeProgramAllowed = {
      for (final spec in senpIncomeProgramSpecs)
        spec.key: initialIncomePrograms[spec.key]?['allowed'] ?? 'NO',
    };
    final Map<String, TextEditingController> incomeProgramNormsControllers = {
      for (final spec in senpIncomeProgramSpecs)
        spec.key: TextEditingController(
          text: initialIncomePrograms[spec.key]?['norms'] ?? '',
        ),
    };

    // Personal Loan Specific Policies
    String isSalarySlipRequired = existingPolicy?['is_salary_slip_required'] ?? 'YES';
    String residenceOwnershipType = existingPolicy?['residence_ownership_type'] ?? 'Owned Only';

    // Business Loan Specific Policies
    String businessOwnershipType = existingPolicy?['business_ownership_type'] ?? 'At least One Owned Required';
    String isGstRequired = existingPolicy?['is_gst_required'] ?? 'YES';
    String isItrRequired = existingPolicy?['is_itr_required'] ?? 'YES';
    String isUdyamRequired = existingPolicy?['is_udyam_required'] ?? 'YES';
    String isCurrentAccountRequired = existingPolicy?['is_current_account_required'] ?? 'YES';
    String bankingsConsidered = existingPolicy?['bankings_considered'] ?? '6';

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isHomeOrMortgage = hasHomeOrMortgageCategory(selectedLoanTypes);
            final isPersonalLoan = hasPersonalLoanCategory(selectedLoanTypes);
            final isBusinessLoan = hasBusinessLoanCategory(selectedLoanTypes);
            final isUnsecured = isStrictlyUnsecuredCategories(selectedLoanTypes);

            return AlertDialog(
              backgroundColor: AppTheme.obsidianMedium,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.black.withOpacity(0.08)),
              ),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isEdit ? 'Edit Bank Credit Policy' : 'Add New Bank Policy',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              content: SizedBox(
                width: ResponsiveUtils.dialogWidth(context, 780),
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // SECTION 1: Bank, Product & Vertical Category
                        const Text(
                          '1. BANK, PRODUCT & SOURCING VERTICAL',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.royalGold, letterSpacing: 1.0),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: bankNameController,
                          decoration: const InputDecoration(labelText: 'Bank / NBFC Name *', hintText: 'e.g. HDFC Bank, ICICI Bank'),
                          validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                        ),
                        const SizedBox(height: 14),
                        LoanCategoryMultiSelectField(
                          selectedCategories: selectedLoanTypes,
                          onChanged: (updated) {
                            setDialogState(() {
                              selectedLoanTypes = updated;
                              if (hasHomeOrMortgageCategory(updated) &&
                                  (ltvRatioController.text == 'Up to 90% LTV' || ltvRatioController.text.isEmpty)) {
                                ltvRatioController.text = '1L-30L: 90% | 30L-75L: 80% | >=75L: 70%';
                              }
                            });
                          },
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                isExpanded: true,
                                value: vertical,
                                dropdownColor: AppTheme.obsidianMedium,
                                decoration: const InputDecoration(
                                  labelText: 'Vertical *',
                                  helperText: 'Prime / Affordable / Informal',
                                  helperStyle: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'Prime', child: Text('Prime (Standard Tier-1)')),
                                  DropdownMenuItem(value: 'Affordable', child: Text('Affordable (Sub-Prime / Low Ticket)')),
                                  DropdownMenuItem(value: 'Informal', child: Text('Informal (Cash / Surrogate Segment)')),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setDialogState(() {
                                      vertical = val;
                                      productType = val;
                                    });
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                isExpanded: true,
                                value: segment,
                                dropdownColor: AppTheme.obsidianMedium,
                                decoration: const InputDecoration(
                                  labelText: 'Segment *',
                                  helperText: 'DSA / Connector / Direct',
                                  helperStyle: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'DSA', child: Text('DSA Channel')),
                                  DropdownMenuItem(value: 'Connector', child: Text('Connector Network')),
                                  DropdownMenuItem(value: 'Direct', child: Text('Direct / Branch Walk-in')),
                                ],
                                onChanged: (val) {
                                  if (val != null) setDialogState(() => segment = val);
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // SECTION 2: Officer & Management Escalation Hierarchy (L1 / L2) & Office Address
                        const Text(
                          '2. OFFICER, OFFICE ADDRESS & ESCALATION HIERARCHY (L1 / L2)',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.royalGold, letterSpacing: 1.0),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: bankerNameController,
                                decoration: const InputDecoration(labelText: 'Primary Bank Officer Name *', hintText: 'e.g. Amit Verma (SM/Sales)'),
                                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: TextFormField(
                                controller: bankerMobileController,
                                decoration: const InputDecoration(labelText: 'Primary Officer Mobile *', hintText: '+91 98765 43210'),
                                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: officeAddressController,
                          decoration: const InputDecoration(
                            labelText: 'Bank Office Address / Branch Location',
                            hintText: 'e.g. 4th Floor, Trade Tower, AB Road, Vijay Nagar, Indore (M.P.)',
                            prefixIcon: Icon(Icons.business_outlined, size: 20),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: l1NameController,
                                decoration: const InputDecoration(labelText: 'L1 Manager Name (Team Lead / Cluster Head)', hintText: 'e.g. Rakesh Mehra'),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: TextFormField(
                                controller: l1MobileController,
                                decoration: const InputDecoration(labelText: 'L1 Manager Mobile Number', hintText: '+91 98221 00112'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: l2NameController,
                                decoration: const InputDecoration(labelText: 'L2 Manager Name (Area / Zonal Head)', hintText: 'e.g. Siddharth Rao'),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: TextFormField(
                                controller: l2MobileController,
                                decoration: const InputDecoration(labelText: 'L2 Manager Mobile Number', hintText: '+91 99334 55667'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // SECTION 3: Underwriting & Operational Eligibility (Min/Max Ticket, LTV, M Profile)
                        const Text(
                          '3. UNDERWRITING CRITERIA, TICKET SIZE, LTV & M PROFILE',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.royalGold, letterSpacing: 1.0),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: minTicketSizeController,
                                decoration: const InputDecoration(labelText: 'Min. Loan Ticket Size *', hintText: 'e.g. ₹1,00,000'),
                                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: TextFormField(
                                controller: maxTicketSizeController,
                                decoration: const InputDecoration(labelText: 'Max. Loan Ticket Size *', hintText: 'e.g. ₹50,00,000'),
                                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (!isUnsecured) ...[
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: ltvRatioController,
                                  decoration: const InputDecoration(
                                    labelText: 'LTV (Loan to Value Ratio) *',
                                    hintText: 'e.g. Up to 90% LTV',
                                    helperText: 'For Property / LAP / Home Loans',
                                    helperStyle: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  value: mProfileAllowed,
                                  dropdownColor: AppTheme.obsidianMedium,
                                  decoration: const InputDecoration(
                                    labelText: 'M Profile Funding *',
                                    helperText: 'Muslim / Minority community loan policy',
                                    helperStyle: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                  ),
                                  items: const [
                                    DropdownMenuItem(value: 'YES', child: Text('YES - M Profile Funded')),
                                    DropdownMenuItem(value: 'NO', child: Text('NO - M Profile Restricted')),
                                  ],
                                  onChanged: (val) {
                                    if (val != null) setDialogState(() => mProfileAllowed = val);
                                  },
                                ),
                              ),
                            ],
                          ),
                        ] else ...[
                          DropdownButtonFormField<String>(
                            isExpanded: true,
                            value: mProfileAllowed,
                            dropdownColor: AppTheme.obsidianMedium,
                            decoration: const InputDecoration(
                              labelText: 'M Profile Funding *',
                              helperText: 'Muslim / Minority community loan policy',
                              helperStyle: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'YES', child: Text('YES - M Profile Funded')),
                              DropdownMenuItem(value: 'NO', child: Text('NO - M Profile Restricted')),
                            ],
                            onChanged: (val) {
                              if (val != null) setDialogState(() => mProfileAllowed = val);
                            },
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: minCibilController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Minimum CIBIL Cutoff *', hintText: 'e.g. 700'),
                                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: TextFormField(
                                controller: minIncomeController,
                                decoration: const InputDecoration(labelText: 'Min Income / Turnover *', hintText: '₹25,000 / mo or ₹30 Lakh / yr'),
                                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: TextFormField(
                                controller: maxBouncesController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Max Allowed Bounces (in case of BALANCE TRANSFER) *',
                                  hintText: '0, 1 or 2',
                                  helperText: 'in case of BALANCE TRANSFER',
                                  helperStyle: TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                                ),
                                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                controller: geoRadiusController,
                                decoration: const InputDecoration(labelText: 'Geo Location (Surrounding Coverage) *', hintText: 'e.g. Up to 50 km from city'),
                                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: approvedPincodesController,
                                          maxLines: 1,
                                          decoration: const InputDecoration(
                                            labelText: 'Approved Locations Pin code',
                                            hintText: 'e.g. 452001, 452010 (Manual or Excel)',
                                            prefixIcon: Icon(Icons.pin_drop_outlined, color: AppTheme.royalGold, size: 18),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      ElevatedButton.icon(
                                        onPressed: pickExcelPincodes,
                                        icon: const Icon(Icons.upload_file, size: 16),
                                        label: const Text('Excel / CSV'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppTheme.royalGold,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    '💡 Enter 6-digit pin codes manually or upload Excel (.xlsx, .xls) / CSV file.',
                                    style: TextStyle(fontSize: 10, color: AppTheme.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: loginFeeController,
                                decoration: const InputDecoration(labelText: 'Bank Login Fee *', hintText: 'e.g. ₹2,500 + GST or Nil'),
                                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: TextFormField(
                                controller: processingFeeController,
                                decoration: const InputDecoration(labelText: 'Processing Fee Policy', hintText: 'e.g. 0.99% flat or ₹3,000 promo'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: interestRateController,
                                decoration: const InputDecoration(labelText: 'Interest Rate Range', hintText: 'e.g. 10.25% - 13.50%'),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: TextFormField(
                                controller: tatController,
                                decoration: const InputDecoration(labelText: 'Approval TAT', hintText: 'e.g. 2 Days'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: AppTheme.royalGold.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.royalGold.withOpacity(0.25)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.description_outlined, color: AppTheme.royalGold, size: 22),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Upload One Pager Policy',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textPrimary),
                                    ),
                                    Text(
                                      (onePagerPolicyUrl != null && onePagerPolicyUrl!.isNotEmpty)
                                          ? 'Attached: ${onePagerPolicyUrl!.split('/').last}'
                                          : 'Attach official 1-pager policy circular / matrix (PDF, Image, Doc)',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: (onePagerPolicyUrl != null && onePagerPolicyUrl!.isNotEmpty)
                                            ? AppTheme.emeraldGreen
                                            : AppTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: isUploadingOnePager
                                    ? null
                                    : () async {
                                        final file = await FilePicker.pickFile(
                                          type: FileType.custom,
                                          allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'docx'],
                                        );
                                        if (file != null) {
                                          setDialogState(() => isUploadingOnePager = true);
                                          final bytes = await file.readAsBytes();
                                          final url = await CloudflareR2Service().uploadDocument(
                                            'one_pager_${DateTime.now().millisecondsSinceEpoch}_${file.name}',
                                            bytes,
                                          );
                                          setDialogState(() {
                                            isUploadingOnePager = false;
                                            if (url != null) onePagerPolicyUrl = url;
                                          });
                                        }
                                      },
                                icon: isUploadingOnePager
                                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Icon(Icons.cloud_upload_outlined, size: 16),
                                label: Text(
                                  isUploadingOnePager
                                      ? 'Uploading...'
                                      : ((onePagerPolicyUrl != null && onePagerPolicyUrl!.isNotEmpty)
                                          ? 'Replace One Pager Policy'
                                          : 'Upload One Pager Policy'),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.royalGold,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: specialFeaturesController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Special Guidelines / Key Underwriting Highlights',
                            alignLabelWithHint: true,
                            hintText: 'e.g. Immediate digital sanction for Super-A companies, no property verification for loans < ₹30L, banking surrogate program active.',
                          ),
                        ),

                        // SECTION 4: HOME & MORTGAGE LOAN EXCLUSIVE POLICIES (क्रेडिट एवं प्रॉपर्टी नियम)
                        if (isHomeOrMortgage) ...[
                          const SizedBox(height: 24),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.royalGold.withOpacity(0.04),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppTheme.royalGold.withOpacity(0.25)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.home_work_outlined, color: AppTheme.royalGold, size: 20),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '4. HOME & MORTGAGE LOAN EXCLUSIVE POLICIES (अंडरराइटिंग एवं प्रॉपर्टी मानदंड)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.royalGold,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),

                                // Age Limit & Repayment Tenure
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: ageLimitController,
                                        decoration: const InputDecoration(
                                          labelText: 'Age Limit (आयु सीमा) *',
                                          hintText: 'e.g. 21 - 65 Years',
                                          helperText: 'Applicant age limit at loan maturity',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: TextFormField(
                                        controller: repaymentTenureController,
                                        decoration: const InputDecoration(
                                          labelText: 'Repayment Tenure (पुनर्भुगतान अवधि) *',
                                          hintText: 'e.g. Up to 30 Years (HL) / 20 Years (LAP)',
                                          helperText: 'Max allowable loan tenure',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),

                                // Income ratio (FOIR)
                                TextFormField(
                                  controller: foirNormsController,
                                  decoration: const InputDecoration(
                                    labelText: 'Income Ratio (FOIR) *',
                                    hintText: '1L-7L: 60% | 7L-10L: 65% | 10L-12L: 70% | >=12L: 75%',
                                    helperText: 'Norms: 1L-7L = 60%, 7L-10L = 65%, 10L-12L = 70%, 12L & above = 75%',
                                  ),
                                ),
                                const SizedBox(height: 16),

                                // Existing Obligations & Employment Stability
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: existingObligationsController,
                                        decoration: const InputDecoration(
                                          labelText: 'Existing Obligations (मौजूदा देनदारियां) *',
                                          hintText: 'e.g. Deducted from net income (>6 months EMI)',
                                          helperText: 'Obligation treatment in FOIR calculation',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: TextFormField(
                                        controller: employmentStabilityController,
                                        decoration: const InputDecoration(
                                          labelText: 'Employment Stability Requirement *',
                                          hintText: 'e.g. Min 2 yrs total / 1 yr current company',
                                          helperText: 'Job or business vintage requirement',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),

                                // LTV on Plot
                                TextFormField(
                                  controller: ltvOnPlotController,
                                  decoration: const InputDecoration(
                                    labelText: 'LTV on Plot (प्लॉट पर LTV अनुपात) *',
                                    hintText: '1L-30L: 90%/80%/70% | 30L-75L: 90%/80%/70% | >=75L: 90%/80%/70%',
                                    helperText: '1L-30L = 90%/80%/70% LTV, 30L-75L = 90%/80%/70% LTV, 75L+ = 90%/80%/70% LTV',
                                  ),
                                ),
                                const SizedBox(height: 20),

                                // SENP Income Calculation & Surrogate Programs (Home Loan & Mortgage Loan Exclusive)
                                SenpIncomeProgramsEditor(
                                  allowedState: incomeProgramAllowed,
                                  normsControllers: incomeProgramNormsControllers,
                                  onAllowedChanged: (key, allowed) {
                                    setDialogState(() {
                                      incomeProgramAllowed[key] = allowed;
                                    });
                                  },
                                ),
                                const SizedBox(height: 20),

                                // 13 Property Funding Options (Yes/No)
                                const Text(
                                  'PROPERTY & COLLATERAL FUNDING PERMISSIONS (संपत्ति एवं पट्टा फंडिंग नियम)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white70,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                const SizedBox(height: 12),

                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Road winding property funding',
                                        hindiLabel: 'रोड वाइंडिंग संपत्ति फंडिंग',
                                        value: roadWindingProperty,
                                        onChanged: (v) => setDialogState(() => roadWindingProperty = v ?? 'YES'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Gram panchayat property funding',
                                        hindiLabel: 'ग्राम पंचायत संपत्ति फंडिंग',
                                        value: gramPanchayatProperty,
                                        onChanged: (v) => setDialogState(() => gramPanchayatProperty = v ?? 'YES'),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Notry to registry funding',
                                        hindiLabel: 'नोटरी से रजिस्ट्री फंडिंग',
                                        value: notaryToRegistry,
                                        onChanged: (v) => setDialogState(() => notaryToRegistry = v ?? 'YES'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Gram panchayat patta funding',
                                        hindiLabel: 'ग्राम पंचायत पट्टा फंडिंग',
                                        value: gramPanchayatPatta,
                                        onChanged: (v) => setDialogState(() => gramPanchayatPatta = v ?? 'YES'),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Dron patta funding',
                                        hindiLabel: 'ड्रोन पट्टा फंडिंग',
                                        value: dronPatta,
                                        onChanged: (v) => setDialogState(() => dronPatta = v ?? 'YES'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Highest ticket size for notry property',
                                        hindiLabel: 'नोटरी प्रॉपर्टी अधिकतम टिकट साइज',
                                        value: highestTicketSizeNotary,
                                        onChanged: (v) => setDialogState(() => highestTicketSizeNotary = v ?? 'YES'),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Property under HIGH tension line funding',
                                        hindiLabel: 'हाई टेंशन लाइन के नीचे संपत्ति फंडिंग',
                                        value: highTensionLine,
                                        onChanged: (v) => setDialogState(() => highTensionLine = v ?? 'NO'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Without diversion property funding',
                                        hindiLabel: 'बिना डायवर्जन संपत्ति फंडिंग',
                                        value: withoutDiversion,
                                        onChanged: (v) => setDialogState(() => withoutDiversion = v ?? 'NO'),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Only diversion property funding',
                                        hindiLabel: 'केवल डायवर्जन संपत्ति फंडिंग',
                                        value: onlyDiversion,
                                        onChanged: (v) => setDialogState(() => onlyDiversion = v ?? 'YES'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'AKVN Property funding',
                                        hindiLabel: 'AKVN संपत्ति फंडिंग',
                                        value: akvnProperty,
                                        onChanged: (v) => setDialogState(() => akvnProperty = v ?? 'YES'),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Green belt property funding',
                                        hindiLabel: 'ग्रीन बेल्ट संपत्ति फंडिंग',
                                        value: greenBeltProperty,
                                        onChanged: (v) => setDialogState(() => greenBeltProperty = v ?? 'NO'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Plot purchase',
                                        hindiLabel: 'प्लॉट खरीद फंडिंग',
                                        value: plotPurchase,
                                        onChanged: (v) => setDialogState(() => plotPurchase = v ?? 'YES'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'Plot mortgage',
                                        hindiLabel: 'प्लॉट बंधक / मॉर्टगेज',
                                        value: plotMortgage,
                                        onChanged: (v) => setDialogState(() => plotMortgage = v ?? 'YES'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],

                        // SECTION: PERSONAL LOAN EXCLUSIVE POLICIES (पर्सनल लोन अंडरराइटिंग मानदंड)
                        if (isPersonalLoan) ...[
                          const SizedBox(height: 24),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.blueAccent.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.25)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.person_pin_outlined, color: Colors.blueAccent, size: 20),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '4. PERSONAL LOAN EXCLUSIVE POLICIES (पर्सनल लोन अंडरराइटिंग मानदंड)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.blueAccent,
                                          letterSpacing: 0.8,
                                        ),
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
                                        value: isSalarySlipRequired,
                                        dropdownColor: AppTheme.obsidianMedium,
                                        decoration: const InputDecoration(
                                          labelText: 'Is Salary Slip Required? *',
                                          helperText: 'सैलरी स्लिप की अनिवार्यता',
                                          helperStyle: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                        ),
                                        items: const [
                                          DropdownMenuItem(value: 'YES', child: Text('YES - Salary Slip Mandatory (अनिवार्य)')),
                                          DropdownMenuItem(value: 'NO', child: Text('NO - Banking / Surrogate Program Allowed (आवश्यक नहीं)')),
                                        ],
                                        onChanged: (val) {
                                          if (val != null) setDialogState(() => isSalarySlipRequired = val);
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        isExpanded: true,
                                        value: residenceOwnershipType,
                                        dropdownColor: AppTheme.obsidianMedium,
                                        decoration: const InputDecoration(
                                          labelText: 'Customer Residence Status *',
                                          helperText: 'निवास स्वामित्व आवश्यकता',
                                          helperStyle: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                        ),
                                        items: const [
                                          DropdownMenuItem(value: 'Owned Only', child: Text('Owned Only Required (केवल खुद का मकान)')),
                                          DropdownMenuItem(value: 'Rented Allowed', child: Text('Rented Allowed (किरायेदार भी मान्य)')),
                                        ],
                                        onChanged: (val) {
                                          if (val != null) setDialogState(() => residenceOwnershipType = val);
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],

                        // SECTION: BUSINESS LOAN EXCLUSIVE POLICIES (बिजनेस लोन अंडरराइटिंग एवं बैंकिंग मानदंड)
                        if (isBusinessLoan) ...[
                          const SizedBox(height: 24),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.emeraldGreen.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppTheme.emeraldGreen.withValues(alpha: 0.25)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.storefront_outlined, color: AppTheme.emeraldGreen, size: 20),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '4. BUSINESS LOAN EXCLUSIVE POLICIES (बिजनेस लोन अंडरराइटिंग एवं बैंकिंग मानदंड)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.emeraldGreen,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),

                                // Residence / Business Ownership & Bankings Considered
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: DropdownButtonFormField<String>(
                                        isExpanded: true,
                                        value: businessOwnershipType,
                                        dropdownColor: AppTheme.obsidianMedium,
                                        decoration: const InputDecoration(
                                          labelText: 'Residence / Business Ownership *',
                                          helperText: 'निवास या व्यवसाय स्वामित्व मानदंड',
                                          helperStyle: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                        ),
                                        items: const [
                                          DropdownMenuItem(
                                            value: 'At least One Owned Required',
                                            child: Text('At least One Owned Required (Residence or Office - 1 खुद का)'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'Both Rented Allowed',
                                            child: Text('Both Rented Allowed (दोनों किराये पर भी मान्य)'),
                                          ),
                                        ],
                                        onChanged: (val) {
                                          if (val != null) setDialogState(() => businessOwnershipType = val);
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      flex: 2,
                                      child: DropdownButtonFormField<String>(
                                        isExpanded: true,
                                        value: bankingsConsidered,
                                        dropdownColor: AppTheme.obsidianMedium,
                                        decoration: const InputDecoration(
                                          labelText: 'Bankings Considered *',
                                          helperText: '(in case of banking surrogate income program)',
                                          helperStyle: TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                                        ),
                                        items: const [
                                          DropdownMenuItem(value: '1', child: Text('1 Month Banking')),
                                          DropdownMenuItem(value: '2', child: Text('2 Months Banking')),
                                          DropdownMenuItem(value: '3', child: Text('3 Months Banking')),
                                          DropdownMenuItem(value: '4', child: Text('4 Months Banking')),
                                          DropdownMenuItem(value: '5', child: Text('5 Months Banking')),
                                          DropdownMenuItem(value: '6', child: Text('6 Months Banking')),
                                          DropdownMenuItem(value: '6+', child: Text('6+ Months Banking')),
                                        ],
                                        onChanged: (val) {
                                          if (val != null) setDialogState(() => bankingsConsidered = val);
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),

                                // 4 Compliance & Document Check Dropdowns (GST, ITR, Udyam, Current Account)
                                const Text(
                                  'REGISTRATION & BANKING CRITERIA (अनिवार्य दस्तावेज एवं खाता आवश्यकता):',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.textSecondary,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'IS GST REQUIRED? *',
                                        hindiLabel: 'GST रजिस्ट्रेशन अनिवार्य',
                                        value: isGstRequired,
                                        onChanged: (v) => setDialogState(() => isGstRequired = v ?? 'YES'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'IS ITR REQUIRED? *',
                                        hindiLabel: 'ITR रिटर्न अनिवार्य',
                                        value: isItrRequired,
                                        onChanged: (v) => setDialogState(() => isItrRequired = v ?? 'YES'),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'IS UDYAM REQUIRED? *',
                                        hindiLabel: 'उद्यम आधार अनिवार्य',
                                        value: isUdyamRequired,
                                        onChanged: (v) => setDialogState(() => isUdyamRequired = v ?? 'YES'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _buildPropertyYesNoField(
                                        label: 'CURRENT A/C REQUIRED? *',
                                        hindiLabel: 'करंट अकाउंट अनिवार्य',
                                        value: isCurrentAccountRequired,
                                        onChanged: (v) => setDialogState(() => isCurrentAccountRequired = v ?? 'YES'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await _apiService.saveBankPolicy(
                      docId: existingPolicy?['id'],
                      bankName: bankNameController.text.trim(),
                      bankerName: bankerNameController.text.trim(),
                      bankerMobile: bankerMobileController.text.trim(),
                      officeAddress: officeAddressController.text.trim().isNotEmpty ? officeAddressController.text.trim() : null,
                      l1ManagerName: l1NameController.text.trim().isNotEmpty ? l1NameController.text.trim() : null,
                      l1ManagerMobile: l1MobileController.text.trim().isNotEmpty ? l1MobileController.text.trim() : null,
                      l2ManagerName: l2NameController.text.trim().isNotEmpty ? l2NameController.text.trim() : null,
                      l2ManagerMobile: l2MobileController.text.trim().isNotEmpty ? l2MobileController.text.trim() : null,
                      loanType: serializeLoanCategories(selectedLoanTypes),
                      productType: productType,
                      vertical: vertical,
                      segment: segment,
                      minCibil: int.tryParse(minCibilController.text.trim()) ?? 700,
                      minIncome: minIncomeController.text.trim(),
                      minTicketSize: minTicketSizeController.text.trim(),
                      maxTicketSize: maxTicketSizeController.text.trim(),
                      ltvRatio: isUnsecured ? null : (ltvRatioController.text.trim().isNotEmpty ? ltvRatioController.text.trim() : null),
                      ltvOnPlot: isHomeOrMortgage && ltvOnPlotController.text.trim().isNotEmpty ? ltvOnPlotController.text.trim() : null,
                      mProfileAllowed: mProfileAllowed,
                      maxAllowedBounces: int.tryParse(maxBouncesController.text.trim()) ?? 0,
                      geoRadius: geoRadiusController.text.trim(),
                      approvedPincodes: approvedPincodesController.text.trim(),
                      onePagerPolicyUrl: onePagerPolicyUrl,
                      loginFee: loginFeeController.text.trim(),
                      interestRate: interestRateController.text.trim(),
                      processingFee: processingFeeController.text.trim(),
                      specialFeatures: specialFeaturesController.text.trim(),
                      tatDays: tatController.text.trim(),
                      ageLimit: isHomeOrMortgage && ageLimitController.text.trim().isNotEmpty ? ageLimitController.text.trim() : null,
                      foirNorms: isHomeOrMortgage && foirNormsController.text.trim().isNotEmpty ? foirNormsController.text.trim() : null,
                      existingObligations: isHomeOrMortgage && existingObligationsController.text.trim().isNotEmpty ? existingObligationsController.text.trim() : null,
                      employmentStability: isHomeOrMortgage && employmentStabilityController.text.trim().isNotEmpty ? employmentStabilityController.text.trim() : null,
                      repaymentTenure: isHomeOrMortgage && repaymentTenureController.text.trim().isNotEmpty ? repaymentTenureController.text.trim() : null,
                      roadWindingPropertyFunding: isHomeOrMortgage ? roadWindingProperty : null,
                      gramPanchayatPropertyFunding: isHomeOrMortgage ? gramPanchayatProperty : null,
                      notaryToRegistryFunding: isHomeOrMortgage ? notaryToRegistry : null,
                      gramPanchayatPattaFunding: isHomeOrMortgage ? gramPanchayatPatta : null,
                      dronPattaFunding: isHomeOrMortgage ? dronPatta : null,
                      highestTicketSizeNotary: isHomeOrMortgage ? highestTicketSizeNotary : null,
                      highTensionLineFunding: isHomeOrMortgage ? highTensionLine : null,
                      withoutDiversionPropertyFunding: isHomeOrMortgage ? withoutDiversion : null,
                      onlyDiversionPropertyFunding: isHomeOrMortgage ? onlyDiversion : null,
                      akvnPropertyFunding: isHomeOrMortgage ? akvnProperty : null,
                      greenBeltPropertyFunding: isHomeOrMortgage ? greenBeltProperty : null,
                      plotPurchase: isHomeOrMortgage ? plotPurchase : null,
                      plotMortgage: isHomeOrMortgage ? plotMortgage : null,
                      incomeAssessmentPrograms: isHomeOrMortgage
                          ? serializeIncomeAssessmentPrograms({
                              for (final spec in senpIncomeProgramSpecs)
                                spec.key: {
                                  'allowed': incomeProgramAllowed[spec.key] ?? 'NO',
                                  'norms': incomeProgramNormsControllers[spec.key]?.text.trim() ?? '',
                                },
                            })
                          : null,
                      isSalarySlipRequired: isPersonalLoan ? isSalarySlipRequired : null,
                      residenceOwnershipType: isPersonalLoan ? residenceOwnershipType : null,
                      businessOwnershipType: isBusinessLoan ? businessOwnershipType : null,
                      isGstRequired: isBusinessLoan ? isGstRequired : null,
                      isItrRequired: isBusinessLoan ? isItrRequired : null,
                      isUdyamRequired: isBusinessLoan ? isUdyamRequired : null,
                      isCurrentAccountRequired: isBusinessLoan ? isCurrentAccountRequired : null,
                      bankingsConsidered: isBusinessLoan ? bankingsConsidered : null,
                    );

                    if (!mounted) return;
                    Navigator.of(context).pop();
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(isEdit ? 'Bank policy updated successfully!' : 'Bank policy created successfully!'),
                        backgroundColor: AppTheme.emeraldGreen,
                      ),
                    );
                    await _loadPolicies();
                    } catch (e) {
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text('Could not save policy: $e'),
                          backgroundColor: AppTheme.rubyRed,
                        ),
                      );
                    }
                  },
                  child: Text(isEdit ? 'Save Changes' : 'Create Policy'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredPolicies;
    final summary = computeBankPolicySummary(filtered);

    return Stack(
      children: [
        CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Header, Summary Stats & Filter Bar scroll up automatically
            // as the user scrolls down so bank policy cards are clearly visible.
            SliverPadding(
              padding: ResponsiveUtils.isMobile(context)
                  ? const EdgeInsets.fromLTRB(12, 12, 12, 10)
                  : const EdgeInsets.fromLTRB(24, 24, 24, 16),
              sliver: SliverToBoxAdapter(
                child: Builder(builder: (context) {
                  final isMobile = ResponsiveUtils.isMobile(context);
                  final actionButtons = Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _filtersExpanded = !_filtersExpanded),
                        icon: Icon(_filtersExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 18),
                        label: Text(_filtersExpanded ? 'Hide Filters' : 'Show Filters'),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => _showPolicyDialog(),
                        icon: const Icon(Icons.add),
                        label: const Text('Add Bank Policy'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.royalGold,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      IconButton(
                        onPressed: _loadPolicies,
                        icon: const Icon(Icons.refresh, color: AppTheme.royalGold),
                        tooltip: 'Refresh Policies',
                      ),
                    ],
                  );
                  return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Header & Actions
                    if (isMobile) ...[
                      const Row(
                        children: [
                          Icon(Icons.policy_outlined, color: PolicyPalette.primaryFg, size: 22),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Banker Credit Policies Hub',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Live lending criteria, LTV norms, M-Profile eligibility, Min/Max ticket sizes & manager hierarchy from partner banks.',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      actionButtons,
                    ] else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.policy_outlined, color: PolicyPalette.primaryFg, size: 28),
                                  SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Banker Credit Policies Hub',
                                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 6),
                              Text(
                                'Live lending criteria, LTV norms, M-Profile eligibility, Min/Max ticket sizes & manager hierarchy from partner banks.',
                                style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        actionButtons,
                      ],
                    ),
                    if (_filtersExpanded) ...[
                      SizedBox(height: isMobile ? 12 : 20),

                      // Live Dynamic Overview Statistics Row (updates with live data & active filters)
                      if (isMobile)
                        Column(
                          children: [
                            Row(
                              children: [
                                _buildMetricCard(
                                  icon: Icons.account_balance,
                                  title: 'Partner Banks Active',
                                  value: summary.activeBanksLabel,
                                  subtitle: summary.activeBanksSubtitle,
                                  color: PolicyPalette.primaryFg,
                                ),
                                const SizedBox(width: 8),
                                _buildMetricCard(
                                  icon: Icons.pie_chart_outline,
                                  title: 'Max Property LTV',
                                  value: summary.maxLtvLabel,
                                  subtitle: summary.maxLtvSubtitle,
                                  color: PolicyPalette.positiveFg,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                _buildMetricCard(
                                  icon: Icons.people_outline,
                                  title: 'M-Profile Coverage',
                                  value: summary.mProfileLabel,
                                  subtitle: summary.mProfileSubtitle,
                                  color: PolicyPalette.infoFg,
                                ),
                                const SizedBox(width: 8),
                                _buildMetricCard(
                                  icon: Icons.currency_rupee,
                                  title: 'Ticket Sizes Supported',
                                  value: summary.ticketRangeLabel,
                                  subtitle: summary.ticketRangeSubtitle,
                                  color: PolicyPalette.neutralFg,
                                ),
                              ],
                            ),
                          ],
                        )
                      else
                      Row(
                        children: [
                          _buildMetricCard(
                            icon: Icons.account_balance,
                            title: 'Partner Banks Active',
                            value: summary.activeBanksLabel,
                            subtitle: summary.activeBanksSubtitle,
                            color: PolicyPalette.primaryFg,
                          ),
                          const SizedBox(width: 16),
                          _buildMetricCard(
                            icon: Icons.pie_chart_outline,
                            title: 'Max Property LTV',
                            value: summary.maxLtvLabel,
                            subtitle: summary.maxLtvSubtitle,
                            color: PolicyPalette.positiveFg,
                          ),
                          const SizedBox(width: 16),
                          _buildMetricCard(
                            icon: Icons.people_outline,
                            title: 'M-Profile Coverage',
                            value: summary.mProfileLabel,
                            subtitle: summary.mProfileSubtitle,
                            color: PolicyPalette.infoFg,
                          ),
                          const SizedBox(width: 16),
                          _buildMetricCard(
                            icon: Icons.currency_rupee,
                            title: 'Ticket Sizes Supported',
                            value: summary.ticketRangeLabel,
                            subtitle: summary.ticketRangeSubtitle,
                            color: PolicyPalette.neutralFg,
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Filter and Search Bar
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 46,
                                  child: TextField(
                                    controller: _searchController,
                                    decoration: InputDecoration(
                                      hintText: 'Search by Bank, Officer, Office Address, L1/L2 Manager, or keywords...',
                                      prefixIcon: const Icon(Icons.search, size: 20, color: AppTheme.textSecondary),
                                      filled: true,
                                      fillColor: AppTheme.obsidianMedium,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: PolicyPalette.cardBorder)),
                                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: PolicyPalette.cardBorder)),
                                    ),
                                    onChanged: (val) => setState(() => _searchQuery = val),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 16,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              // Loan Category Chips
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text('Category: ', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.bold)),
                                  ..._loanTypeFilters.map((type) {
                                    final isSelected = _selectedLoanType == type;
                                    return ChoiceChip(
                                      label: Text(type),
                                      selected: isSelected,
                                      selectedColor: PolicyPalette.primaryFg,
                                      backgroundColor: AppTheme.obsidianMedium,
                                      side: BorderSide(color: isSelected ? PolicyPalette.primaryFg : PolicyPalette.cardBorder),
                                      labelStyle: TextStyle(
                                        color: isSelected ? Colors.white : PolicyPalette.neutralFg,
                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                        fontSize: 11,
                                      ),
                                      onSelected: (selected) {
                                        if (selected) setState(() => _selectedLoanType = type);
                                      },
                                    );
                                  }),
                                ],
                              ),

                              // Product Tier Chips
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text('Product: ', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.bold)),
                                  ..._productTypeFilters.map((pType) {
                                    final isSelected = _selectedProductType == pType;
                                    return ChoiceChip(
                                      label: Text(pType),
                                      selected: isSelected,
                                      selectedColor: PolicyPalette.infoFg,
                                      backgroundColor: AppTheme.obsidianMedium,
                                      side: BorderSide(color: isSelected ? PolicyPalette.infoFg : PolicyPalette.cardBorder),
                                      labelStyle: TextStyle(
                                        color: isSelected ? Colors.white : PolicyPalette.neutralFg,
                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                        fontSize: 11,
                                      ),
                                      onSelected: (selected) {
                                        if (selected) setState(() => _selectedProductType = pType);
                                      },
                                    );
                                  }),
                                ],
                              ),

                              // Segment / Channel Chips
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text('Segment: ', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.bold)),
                                  ..._verticalFilters.map((v) {
                                    final isSelected = _selectedVertical == v;
                                    return ChoiceChip(
                                      label: Text(v),
                                      selected: isSelected,
                                      selectedColor: PolicyPalette.neutralFg,
                                      backgroundColor: AppTheme.obsidianMedium,
                                      side: BorderSide(color: isSelected ? PolicyPalette.neutralFg : PolicyPalette.cardBorder),
                                      labelStyle: TextStyle(
                                        color: isSelected ? Colors.white : PolicyPalette.neutralFg,
                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                        fontSize: 11,
                                      ),
                                      onSelected: (selected) {
                                        if (selected) setState(() => _selectedVertical = v);
                                      },
                                    );
                                  }),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ],
                );
                }),
              ),
            ),

            // Policies Cards Grid / List
            if (_isLoading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator(color: AppTheme.royalGold)),
              )
            else if (filtered.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text('No bank policies match your filters.', style: TextStyle(color: AppTheme.textSecondary))),
              )
            else if (ResponsiveUtils.isCompact(context))
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final policy = filtered[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildPolicyCard(policy, isCompactList: true),
                      );
                    },
                    childCount: filtered.length,
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 1.22,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final policy = filtered[index];
                      return _buildPolicyCard(policy);
                    },
                    childCount: filtered.length,
                  ),
                ),
              ),
          ],
        ),
        if (_showBackToFiltersBtn)
          Positioned(
            right: 24,
            bottom: 24,
            child: FloatingActionButton.extended(
              heroTag: 'banker_policies_back_to_filters',
              onPressed: () {
                _scrollController.animateTo(
                  0,
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOutCubic,
                );
              },
              backgroundColor: AppTheme.royalGold,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.filter_list, size: 18),
              label: const Text('Back to Filters'),
            ),
          ),
      ],
    );
  }

  Widget _buildMetricCard({
    required IconData icon,
    required String title,
    required String value,
    required String subtitle,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: AppTheme.glassDecoration(),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: color.withOpacity(0.3)),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: AppTheme.textPrimary)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPolicyCard(Map<String, dynamic> policy, {bool isCompactList = false}) {
    final minCibil = policy['min_cibil'] ?? 700;
    final maxBounces = policy['max_allowed_bounces'] ?? 0;
    final productType = (policy['product_type'] ?? policy['vertical'] ?? 'Prime').toString();
    final vertical = (policy['vertical'] ?? productType).toString();
    final segment = policy['segment'];
    final mProfile = (policy['m_profile_allowed'] ?? 'YES').toString();
    final isMProfileYes = mProfile.toUpperCase().startsWith('YES');
    final ltv = policy['ltv_ratio'] ?? 'N/A';
    final minTicket = policy['min_ticket_size'] ?? '₹1 Lakh';
    final maxTicket = policy['max_ticket_size'] ?? (policy['max_loan_amount'] ?? '₹50 Lakh');
    final policyLoanCategories = parseLoanCategories(policy['loan_type']);
    final isHomeOrLap = hasHomeOrMortgageCategory(policyLoanCategories);
    final isPersonal = hasPersonalLoanCategory(policyLoanCategories);
    final isBusiness = hasBusinessLoanCategory(policyLoanCategories);
    final bankName = (policy['bank_name'] ?? 'Bank').toString().trim();

    return Container(
      padding: EdgeInsets.all(isCompactList ? 14 : 18),
      decoration: AppTheme.glassDecoration(borderRadius: 14),
      child: Column(
        mainAxisSize: isCompactList ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Bank Name, Product & Segment & M-Profile Tags, Edit Button
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: PolicyPalette.primaryBg,
                      child: Text(
                        (bankName.isNotEmpty ? bankName : 'B').substring(0, 1).toUpperCase(),
                        style: const TextStyle(color: PolicyPalette.primaryFg, fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                bankName.isNotEmpty ? bankName : 'Bank',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.textPrimary),
                              ),
                              ...(policyLoanCategories.isEmpty ? ['Loan'] : policyLoanCategories).map(
                                (cat) => Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: PolicyPalette.primaryBg,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: PolicyPalette.primaryBorder),
                                  ),
                                  child: Text(
                                    cat,
                                    style: const TextStyle(color: PolicyPalette.primaryFg, fontWeight: FontWeight.bold, fontSize: 10),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              _buildCriterionBadge(
                                productType.toUpperCase(),
                                fg: PolicyPalette.infoFg,
                                bg: PolicyPalette.infoBg,
                                border: PolicyPalette.infoBorder,
                              ),
                              if (vertical.toLowerCase() != productType.toLowerCase())
                                _buildCriterionBadge('VERTICAL: $vertical'),
                              if (segment != null && segment.toString().isNotEmpty)
                                _buildCriterionBadge('SEGMENT: $segment'),
                              _buildCriterionBadge(
                                'M-PROFILE: $mProfile',
                                fg: isMProfileYes ? PolicyPalette.positiveFg : PolicyPalette.negativeFg,
                                bg: isMProfileYes ? PolicyPalette.positiveBg : PolicyPalette.negativeBg,
                                border: isMProfileYes ? PolicyPalette.positiveBorder : PolicyPalette.negativeBorder,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.textSecondary),
                    onPressed: () => _showPolicyDialog(existingPolicy: policy),
                    tooltip: 'Edit Policy',
                  ),
                  if (ApiClient.isPrimaryAdmin)
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18, color: AppTheme.rubyRed),
                      onPressed: () => _deletePolicy(policy),
                      tooltip: 'Delete Policy',
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(color: PolicyPalette.cardBorder, height: 1),
          const SizedBox(height: 8),

          // Officer Hierarchy Row (Officer + Office Address + L1 + L2)
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: PolicyPalette.subtleSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: PolicyPalette.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.person_pin, size: 14, color: PolicyPalette.primaryFg),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Officer: ${policy['banker_name']} (${policy['banker_mobile']})',
                        style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold, fontSize: 11),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (policy['office_address'] != null && policy['office_address'].toString().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 12, color: AppTheme.textSecondary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Address: ${policy['office_address']}',
                          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                if (policy['l1_manager_name'] != null && policy['l1_manager_name'].toString().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'L1 Manager: ${policy['l1_manager_name']} ${policy['l1_manager_mobile'] != null ? '(${policy['l1_manager_mobile']})' : ''}',
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (policy['l2_manager_name'] != null && policy['l2_manager_name'].toString().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'L2 Manager: ${policy['l2_manager_name']} ${policy['l2_manager_mobile'] != null ? '(${policy['l2_manager_mobile']})' : ''}',
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Criteria Badges Grid (Standard Professional Slate Combination)
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              _buildCriterionBadge('Min: $minTicket'),
              _buildCriterionBadge('Max: $maxTicket'),
              if (!isPersonal && !isBusiness)
                _buildCriterionBadge('LTV: $ltv'),
              _buildCriterionBadge('Min CIBIL: $minCibil'),
              _buildCriterionBadge('Income: ${policy['min_income']}'),
              _buildCriterionBadge(
                'Bounces: $maxBounces Max',
                fg: maxBounces == 0 ? PolicyPalette.negativeFg : PolicyPalette.neutralFg,
                bg: maxBounces == 0 ? PolicyPalette.negativeBg : PolicyPalette.neutralBg,
                border: maxBounces == 0 ? PolicyPalette.negativeBorder : PolicyPalette.neutralBorder,
              ),
              _buildCriterionBadge('Geo: ${policy['geo_radius'] ?? 'City limits'}'),
              if (policy['approved_pincodes'] != null && policy['approved_pincodes'].toString().isNotEmpty)
                _buildCriterionBadge(
                  'Pincodes Approved',
                  fg: PolicyPalette.infoFg,
                  bg: PolicyPalette.infoBg,
                  border: PolicyPalette.infoBorder,
                ),
              if (policy['one_pager_policy_url'] != null && policy['one_pager_policy_url'].toString().isNotEmpty)
                _buildCriterionBadge(
                  'One Pager Attached',
                  fg: PolicyPalette.positiveFg,
                  bg: PolicyPalette.positiveBg,
                  border: PolicyPalette.positiveBorder,
                ),
              _buildCriterionBadge('Login Fee: ${policy['login_fee'] ?? 'Nil'}'),
              _buildCriterionBadge('ROI: ${policy['interest_rate']}'),
              _buildCriterionBadge('TAT: ${policy['tat_days']}'),
              if (isPersonal) ...[
                if (policy['is_salary_slip_required'] != null)
                  _buildCriterionBadge('Salary Slip: ${policy['is_salary_slip_required']}'),
                if (policy['residence_ownership_type'] != null)
                  _buildCriterionBadge('Residence: ${policy['residence_ownership_type']}'),
              ],
              if (isBusiness) ...[
                if (policy['business_ownership_type'] != null)
                  _buildCriterionBadge('Ownership: ${policy['business_ownership_type']}'),
                if (policy['bankings_considered'] != null)
                  _buildCriterionBadge('Banking: ${policy['bankings_considered']} Mo'),
                if (policy['is_gst_required'] != null)
                  _buildCriterionBadge('GST: ${policy['is_gst_required']}'),
                if (policy['is_itr_required'] != null)
                  _buildCriterionBadge('ITR: ${policy['is_itr_required']}'),
                if (policy['is_udyam_required'] != null)
                  _buildCriterionBadge('Udyam: ${policy['is_udyam_required']}'),
                if (policy['is_current_account_required'] != null)
                  _buildCriterionBadge('Current A/C: ${policy['is_current_account_required']}'),
              ],
              if (policy['repayment_tenure'] != null && policy['repayment_tenure'].toString().isNotEmpty)
                _buildCriterionBadge('Tenure: ${policy['repayment_tenure']}'),
              if (policy['age_limit'] != null && policy['age_limit'].toString().isNotEmpty)
                _buildCriterionBadge('Age: ${policy['age_limit']}'),
              if (policy['ltv_on_plot'] != null && policy['ltv_on_plot'].toString().isNotEmpty)
                _buildCriterionBadge('Plot LTV: ${policy['ltv_on_plot']}'),
              if (policy['foir_norms'] != null && policy['foir_norms'].toString().isNotEmpty)
                _buildCriterionBadge('FOIR Norms Active'),
              if (isHomeOrLap && countEnabledIncomePrograms(policy['income_assessment_programs']) > 0)
                _buildCriterionBadge(
                  'SENP Programs: ${countEnabledIncomePrograms(policy['income_assessment_programs'])}/${senpIncomeProgramSpecs.length}',
                  fg: PolicyPalette.infoFg,
                  bg: PolicyPalette.infoBg,
                  border: PolicyPalette.infoBorder,
                ),
            ],
          ),
          const SizedBox(height: 6),

          if (isHomeOrLap) ...[
            InkWell(
              onTap: () => _showPropertyNormsDialog(policy),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: PolicyPalette.primaryBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: PolicyPalette.primaryBorder),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.home_work_outlined, size: 13, color: PolicyPalette.primaryFg),
                    SizedBox(width: 6),
                    Text(
                      'View HL/LAP Underwriting, Income Programs & 13 Property Norms',
                      style: TextStyle(color: PolicyPalette.primaryFg, fontWeight: FontWeight.bold, fontSize: 10),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_forward_ios, size: 9, color: PolicyPalette.primaryFg),
                  ],
                ),
              ),
            ),
          ],
          if (isPersonal && (policy['is_salary_slip_required'] != null || policy['residence_ownership_type'] != null)) ...[
            InkWell(
              onTap: () => _showPersonalLoanNormsDialog(policy),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: PolicyPalette.infoBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: PolicyPalette.infoBorder),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.person_pin_outlined, size: 13, color: PolicyPalette.infoFg),
                    SizedBox(width: 6),
                    Text(
                      'View Personal Loan Underwriting Norms',
                      style: TextStyle(color: PolicyPalette.infoFg, fontWeight: FontWeight.bold, fontSize: 10),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_forward_ios, size: 9, color: PolicyPalette.infoFg),
                  ],
                ),
              ),
            ),
          ],
          if (isBusiness && (policy['business_ownership_type'] != null || policy['bankings_considered'] != null || policy['is_gst_required'] != null)) ...[
            InkWell(
              onTap: () => _showBusinessLoanNormsDialog(policy),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: PolicyPalette.positiveBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: PolicyPalette.positiveBorder),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.storefront_outlined, size: 13, color: PolicyPalette.positiveFg),
                    SizedBox(width: 6),
                    Text(
                      'View Business Loan & Banking Norms',
                      style: TextStyle(color: PolicyPalette.positiveFg, fontWeight: FontWeight.bold, fontSize: 10),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_forward_ios, size: 9, color: PolicyPalette.positiveFg),
                  ],
                ),
              ),
            ),
          ],

          // Guidelines snippet
          if (isCompactList)
            Text(
              policy['special_features'] ?? 'Standard underwriting guidelines apply.',
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10.5, height: 1.25),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            )
          else
            Expanded(
              child: Text(
                policy['special_features'] ?? 'Standard underwriting guidelines apply.',
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10.5, height: 1.25),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCriterionBadge(
    String text, {
    Color fg = PolicyPalette.neutralFg,
    Color bg = PolicyPalette.neutralBg,
    Color border = PolicyPalette.neutralBorder,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: border),
      ),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: 9.5, fontWeight: FontWeight.w600),
      ),
    );
  }

  static Widget _buildPropertyYesNoField({
    required String label,
    required String hindiLabel,
    required String value,
    required ValueChanged<String?> onChanged,
  }) {
    final isYes = value.toUpperCase() == 'YES';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: PolicyPalette.subtleSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: PolicyPalette.cardBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  hindiLabel,
                  style: const TextStyle(fontSize: 9.5, color: AppTheme.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: isYes ? AppTheme.emeraldGreen.withOpacity(0.15) : AppTheme.rubyRed.withOpacity(0.15),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: isYes ? AppTheme.emeraldGreen.withOpacity(0.4) : AppTheme.rubyRed.withOpacity(0.4)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: isYes ? 'YES' : 'NO',
                dropdownColor: AppTheme.obsidianMedium,
                isDense: true,
                items: const [
                  DropdownMenuItem(
                    value: 'YES',
                    child: Text('YES', style: TextStyle(color: AppTheme.emeraldGreen, fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                  DropdownMenuItem(
                    value: 'NO',
                    child: Text('NO', style: TextStyle(color: AppTheme.rubyRed, fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                ],
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showPropertyNormsDialog(Map<String, dynamic> policy) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppTheme.royalGold.withOpacity(0.25)),
          ),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.home_work_outlined, color: AppTheme.royalGold, size: 22),
                  const SizedBox(width: 10),
                  Text(
                    '${policy['bank_name']} - ${policy['loan_type']} Criteria',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(context, 740),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Underwriting Slabs Box
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: PolicyPalette.subtleSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PolicyPalette.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'UNDERWRITING & RATIO NORMS',
                          style: TextStyle(color: AppTheme.royalGold, fontWeight: FontWeight.bold, fontSize: 11, letterSpacing: 0.8),
                        ),
                        const SizedBox(height: 10),
                        _buildDetailRow('Age Limit (आयु सीमा):', policy['age_limit'] ?? '21 - 65 Years'),
                        _buildDetailRow('Repayment Tenure (अवधि):', policy['repayment_tenure'] ?? 'Up to 30 Years'),
                        _buildDetailRow('Income Ratio (FOIR):', policy['foir_norms'] ?? '1L-7L: 60% | 7L-10L: 65% | 10L-12L: 70% | >=12L: 75%'),
                        _buildDetailRow('Existing Obligations:', policy['existing_obligations'] ?? 'Deducted from net income'),
                        _buildDetailRow('Employment Stability:', policy['employment_stability'] ?? 'Min 2 yrs total / 1 yr current'),
                        _buildDetailRow('LTV Ratio:', policy['ltv_ratio'] ?? '1L-30L: 90% | 30L-75L: 80% | >=75L: 70%'),
                        _buildDetailRow('LTV on Plot (प्लॉट LTV):', policy['ltv_on_plot'] ?? '1L-30L: 90%/80%/70% | 30L-75L: 90%/80%/70% | >=75L: 90%/80%/70%'),
                        _buildDetailRow('Vertical / Segment:', '${policy['vertical'] ?? 'Prime'} | ${policy['segment'] ?? 'DSA'}'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SenpIncomeProgramsViewer(
                    rawPrograms: policy['income_assessment_programs'],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'PROPERTY & COLLATERAL FUNDING PERMISSIONS (13 NORMS)',
                    style: TextStyle(color: AppTheme.royalGold, fontWeight: FontWeight.bold, fontSize: 11, letterSpacing: 0.8),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _buildPropertyStatusChip('Road Winding Property', policy['road_winding_property_funding']),
                      _buildPropertyStatusChip('Gram Panchayat Property', policy['gram_panchayat_property_funding']),
                      _buildPropertyStatusChip('Notary to Registry', policy['notary_to_registry_funding']),
                      _buildPropertyStatusChip('Gram Panchayat Patta', policy['gram_panchayat_patta_funding']),
                      _buildPropertyStatusChip('Dron Patta Funding', policy['dron_patta_funding']),
                      _buildPropertyStatusChip('Highest Ticket Notary', policy['highest_ticket_size_notary']),
                      _buildPropertyStatusChip('High Tension Line', policy['high_tension_line_funding']),
                      _buildPropertyStatusChip('Without Diversion', policy['without_diversion_property_funding']),
                      _buildPropertyStatusChip('Only Diversion', policy['only_diversion_property_funding']),
                      _buildPropertyStatusChip('AKVN Property Funding', policy['akvn_property_funding']),
                      _buildPropertyStatusChip('Green Belt Property', policy['green_belt_property_funding']),
                      _buildPropertyStatusChip('Plot Purchase Funding', policy['plot_purchase']),
                      _buildPropertyStatusChip('Plot Mortgage Funding', policy['plot_mortgage']),
                    ],
                  ),
                ],
              ),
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

  static Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 170,
            child: Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(color: AppTheme.textPrimary, fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  static Widget _buildPropertyStatusChip(String label, dynamic val) {
    final isYes = (val?.toString().toUpperCase() ?? 'NO') == 'YES';
    return Container(
      width: 225,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isYes ? AppTheme.emeraldGreen.withOpacity(0.08) : AppTheme.rubyRed.withOpacity(0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: isYes ? AppTheme.emeraldGreen.withOpacity(0.3) : AppTheme.rubyRed.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppTheme.textPrimary, fontSize: 11),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: isYes ? AppTheme.emeraldGreen.withOpacity(0.2) : AppTheme.rubyRed.withOpacity(0.2),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              isYes ? 'YES' : 'NO',
              style: TextStyle(
                color: isYes ? AppTheme.emeraldGreen : AppTheme.rubyRed,
                fontWeight: FontWeight.bold,
                fontSize: 9.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showPersonalLoanNormsDialog(Map<String, dynamic> policy) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.blueAccent.withValues(alpha: 0.25)),
          ),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.person_pin_outlined, color: Colors.blueAccent, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${policy['bank_name']} - Personal Loan Criteria',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(context, 650),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: PolicyPalette.subtleSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PolicyPalette.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'PERSONAL LOAN UNDERWRITING NORMS',
                          style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold, fontSize: 11, letterSpacing: 0.8),
                        ),
                        const SizedBox(height: 10),
                        _buildDetailRow('Salary Slip Requirement:', policy['is_salary_slip_required'] == 'YES' ? 'YES - Salary Slip Mandatory (अनिवार्य)' : 'NO - Banking / Surrogate Allowed (आवश्यक नहीं)'),
                        _buildDetailRow('Residence Status Requirement:', policy['residence_ownership_type'] ?? 'Owned Only Required'),
                        _buildDetailRow('Minimum CIBIL Score:', '${policy['min_cibil'] ?? 700} Cutoff'),
                        _buildDetailRow('Min Net Monthly Salary:', policy['min_income'] ?? '₹25,000 / mo'),
                        _buildDetailRow('Ticket Size Range:', '${policy['min_ticket_size'] ?? '₹1 Lakh'} to ${policy['max_ticket_size'] ?? '₹50 Lakh'}'),
                        _buildDetailRow('Max Allowed Bounces (BT):', '${policy['max_allowed_bounces'] ?? 0} allowed'),
                        _buildDetailRow('Bank Login Fee:', policy['login_fee'] ?? 'Nil'),
                        _buildDetailRow('Processing Fee:', policy['processing_fee'] ?? 'Standard'),
                        _buildDetailRow('Interest Rate Range:', policy['interest_rate'] ?? 'N/A'),
                        _buildDetailRow('TAT Days:', policy['tat_days'] ?? '3 Days'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  void _showBusinessLoanNormsDialog(Map<String, dynamic> policy) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppTheme.emeraldGreen.withValues(alpha: 0.25)),
          ),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.storefront_outlined, color: AppTheme.emeraldGreen, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${policy['bank_name']} - Business Loan Criteria',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(context, 650),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: PolicyPalette.subtleSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PolicyPalette.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'BUSINESS LOAN UNDERWRITING & BANKING NORMS',
                          style: TextStyle(color: AppTheme.emeraldGreen, fontWeight: FontWeight.bold, fontSize: 11, letterSpacing: 0.8),
                        ),
                        const SizedBox(height: 10),
                        _buildDetailRow('Residence / Business Ownership:', policy['business_ownership_type'] ?? 'At least One Owned Required'),
                        _buildDetailRow('Bankings Considered (Surrogate):', '${policy['bankings_considered'] ?? '6'} Months'),
                        _buildDetailRow('GST Registration Required:', policy['is_gst_required'] ?? 'YES'),
                        _buildDetailRow('ITR Filing Required:', policy['is_itr_required'] ?? 'YES'),
                        _buildDetailRow('Udyam Aadhar Required:', policy['is_udyam_required'] ?? 'YES'),
                        _buildDetailRow('Current Account Required:', policy['is_current_account_required'] ?? 'YES'),
                        _buildDetailRow('Minimum CIBIL Score:', '${policy['min_cibil'] ?? 700} Cutoff'),
                        _buildDetailRow('Min Turnover / Income:', policy['min_income'] ?? '₹30 Lakh / yr'),
                        _buildDetailRow('Ticket Size Range:', '${policy['min_ticket_size'] ?? '₹1 Lakh'} to ${policy['max_ticket_size'] ?? '₹50 Lakh'}'),
                        _buildDetailRow('Max Allowed Bounces (BT):', '${policy['max_allowed_bounces'] ?? 0} allowed'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}
