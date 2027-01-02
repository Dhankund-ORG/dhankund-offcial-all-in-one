import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../cloudflare_r2_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/incentive_calculator.dart';
import '../../utils/indian_currency.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/document_actions.dart';

class SalarySlipsPage extends StatefulWidget {
  const SalarySlipsPage({super.key});

  @override
  State<SalarySlipsPage> createState() => _SalarySlipsPageState();
}

class _SalarySlipsPageState extends State<SalarySlipsPage>
    with SingleTickerProviderStateMixin {
  final ApiService _api = ApiService();
  final CloudflareR2Service _r2 = CloudflareR2Service();
  late TabController _tabController;

  bool _loading = true;
  bool _generating = false;
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;
  String _selectedEmployeeId = 'all';

  List<Map<String, dynamic>> _profiles = [];
  List<Map<String, dynamic>> _slips = [];
  Map<String, IncentiveCategoryConfig> _structures =
      Map<String, IncentiveCategoryConfig>.from(IncentiveCalculator.defaults);
  List<Map<String, dynamic>> _employeesMapping = [];
  String _myCategory = 'telecaller';
  String _myDesignation = '';
  double _myBasicSalary = 13000;

  // Cached bytes for any custom R2-uploaded poster images
  final Map<String, Uint8List> _r2PosterCache = {};

  // Quick interactive incentive calculator state
  String _calcCategory = 'telecaller';
  final TextEditingController _calcBasicCtrl = TextEditingController(text: '13,000');
  final TextEditingController _calcUnsecCtrl = TextEditingController(text: '30,00,000');
  final TextEditingController _calcSecCtrl = TextEditingController(text: '0');

  bool get _isAdmin => ApiClient.isAdmin;

  static const List<String> _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _isAdmin ? 3 : 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _calcBasicCtrl.dispose();
    _calcUnsecCtrl.dispose();
    _calcSecCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final futures = <Future<dynamic>>[
        _api.fetchSalarySlips(
          year: _selectedYear,
          month: _selectedMonth,
          employeeId: _isAdmin ? _selectedEmployeeId : null,
        ),
        _api.fetchIncentiveStructures().catchError((_) => <String, dynamic>{}),
        if (_isAdmin) _api.fetchSalaryProfiles(),
      ];
      final res = await Future.wait(futures);
      if (!mounted) return;

      final slipData = (res[0] is Map<String, dynamic>)
          ? res[0] as Map<String, dynamic>
          : <String, dynamic>{};
      final structData = (res[1] is Map<String, dynamic>)
          ? res[1] as Map<String, dynamic>
          : <String, dynamic>{};
      final profiles = (_isAdmin && res.length > 2 && res[2] is List<Map<String, dynamic>>)
          ? res[2] as List<Map<String, dynamic>>
          : <Map<String, dynamic>>[];

      final rawStructs = (structData['structures'] is List)
          ? (structData['structures'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
          : <Map<String, dynamic>>[];
      final mergedStructs = IncentiveCalculator.mergeFromApiList(rawStructs);

      final empMapping = (structData['employees_mapping'] is List)
          ? (structData['employees_mapping'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
          : <Map<String, dynamic>>[];

      final resolvedMyCat = IncentiveCalculator.normalizeCategory(
            structData['my_category']?.toString(),
          ) ??
          'telecaller';
      final myBasic = (structData['my_basic_salary'] as num?)?.toDouble() ?? 0;

      setState(() {
        _slips = (slipData['slips'] is List)
            ? (slipData['slips'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
            : [];
        _structures = mergedStructs;
        _employeesMapping = empMapping;
        _myCategory = resolvedMyCat;
        _myDesignation = (structData['my_designation'] ?? '').toString();
        if (myBasic > 0) {
          _myBasicSalary = myBasic;
        }
        if (!_isAdmin) {
          _calcCategory = resolvedMyCat;
          _applyCalculatorExampleForCategory(_calcCategory);
        }
        _profiles = profiles;
        _loading = false;
      });

      // Prefetch any custom R2 poster images asynchronously
      for (final cfg in mergedStructs.values) {
        final url = cfg.posterImageUrl;
        if (url != null && url.isNotEmpty && !_r2PosterCache.containsKey(url)) {
          _prefetchR2Poster(url);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load salary data: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  Future<void> _prefetchR2Poster(String url) async {
    final preview = await _r2.loadDocumentPreview(url);
    if (!mounted) return;
    if (preview.bytes != null && preview.bytes!.isNotEmpty) {
      setState(() {
        _r2PosterCache[url] = preview.bytes!;
      });
    }
  }

  void _applyCalculatorExampleForCategory(String cat) {
    final baseVal = _myBasicSalary > 0 ? _myBasicSalary : 13000.0;
    _calcBasicCtrl.text = formatIndianInput(baseVal.round());
    if (cat == 'operations_head') {
      _calcUnsecCtrl.text = formatIndianInput(25000000);
      _calcSecCtrl.text = formatIndianInput(25000000);
    } else if (cat == 'marketing_support') {
      _calcUnsecCtrl.text = '0';
      _calcSecCtrl.text = formatIndianInput(20000000);
    } else {
      _calcUnsecCtrl.text = formatIndianInput(3000000);
      _calcSecCtrl.text = '0';
    }
  }

  Future<void> _generateSlips({
    String? employeeId,
    Map<String, Map<String, dynamic>>? disbursements,
  }) async {
    if (!_isAdmin || _generating) return;
    setState(() => _generating = true);
    try {
      final res = await _api.generateSalarySlips(
        year: _selectedYear,
        month: _selectedMonth,
        employeeId: employeeId ?? (_selectedEmployeeId == 'all' ? null : _selectedEmployeeId),
        disbursements: disbursements,
      );
      if (!mounted) return;
      final cnt = res['generated_count'] ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Generated $cnt salary slip(s) for ${_monthNames[_selectedMonth - 1]} $_selectedYear with attendance & incentive calculation!',
          ),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Salary generation failed: $e'), backgroundColor: AppTheme.rubyRed),
      );
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _openPrintableSlip(Map<String, dynamic> slip) async {
    try {
      final url = await _api.createSalarySlipPrintUrl(slip['id'].toString());
      if (!mounted) return;
      await openDocumentLink(context, url);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open salary slip: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  Color _categoryColor(String category) {
    switch (IncentiveCalculator.normalizeCategory(category)) {
      case 'operations_head':
        return Colors.deepPurpleAccent;
      case 'marketing_support':
        return Colors.tealAccent;
      default:
        return AppTheme.royalGold;
    }
  }

  IconData _categoryIcon(String category) {
    switch (IncentiveCalculator.normalizeCategory(category)) {
      case 'operations_head':
        return Icons.account_balance_outlined;
      case 'marketing_support':
        return Icons.campaign_outlined;
      default:
        return Icons.headset_mic_outlined;
    }
  }

  Widget _buildPosterImage(IncentiveCategoryConfig cfg, {BoxFit fit = BoxFit.contain}) {
    final customUrl = cfg.posterImageUrl;
    if (customUrl != null && customUrl.isNotEmpty) {
      final cached = _r2PosterCache[customUrl];
      if (cached != null) {
        return Image.memory(
          cached,
          fit: fit,
          errorBuilder: (_, _, _) => Image.asset(cfg.defaultAssetPath, fit: fit),
        );
      }
    }
    return Image.asset(
      cfg.defaultAssetPath,
      fit: fit,
      errorBuilder: (_, _, _) => Container(
        height: 220,
        alignment: Alignment.center,
        color: AppTheme.obsidianDark,
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.image_not_supported_outlined, size: 36, color: AppTheme.textSecondary),
            SizedBox(height: 8),
            Text('Poster image unavailable', style: TextStyle(color: AppTheme.textSecondary)),
          ],
        ),
      ),
    );
  }

  Future<void> _showFullPosterDialog(IncentiveCategoryConfig cfg) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.obsidianMedium,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760, maxHeight: 820),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    Icon(_categoryIcon(cfg.category), color: _categoryColor(cfg.category)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cfg.title,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          Text(
                            cfg.loanScope,
                            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _buildPosterImage(cfg, fit: BoxFit.contain),
                  ),
                ),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.obsidianDark.withValues(alpha: 0.55),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                ),
                child: Text(
                  cfg.notes,
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Admin dialog to enter monthly disbursement & live-preview incentives while generating Salary Slips.
  Future<void> _showGenerateWithIncentiveDialog({Map<String, dynamic>? singleEmployeeProfile}) async {
    if (!_isAdmin) return;
    final configuredProfiles = _profiles
        .where((p) => ((p['basic_salary'] as num?)?.toDouble() ?? 0) > 0)
        .toList();

    final targetProfiles = singleEmployeeProfile != null
        ? [singleEmployeeProfile]
        : (_selectedEmployeeId != 'all'
            ? configuredProfiles
                .where((p) => p['employee_id'].toString() == _selectedEmployeeId)
                .toList()
            : configuredProfiles);

    if (targetProfiles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please configure Basic Salary in "Salary Setup (One-Time)" tab first.'),
          backgroundColor: AppTheme.rubyRed,
        ),
      );
      return;
    }

    final slipByEmpId = <String, Map<String, dynamic>>{
      for (final s in _slips) s['employee_id'].toString(): s,
    };

    final unsecCtrls = <String, TextEditingController>{};
    final secCtrls = <String, TextEditingController>{};
    final extraUnsecCtrls = <String, TextEditingController>{};
    final extraSecCtrls = <String, TextEditingController>{};
    final catByEmp = <String, String>{};

    for (final p in targetProfiles) {
      final empId = p['employee_id'].toString();
      final existingSlip = slipByEmpId[empId];
      final cat = IncentiveCalculator.inferCategory(
        explicitCategory: (existingSlip?['incentive_category'] ?? p['incentive_category'])?.toString(),
        designation: p['designation']?.toString(),
        employeeId: empId,
        employeeEmail: p['employee_email']?.toString(),
      );
      catByEmp[empId] = cat;
      final existingUnsec = (existingSlip?['unsecured_disbursement'] as num?)?.toDouble() ?? 0;
      final existingSec = (existingSlip?['secured_disbursement'] as num?)?.toDouble() ?? 0;
      unsecCtrls[empId] = TextEditingController(
        text: existingUnsec > 0 ? formatIndianInput(existingUnsec.round()) : '',
      );
      secCtrls[empId] = TextEditingController(
        text: existingSec > 0 ? formatIndianInput(existingSec.round()) : '',
      );
      extraUnsecCtrls[empId] = TextEditingController();
      extraSecCtrls[empId] = TextEditingController();
    }

    bool submitting = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.emoji_events_outlined, color: AppTheme.royalGold),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Generate Salary Slip + Incentive (${_monthNames[_selectedMonth - 1]} $_selectedYear)',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    ),
                    const Text(
                      'Enter monthly disbursement per employee — Bumper & Extra % Incentives calculate automatically by designation.',
                      style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: submitting ? null : () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(ctx, 740),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: targetProfiles.map((p) {
                  final empId = p['employee_id'].toString();
                  final cat = catByEmp[empId] ?? 'telecaller';
                  final cfg = _structures[cat] ?? IncentiveCalculator.defaults[cat]!;
                  final basic = (p['basic_salary'] as num?)?.toDouble() ?? 0;
                  final unsecVal = parseIndianAmount(unsecCtrls[empId]!.text);
                  final secVal = parseIndianAmount(secCtrls[empId]!.text);
                  final rawExtraU = extraUnsecCtrls[empId]!.text.trim();
                  final rawExtraS = extraSecCtrls[empId]!.text.trim();

                  final preview = IncentiveCalculator.calculate(
                    category: cat,
                    config: cfg,
                    unsecuredDisbursement: unsecVal,
                    securedDisbursement: secVal,
                    extraUnsecuredOverride: rawExtraU.isNotEmpty ? parseIndianAmount(rawExtraU) : null,
                    extraSecuredOverride: rawExtraS.isNotEmpty ? parseIndianAmount(rawExtraS) : null,
                  );

                  final catColor = _categoryColor(cat);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.obsidianDark.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: catColor.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${p['employee_name']}  •  ${p['designation'] ?? ''}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14.5,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    'Basic: ${formatIndianAmount(basic)}  •  Min Target: ${formatIndianAmount(cfg.minTargetAmount)} (${cfg.loanScope})',
                                    style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: catColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: catColor.withValues(alpha: 0.5)),
                              ),
                              child: Text(
                                cfg.shortLabel,
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: catColor),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (cat == 'telecaller')
                          TextField(
                            controller: unsecCtrls[empId],
                            keyboardType: TextInputType.number,
                            inputFormatters: const [IndianNumberInputFormatter()],
                            onChanged: (_) => setDlg(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Monthly Unsecured Disbursement (PL + BL in ₹)',
                              hintText: 'e.g. 30,00,000 (Min ₹15 Lakh for Bumper + 0.70% Extra)',
                              prefixIcon: Icon(Icons.currency_rupee, size: 18),
                              isDense: true,
                            ),
                          )
                        else if (cat == 'marketing_support')
                          TextField(
                            controller: secCtrls[empId],
                            keyboardType: TextInputType.number,
                            inputFormatters: const [IndianNumberInputFormatter()],
                            onChanged: (_) => setDlg(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Monthly Secured Disbursement (Home Loan + Mortgage/LAP in ₹)',
                              hintText: 'e.g. 2,00,00,000 (Min ₹50 Lakh for Bumper + 0.20% Extra)',
                              prefixIcon: Icon(Icons.currency_rupee, size: 18),
                              isDense: true,
                            ),
                          )
                        else ...[
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: unsecCtrls[empId],
                                  keyboardType: TextInputType.number,
                                  inputFormatters: const [IndianNumberInputFormatter()],
                                  onChanged: (_) => setDlg(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Branch Unsecured (PL + BL ₹)',
                                    hintText: 'e.g. 2,50,00,000',
                                    prefixIcon: Icon(Icons.currency_rupee, size: 16),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: secCtrls[empId],
                                  keyboardType: TextInputType.number,
                                  inputFormatters: const [IndianNumberInputFormatter()],
                                  onChanged: (_) => setDlg(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Branch Secured (HL + LAP ₹)',
                                    hintText: 'e.g. 2,50,00,000',
                                    prefixIcon: Icon(Icons.currency_rupee, size: 16),
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: extraUnsecCtrls[empId],
                                  keyboardType: TextInputType.number,
                                  inputFormatters: const [IndianNumberInputFormatter()],
                                  onChanged: (_) => setDlg(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Optional: Extra Unsecured above 4Cr (0.35%)',
                                    hintText: 'Auto proportional if blank',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: extraSecCtrls[empId],
                                  keyboardType: TextInputType.number,
                                  inputFormatters: const [IndianNumberInputFormatter()],
                                  onChanged: (_) => setDlg(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Optional: Extra Secured above 4Cr (0.10%)',
                                    hintText: 'Auto proportional if blank',
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _statChip(
                              'Target Status',
                              preview.salaryJustified
                                  ? 'MET • JUSTIFIED'
                                  : (preview.requireBothMissing
                                      ? 'NEED BOTH UNSEC + SEC'
                                      : 'NOT MET (₹0 Inc.)'),
                              preview.salaryJustified ? AppTheme.emeraldGreen : Colors.amber,
                            ),
                            _statChip(
                              'Bumper Incentive',
                              formatIndianAmount(preview.bumperIncentive),
                              AppTheme.royalGold,
                            ),
                            _statChip(
                              'Extra % Incentive',
                              formatIndianAmount(preview.extraIncentive),
                              Colors.lightBlueAccent,
                            ),
                            _statChip(
                              'Total Incentive',
                              formatIndianAmount(preview.totalIncentive),
                              AppTheme.emeraldGreen,
                            ),
                            _statChip(
                              'Est. Full-Month Total',
                              formatIndianAmount(basic + preview.totalIncentive),
                              Colors.tealAccent,
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: submitting
                  ? null
                  : () async {
                      setDlg(() => submitting = true);
                      final disbMap = <String, Map<String, dynamic>>{};
                      for (final p in targetProfiles) {
                        final empId = p['employee_id'].toString();
                        final cat = catByEmp[empId] ?? 'telecaller';
                        final rawExtraU = extraUnsecCtrls[empId]!.text.trim();
                        final rawExtraS = extraSecCtrls[empId]!.text.trim();
                        disbMap[empId] = {
                          'incentive_category': cat,
                          'unsecured_disbursement': parseIndianAmount(unsecCtrls[empId]!.text),
                          'secured_disbursement': parseIndianAmount(secCtrls[empId]!.text),
                          if (rawExtraU.isNotEmpty)
                            'extra_unsecured_disbursement': parseIndianAmount(rawExtraU),
                          if (rawExtraS.isNotEmpty)
                            'extra_secured_disbursement': parseIndianAmount(rawExtraS),
                        };
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      await _generateSlips(
                        employeeId: singleEmployeeProfile != null
                            ? singleEmployeeProfile['employee_id'].toString()
                            : null,
                        disbursements: disbMap,
                      );
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.emeraldGreen,
                foregroundColor: Colors.white,
              ),
              icon: submitting
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome, size: 17),
              label: const Text('Generate Salary Slip(s)'),
            ),
          ],
        ),
      ),
    );

    for (final c in unsecCtrls.values) {
      c.dispose();
    }
    for (final c in secCtrls.values) {
      c.dispose();
    }
    for (final c in extraUnsecCtrls.values) {
      c.dispose();
    }
    for (final c in extraSecCtrls.values) {
      c.dispose();
    }
  }

  /// Admin dialog to update an incentive structure's numbers OR upload a replacement poster image to Cloudflare R2.
  Future<void> _showEditStructureDialog(IncentiveCategoryConfig cfg) async {
    if (!_isAdmin) return;
    final targetCtrl = TextEditingController(text: formatIndianInput(cfg.minTargetAmount.round()));
    final bumperCtrl = TextEditingController(text: formatIndianInput(cfg.bumperIncentive.round()));
    final unsecRateCtrl = TextEditingController(text: cfg.unsecuredRatePct.toString());
    final secRateCtrl = TextEditingController(text: cfg.securedRatePct.toString());
    final notesCtrl = TextEditingController(text: cfg.notes);
    String? uploadedPosterUrl = cfg.posterImageUrl;
    bool uploading = false;
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(_categoryIcon(cfg.category), color: _categoryColor(cfg.category)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Edit ${cfg.shortLabel} Incentive & Poster',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                ),
              ),
              IconButton(
                onPressed: (saving || uploading) ? null : () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(ctx, 540),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: targetCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: const [IndianNumberInputFormatter()],
                          decoration: const InputDecoration(
                            labelText: 'Minimum Target (₹) *',
                            prefixIcon: Icon(Icons.currency_rupee, size: 17),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: bumperCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: const [IndianNumberInputFormatter()],
                          decoration: const InputDecoration(
                            labelText: 'Bumper Incentive (₹) *',
                            prefixIcon: Icon(Icons.card_giftcard, size: 17),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: unsecRateCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Unsecured Extra Rate (%)',
                            hintText: 'e.g. 0.70 or 0.35',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: secRateCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Secured Extra Rate (%)',
                            hintText: 'e.g. 0.20 or 0.10',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Structure Notes / Policy Details'),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.obsidianDark.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.royalGold.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.image_outlined, color: AppTheme.royalGold),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Official Incentive Poster Image',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textPrimary),
                              ),
                              Text(
                                (uploadedPosterUrl != null && uploadedPosterUrl!.isNotEmpty)
                                    ? 'Custom R2 Poster Uploaded'
                                    : 'Using Official Bundled CRM Poster',
                                style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: uploading
                              ? null
                              : () async {
                                  final file = await FilePicker.pickFile(
                                    type: FileType.image,
                                  );
                                  if (file == null) return;
                                  final bytes = await file.readAsBytes();
                                  if (bytes.isEmpty) return;
                                  setDlg(() => uploading = true);
                                  try {
                                    final nameParts = file.name.split('.');
                                    final ext = nameParts.length > 1
                                        ? nameParts.last.toLowerCase()
                                        : 'jpg';
                                    final key =
                                        'incentive_posters/${cfg.category}_${DateTime.now().millisecondsSinceEpoch}.$ext';
                                    final ct = ext == 'png'
                                        ? 'image/png'
                                        : ext == 'webp'
                                            ? 'image/webp'
                                            : 'image/jpeg';
                                    final url = await _r2.uploadDocument(key, bytes, contentType: ct);
                                    if (url != null && url.isNotEmpty) {
                                      _r2PosterCache[url] = bytes;
                                      setDlg(() {
                                        uploadedPosterUrl = url;
                                        uploading = false;
                                      });
                                    } else {
                                      setDlg(() => uploading = false);
                                    }
                                  } catch (e) {
                                    setDlg(() => uploading = false);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Poster upload failed: $e'), backgroundColor: AppTheme.rubyRed),
                                      );
                                    }
                                  }
                                },
                          icon: uploading
                              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.upload_file, size: 16),
                          label: const Text('Upload to R2'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: (saving || uploading) ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: (saving || uploading)
                  ? null
                  : () async {
                      setDlg(() => saving = true);
                      try {
                        await _api.updateIncentiveStructure(cfg.category, {
                          'min_target_amount': parseIndianAmount(targetCtrl.text),
                          'bumper_incentive': parseIndianAmount(bumperCtrl.text),
                          'unsecured_rate_pct': double.tryParse(unsecRateCtrl.text.trim()) ?? cfg.unsecuredRatePct,
                          'secured_rate_pct': double.tryParse(secRateCtrl.text.trim()) ?? cfg.securedRatePct,
                          'poster_image_url': uploadedPosterUrl ?? '',
                          'notes': notesCtrl.text.trim(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Incentive structure updated successfully!'),
                              backgroundColor: AppTheme.emeraldGreen,
                            ),
                          );
                        }
                        await _loadData();
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Update failed: $e'), backgroundColor: AppTheme.rubyRed),
                          );
                        }
                        if (ctx.mounted) setDlg(() => saving = false);
                      }
                    },
              icon: saving
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.save, size: 17),
              label: const Text('Save Structure'),
            ),
          ],
        ),
      ),
    );

    targetCtrl.dispose();
    bumperCtrl.dispose();
    unsecRateCtrl.dispose();
    secRateCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _showSalarySetupDialog(Map<String, dynamic> prof) async {
    if (!_isAdmin) return;
    final basicCtrl = TextEditingController(
      text: ((prof['basic_salary'] as num?)?.toDouble() ?? 0) > 0
          ? prof['basic_salary'].toString()
          : '',
    );
    final hraCtrl = TextEditingController(text: (prof['hra'] ?? 0).toString());
    final otherCtrl = TextEditingController(text: (prof['other_allowance'] ?? 0).toString());
    final dedCtrl = TextEditingController(text: (prof['fixed_deductions'] ?? 0).toString());
    final codeCtrl = TextEditingController(text: (prof['employee_code'] ?? '').toString());
    final desigCtrl = TextEditingController(text: (prof['designation'] ?? '').toString());
    final bankNameCtrl = TextEditingController(text: (prof['bank_name'] ?? '').toString());
    final bankAccCtrl = TextEditingController(text: (prof['bank_account_number'] ?? '').toString());
    final bankIfscCtrl = TextEditingController(text: (prof['bank_ifsc'] ?? '').toString());
    final panCtrl = TextEditingController(text: (prof['pan_number'] ?? '').toString());
    String doj = (prof['date_of_joining'] ?? '').toString();
    String incentiveCategory = IncentiveCalculator.inferCategory(
      explicitCategory: prof['incentive_category']?.toString(),
      designation: prof['designation']?.toString(),
      employeeId: prof['employee_id']?.toString(),
      employeeEmail: prof['employee_email']?.toString(),
    );
    bool saving = false;

    String fmtDate(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final activeCfg =
              _structures[incentiveCategory] ?? IncentiveCalculator.defaults[incentiveCategory]!;
          return AlertDialog(
            backgroundColor: AppTheme.obsidianMedium,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.payments_outlined, color: AppTheme.royalGold),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Salary & Incentive Setup — ${prof['employee_name']}',
                        style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      Text(
                        (prof['employee_email'] ?? '').toString(),
                        style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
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
              width: ResponsiveUtils.dialogWidth(ctx, 580),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: basicCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Basic Salary (₹/Month) *',
                              prefixIcon: Icon(Icons.currency_rupee, size: 18),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final initial = DateTime.tryParse(doj) ?? DateTime.now();
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: initial,
                                firstDate: DateTime(2015),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                setDlg(() => doj = fmtDate(picked));
                              }
                            },
                            icon: const Icon(Icons.calendar_month, size: 17),
                            label: Text(doj.isEmpty ? 'Select Date of Joining *' : 'DOJ: $doj'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('inc_cat_$incentiveCategory'),
                      isExpanded: true,
                      initialValue: incentiveCategory,
                      dropdownColor: AppTheme.obsidianMedium,
                      decoration: const InputDecoration(
                        labelText: 'Incentive Structure Plan (Auto-mapped from Designation)',
                        prefixIcon: Icon(Icons.emoji_events_outlined, size: 18),
                      ),
                      items: IncentiveCalculator.categoryOrder.map((cat) {
                        final cfg = _structures[cat] ?? IncentiveCalculator.defaults[cat]!;
                        return DropdownMenuItem<String>(
                          value: cat,
                          child: Text(
                            '${cfg.shortLabel} (Min ${formatIndianAmount(cfg.minTargetAmount)})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (v) {
                        if (v != null) setDlg(() => incentiveCategory = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _categoryColor(incentiveCategory).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _categoryColor(incentiveCategory).withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        activeCfg.notes,
                        style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: hraCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'HRA (₹, Optional)'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: otherCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Other Allowance (₹)'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: dedCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Fixed Deductions (PF/TDS ₹)'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: codeCtrl,
                            decoration: const InputDecoration(labelText: 'Employee Code'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: desigCtrl,
                            onChanged: (val) {
                              final inferred = IncentiveCalculator.inferCategory(
                                designation: val,
                                employeeId: prof['employee_id']?.toString(),
                                employeeEmail: prof['employee_email']?.toString(),
                              );
                              if (inferred != incentiveCategory) {
                                setDlg(() => incentiveCategory = inferred);
                              }
                            },
                            decoration: const InputDecoration(labelText: 'Designation'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: panCtrl,
                            decoration: const InputDecoration(labelText: 'PAN Number'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: bankNameCtrl,
                            decoration: const InputDecoration(labelText: 'Bank Name'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: bankAccCtrl,
                            decoration: const InputDecoration(labelText: 'Account Number'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: bankIfscCtrl,
                      decoration: const InputDecoration(labelText: 'IFSC Code'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton.icon(
                onPressed: saving
                    ? null
                    : () async {
                        final basic = double.tryParse(basicCtrl.text.trim());
                        if (basic == null || basic <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Please enter a valid Basic Salary.'),
                              backgroundColor: AppTheme.rubyRed,
                            ),
                          );
                          return;
                        }
                        setDlg(() => saving = true);
                        try {
                          await _api.saveSalaryProfile(prof['employee_id'].toString(), {
                            'basic_salary': basic,
                            'hra': double.tryParse(hraCtrl.text.trim()) ?? 0,
                            'other_allowance': double.tryParse(otherCtrl.text.trim()) ?? 0,
                            'fixed_deductions': double.tryParse(dedCtrl.text.trim()) ?? 0,
                            'date_of_joining': doj,
                            'employee_code': codeCtrl.text.trim(),
                            'designation': desigCtrl.text.trim(),
                            'incentive_category': incentiveCategory,
                            'bank_name': bankNameCtrl.text.trim(),
                            'bank_account_number': bankAccCtrl.text.trim(),
                            'bank_ifsc': bankIfscCtrl.text.trim(),
                            'pan_number': panCtrl.text.trim(),
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Salary & Incentive profile saved! Auto salary slip generation is ready.'),
                                backgroundColor: AppTheme.emeraldGreen,
                              ),
                            );
                          }
                          await _loadData();
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Save failed: $e'), backgroundColor: AppTheme.rubyRed),
                            );
                          }
                          if (ctx.mounted) setDlg(() => saving = false);
                        }
                      },
                icon: saving
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.save, size: 17),
                label: const Text('Save One-Time Setup'),
              ),
            ],
          );
        },
      ),
    );

    basicCtrl.dispose();
    hraCtrl.dispose();
    otherCtrl.dispose();
    dedCtrl.dispose();
    codeCtrl.dispose();
    desigCtrl.dispose();
    bankNameCtrl.dispose();
    bankAccCtrl.dispose();
    bankIfscCtrl.dispose();
    panCtrl.dispose();
  }

  Widget _statChip(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(fontSize: 10.5, color: AppTheme.textSecondary)),
          Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _buildSlipsListTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isAdmin)
            Card(
              color: AppTheme.obsidianMedium,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: AppTheme.royalGold.withValues(alpha: 0.35)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 240,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _selectedEmployeeId,
                        dropdownColor: AppTheme.obsidianMedium,
                        decoration: const InputDecoration(labelText: 'Employee Filter', isDense: true),
                        items: [
                          const DropdownMenuItem(value: 'all', child: Text('All Configured Employees')),
                          ..._profiles.map((p) => DropdownMenuItem(
                                value: p['employee_id'].toString(),
                                child: Text('${p['employee_name']}'),
                              )),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _selectedEmployeeId = v);
                            _loadData();
                          }
                        },
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _generating ? null : () => _showGenerateWithIncentiveDialog(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.royalGold,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      ),
                      icon: const Icon(Icons.emoji_events, size: 18),
                      label: Text(
                        'Generate Slip + Incentive (${_monthNames[_selectedMonth - 1]} $_selectedYear)',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _generating ? null : () => _generateSlips(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.emeraldGreen,
                        side: BorderSide(color: AppTheme.emeraldGreen.withValues(alpha: 0.6)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      icon: _generating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(color: AppTheme.emeraldGreen, strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome, size: 18),
                      label: Text(
                        _generating
                            ? 'Generating...'
                            : 'Auto-Generate Slips (${_monthNames[_selectedMonth - 1]} $_selectedYear)',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 14),
          if (_slips.isEmpty)
            Card(
              color: AppTheme.obsidianMedium,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _isAdmin
                      ? 'No salary slips generated for ${_monthNames[_selectedMonth - 1]} $_selectedYear yet. Configure Basic Salary & Incentive Plan in Salary Setup and click Generate Slip + Incentive.'
                      : 'No salary slips have been generated for you for ${_monthNames[_selectedMonth - 1]} $_selectedYear yet. Check the "Incentive Structure & Posters" tab to view your monthly incentive targets.',
                  style: const TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            )
          else
            ..._slips.map((s) {
              final net = (s['net_salary'] as num?)?.toDouble() ?? 0;
              final basic = (s['basic_salary'] as num?)?.toDouble() ?? 0;
              final ded = (s['total_deductions'] as num?)?.toDouble() ?? 0;
              final totalDisb = (s['total_disbursement'] as num?)?.toDouble() ?? 0;
              final bumper = (s['bumper_incentive'] as num?)?.toDouble() ?? 0;
              final extraInc = (s['extra_incentive'] as num?)?.toDouble() ?? 0;
              final totalInc = (s['total_incentive'] as num?)?.toDouble() ?? (bumper + extraInc);
              final justified = (s['salary_justified'] == 1) || (s['salary_justified'] == true);
              final cat = IncentiveCalculator.inferCategory(
                explicitCategory: s['incentive_category']?.toString(),
                designation: s['designation']?.toString(),
                employeeId: s['employee_id']?.toString(),
                employeeEmail: s['employee_email']?.toString(),
              );
              final catColor = _categoryColor(cat);
              final matchingProfile = _profiles.cast<Map<String, dynamic>?>().firstWhere(
                    (p) => p != null && p['employee_id'].toString() == s['employee_id'].toString(),
                    orElse: () => null,
                  );

              return Card(
                color: AppTheme.obsidianMedium,
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: AppTheme.emeraldGreen.withValues(alpha: 0.35)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${s['employee_name'] ?? 'Employee'}  •  ${s['period_label'] ?? ''}',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: catColor.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: catColor.withValues(alpha: 0.45)),
                                    ),
                                    child: Text(
                                      IncentiveCalculator.labelForCategory(cat),
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: catColor),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${s['designation'] ?? ''} | Code: ${s['employee_code'] ?? '-'} | DOJ: ${s['date_of_joining'] ?? '-'}',
                                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (_isAdmin && matchingProfile != null)
                                OutlinedButton.icon(
                                  onPressed: () => _showGenerateWithIncentiveDialog(
                                    singleEmployeeProfile: matchingProfile,
                                  ),
                                  icon: const Icon(Icons.edit_note, size: 17),
                                  label: const Text('Update Disbursement / Incentive'),
                                ),
                              ElevatedButton.icon(
                                onPressed: () => _openPrintableSlip(s),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.royalGold,
                                  foregroundColor: Colors.black,
                                ),
                                icon: const Icon(Icons.print, size: 17),
                                label: const Text('View / Print PDF'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          _statChip('Basic Salary', formatIndianAmount(basic), Colors.lightBlueAccent),
                          _statChip('Present', '${s['present_days']} d', AppTheme.emeraldGreen),
                          _statChip('Half Days', '${s['half_days']}', AppTheme.royalGold),
                          _statChip('Paid Sick Leave', '${s['paid_sick_leave_days']} d', Colors.tealAccent),
                          _statChip('Weekly Offs', '${s['weekly_off_days']} d', Colors.blueGrey),
                          _statChip(
                            'Absent / Unpaid',
                            '${((s['unpaid_leave_days'] as num?) ?? 0) + ((s['absent_days'] as num?) ?? 0)} d',
                            AppTheme.rubyRed,
                          ),
                          _statChip('Payable Days', '${s['payable_days']} / ${s['total_days_in_month']}', AppTheme.emeraldGreen),
                          _statChip(
                            'Disbursement',
                            formatIndianAmount(totalDisb),
                            Colors.cyanAccent,
                          ),
                          _statChip(
                            'Target Status',
                            justified ? 'JUSTIFIED' : 'NOT MET',
                            justified ? AppTheme.emeraldGreen : Colors.amber,
                          ),
                          _statChip('Bumper Inc.', formatIndianAmount(bumper), AppTheme.royalGold),
                          _statChip('Extra % Inc.', formatIndianAmount(extraInc), Colors.deepPurpleAccent),
                          _statChip('Total Incentive', formatIndianAmount(totalInc), AppTheme.emeraldGreen),
                          _statChip('Deductions', formatIndianAmount(ded), AppTheme.rubyRed),
                          _statChip('NET SALARY', formatIndianAmount(net), AppTheme.emeraldGreen),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildSalarySetupTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'One-Time Employee Salary, Designation & Incentive Structure Setup (Admin Only)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 4),
          const Text(
            'Each employee is automatically mapped to their Incentive Structure based on their CRM Designation (Operations Head / Telecalling Team / Marketing & Customer Support). Set Basic Salary & DOJ once to enable auto-slips + incentives.',
            style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 14),
          if (_profiles.isEmpty)
            const Card(
              color: AppTheme.obsidianMedium,
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No active CRM employees found.', style: TextStyle(color: AppTheme.textSecondary)),
              ),
            )
          else
            ..._profiles.map((p) {
              final configured = p['configured'] == true;
              final basic = (p['basic_salary'] as num?)?.toDouble() ?? 0;
              final cat = IncentiveCalculator.inferCategory(
                explicitCategory: p['incentive_category']?.toString(),
                designation: p['designation']?.toString(),
                employeeId: p['employee_id']?.toString(),
                employeeEmail: p['employee_email']?.toString(),
              );
              final cfg = _structures[cat] ?? IncentiveCalculator.defaults[cat]!;
              final catColor = _categoryColor(cat);

              return Card(
                color: AppTheme.obsidianMedium,
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: catColor.withValues(alpha: 0.3)),
                ),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: (configured ? AppTheme.emeraldGreen : AppTheme.royalGold).withValues(alpha: 0.2),
                    child: Icon(
                      configured ? Icons.check_circle_outline : Icons.pending_outlined,
                      color: configured ? AppTheme.emeraldGreen : AppTheme.royalGold,
                    ),
                  ),
                  title: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${p['employee_name']} (${p['designation'] ?? p['role']})',
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: catColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: catColor.withValues(alpha: 0.45)),
                        ),
                        child: Text(
                          '${cfg.shortLabel} • Min ${formatIndianAmount(cfg.minTargetAmount)}',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: catColor),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Text(
                    '${p['employee_email']}  •  Basic: ${basic > 0 ? formatIndianAmount(basic) : 'Not Set'}  •  DOJ: ${p['date_of_joining'] ?? 'Not Set'}',
                    style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                  ),
                  trailing: ElevatedButton.icon(
                    onPressed: () => _showSalarySetupDialog(p),
                    icon: const Icon(Icons.edit, size: 16),
                    label: Text(configured ? 'Edit Setup' : 'Set Salary'),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildQuickIncentiveCalculatorCard() {
    final cfg = _structures[_calcCategory] ?? IncentiveCalculator.defaults[_calcCategory]!;
    final basicVal = parseIndianAmount(_calcBasicCtrl.text);
    final unsecVal = parseIndianAmount(_calcUnsecCtrl.text);
    final secVal = parseIndianAmount(_calcSecCtrl.text);
    final res = IncentiveCalculator.calculate(
      category: _calcCategory,
      config: cfg,
      unsecuredDisbursement: unsecVal,
      securedDisbursement: secVal,
    );
    final catColor = _categoryColor(_calcCategory);

    return Card(
      color: AppTheme.obsidianMedium,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: catColor.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.calculate_outlined, color: catColor),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Interactive Monthly Incentive & Total Salary Calculator',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: 260,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('calc_cat_$_calcCategory'),
                    isExpanded: true,
                    initialValue: _calcCategory,
                    dropdownColor: AppTheme.obsidianMedium,
                    decoration: const InputDecoration(labelText: 'Select Role / Structure', isDense: true),
                    items: IncentiveCalculator.categoryOrder.map((cat) {
                      final item = _structures[cat] ?? IncentiveCalculator.defaults[cat]!;
                      return DropdownMenuItem(value: cat, child: Text(item.shortLabel));
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _calcCategory = v;
                          _applyCalculatorExampleForCategory(v);
                        });
                      }
                    },
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: TextField(
                    controller: _calcBasicCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: const [IndianNumberInputFormatter()],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Base Salary (₹)',
                      isDense: true,
                    ),
                  ),
                ),
                if (_calcCategory == 'telecaller' || _calcCategory == 'operations_head')
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _calcUnsecCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [IndianNumberInputFormatter()],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Unsecured (PL + BL ₹)',
                        isDense: true,
                      ),
                    ),
                  ),
                if (_calcCategory == 'marketing_support' || _calcCategory == 'operations_head')
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _calcSecCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [IndianNumberInputFormatter()],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Secured (HL + LAP ₹)',
                        isDense: true,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _statChip('Min Target', formatIndianAmount(cfg.minTargetAmount), Colors.blueGrey),
                _statChip(
                  'Salary Justified',
                  res.salaryJustified ? 'YES' : 'NO (Target Not Met)',
                  res.salaryJustified ? AppTheme.emeraldGreen : Colors.amber,
                ),
                _statChip('Bumper Incentive', formatIndianAmount(res.bumperIncentive), AppTheme.royalGold),
                _statChip('Extra % Incentive', formatIndianAmount(res.extraIncentive), Colors.lightBlueAccent),
                _statChip('Total Incentive', formatIndianAmount(res.totalIncentive), AppTheme.emeraldGreen),
                _statChip(
                  'ESTIMATED TOTAL SALARY',
                  formatIndianAmount(basicVal + res.totalIncentive),
                  Colors.tealAccent,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIncentiveStructuresTab() {
    final myCfg = _structures[_myCategory] ?? IncentiveCalculator.defaults[_myCategory]!;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_isAdmin) ...[
            Card(
              color: AppTheme.obsidianMedium,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: _categoryColor(_myCategory).withValues(alpha: 0.6), width: 1.4),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.verified_user_outlined, color: _categoryColor(_myCategory)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Your Active Incentive Plan: ${myCfg.shortLabel}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: _categoryColor(_myCategory),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Designation: ${_myDesignation.isNotEmpty ? _myDesignation : myCfg.shortLabel}  •  ${myCfg.notes}',
                      style: const TextStyle(fontSize: 13, color: AppTheme.textPrimary),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (_isAdmin && _employeesMapping.isNotEmpty) ...[
            Card(
              color: AppTheme.obsidianMedium,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: AppTheme.royalGold.withValues(alpha: 0.35)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Active Team Mapping (5 Employees Mapped by Designation)',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: _employeesMapping.map((emp) {
                        final cat = emp['incentive_category']?.toString() ?? 'telecaller';
                        final color = _categoryColor(cat);
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: color.withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${emp['employee_name']}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppTheme.textPrimary),
                              ),
                              Text(
                                '${emp['designation']}',
                                style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                IncentiveCalculator.labelForCategory(cat),
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: color),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          const Text(
            'Official Bumper Incentive Dhamaka — Role-Wise Structures & Posters',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 4),
          const Text(
            'Tap any official poster to view in full-screen zoom. All 3 structures are integrated directly into monthly Salary Slip generation.',
            style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 980;
              final isMedium = constraints.maxWidth >= 640;
              final cardWidth = isWide
                  ? (constraints.maxWidth - 28) / 3
                  : isMedium
                      ? (constraints.maxWidth - 14) / 2
                      : constraints.maxWidth;

              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: IncentiveCalculator.categoryOrder.map((cat) {
                  final cfg = _structures[cat] ?? IncentiveCalculator.defaults[cat]!;
                  final color = _categoryColor(cat);
                  final isMyPlan = !_isAdmin && cat == _myCategory;

                  return SizedBox(
                    width: cardWidth,
                    child: Card(
                      color: AppTheme.obsidianMedium,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: isMyPlan ? color : color.withValues(alpha: 0.4),
                          width: isMyPlan ? 2 : 1,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(_categoryIcon(cat), color: color, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    cfg.shortLabel,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: color,
                                    ),
                                  ),
                                ),
                                if (isMyPlan)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: color,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Text(
                                      'YOUR PLAN',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              cfg.loanScope,
                              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                            ),
                            const SizedBox(height: 10),
                            InkWell(
                              onTap: () => _showFullPosterDialog(cfg),
                              borderRadius: BorderRadius.circular(10),
                              child: Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: AspectRatio(
                                      aspectRatio: 0.75,
                                      child: Container(
                                        color: Colors.white,
                                        child: _buildPosterImage(cfg, fit: BoxFit.cover),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    right: 8,
                                    bottom: 8,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.72),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.zoom_in, size: 15, color: Colors.white),
                                          SizedBox(width: 4),
                                          Text('Zoom Poster', style: TextStyle(fontSize: 11, color: Colors.white)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _statChip('Min Target', formatIndianAmount(cfg.minTargetAmount), color),
                                _statChip('Bumper Reward', formatIndianAmount(cfg.bumperIncentive), AppTheme.royalGold),
                                if (cfg.unsecuredRatePct > 0)
                                  _statChip('Unsecured Rate', '${cfg.unsecuredRatePct}%', AppTheme.emeraldGreen),
                                if (cfg.securedRatePct > 0)
                                  _statChip('Secured Rate', '${cfg.securedRatePct}%', Colors.lightBlueAccent),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              cfg.exampleSummary,
                              style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                            ),
                            if (_isAdmin) ...[
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () => _showEditStructureDialog(cfg),
                                  icon: const Icon(Icons.edit_outlined, size: 16),
                                  label: const Text('Update Poster / Edit Rules'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 18),
          _buildQuickIncentiveCalculatorCard(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nowYear = DateTime.now().year;
    final years = [nowYear - 1, nowYear, nowYear + 1];

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(_isAdmin ? 'Salary Slips & Incentive Structure' : 'My Salary Slips & Incentive Plan'),
        actions: [
          DropdownButton<int>(
            value: _selectedMonth,
            dropdownColor: AppTheme.obsidianMedium,
            underline: const SizedBox(),
            items: List.generate(12, (i) => DropdownMenuItem(value: i + 1, child: Text(_monthNames[i]))),
            onChanged: (v) {
              if (v != null) {
                setState(() => _selectedMonth = v);
                _loadData();
              }
            },
          ),
          const SizedBox(width: 8),
          DropdownButton<int>(
            value: years.contains(_selectedYear) ? _selectedYear : nowYear,
            dropdownColor: AppTheme.obsidianMedium,
            underline: const SizedBox(),
            items: years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
            onChanged: (v) {
              if (v != null) {
                setState(() => _selectedYear = v);
                _loadData();
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: AppTheme.royalGold),
            onPressed: _loadData,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: AppTheme.royalGold,
          labelColor: AppTheme.royalGold,
          unselectedLabelColor: AppTheme.textSecondary,
          tabs: _isAdmin
              ? const [
                  Tab(text: 'Salary Slips'),
                  Tab(text: 'Salary Setup (One-Time)'),
                  Tab(text: 'Incentive Structure & Posters'),
                ]
              : const [
                  Tab(text: 'My Salary Slips'),
                  Tab(text: 'Incentive Structure & Posters'),
                ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
          : TabBarView(
              controller: _tabController,
              children: _isAdmin
                  ? [
                      _buildSlipsListTab(),
                      _buildSalarySetupTab(),
                      _buildIncentiveStructuresTab(),
                    ]
                  : [
                      _buildSlipsListTab(),
                      _buildIncentiveStructuresTab(),
                    ],
            ),
    );
  }
}
