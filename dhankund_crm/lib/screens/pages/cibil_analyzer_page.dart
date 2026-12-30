import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api_service.dart';
import '../../cloudflare_r2_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/cibil_pdf_reader.dart';
import '../../utils/indian_currency.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/glass_card.dart';

/// Dedicated CRM CIBIL PDF Analyzer & Complete Excel (.xlsx) Export Desk.
/// Supports uploading any Indian Credit Bureau PDF (TransUnion CIBIL, Experian,
/// Equifax, CRIF High Mark — including password-protected PDFs), analyzing all
/// 16 required account/tradeline fields, inspecting/editing rows inline, and
/// downloading a genuine multi-sheet Excel (.xlsx) workbook.
class CibilAnalyzerPage extends StatefulWidget {
  final String? initialLoanId;
  final String? initialApplicantName;
  final bool embeddedInRoute;

  const CibilAnalyzerPage({
    super.key,
    this.initialLoanId,
    this.initialApplicantName,
    this.embeddedInRoute = false,
  });

  @override
  State<CibilAnalyzerPage> createState() => _CibilAnalyzerPageState();
}

class _CibilAnalyzerPageState extends State<CibilAnalyzerPage> {
  final ApiService _apiService = ApiService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  final TextEditingController _pdfPasswordCtrl = TextEditingController();
  final TextEditingController _tableSearchCtrl = TextEditingController();
  final TextEditingController _historySearchCtrl = TextEditingController();
  final ScrollController _tableHorizontalCtrl = ScrollController();

  bool _obscurePassword = true;
  bool _analyzing = false;
  String _analyzeStage = '';
  bool _downloadingExcel = false;
  bool _savingEdits = false;
  bool _loadingHistory = true;
  bool _loadingDetail = false;

  String? _selectedFileName;
  Uint8List? _selectedPdfBytes;
  String _statusFilter = 'All'; // All | Active | Closed | Overdue | Derogatory | Delayed
  int _activeSubTab = 0; // 0 = 16-Col Accounts, 1 = Applicant Summary, 2 = Enquiries

  Map<String, dynamic>? _currentAnalysis;
  String? _latestExcelUrl;
  List<Map<String, dynamic>> _history = [];

  static const List<String> _excelColumns = [
    'Account Type',
    'Account Number',
    'Lender Type',
    'Loan Amount / Disbd Amt / High Credit',
    'Credit Grantor / Company Name / Bank Name / Institution Name',
    'Ownership',
    'Loan Disbursement Date',
    'Loan Status',
    'Loan Closure Date',
    'Current Balance',
    'EMI',
    'Tenure',
    'Overdue Amount',
    'Total Writeoff Amount',
    'Settlement Amount',
    'Payment History Status',
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _pdfPasswordCtrl.dispose();
    _tableSearchCtrl.dispose();
    _historySearchCtrl.dispose();
    _tableHorizontalCtrl.dispose();
    super.dispose();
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

  Future<void> _loadHistory({String? query}) async {
    setState(() => _loadingHistory = true);
    try {
      final items = await _apiService.fetchCibilAnalyses(
        loanApplicationId: widget.initialLoanId,
        query: query ?? _historySearchCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _history = items;
        _loadingHistory = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingHistory = false);
      _toast('Could not load saved CIBIL history: $e', error: true);
    }
  }

  Future<void> _pickAndAnalyzePdf() async {
    if (_analyzing) return;
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      _toast('Selected PDF file is empty.', error: true);
      return;
    }

    setState(() {
      _selectedFileName = file.name;
      _selectedPdfBytes = bytes;
    });

    await _runAnalysis(
      pdfBytes: bytes,
      fileName: file.name,
      password: _pdfPasswordCtrl.text.trim(),
    );
  }

  Future<String?> _promptForPdfPassword({bool incorrect = false}) async {
    final ctrl = TextEditingController(text: _pdfPasswordCtrl.text.trim());
    bool hide = true;
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.lock_outline, color: AppTheme.royalGold),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Password-Protected CIBIL PDF',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(ctx, 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  incorrect
                      ? 'The password entered did not unlock this CIBIL PDF. Please check and enter the correct password (usually PAN in uppercase or DOB DDMMYYYY).'
                      : 'This CIBIL PDF is password-protected. Enter the PDF password to unlock and analyze it securely in your browser. The password is never saved.',
                  style: TextStyle(
                    fontSize: 13,
                    color: incorrect ? AppTheme.rubyRed : AppTheme.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: ctrl,
                  obscureText: hide,
                  autofocus: true,
                  onSubmitted: (_) => Navigator.pop(ctx, ctrl.text.trim()),
                  decoration: InputDecoration(
                    labelText: 'PDF Password *',
                    hintText: 'e.g. ABCDE1234F or 15081992',
                    prefixIcon: const Icon(Icons.key_outlined, size: 18),
                    suffixIcon: IconButton(
                      onPressed: () => setDlgState(() => hide = !hide),
                      icon: Icon(hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: () {
                final pwd = ctrl.text.trim();
                if (pwd.isEmpty) return;
                Navigator.pop(ctx, pwd);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.royalGold,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.lock_open, size: 16),
              label: const Text('Unlock & Analyze'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    return result;
  }

  Future<void> _runAnalysis({
    required Uint8List pdfBytes,
    required String fileName,
    String password = '',
  }) async {
    setState(() {
      _analyzing = true;
      _analyzeStage = 'Step 1/3: Reading CIBIL PDF pages & table structure...';
    });

    try {
      String extractedText = '';
      var readRes = await extractCibilPdfTextInBrowser(pdfBytes, password: password);

      // Handle password-protected PDFs cleanly with an interactive unlock modal
      int attempts = 0;
      while (readRes.passwordRequired && attempts < 3) {
        attempts++;
        if (!mounted) return;
        final enteredPwd = await _promptForPdfPassword(incorrect: readRes.incorrectPassword);
        if (enteredPwd == null || enteredPwd.isEmpty) {
          setState(() {
            _analyzing = false;
            _analyzeStage = '';
          });
          _toast('Analysis cancelled — password is required to unlock this CIBIL PDF.', error: true);
          return;
        }
        _pdfPasswordCtrl.text = enteredPwd;
        if (!mounted) return;
        setState(() {
          _analyzeStage = 'Unlocking PDF and extracting CIBIL tradelines...';
        });
        readRes = await extractCibilPdfTextInBrowser(pdfBytes, password: enteredPwd);
      }

      if (readRes.passwordRequired) {
        setState(() {
          _analyzing = false;
          _analyzeStage = '';
        });
        _toast('Could not unlock PDF after multiple password attempts.', error: true);
        return;
      }

      if (!readRes.fallbackToServer && readRes.text.trim().isNotEmpty) {
        extractedText = readRes.text.trim();
      }

      if (!mounted) return;
      setState(() {
        _analyzeStage = 'Step 2/3: Extracting all 16 CIBIL columns, DPD history & Lender Type...';
      });

      final res = await _apiService.analyzeCibilPdf(
        pdfBytes: pdfBytes,
        fileName: fileName,
        extractedText: extractedText,
        loanApplicationId: widget.initialLoanId,
      );

      if (!mounted) return;
      setState(() {
        _analyzeStage = 'Step 3/3: Preparing Complete Excel (.xlsx) workbook...';
      });

      final analysis = (res['analysis'] is Map)
          ? (res['analysis'] as Map).cast<String, dynamic>()
          : null;
      final excelPath = (res['excel_download_url'] ?? '').toString().trim();
      final fullExcelUrl = excelPath.isEmpty
          ? null
          : (excelPath.startsWith('http') ? excelPath : '${ApiClient.baseUrl}$excelPath');

      setState(() {
        _currentAnalysis = analysis;
        _latestExcelUrl = fullExcelUrl;
        _statusFilter = 'All';
        _activeSubTab = 0;
        _analyzing = false;
        _analyzeStage = '';
      });

      final accCount = (analysis?['accounts'] is List) ? (analysis!['accounts'] as List).length : 0;
      _toast(
        'CIBIL analysis complete! Extracted $accCount account(s). Excel (.xlsx) is ready to download.',
      );
      _loadHistory();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _analyzeStage = '';
      });
      final errStr = e.toString();
      if (errStr.toLowerCase().contains('password')) {
        final enteredPwd = await _promptForPdfPassword();
        if (enteredPwd != null && enteredPwd.isNotEmpty) {
          _pdfPasswordCtrl.text = enteredPwd;
          await _runAnalysis(pdfBytes: pdfBytes, fileName: fileName, password: enteredPwd);
          return;
        }
      }
      _toast('CIBIL analysis failed: $e', error: true);
    }
  }

  Future<void> _openSavedAnalysis(String id) async {
    setState(() => _loadingDetail = true);
    try {
      final detail = await _apiService.fetchCibilAnalysisDetail(id);
      if (!mounted) return;
      setState(() {
        _currentAnalysis = detail;
        _latestExcelUrl = null;
        _statusFilter = 'All';
        _activeSubTab = 0;
        _loadingDetail = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingDetail = false);
      _toast('Could not load CIBIL analysis: $e', error: true);
    }
  }

  Future<void> _downloadExcel({String? analysisId}) async {
    final id = analysisId ?? (_currentAnalysis?['id'] ?? '').toString();
    if (id.isEmpty) return;

    setState(() => _downloadingExcel = true);
    try {
      final url = (analysisId == null && _latestExcelUrl != null && _latestExcelUrl!.isNotEmpty)
          ? _latestExcelUrl!
          : await _apiService.createCibilExcelDownloadUrl(id);
      final uri = Uri.parse(url);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        _toast('Could not launch browser to download Excel file.', error: true);
      } else {
        _toast('CIBIL Complete Analysis Excel (.xlsx) download started!');
      }
    } catch (e) {
      _toast('Excel download failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _downloadingExcel = false);
    }
  }

  Future<void> _viewOriginalPdf(String pdfR2Key) async {
    if (pdfR2Key.trim().isEmpty) {
      _toast('Original PDF file is not stored for this record.', error: true);
      return;
    }
    try {
      final url = await _r2Service.getBankerDocumentUrl(pdfR2Key);
      if (url == null || url.isEmpty) {
        _toast('Could not generate signed link for PDF.', error: true);
        return;
      }
      final uri = Uri.parse(url);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        _toast('Could not open original PDF.', error: true);
      }
    } catch (e) {
      _toast('Could not open PDF: $e', error: true);
    }
  }

  Future<void> _deleteSavedAnalysis(Map<String, dynamic> item) async {
    final id = (item['id'] ?? '').toString();
    if (id.isEmpty) return;
    final label = (item['applicant_name'] ?? '').toString().trim().isNotEmpty
        ? item['applicant_name'].toString()
        : (item['file_name'] ?? 'CIBIL Report').toString();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.obsidianMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Delete CIBIL Analysis?'),
        content: Text(
          'Are you sure you want to permanently delete "$label" and its uploaded CIBIL PDF from Cloudflare R2?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.rubyRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await _apiService.deleteCibilAnalysis(id);
      if (!mounted) return;
      if ((_currentAnalysis?['id'] ?? '').toString() == id) {
        setState(() {
          _currentAnalysis = null;
          _latestExcelUrl = null;
        });
      }
      _toast('CIBIL analysis deleted.');
      _loadHistory();
    } catch (e) {
      _toast('Delete failed: $e', error: true);
    }
  }

  Future<void> _editOrAddAccountDialog({int? editIndex}) async {
    final analysis = _currentAnalysis;
    if (analysis == null) return;
    final accounts = _currentAccounts;
    final existing = (editIndex != null && editIndex >= 0 && editIndex < accounts.length)
        ? Map<String, dynamic>.from(accounts[editIndex])
        : <String, dynamic>{
            'account_type': '',
            'account_number': '',
            'lender_type': '',
            'loan_amount': 0,
            'credit_grantor': '',
            'ownership': 'Individual',
            'loan_disbursement_date': '',
            'loan_status': 'Active',
            'loan_closure_date': '',
            'current_balance': 0,
            'emi': 0,
            'tenure': '',
            'overdue_amount': 0,
            'total_writeoff_amount': 0,
            'settlement_amount': 0,
            'payment_history_status': 'Clean (000)',
          };

    final ctrls = <String, TextEditingController>{
      'account_type': TextEditingController(text: '${existing['account_type'] ?? ''}'),
      'account_number': TextEditingController(text: '${existing['account_number'] ?? ''}'),
      'lender_type': TextEditingController(text: '${existing['lender_type'] ?? ''}'),
      'loan_amount': TextEditingController(text: '${existing['loan_amount'] ?? 0}'),
      'credit_grantor': TextEditingController(text: '${existing['credit_grantor'] ?? ''}'),
      'ownership': TextEditingController(text: '${existing['ownership'] ?? 'Individual'}'),
      'loan_disbursement_date': TextEditingController(text: '${existing['loan_disbursement_date'] ?? ''}'),
      'loan_status': TextEditingController(text: '${existing['loan_status'] ?? 'Active'}'),
      'loan_closure_date': TextEditingController(text: '${existing['loan_closure_date'] ?? ''}'),
      'current_balance': TextEditingController(text: '${existing['current_balance'] ?? 0}'),
      'emi': TextEditingController(text: '${existing['emi'] ?? 0}'),
      'tenure': TextEditingController(text: '${existing['tenure'] ?? ''}'),
      'overdue_amount': TextEditingController(text: '${existing['overdue_amount'] ?? 0}'),
      'total_writeoff_amount': TextEditingController(text: '${existing['total_writeoff_amount'] ?? 0}'),
      'settlement_amount': TextEditingController(text: '${existing['settlement_amount'] ?? 0}'),
      'payment_history_status': TextEditingController(text: '${existing['payment_history_status'] ?? ''}'),
    };

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.obsidianMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.edit_note, color: AppTheme.royalGold),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                editIndex == null ? 'Add Account Row to CIBIL Excel' : 'Edit Extracted Account Row',
                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(ctx, false),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        content: SizedBox(
          width: ResponsiveUtils.dialogWidth(ctx, 640),
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _dialogField(ctrls['account_type']!, 'Account Type *', width: 290),
                _dialogField(ctrls['account_number']!, 'Account Number', width: 290),
                _dialogField(ctrls['credit_grantor']!, 'Credit Grantor / Bank / Institution Name', width: 290),
                _dialogField(ctrls['lender_type']!, 'Lender Type (Bank / NBFC / HFC)', width: 290),
                _dialogField(ctrls['loan_amount']!, 'Loan Amount / Disbd Amt / High Credit (₹)', width: 290, isNum: true),
                _dialogField(ctrls['ownership']!, 'Ownership (Individual / Joint / Guarantor)', width: 290),
                _dialogField(ctrls['loan_disbursement_date']!, 'Loan Disbursement Date (DD-MM-YYYY)', width: 290),
                _dialogField(ctrls['loan_status']!, 'Loan Status (Active / Closed / Written-Off / Settled)', width: 290),
                _dialogField(ctrls['loan_closure_date']!, 'Loan Closure Date (DD-MM-YYYY or -)', width: 290),
                _dialogField(ctrls['current_balance']!, 'Current Balance (₹)', width: 290, isNum: true),
                _dialogField(ctrls['emi']!, 'EMI (₹)', width: 290, isNum: true),
                _dialogField(ctrls['tenure']!, 'Tenure (e.g. 36 Months)', width: 290),
                _dialogField(ctrls['overdue_amount']!, 'Overdue Amount (₹)', width: 290, isNum: true),
                _dialogField(ctrls['total_writeoff_amount']!, 'Total Writeoff Amount (₹)', width: 290, isNum: true),
                _dialogField(ctrls['settlement_amount']!, 'Settlement Amount (₹)', width: 290, isNum: true),
                _dialogField(ctrls['payment_history_status']!, 'Payment History Status (DPD)', width: 592),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.royalGold,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.save, size: 16),
            label: const Text('Save & Update Excel'),
          ),
        ],
      ),
    );

    if (saved == true) {
      double parseNum(String s) => double.tryParse(s.replaceAll(',', '').trim()) ?? 0;
      final updatedRow = <String, dynamic>{
        ...existing,
        'account_type': ctrls['account_type']!.text.trim(),
        'account_number': ctrls['account_number']!.text.trim(),
        'lender_type': ctrls['lender_type']!.text.trim(),
        'loan_amount': parseNum(ctrls['loan_amount']!.text),
        'credit_grantor': ctrls['credit_grantor']!.text.trim(),
        'ownership': ctrls['ownership']!.text.trim(),
        'loan_disbursement_date': ctrls['loan_disbursement_date']!.text.trim(),
        'loan_status': ctrls['loan_status']!.text.trim(),
        'loan_closure_date': ctrls['loan_closure_date']!.text.trim(),
        'current_balance': parseNum(ctrls['current_balance']!.text),
        'emi': parseNum(ctrls['emi']!.text),
        'tenure': ctrls['tenure']!.text.trim(),
        'overdue_amount': parseNum(ctrls['overdue_amount']!.text),
        'total_writeoff_amount': parseNum(ctrls['total_writeoff_amount']!.text),
        'settlement_amount': parseNum(ctrls['settlement_amount']!.text),
        'payment_history_status': ctrls['payment_history_status']!.text.trim(),
      };

      final nextAccounts = accounts.map((e) => Map<String, dynamic>.from(e)).toList();
      if (editIndex == null) {
        nextAccounts.add(updatedRow);
      } else {
        nextAccounts[editIndex] = updatedRow;
      }

      setState(() => _savingEdits = true);
      try {
        final refreshed = await _apiService.updateCibilAnalysis(
          analysis['id'].toString(),
          {'accounts': nextAccounts},
        );
        if (!mounted) return;
        setState(() {
          _currentAnalysis = refreshed;
          _latestExcelUrl = null;
          _savingEdits = false;
        });
        _toast('Account row updated! Next Excel download will reflect your changes.');
        _loadHistory();
      } catch (e) {
        if (!mounted) return;
        setState(() => _savingEdits = false);
        _toast('Could not save changes: $e', error: true);
      }
    }

    for (final c in ctrls.values) {
      c.dispose();
    }
  }

  Widget _dialogField(
    TextEditingController ctrl,
    String label, {
    required double width,
    bool isNum = false,
  }) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: ctrl,
        keyboardType: isNum ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _currentAccounts {
    final raw = _currentAnalysis?['accounts'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  }

  List<Map<String, dynamic>> get _currentEnquiries {
    final raw = _currentAnalysis?['enquiries'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  }

  Map<String, dynamic> get _currentSummary {
    final raw = _currentAnalysis?['summary'];
    if (raw is Map) return raw.cast<String, dynamic>();
    return _currentAnalysis ?? const {};
  }

  List<Map<String, dynamic>> get _filteredAccounts {
    final q = _tableSearchCtrl.text.trim().toLowerCase();
    return _currentAccounts.where((a) {
      final status = (a['loan_status'] ?? '').toString().toLowerCase();
      final overdue = (a['overdue_amount'] as num?)?.toDouble() ?? 0;
      final writeoff = (a['total_writeoff_amount'] as num?)?.toDouble() ?? 0;
      final settlement = (a['settlement_amount'] as num?)?.toDouble() ?? 0;
      final ph = (a['payment_history_status'] ?? '').toString().toLowerCase();

      if (_statusFilter == 'Active' && status == 'closed') return false;
      if (_statusFilter == 'Closed' && status != 'closed') return false;
      if (_statusFilter == 'Overdue' && overdue <= 0) return false;
      if (_statusFilter == 'Derogatory' &&
          writeoff <= 0 &&
          settlement <= 0 &&
          !status.contains('written') &&
          !status.contains('settled') &&
          !status.contains('suit') &&
          !status.contains('wilful')) {
        return false;
      }
      if (_statusFilter == 'Delayed' &&
          !ph.contains('delay') &&
          !ph.contains('high risk') &&
          !ph.contains('dpd')) {
        return false;
      }

      if (q.isNotEmpty) {
        final hay = [
          a['account_type'],
          a['account_number'],
          a['lender_type'],
          a['credit_grantor'],
          a['ownership'],
          a['loan_status'],
          a['payment_history_status'],
        ].map((v) => (v ?? '').toString().toLowerCase()).join(' ');
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  Color _scoreColor(int? score) {
    if (score == null) return AppTheme.textSecondary;
    if (score >= 750) return AppTheme.emeraldGreen;
    if (score >= 700) return AppTheme.brightGold;
    if (score >= 650) return Colors.orange.shade700;
    return AppTheme.rubyRed;
  }

  Color _loanStatusColor(String status) {
    final s = status.toLowerCase();
    if (s.contains('written') || s.contains('settled') || s.contains('suit') || s.contains('wilful')) {
      return AppTheme.rubyRed;
    }
    if (s == 'closed') return AppTheme.textSecondary;
    if (s.contains('restructured')) return Colors.orange.shade800;
    return AppTheme.emeraldGreen;
  }

  Color _paymentStatusColor(String status) {
    final s = status.toLowerCase();
    if (s.contains('high risk') || s.contains('critical') || s.contains('90+')) return AppTheme.rubyRed;
    if (s.contains('severe') || s.contains('moderate') || s.contains('delay')) return Colors.orange.shade800;
    if (s.contains('clean')) return AppTheme.emeraldGreen;
    return AppTheme.textSecondary;
  }

  String _fmtAmt(dynamic raw) {
    final n = (raw as num?)?.toDouble() ?? double.tryParse('$raw') ?? 0;
    if (n == 0) return '₹0';
    return formatIndianAmount(n);
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveUtils.isMobile(context);

    final body = SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 12 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeaderBanner(isMobile),
          const SizedBox(height: 18),
          _buildUploadCard(isMobile),
          if (_loadingDetail) ...[
            const SizedBox(height: 20),
            const Center(child: CircularProgressIndicator()),
          ] else if (_currentAnalysis != null) ...[
            const SizedBox(height: 20),
            _buildAnalysisWorkspace(isMobile),
          ],
          const SizedBox(height: 24),
          _buildHistorySection(isMobile),
        ],
      ),
    );

    if (widget.embeddedInRoute) {
      return Scaffold(
        backgroundColor: AppTheme.obsidianDark,
        appBar: AppBar(
          title: Text(
            widget.initialApplicantName != null && widget.initialApplicantName!.trim().isNotEmpty
                ? 'CIBIL PDF Analyzer — ${widget.initialApplicantName}'
                : 'CIBIL PDF Analyzer & Excel Export',
          ),
        ),
        body: body,
      );
    }
    return body;
  }

  Widget _buildHeaderBanner(bool isMobile) {
    return GlassCard(
      padding: isMobile ? 16 : 22,
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.royalGold.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.document_scanner_outlined,
                        color: AppTheme.royalGold,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CIBIL PDF Analyzer & Complete Excel (.xlsx) Generator',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Upload TransUnion CIBIL, Experian, Equifax or CRIF PDF reports → Automatic 16-column tradeline & DPD analysis → Download ready Excel (.xlsx)',
                            style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_currentAnalysis != null)
            ElevatedButton.icon(
              onPressed: _downloadingExcel ? null : () => _downloadExcel(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.emeraldGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: _downloadingExcel
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded, size: 20),
              label: Text(
                _downloadingExcel ? 'Preparing Excel...' : 'Download Complete Excel (.xlsx)',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildUploadCard(bool isMobile) {
    return GlassCard(
      padding: isMobile ? 16 : 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.picture_as_pdf_outlined, color: AppTheme.rubyRed, size: 22),
              SizedBox(width: 8),
              Text(
                'Upload CIBIL Credit Report PDF',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Supports both unlocked and password-protected CIBIL PDFs (up to 25 MB). Original PDF is stored privately in Cloudflare R2 (admin-only access).',
            style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 14,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: isMobile ? double.infinity : 290,
                child: TextField(
                  controller: _pdfPasswordCtrl,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'PDF Password (Optional if unlocked)',
                    hintText: 'PAN or DOB if PDF is locked',
                    isDense: true,
                    prefixIcon: const Icon(Icons.lock_outline, size: 18),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _analyzing ? null : _pickAndAnalyzePdf,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.royalGold,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: _analyzing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file_rounded, size: 20),
                label: Text(
                  _analyzing ? 'Analyzing CIBIL PDF...' : 'Select & Analyze CIBIL PDF',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              if (_selectedPdfBytes != null && !_analyzing)
                OutlinedButton.icon(
                  onPressed: () => _runAnalysis(
                    pdfBytes: _selectedPdfBytes!,
                    fileName: _selectedFileName ?? 'cibil_report.pdf',
                    password: _pdfPasswordCtrl.text.trim(),
                  ),
                  icon: const Icon(Icons.refresh, size: 17),
                  label: Text('Re-Analyze (${_selectedFileName ?? 'PDF'})'),
                ),
            ],
          ),
          if (_analyzing && _analyzeStage.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.royalGold.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.royalGold.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _analyzeStage,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.royalGold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: const [
              _FeatureBadge(icon: Icons.table_chart_outlined, text: 'All 16 Required Columns'),
              _FeatureBadge(icon: Icons.account_balance_outlined, text: 'Auto Lender Type (Bank/NBFC/HFC)'),
              _FeatureBadge(icon: Icons.history_toggle_off, text: '36-Month DPD Payment History'),
              _FeatureBadge(icon: Icons.verified_user_outlined, text: 'Private R2 Encrypted Storage'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAnalysisWorkspace(bool isMobile) {
    final s = _currentSummary;
    final analysis = _currentAnalysis!;
    final score = (s['cibil_score'] as num?)?.toInt();
    final riskGrade = (s['risk_grade'] ?? 'Review Required').toString();
    final accounts = _filteredAccounts;
    final totalAccounts = _currentAccounts.length;
    final pdfKey = (analysis['pdf_r2_key'] ?? '').toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Applicant & Score Executive Header Card
        GlassCard(
          padding: isMobile ? 16 : 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 16,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: _scoreColor(score).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _scoreColor(score).withValues(alpha: 0.45),
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              score != null ? '$score' : 'N/A',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: _scoreColor(score),
                              ),
                            ),
                            Text(
                              'CIBIL',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: _scoreColor(score),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (s['applicant_name'] ?? '').toString().trim().isNotEmpty
                                ? s['applicant_name'].toString()
                                : (analysis['file_name'] ?? 'CIBIL Analysis').toString(),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              if ((s['pan_number'] ?? '').toString().isNotEmpty)
                                Text(
                                  'PAN: ${s['pan_number']}',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                              if ((s['bureau_name'] ?? '').toString().isNotEmpty)
                                Text(
                                  'Bureau: ${s['bureau_name']}',
                                  style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                                ),
                              if ((s['report_date'] ?? '').toString().isNotEmpty)
                                Text(
                                  'Report Date: ${s['report_date']}',
                                  style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                                ),
                              if ((s['control_number'] ?? '').toString().isNotEmpty)
                                Text(
                                  'Control No: ${s['control_number']}',
                                  style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                                ),
                              if (((s['pdf_page_count'] as num?)?.toInt() ?? 0) > 0)
                                Text(
                                  'PDF Pages: ${s['pdf_page_count']}',
                                  style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                                ),
                              if (((s['expected_accounts_in_report'] as num?)?.toInt() ?? 0) > 0)
                                Text(
                                  'Extracted: $totalAccounts / ${s['expected_accounts_in_report']} Accounts',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: totalAccounts >= ((s['expected_accounts_in_report'] as num?)?.toInt() ?? 0)
                                        ? AppTheme.emeraldGreen
                                        : Colors.orange.shade800,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: riskGrade.toLowerCase().contains('high')
                                  ? AppTheme.rubyRed.withValues(alpha: 0.12)
                                  : riskGrade.toLowerCase().contains('moderate')
                                      ? Colors.orange.withValues(alpha: 0.14)
                                      : AppTheme.emeraldGreen.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              riskGrade,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: riskGrade.toLowerCase().contains('high')
                                    ? AppTheme.rubyRed
                                    : riskGrade.toLowerCase().contains('moderate')
                                        ? Colors.orange.shade900
                                        : AppTheme.emeraldGreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (pdfKey.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () => _viewOriginalPdf(pdfKey),
                          icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                          label: const Text('Original PDF'),
                        ),
                      OutlinedButton.icon(
                        onPressed: _savingEdits ? null : () => _editOrAddAccountDialog(),
                        icon: const Icon(Icons.add_circle_outline, size: 17),
                        label: const Text('Add Row'),
                      ),
                      ElevatedButton.icon(
                        onPressed: _downloadingExcel ? null : () => _downloadExcel(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.emeraldGreen,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                        ),
                        icon: _downloadingExcel
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Icon(Icons.file_download_outlined, size: 19),
                        label: const Text(
                          'Download Excel (.xlsx)',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // KPI Metrics Strip
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _kpiTile(
                    'Total Accounts',
                    '$totalAccounts',
                    'Active: ${s['active_accounts'] ?? 0} | Closed: ${s['closed_accounts'] ?? 0}',
                    AppTheme.royalGold,
                  ),
                  _kpiTile(
                    'Total Sanctioned / High Credit',
                    _fmtAmt(s['total_sanctioned']),
                    'All reported credit lines',
                    AppTheme.brightGold,
                  ),
                  _kpiTile(
                    'Total Current Balance',
                    _fmtAmt(s['total_current_balance']),
                    'Current outstanding',
                    Colors.indigo,
                  ),
                  _kpiTile(
                    'Active Monthly EMI',
                    _fmtAmt(s['total_active_emi']),
                    'Sum of active EMIs',
                    AppTheme.emeraldGreen,
                  ),
                  _kpiTile(
                    'Overdue Amount',
                    _fmtAmt(s['total_overdue']),
                    'Accounts overdue: ${s['overdue_accounts'] ?? 0}',
                    ((s['total_overdue'] as num?)?.toDouble() ?? 0) > 0
                        ? AppTheme.rubyRed
                        : AppTheme.emeraldGreen,
                  ),
                  _kpiTile(
                    'Write-off & Settlement',
                    '${_fmtAmt(s['total_writeoff'])} / ${_fmtAmt(s['total_settlement'])}',
                    'WO: ${s['written_off_accounts'] ?? 0} | Settled: ${s['settled_accounts'] ?? 0}',
                    (((s['total_writeoff'] as num?)?.toDouble() ?? 0) > 0 ||
                            ((s['total_settlement'] as num?)?.toDouble() ?? 0) > 0)
                        ? AppTheme.rubyRed
                        : AppTheme.textSecondary,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Sub-Tabs + Complete 16-Column Data Table
        GlassCard(
          padding: isMobile ? 14 : 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text('16-Column Accounts ($totalAccounts)'),
                        selected: _activeSubTab == 0,
                        onSelected: (_) => setState(() => _activeSubTab = 0),
                      ),
                      ChoiceChip(
                        label: const Text('Applicant & Summary'),
                        selected: _activeSubTab == 1,
                        onSelected: (_) => setState(() => _activeSubTab = 1),
                      ),
                      ChoiceChip(
                        label: Text('Credit Enquiries (${_currentEnquiries.length})'),
                        selected: _activeSubTab == 2,
                        onSelected: (_) => setState(() => _activeSubTab = 2),
                      ),
                    ],
                  ),
                  if (_activeSubTab == 0)
                    SizedBox(
                      width: isMobile ? double.infinity : 260,
                      child: TextField(
                        controller: _tableSearchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: 'Filter by bank, account type, DPD...',
                          isDense: true,
                          prefixIcon: Icon(Icons.search, size: 18),
                        ),
                      ),
                    ),
                ],
              ),
              if (_activeSubTab == 0) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: ['All', 'Active', 'Closed', 'Overdue', 'Derogatory', 'Delayed'].map((f) {
                    final active = _statusFilter == f;
                    return FilterChip(
                      label: Text(f),
                      selected: active,
                      onSelected: (_) => setState(() => _statusFilter = f),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                if (accounts.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AppTheme.obsidianLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'No accounts match this filter. You can reset filters or click "Add Row" to add/adjust an account manually.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  )
                else
                  Scrollbar(
                    controller: _tableHorizontalCtrl,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _tableHorizontalCtrl,
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowColor: WidgetStateProperty.all(
                          AppTheme.royalGold.withValues(alpha: 0.08),
                        ),
                        border: TableBorder.all(
                          color: const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        columnSpacing: 18,
                        horizontalMargin: 12,
                        columns: [
                          const DataColumn(
                            label: Text('Edit', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                          ..._excelColumns.map(
                            (col) => DataColumn(
                              label: Text(
                                col,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                        rows: accounts.map((a) {
                          final origIdx = _currentAccounts.indexOf(a);
                          final statusText = (a['loan_status'] ?? '-').toString();
                          final phText = (a['payment_history_status'] ?? 'Not Available').toString();
                          final overdue = (a['overdue_amount'] as num?)?.toDouble() ?? 0;
                          final writeoff = (a['total_writeoff_amount'] as num?)?.toDouble() ?? 0;
                          final settlement = (a['settlement_amount'] as num?)?.toDouble() ?? 0;

                          return DataRow(
                            cells: [
                              DataCell(
                                IconButton(
                                  tooltip: 'Edit row',
                                  onPressed: () => _editOrAddAccountDialog(editIndex: origIdx),
                                  icon: const Icon(Icons.edit_outlined, size: 17, color: AppTheme.royalGold),
                                ),
                              ),
                              DataCell(Text('${a['account_type'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5))),
                              DataCell(Text('${a['account_number'] ?? '-'}', style: const TextStyle(fontSize: 12))),
                              DataCell(Text('${a['lender_type'] ?? '-'}', style: const TextStyle(fontSize: 12))),
                              DataCell(Text(_fmtAmt(a['loan_amount']), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5))),
                              DataCell(Text('${a['credit_grantor'] ?? 'Not Disclosed'}', style: const TextStyle(fontSize: 12.5))),
                              DataCell(Text('${a['ownership'] ?? 'Individual'}', style: const TextStyle(fontSize: 12))),
                              DataCell(Text('${a['loan_disbursement_date'] ?? '-'}', style: const TextStyle(fontSize: 12))),
                              DataCell(
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: _loanStatusColor(statusText).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    statusText,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: _loanStatusColor(statusText),
                                    ),
                                  ),
                                ),
                              ),
                              DataCell(Text('${a['loan_closure_date'] ?? '-'}', style: const TextStyle(fontSize: 12))),
                              DataCell(Text(_fmtAmt(a['current_balance']), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5))),
                              DataCell(Text(_fmtAmt(a['emi']), style: const TextStyle(fontSize: 12.5))),
                              DataCell(Text('${a['tenure'] ?? '-'}', style: const TextStyle(fontSize: 12))),
                              DataCell(
                                Text(
                                  _fmtAmt(overdue),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: overdue > 0 ? FontWeight.bold : FontWeight.normal,
                                    color: overdue > 0 ? AppTheme.rubyRed : AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  _fmtAmt(writeoff),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: writeoff > 0 ? FontWeight.bold : FontWeight.normal,
                                    color: writeoff > 0 ? AppTheme.rubyRed : AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  _fmtAmt(settlement),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: settlement > 0 ? FontWeight.bold : FontWeight.normal,
                                    color: settlement > 0 ? AppTheme.rubyRed : AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              DataCell(
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 280),
                                  child: Text(
                                    phText,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _paymentStatusColor(phText),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
              ] else if (_activeSubTab == 1) ...[
                const SizedBox(height: 14),
                _buildApplicantSummaryGrid(s, analysis),
              ] else ...[
                const SizedBox(height: 14),
                _buildEnquiriesList(),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _kpiTile(String title, String value, String sub, Color accent) {
    return Container(
      width: 215,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: accent),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(sub, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _buildApplicantSummaryGrid(Map<String, dynamic> s, Map<String, dynamic> analysis) {
    final entries = <MapEntry<String, String>>[
      MapEntry('Applicant Name', '${s['applicant_name'] ?? '-'}'),
      MapEntry('PAN Number', '${s['pan_number'] ?? '-'}'),
      MapEntry('Date of Birth', '${s['dob'] ?? '-'}'),
      MapEntry('Gender', '${s['gender'] ?? '-'}'),
      MapEntry('Mobile', '${s['mobile'] ?? '-'}'),
      MapEntry('Email', '${s['email'] ?? '-'}'),
      MapEntry('Credit Bureau', '${s['bureau_name'] ?? 'TransUnion CIBIL'}'),
      MapEntry('CIBIL Score', s['cibil_score'] != null ? '${s['cibil_score']}' : 'Not Available'),
      MapEntry('Control Number', '${s['control_number'] ?? '-'}'),
      MapEntry('Report Date', '${s['report_date'] ?? '-'}'),
      MapEntry('Max DPD Observed', '${s['max_dpd_overall'] ?? 0} Days'),
      MapEntry('Extraction Engine', '${analysis['extraction_engine'] ?? '-'}'),
      MapEntry('Source PDF', '${analysis['file_name'] ?? '-'}'),
      MapEntry('Analyzed By', '${analysis['analyzed_by_name'] ?? '-'}'),
    ];

    return Wrap(
      spacing: 12,
      runSpacing: 10,
      children: entries.map((e) {
        return Container(
          width: 240,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.obsidianLight,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.key, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
              const SizedBox(height: 3),
              Text(
                e.value.trim().isEmpty ? '-' : e.value,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildEnquiriesList() {
    final enquiries = _currentEnquiries;
    if (enquiries.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'No credit enquiries table detected in this PDF report.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('#', style: TextStyle(fontWeight: FontWeight.bold))),
          DataColumn(label: Text('Enquiry Date', style: TextStyle(fontWeight: FontWeight.bold))),
          DataColumn(label: Text('Reporting Institution', style: TextStyle(fontWeight: FontWeight.bold))),
          DataColumn(label: Text('Purpose', style: TextStyle(fontWeight: FontWeight.bold))),
          DataColumn(label: Text('Amount', style: TextStyle(fontWeight: FontWeight.bold))),
        ],
        rows: List.generate(enquiries.length, (i) {
          final e = enquiries[i];
          return DataRow(
            cells: [
              DataCell(Text('${i + 1}')),
              DataCell(Text('${e['enquiry_date'] ?? '-'}')),
              DataCell(Text('${e['member_name'] ?? 'Not Disclosed'}')),
              DataCell(Text('${e['enquiry_purpose'] ?? '-'}')),
              DataCell(Text(_fmtAmt(e['enquiry_amount']))),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildHistorySection(bool isMobile) {
    return GlassCard(
      padding: isMobile ? 14 : 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.history, color: AppTheme.royalGold, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Saved CIBIL Analyses History',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: isMobile ? 190 : 250,
                    child: TextField(
                      controller: _historySearchCtrl,
                      onSubmitted: (v) => _loadHistory(query: v),
                      decoration: const InputDecoration(
                        hintText: 'Search name, PAN, file...',
                        isDense: true,
                        prefixIcon: Icon(Icons.search, size: 17),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Refresh history',
                    onPressed: () => _loadHistory(),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_loadingHistory)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_history.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: AppTheme.obsidianLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'No CIBIL reports analyzed yet. Upload a CIBIL PDF above to generate your first complete 16-column Excel report.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textSecondary),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _history.length,
              separatorBuilder: (_, _) => const Divider(height: 16),
              itemBuilder: (_, idx) {
                final item = _history[idx];
                final id = (item['id'] ?? '').toString();
                final score = (item['cibil_score'] as num?)?.toInt();
                final isSelected = (_currentAnalysis?['id'] ?? '').toString() == id;
                final name = (item['applicant_name'] ?? '').toString().trim();
                final pan = (item['pan_number'] ?? '').toString().trim();
                final fileName = (item['file_name'] ?? 'cibil.pdf').toString();

                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppTheme.royalGold.withValues(alpha: 0.08)
                        : AppTheme.obsidianLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? AppTheme.royalGold.withValues(alpha: 0.4)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: _scoreColor(score).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              score != null ? '$score' : 'N/A',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: _scoreColor(score),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name.isNotEmpty ? name : fileName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${pan.isNotEmpty ? 'PAN: $pan • ' : ''}Accounts: ${item['total_accounts'] ?? 0} (Active: ${item['active_accounts'] ?? 0}) • Balance: ${_fmtAmt(item['total_current_balance'])} • Overdue: ${_fmtAmt(item['total_overdue'])}',
                                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                              ),
                              Text(
                                'File: $fileName • By: ${item['analyzed_by_name'] ?? 'CRM'} • ${(item['created_at'] ?? '').toString().split('T').first}',
                                style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _openSavedAnalysis(id),
                            icon: const Icon(Icons.visibility_outlined, size: 16),
                            label: const Text('View'),
                          ),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.emeraldGreen,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => _downloadExcel(analysisId: id),
                            icon: const Icon(Icons.download_outlined, size: 16),
                            label: const Text('Excel (.xlsx)'),
                          ),
                          IconButton(
                            tooltip: 'Delete analysis',
                            onPressed: () => _deleteSavedAnalysis(item),
                            icon: const Icon(Icons.delete_outline, color: AppTheme.rubyRed),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _FeatureBadge extends StatelessWidget {
  final IconData icon;
  final String text;

  const _FeatureBadge({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.obsidianLight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppTheme.royalGold),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
          ),
        ],
      ),
    );
  }
}
