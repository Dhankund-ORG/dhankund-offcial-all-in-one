import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api_service.dart';
import '../../cloudflare_r2_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/responsive_utils.dart';
import '../../utils/indian_currency.dart';
import '../../widgets/glass_card.dart';
import 'cibil_analyzer_page.dart';

/// Page 2 of the full-screen Loan Pipeline Lead workflow:
/// Dedicated Financial Verification & Fetch desk for:
///   1) Fetch CIBIL Score
///   2) Fetch Bank Statement
///   3) Fetch ITR
/// Supports Primary Applicant AND every Co-Applicant (1..3).
class LoanFinancialFetchPage extends StatefulWidget {
  final String loanId;
  final Map<String, dynamic> leadSnapshot;

  const LoanFinancialFetchPage({
    super.key,
    required this.loanId,
    required this.leadSnapshot,
  });

  @override
  State<LoanFinancialFetchPage> createState() => _LoanFinancialFetchPageState();
}

class _LoanFinancialFetchPageState extends State<LoanFinancialFetchPage> {
  final ApiService _apiService = ApiService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  late Map<String, dynamic> _lead;
  late Map<String, dynamic> _verifications;
  late List<Map<String, dynamic>> _coApplicants;

  int _selectedPersonIndex = 0; // 0 = Primary Applicant, 1..N = Co-Applicants
  bool _saving = false;
  final Set<String> _fetchingKeys = {};
  final Set<String> _uploadingKeys = {};
  final Map<String, String> _inlineAlerts = {};

  // Per-person text controllers keyed by personKey ('applicant' or 'co_0', 'co_1'...)
  final Map<String, TextEditingController> _cibilScoreCtrls = {};
  final Map<String, TextEditingController> _bankNameCtrls = {};
  final Map<String, TextEditingController> _bankRemarksCtrls = {};
  final Map<String, TextEditingController> _itrRemarksCtrls = {};
  final Map<String, bool> _cibilConsents = {};
  final Map<String, bool> _bankConsents = {};
  final Map<String, bool> _itrConsents = {};
  final Map<String, String> _bankPeriods = {};
  final Map<String, String> _itrYears = {};

  static const List<String> _bankPeriodOptions = [
    'Last 6 Months',
    'Last 12 Months',
    'Last 3 Months',
  ];

  static const List<String> _itrYearOptions = [
    'Last 3 Years (AY 2024-25 to 2026-27)',
    'Last 2 Years (AY 2025-26 to 2026-27)',
    'Latest Assessment Year (AY 2026-27)',
  ];

  @override
  void initState() {
    super.initState();
    _lead = Map<String, dynamic>.from(widget.leadSnapshot);
    final rawCo = _lead['co_applicants'];
    _coApplicants = rawCo is List
        ? rawCo.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];

    final rawFv = _lead['financial_verifications'];
    _verifications = rawFv is Map
        ? Map<String, dynamic>.from(rawFv)
        : <String, dynamic>{};

    _ensurePersonState('applicant', _getPersonFv('applicant'), initialCibil: _lead['applicant_cibil']);
    for (int i = 0; i < _coApplicants.length; i++) {
      _ensurePersonState('co_$i', _getPersonFv('co_$i'), initialCibil: _coApplicants[i]['cibil']);
    }
  }

  @override
  void dispose() {
    for (final c in _cibilScoreCtrls.values) {
      c.dispose();
    }
    for (final c in _bankNameCtrls.values) {
      c.dispose();
    }
    for (final c in _bankRemarksCtrls.values) {
      c.dispose();
    }
    for (final c in _itrRemarksCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _personKey(int personIndex) => personIndex == 0 ? 'applicant' : 'co_${personIndex - 1}';

  Map<String, dynamic> _getPersonFv(String key) {
    if (key == 'applicant') {
      final raw = _verifications['applicant'];
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return <String, dynamic>{};
    }
    final idx = int.tryParse(key.replaceFirst('co_', '')) ?? 0;
    final list = _verifications['co_applicants'];
    if (list is List && idx >= 0 && idx < list.length && list[idx] is Map) {
      return Map<String, dynamic>.from(list[idx] as Map);
    }
    return <String, dynamic>{};
  }

  void _setPersonSection(String key, String section, Map<String, dynamic> value) {
    if (key == 'applicant') {
      final cur = _getPersonFv('applicant');
      cur[section] = value;
      _verifications['applicant'] = cur;
      return;
    }
    final idx = int.tryParse(key.replaceFirst('co_', '')) ?? 0;
    final rawList = _verifications['co_applicants'];
    final list = rawList is List
        ? rawList.map((e) => e is Map ? Map<String, dynamic>.from(e) : <String, dynamic>{}).toList()
        : <Map<String, dynamic>>[];
    while (list.length <= idx) {
      list.add(<String, dynamic>{});
    }
    list[idx][section] = value;
    _verifications['co_applicants'] = list;
  }

  void _ensurePersonState(String key, Map<String, dynamic> fv, {dynamic initialCibil}) {
    final cibilMap = fv['cibil'] is Map ? Map<String, dynamic>.from(fv['cibil']) : <String, dynamic>{};
    final bankMap = fv['bank_statement'] is Map ? Map<String, dynamic>.from(fv['bank_statement']) : <String, dynamic>{};
    final itrMap = fv['itr'] is Map ? Map<String, dynamic>.from(fv['itr']) : <String, dynamic>{};

    final scoreVal = cibilMap['score'] ?? initialCibil;
    _cibilScoreCtrls[key] = TextEditingController(text: scoreVal != null ? '$scoreVal' : '');
    _bankNameCtrls[key] = TextEditingController(text: (bankMap['bank_name'] ?? '').toString());
    _bankRemarksCtrls[key] = TextEditingController(text: (bankMap['summary'] ?? '').toString());
    _itrRemarksCtrls[key] = TextEditingController(text: (itrMap['summary'] ?? '').toString());

    _cibilConsents[key] = true;
    _bankConsents[key] = true;
    _itrConsents[key] = true;

    final savedPeriod = (bankMap['period'] ?? '').toString();
    _bankPeriods[key] = _bankPeriodOptions.contains(savedPeriod) ? savedPeriod : _bankPeriodOptions.first;

    final savedYr = (itrMap['assessment_year'] ?? '').toString();
    _itrYears[key] = _itrYearOptions.contains(savedYr) ? savedYr : _itrYearOptions.first;
  }

  Map<String, String> _personDetails(int personIndex) {
    if (personIndex == 0) {
      return {
        'label': 'Primary Applicant',
        'name': (_lead['full_name'] ?? 'Applicant').toString(),
        'pan': (_lead['pan_number'] ?? '').toString(),
        'mobile': (_lead['mobile_number'] ?? '').toString(),
        'occupation': (_lead['occupation'] ?? 'Salaried').toString(),
      };
    }
    final co = _coApplicants[personIndex - 1];
    return {
      'label': 'Co-Applicant $personIndex',
      'name': (co['full_name'] ?? 'Co-Applicant $personIndex').toString(),
      'pan': (co['pan_number'] ?? '').toString(),
      'mobile': (co['mobile_number'] ?? '').toString(),
      'occupation': (co['occupation'] ?? 'Salaried').toString(),
    };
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

  Future<void> _triggerFetch(int personIndex, String type) async {
    final key = _personKey(personIndex);
    final fetchKey = '${key}_$type';
    if (_fetchingKeys.contains(fetchKey)) return;

    final details = _personDetails(personIndex);
    final pan = details['pan']?.trim() ?? '';
    final mobile = details['mobile']?.trim() ?? '';

    if ((type == 'cibil' || type == 'itr') && pan.isEmpty) {
      _toast('Please enter PAN Card Number for ${details['label']} on Step 1 before fetching.', error: true);
      return;
    }
    if (type == 'bank_statement' && mobile.isEmpty) {
      _toast('Please enter Mobile Number for ${details['label']} on Step 1 before fetching.', error: true);
      return;
    }

    final consentOk = type == 'cibil'
        ? (_cibilConsents[key] ?? true)
        : type == 'bank_statement'
            ? (_bankConsents[key] ?? true)
            : (_itrConsents[key] ?? true);
    if (!consentOk) {
      _toast('Customer consent checkbox is required to trigger live fetch.', error: true);
      return;
    }

    setState(() {
      _fetchingKeys.add(fetchKey);
      _inlineAlerts.remove(fetchKey);
    });

    try {
      final months = (_bankPeriods[key] ?? '').contains('12')
          ? 12
          : (_bankPeriods[key] ?? '').contains('3')
              ? 3
              : 6;

      final res = await _apiService.triggerLoanFinancialFetch(widget.loanId, {
        'target': personIndex == 0 ? 'applicant' : 'co_applicant',
        if (personIndex > 0) 'co_applicant_index': personIndex - 1,
        'type': type,
        'full_name': details['name'] ?? '',
        'pan_number': pan,
        'mobile_number': mobile,
        'consent': true,
        'bank_name': _bankNameCtrls[key]?.text.trim() ?? '',
        'months': months,
        'assessment_year': _itrYears[key] ?? _itrYearOptions.first,
      });

      if (!mounted) return;
      if (res['financial_verifications'] is Map) {
        setState(() {
          _verifications = Map<String, dynamic>.from(res['financial_verifications'] as Map);
          final updatedFv = _getPersonFv(key);
          if (type == 'cibil' && updatedFv['cibil'] is Map && updatedFv['cibil']['score'] != null) {
            _cibilScoreCtrls[key]?.text = '${updatedFv['cibil']['score']}';
          }
        });
      }
      _toast('${type.toUpperCase().replaceAll('_', ' ')} fetched successfully for ${details['label']}!');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _inlineAlerts[fetchKey] = e.message;
      });
      _toast(e.message, error: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _inlineAlerts[fetchKey] = e.toString();
      });
      _toast('Fetch failed: $e', error: true);
    } finally {
      if (mounted) {
        setState(() => _fetchingKeys.remove(fetchKey));
      }
    }
  }

  Future<void> _uploadReport(int personIndex, String type) async {
    final key = _personKey(personIndex);
    final uploadKey = '${key}_$type';
    if (_uploadingKeys.contains(uploadKey)) return;

    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null) return;

    setState(() => _uploadingKeys.add(uploadKey));
    try {
      final bytes = await file.readAsBytes();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final uploadedUrl = await _r2Service.uploadDocument(
        'financial_verifications/${widget.loanId}/${key}_${type}_${ts}_$safeName',
        bytes,
      );
      if (!mounted) return;
      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        _toast('Failed to upload report file.', error: true);
        return;
      }

      final curFv = _getPersonFv(key);
      final curSection = curFv[type] is Map
          ? Map<String, dynamic>.from(curFv[type] as Map)
          : <String, dynamic>{};
      curSection['report_url'] = uploadedUrl;
      curSection['report_name'] = file.name;
      curSection['status'] = (curSection['status'] == 'Fetched') ? 'Fetched' : 'Uploaded';
      curSection['updated_at'] = DateTime.now().toUtc().toIso8601String();

      setState(() {
        _setPersonSection(key, type, curSection);
      });
      _toast('Report "${file.name}" uploaded successfully.');
    } catch (e) {
      _toast('Upload error: $e', error: true);
    } finally {
      if (mounted) setState(() => _uploadingKeys.remove(uploadKey));
    }
  }

  Future<void> _openReportUrl(String storedValue) async {
    if (storedValue.isEmpty) return;
    try {
      String? url;
      if (storedValue.startsWith('http://') || storedValue.startsWith('https://')) {
        url = storedValue;
      } else {
        url = await _r2Service.getBankerDocumentUrl(storedValue);
      }
      if (url == null || url.isEmpty) {
        _toast('Could not open report file.', error: true);
        return;
      }
      final uri = Uri.parse(url);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        _toast('Could not launch browser for report.', error: true);
      }
    } catch (e) {
      _toast('Could not open report: $e', error: true);
    }
  }

  void _syncLocalControllersIntoVerifications() {
    final totalPersons = 1 + _coApplicants.length;
    for (int i = 0; i < totalPersons; i++) {
      final key = _personKey(i);
      final curFv = _getPersonFv(key);

      // CIBIL
      final cibilMap = curFv['cibil'] is Map
          ? Map<String, dynamic>.from(curFv['cibil'] as Map)
          : <String, dynamic>{};
      final scoreText = _cibilScoreCtrls[key]?.text.trim() ?? '';
      final parsedScore = int.tryParse(scoreText);
      if (parsedScore != null) {
        cibilMap['score'] = parsedScore;
        cibilMap['status'] = cibilMap['status'] ?? 'Recorded';
      } else if (scoreText.isEmpty) {
        cibilMap.remove('score');
      }
      if (cibilMap.isNotEmpty) {
        _setPersonSection(key, 'cibil', cibilMap);
      }

      // Bank Statement
      final bankMap = curFv['bank_statement'] is Map
          ? Map<String, dynamic>.from(curFv['bank_statement'] as Map)
          : <String, dynamic>{};
      final bankName = _bankNameCtrls[key]?.text.trim() ?? '';
      final bankRemarks = _bankRemarksCtrls[key]?.text.trim() ?? '';
      if (bankName.isNotEmpty) bankMap['bank_name'] = bankName;
      if (bankRemarks.isNotEmpty) bankMap['summary'] = bankRemarks;
      bankMap['period'] = _bankPeriods[key] ?? _bankPeriodOptions.first;
      if (bankMap.isNotEmpty) {
        _setPersonSection(key, 'bank_statement', bankMap);
      }

      // ITR
      final itrMap = curFv['itr'] is Map
          ? Map<String, dynamic>.from(curFv['itr'] as Map)
          : <String, dynamic>{};
      final itrRemarks = _itrRemarksCtrls[key]?.text.trim() ?? '';
      if (itrRemarks.isNotEmpty) itrMap['summary'] = itrRemarks;
      itrMap['assessment_year'] = _itrYears[key] ?? _itrYearOptions.first;
      if (itrMap.isNotEmpty) {
        _setPersonSection(key, 'itr', itrMap);
      }

      // Sync cibil back onto co-applicant array too
      if (i > 0) {
        _coApplicants[i - 1]['cibil'] = parsedScore;
      }
    }
  }

  Future<void> _saveAll({bool popAfter = true}) async {
    // Validate CIBIL ranges if entered
    final totalPersons = 1 + _coApplicants.length;
    for (int i = 0; i < totalPersons; i++) {
      final key = _personKey(i);
      final raw = _cibilScoreCtrls[key]?.text.trim() ?? '';
      if (raw.isNotEmpty) {
        final score = int.tryParse(raw);
        if (score == null || score < 300 || score > 900) {
          _toast('${_personDetails(i)['label']} CIBIL score must be between 300 and 900.', error: true);
          return;
        }
      }
    }

    _syncLocalControllersIntoVerifications();
    final appScore = int.tryParse(_cibilScoreCtrls['applicant']?.text.trim() ?? '');

    setState(() => _saving = true);
    try {
      await _apiService.saveLoanFinancialVerifications(
        widget.loanId,
        financialVerifications: _verifications,
        applicantCibil: appScore,
        coApplicants: _coApplicants,
      );
      if (!mounted) return;
      _toast('Financial verification details saved successfully!');
      if (popAfter) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      _toast('Could not save financial verifications: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildStatusBadge(String status) {
    Color color = AppTheme.textSecondary;
    if (status == 'Fetched' || status == 'Verified') {
      color = AppTheme.emeraldGreen;
    } else if (status == 'Uploaded' || status == 'Recorded') {
      color = AppTheme.royalGold;
    } else if (status == 'Pending') {
      color = Colors.orange;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(
        status,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  Widget _buildAlertBanner(String? message) {
    if (message == null || message.trim().isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amber.shade700.withOpacity(0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: Colors.amber.shade900),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12.5, color: Colors.amber.shade900, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportFileRow(int personIndex, String type, Map<String, dynamic> sectionMap) {
    final key = _personKey(personIndex);
    final uploadKey = '${key}_$type';
    final isUploading = _uploadingKeys.contains(uploadKey);
    final reportUrl = (sectionMap['report_url'] ?? '').toString().trim();
    final reportName = (sectionMap['report_name'] ?? '').toString().trim();
    final hasFile = reportUrl.isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.obsidianLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasFile ? Icons.check_circle : Icons.description_outlined,
                size: 18,
                color: hasFile ? AppTheme.emeraldGreen : AppTheme.textSecondary,
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: Text(
                  hasFile
                      ? (reportName.isNotEmpty ? reportName : 'Report attached')
                      : 'No report PDF attached yet',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: hasFile ? FontWeight.w600 : FontWeight.normal,
                    color: hasFile ? AppTheme.emeraldGreen : AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasFile) ...[
                OutlinedButton.icon(
                  onPressed: () => _openReportUrl(reportUrl),
                  icon: const Icon(Icons.open_in_new, size: 15),
                  label: const Text('View Report', style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
              ],
              OutlinedButton.icon(
                onPressed: isUploading ? null : () => _uploadReport(personIndex, type),
                icon: isUploading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file, size: 15),
                label: Text(
                  isUploading ? 'Uploading...' : (hasFile ? 'Replace PDF' : 'Upload PDF'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPersonVerificationDesk(int personIndex) {
    final key = _personKey(personIndex);
    final details = _personDetails(personIndex);
    final fv = _getPersonFv(key);
    final cibilMap = fv['cibil'] is Map ? Map<String, dynamic>.from(fv['cibil'] as Map) : <String, dynamic>{};
    final bankMap = fv['bank_statement'] is Map ? Map<String, dynamic>.from(fv['bank_statement'] as Map) : <String, dynamic>{};
    final itrMap = fv['itr'] is Map ? Map<String, dynamic>.from(fv['itr'] as Map) : <String, dynamic>{};

    final cibilStatus = (cibilMap['status'] ?? ((_cibilScoreCtrls[key]?.text.trim().isNotEmpty ?? false) ? 'Recorded' : 'Not Fetched')).toString();
    final bankStatus = (bankMap['status'] ?? 'Not Fetched').toString();
    final itrStatus = (itrMap['status'] ?? 'Not Fetched').toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Identity Banner for active person
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.royalGold.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.royalGold.withOpacity(0.28)),
          ),
          child: Wrap(
            spacing: 20,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.person_pin, color: AppTheme.royalGold, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    '${details['label']}: ${details['name']}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppTheme.textPrimary),
                  ),
                ],
              ),
              Text('PAN: ${details['pan']!.isEmpty ? 'Not entered' : details['pan']}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
              Text('Mobile: ${details['mobile']!.isEmpty ? 'Not entered' : details['mobile']}',
                  style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
              Text('Occupation: ${details['occupation']}',
                  style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // 1. FETCH CIBIL SCORE CARD
        GlassCard(
          padding: 20,
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.speed, color: AppTheme.royalGold, size: 22),
                      SizedBox(width: 10),
                      Text('1. Fetch CIBIL Score', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
                    ],
                  ),
                  _buildStatusBadge(cibilStatus),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Fetch credit bureau score using PAN & Mobile with customer consent, or record/upload the verified bureau report.',
                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 14),
              CheckboxListTile(
                value: _cibilConsents[key] ?? true,
                onChanged: (v) => setState(() => _cibilConsents[key] = v ?? true),
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  'I confirm consent from ${details['name']} to fetch CIBIL / Credit Bureau report.',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: _fetchingKeys.contains('${key}_cibil')
                        ? null
                        : () => _triggerFetch(personIndex, 'cibil'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.royalGold,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    ),
                    icon: _fetchingKeys.contains('${key}_cibil')
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.cloud_download_outlined, size: 18),
                    label: Text(_fetchingKeys.contains('${key}_cibil') ? 'Fetching CIBIL...' : 'Fetch CIBIL Score'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => CibilAnalyzerPage(
                            initialLoanId: widget.loanId,
                            initialApplicantName: details['name'],
                            embeddedInRoute: true,
                          ),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.emeraldGreen,
                      side: const BorderSide(color: AppTheme.emeraldGreen),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                    icon: const Icon(Icons.table_view_outlined, size: 18),
                    label: const Text('Upload CIBIL PDF → Excel'),
                  ),
                  SizedBox(
                    width: 240,
                    child: TextFormField(
                      controller: _cibilScoreCtrls[key],
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'CIBIL Score (300 - 900)',
                        hintText: 'e.g. 765',
                        isDense: true,
                        prefixIcon: Icon(Icons.verified_outlined, size: 18),
                      ),
                    ),
                  ),
                  if (cibilMap['fetched_at'] != null)
                    Text(
                      'Last Fetched: ${cibilMap['fetched_at'].toString().substring(0, 10)}',
                      style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                ],
              ),
              _buildAlertBanner(_inlineAlerts['${key}_cibil']),
              const SizedBox(height: 14),
              _buildReportFileRow(personIndex, 'cibil', cibilMap),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. FETCH BANK STATEMENT CARD
        GlassCard(
          padding: 20,
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.account_balance, color: AppTheme.emeraldGreen, size: 22),
                      SizedBox(width: 10),
                      Text('2. Fetch Bank Statement', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
                    ],
                  ),
                  _buildStatusBadge(bankStatus),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Initiate Account Aggregator / Bank Statement pull or attach verified bank statement PDF for underwriting.',
                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _bankNameCtrls[key],
                      decoration: const InputDecoration(
                        labelText: 'Primary Bank Name',
                        hintText: 'e.g. HDFC Bank, SBI, ICICI Bank',
                        isDense: true,
                        prefixIcon: Icon(Icons.account_balance_outlined, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _bankPeriods[key] ?? _bankPeriodOptions.first,
                      dropdownColor: AppTheme.obsidianMedium,
                      decoration: const InputDecoration(
                        labelText: 'Statement Duration',
                        isDense: true,
                      ),
                      items: _bankPeriodOptions
                          .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _bankPeriods[key] = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                value: _bankConsents[key] ?? true,
                onChanged: (v) => setState(() => _bankConsents[key] = v ?? true),
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  'Customer consent obtained for Bank Statement / Account Aggregator fetch for ${details['name']}.',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: _fetchingKeys.contains('${key}_bank_statement')
                        ? null
                        : () => _triggerFetch(personIndex, 'bank_statement'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.emeraldGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    ),
                    icon: _fetchingKeys.contains('${key}_bank_statement')
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.sync, size: 18),
                    label: Text(_fetchingKeys.contains('${key}_bank_statement') ? 'Fetching Statement...' : 'Fetch Bank Statement'),
                  ),
                  SizedBox(
                    width: ResponsiveUtils.fieldWidth(context, 340),
                    child: TextFormField(
                      controller: _bankRemarksCtrls[key],
                      decoration: const InputDecoration(
                        labelText: 'Banking Summary / ABB Remarks',
                        hintText: 'e.g. Avg Monthly Balance, EMI bounces, salary credits',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              _buildAlertBanner(_inlineAlerts['${key}_bank_statement']),
              const SizedBox(height: 14),
              _buildReportFileRow(personIndex, 'bank_statement', bankMap),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3. FETCH ITR CARD
        GlassCard(
          padding: 20,
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.receipt_long, color: Colors.indigo, size: 22),
                      SizedBox(width: 10),
                      Text('3. Fetch ITR', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
                    ],
                  ),
                  _buildStatusBadge(itrStatus),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Fetch Income Tax Return (ITR-V / Computation / 26AS) via PAN verification API or upload verified ITR documents.',
                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _itrYears[key] ?? _itrYearOptions.first,
                      dropdownColor: AppTheme.obsidianMedium,
                      decoration: const InputDecoration(
                        labelText: 'Assessment Year Range',
                        isDense: true,
                      ),
                      items: _itrYearOptions
                          .map((y) => DropdownMenuItem(value: y, child: Text(y)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _itrYears[key] = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: TextFormField(
                      controller: _itrRemarksCtrls[key],
                      decoration: const InputDecoration(
                        labelText: 'ITR Income / Net Profit Remarks',
                        hintText: 'e.g. Gross Total Income, filing dates',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                value: _itrConsents[key] ?? true,
                onChanged: (v) => setState(() => _itrConsents[key] = v ?? true),
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  'Customer consent obtained for ITR fetch for ${details['name']}.',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: _fetchingKeys.contains('${key}_itr')
                    ? null
                    : () => _triggerFetch(personIndex, 'itr'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigo,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                ),
                icon: _fetchingKeys.contains('${key}_itr')
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.file_download_outlined, size: 18),
                label: Text(_fetchingKeys.contains('${key}_itr') ? 'Fetching ITR...' : 'Fetch ITR'),
              ),
              _buildAlertBanner(_inlineAlerts['${key}_itr']),
              const SizedBox(height: 14),
              _buildReportFileRow(personIndex, 'itr', itrMap),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final leadIdLabel = (_lead['lead_id'] ?? widget.loanId).toString();
    final totalPersons = 1 + _coApplicants.length;

    return Scaffold(
      backgroundColor: AppTheme.obsidianDark,
      appBar: AppBar(
        backgroundColor: AppTheme.obsidianMedium,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.textPrimary),
          onPressed: () => Navigator.of(context).pop(false),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Financial Fetch — CIBIL Score, Bank Statement & ITR',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: AppTheme.textPrimary),
            ),
            Text(
              'Step 2 of 2 • LEAD ID: $leadIdLabel • ${_lead['loan_type'] ?? 'Loan'} • ${formatIndianAmount(_lead['loan_amount'])}',
              style: const TextStyle(fontSize: 11.5, color: AppTheme.royalGold, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: ElevatedButton.icon(
              onPressed: _saving ? null : () => _saveAll(popAfter: true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.emeraldGreen,
                foregroundColor: Colors.white,
              ),
              icon: _saving
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.check_circle_outline, size: 18),
              label: Text(_saving ? 'Saving...' : 'Save & Finish'),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Person selector tabs: Applicant + Co-Applicants
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: List.generate(totalPersons, (idx) {
                    final info = _personDetails(idx);
                    final selected = _selectedPersonIndex == idx;
                    return ChoiceChip(
                      selected: selected,
                      selectedColor: AppTheme.royalGold,
                      backgroundColor: Colors.white,
                      avatar: Icon(
                        idx == 0 ? Icons.person : Icons.group_add_outlined,
                        size: 16,
                        color: selected ? Colors.white : AppTheme.royalGold,
                      ),
                      label: Text(
                        idx == 0
                            ? 'Primary Applicant (${info['name']})'
                            : 'Co-Applicant $idx (${info['name']})',
                        style: TextStyle(
                          color: selected ? Colors.white : AppTheme.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      onSelected: (_) => setState(() => _selectedPersonIndex = idx),
                    );
                  }),
                ),
                if (_coApplicants.isEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Tip: Add Co-Applicants on Step 1 (Lead Details) to also fetch CIBIL, Bank Statement, and ITR for Co-Applicants here.',
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                ],
                const SizedBox(height: 18),
                _buildPersonVerificationDesk(_selectedPersonIndex),
                const SizedBox(height: 28),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text('Back to Lead Details'),
                    ),
                    ElevatedButton.icon(
                      onPressed: _saving ? null : () => _saveAll(popAfter: true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.emeraldGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                      ),
                      icon: _saving
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.save, size: 18),
                      label: Text(_saving ? 'Saving...' : 'Save Financial Verifications & Finish'),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
