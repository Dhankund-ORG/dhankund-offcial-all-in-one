import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../cloudflare_r2_service.dart';
import '../../daily_leads_helpers.dart';
import '../../theme/app_theme.dart';
import '../../utils/indian_currency.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/document_actions.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/secure_delete_dialog.dart';
import 'daily_lead_detail_page.dart';

class DailyLeadsPage extends StatefulWidget {
  final VoidCallback? onConvertedToLoanPipeline;

  const DailyLeadsPage({super.key, this.onConvertedToLoanPipeline});

  @override
  State<DailyLeadsPage> createState() => _DailyLeadsPageState();
}

class _DailyLeadsPageState extends State<DailyLeadsPage> {
  final ApiService _apiService = ApiService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<Map<String, dynamic>> _leads = [];
  List<Map<String, dynamic>> _employees = [];
  bool _isLoading = true;
  bool _isAssigning = false;
  bool _filtersExpanded = true;
  bool _showBackToFiltersBtn = false;
  final Set<String> _convertingIds = {};
  final Set<String> _selectedLeadIds = {};

  String _searchQuery = '';
  String _selectedStatus = 'All';
  String _selectedLoanType = 'All';
  String _selectedFollowup = 'All';
  String _selectedAmountRange = 'All';
  String _selectedAssignedTo = 'All';
  DateTimeRange? _selectedDateRange;
  bool _onlyWithAttachments = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScrollChanged);
    _loadEmployees();
    _loadLeads();
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final shouldShow = _scrollController.offset > 220;
    if (shouldShow != _showBackToFiltersBtn) {
      setState(() => _showBackToFiltersBtn = shouldShow);
    }
  }

  Future<void> _loadEmployees() async {
    try {
      final list = await _apiService.fetchCrmEmployees();
      if (!mounted) return;
      setState(() => _employees = list);
    } catch (_) {}
  }

  String _employeeDisplayName(Map<String, dynamic> lead) {
    final directName = (lead['assigned_to_name'] ?? '').toString().trim();
    if (directName.isNotEmpty) return directName;
    final empId = (lead['assigned_to'] ?? '').toString().trim();
    if (empId.isEmpty) return '';
    for (final e in _employees) {
      if (e['id'].toString() == empId || (e['email'] ?? '').toString().toLowerCase() == empId.toLowerCase()) {
        return (e['name'] ?? e['email'] ?? empId).toString();
      }
    }
    return empId;
  }

  String _employeeAllottedMobile(Map<String, dynamic> lead) {
    final directMob = (lead['assigned_to_mobile'] ?? '').toString().trim();
    if (directMob.isNotEmpty) return directMob;
    final empId = (lead['assigned_to'] ?? '').toString().trim();
    if (empId.isNotEmpty) {
      for (final e in _employees) {
        if (e['id'].toString() == empId || (e['email'] ?? '').toString().toLowerCase() == empId.toLowerCase()) {
          final mob = (e['mobile'] ?? '').toString().trim();
          if (mob.isNotEmpty) return mob;
        }
      }
    }
    return (ApiClient.currentUserMobile ?? '').trim();
  }

  Future<void> _showEmployeeMobileAllotmentDialog() async {
    if (!ApiClient.isPrimaryAdmin) return;
    await _loadEmployees();
    if (!mounted) return;
    final allStaff = await _apiService.fetchCrmEmployees(includeAdmin: true).catchError((_) => _employees);
    if (!mounted) return;
    if (allStaff.isEmpty) {
      _toast('No active CRM employees found.', error: true);
      return;
    }

    final controllers = <String, TextEditingController>{};
    for (final emp in allStaff) {
      controllers[emp['id'].toString()] = TextEditingController(text: (emp['mobile'] ?? '').toString());
    }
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
              const Icon(Icons.phone_android, color: AppTheme.royalGold),
              const SizedBox(width: 8),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Employee Mobile Number Allotment',
                      style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    ),
                    Text(
                      'Allotted mobile numbers are automatically included in each employee\'s One-Click First-Time Greeting & WhatsApp message.',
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
            width: ResponsiveUtils.dialogWidth(ctx, 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: allStaff.map((emp) {
                  final id = emp['id'].toString();
                  final name = (emp['name'] ?? 'Employee').toString();
                  final email = (emp['email'] ?? '').toString();
                  final desig = (emp['designation'] ?? 'Staff').toString();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: PolicyPalette.cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$name ($desig)',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                          ),
                          Text(email, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
                          const SizedBox(height: 8),
                          TextField(
                            controller: controllers[id],
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'Allotted Official Mobile Number',
                              hintText: 'e.g. 9876543210',
                              prefixIcon: Icon(Icons.phone_outlined, size: 17),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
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
                        for (final emp in allStaff) {
                          final id = emp['id'].toString();
                          final newMob = (controllers[id]?.text ?? '').trim();
                          final oldMob = (emp['mobile'] ?? '').toString().trim();
                          if (newMob != oldMob) {
                            await _apiService.updateCrmEmployee(id, mobile: newMob);
                          }
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadEmployees();
                        await _loadLeads();
                        _toast('Employee allotted mobile numbers saved!');
                      } catch (e) {
                        _toast('Failed to save mobile numbers: $e', error: true);
                        if (ctx.mounted) setDialogState(() => saving = false);
                      }
                    },
              icon: saving
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.save, size: 16),
              label: const Text('Save Allotted Numbers'),
            ),
          ],
        ),
      ),
    );

    for (final c in controllers.values) {
      c.dispose();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScrollChanged);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadLeads() async {
    setState(() => _isLoading = true);
    try {
      final rows = await _apiService.fetchDailyLeads();
      if (!mounted) return;
      final validIds = rows.map((r) => (r['id'] ?? '').toString()).toSet();
      setState(() {
        _leads = rows;
        _selectedLeadIds.removeWhere((id) => !validIds.contains(id));
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast('Could not load daily leads: $e', error: true);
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

  List<Map<String, dynamic>> get _filteredLeads => filterDailyLeads(
        _leads,
        searchQuery: _searchQuery,
        status: _selectedStatus,
        loanType: _selectedLoanType,
        followupFilter: _selectedFollowup,
        amountRange: _selectedAmountRange,
        assignedTo: _selectedAssignedTo,
        dateRange: _selectedDateRange,
        onlyWithAttachments: _onlyWithAttachments,
      );

  int get _dueTodayOrOverdueCount {
    int count = 0;
    for (final l in _leads) {
      if ((l['status'] ?? '').toString().toLowerCase() == 'converted') continue;
      final b = classifyFollowupBucket(l['next_followup_at']);
      if (b == 'overdue' || b == 'today') count++;
    }
    return count;
  }

  int get _convertedCount =>
      _leads.where((l) => (l['status'] ?? '').toString().toLowerCase() == 'converted').length;

  int get _recordingsCount {
    int count = 0;
    for (final l in _leads) {
      final atts = l['attachments'];
      if (atts is List) {
        count += atts.where((a) => a is Map && a['kind'] == 'call_recording').length;
      }
    }
    return count;
  }

  Future<void> _openAttachment(Map<String, dynamic> att) async {
    final rawUrl = (att['url'] ?? '').toString().trim();
    if (rawUrl.isEmpty) return;
    try {
      String? signed;
      if (rawUrl.startsWith('http://') || rawUrl.startsWith('https://')) {
        signed = rawUrl;
      } else {
        signed = await _r2Service.getBankerDocumentUrl(rawUrl);
      }
      if (!mounted) return;
      if (signed == null || signed.isEmpty) {
        _toast('Could not generate secure link for attachment.', error: true);
        return;
      }
      await openDocumentLink(context, signed);
    } catch (e) {
      _toast('Could not open attachment: $e', error: true);
    }
  }

  Future<void> _convertOneClick(Map<String, dynamic> lead) async {
    final id = (lead['id'] ?? '').toString();
    if (id.isEmpty || _convertingIds.contains(id)) return;
    setState(() => _convertingIds.add(id));
    try {
      final res = await _apiService.convertDailyLeadToLoan(id);
      if (!mounted) return;
      final already = res['already_converted'] == true;
      final leadId = (res['lead_id'] ?? lead['lead_id'] ?? '').toString();
      await _loadLeads();
      if (!mounted) return;
      _toast(
        already
            ? 'Lead ($leadId) is already in Loan Pipelines.'
            : 'Lead ($leadId) converted to Loan Pipeline!',
      );
      widget.onConvertedToLoanPipeline?.call();
    } catch (e) {
      _toast('Conversion failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _convertingIds.remove(id));
    }
  }

  Future<void> _quickStatusChange(Map<String, dynamic> lead, String newStatus) async {
    final id = (lead['id'] ?? '').toString();
    if (id.isEmpty) return;
    if (newStatus == 'Converted') {
      await _convertOneClick(lead);
      return;
    }
    try {
      await _apiService.updateDailyLeadStatus(id, newStatus);
      await _loadLeads();
      _toast('Lead status updated to $newStatus.');
    } catch (e) {
      _toast('Status update failed: $e', error: true);
    }
  }

  Future<void> _confirmDelete(Map<String, dynamic> lead) async {
    final id = (lead['id'] ?? '').toString();
    final name = (lead['name'] ?? 'Lead').toString();
    await showDialog<bool>(
      context: context,
      builder: (_) => SecureDeleteDialog(
        title: 'Delete Daily Lead',
        content: 'Are you sure you want to permanently delete "$name"? This cannot be undone.',
        onDeleteConfirmed: () async {
          await _apiService.deleteDailyLead(id);
          await _loadLeads();
        },
      ),
    );
  }

  String _sanitizeName(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return cleaned.isEmpty ? 'attachment' : cleaned;
  }

  Future<void> _showLeadFormDialog({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: (existing?['name'] ?? '').toString());
    final mobileCtrl = TextEditingController(text: (existing?['mobile_no'] ?? '').toString());
    final altMobileCtrl = TextEditingController(text: (existing?['alternate_mobile_no'] ?? '').toString());
    final amountCtrl = TextEditingController(text: formatIndianInput(existing?['loan_amount']));
    final referredByCtrl = TextEditingController(text: (existing?['referred_by'] ?? '').toString());
    final descCtrl = TextEditingController(text: (existing?['description'] ?? '').toString());

    String selectedLoanType = dailyLeadLoanTypes.contains(existing?['loan_type'])
        ? existing!['loan_type'].toString()
        : dailyLeadLoanTypes.first;
    String selectedStatus = dailyLeadStatuses.contains(existing?['status'])
        ? existing!['status'].toString()
        : 'New';
    String selectedAssignedTo = (existing?['assigned_to'] ?? '').toString().trim();
    if (selectedAssignedTo.isNotEmpty &&
        !_employees.any((e) => e['id'].toString() == selectedAssignedTo)) {
      selectedAssignedTo = '';
    }

    DateTime? nextFollowup = existing?['next_followup_at'] != null
        ? DateTime.tryParse(existing!['next_followup_at'].toString())?.toLocal()
        : null;

    final List<Map<String, dynamic>> attachments = [];
    if (existing?['attachments'] is List) {
      for (final item in (existing!['attachments'] as List)) {
        if (item is Map) attachments.add(Map<String, dynamic>.from(item));
      }
    }

    bool uploading = false;
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> pickFollowupDateTime() async {
            final now = DateTime.now();
            final initial = nextFollowup ?? now.add(const Duration(hours: 2));
            final date = await showDatePicker(
              context: ctx,
              initialDate: initial,
              firstDate: now.subtract(const Duration(days: 30)),
              lastDate: now.add(const Duration(days: 365 * 2)),
            );
            if (date == null || !ctx.mounted) return;
            final time = await showTimePicker(
              context: ctx,
              initialTime: TimeOfDay.fromDateTime(initial),
            );
            if (time == null) return;
            setDialogState(() {
              nextFollowup = DateTime(date.year, date.month, date.day, time.hour, time.minute);
            });
          }

          Future<void> uploadAttachment(String kind) async {
            final file = await FilePicker.pickFile(
              type: kind == 'call_recording' ? FileType.custom : FileType.any,
              allowedExtensions: kind == 'call_recording'
                  ? const ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'opus', 'amr', 'webm']
                  : null,
            );
            if (file == null) return;
            setDialogState(() => uploading = true);
            try {
              final bytes = await file.readAsBytes();
              final ts = DateTime.now().millisecondsSinceEpoch;
              final folder = kind == 'call_recording' ? 'daily_leads/recordings' : 'daily_leads/docs';
              final key = '$folder/${ts}_${_sanitizeName(file.name)}';
              final url = await _r2Service.uploadDocument(key, bytes);
              if (url == null || url.isEmpty) {
                throw Exception('Upload failed. Check file type and 25 MB size limit.');
              }
              setDialogState(() {
                attachments.add({
                  'id': 'att_$ts',
                  'kind': kind,
                  'name': file.name,
                  'url': url,
                  'size': bytes.length,
                  'uploaded_at': DateTime.now().toUtc().toIso8601String(),
                });
              });
            } catch (e) {
              _toast('Attachment upload failed: $e', error: true);
            } finally {
              if (ctx.mounted) setDialogState(() => uploading = false);
            }
          }

          return AlertDialog(
            backgroundColor: AppTheme.obsidianMedium,
            insetPadding: ResponsiveUtils.isMobile(ctx)
                ? const EdgeInsets.symmetric(horizontal: 10, vertical: 14)
                : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(isEdit ? Icons.edit_note : Icons.person_add_alt_1, color: AppTheme.royalGold),
                    const SizedBox(width: 10),
                    Text(
                      isEdit ? 'Edit Daily Lead' : 'Add Daily New Lead',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    ),
                  ],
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
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Name *',
                                prefixIcon: Icon(Icons.person_outline, size: 18),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: mobileCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Mobile No. *',
                                prefixIcon: Icon(Icons.phone_outlined, size: 18),
                              ),
                              validator: (v) {
                                final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                                if (digits.length < 10) return 'Enter at least 10 digits';
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: altMobileCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Alternate Mobile No. (Optional)',
                          hintText: 'Second mobile number of the same person',
                          prefixIcon: Icon(Icons.phone_forwarded_outlined, size: 18),
                        ),
                        validator: (v) {
                          final raw = (v ?? '').trim();
                          if (raw.isEmpty) return null;
                          final digits = raw.replaceAll(RegExp(r'\D'), '');
                          if (digits.length < 10) return 'Enter at least 10 digits (or leave empty)';
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: amountCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: const [IndianNumberInputFormatter()],
                              decoration: const InputDecoration(
                                labelText: 'Loan Amount (₹)',
                                hintText: 'e.g. 3,00,000',
                                prefixIcon: Icon(Icons.currency_rupee, size: 18),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              isExpanded: true,
                              value: selectedLoanType,
                              dropdownColor: AppTheme.obsidianMedium,
                              decoration: const InputDecoration(
                                labelText: 'Loan Type',
                                prefixIcon: Icon(Icons.category_outlined, size: 18),
                              ),
                              items: dailyLeadLoanTypes
                                  .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                                  .toList(),
                              onChanged: (v) => setDialogState(() => selectedLoanType = v ?? dailyLeadLoanTypes.first),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: referredByCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Referred By',
                                hintText: 'DSA / Staff / Walk-in / Campaign',
                                prefixIcon: Icon(Icons.group_outlined, size: 18),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              isExpanded: true,
                              value: selectedStatus,
                              dropdownColor: AppTheme.obsidianMedium,
                              decoration: const InputDecoration(
                                labelText: 'Lead Status',
                                prefixIcon: Icon(Icons.flag_outlined, size: 18),
                              ),
                              items: dailyLeadStatuses
                                  .where((s) => s != 'Converted' || isEdit)
                                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                                  .toList(),
                              onChanged: (v) => setDialogState(() => selectedStatus = v ?? 'New'),
                            ),
                          ),
                        ],
                      ),
                      if (ApiClient.isPrimaryAdmin && _employees.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          value: selectedAssignedTo,
                          dropdownColor: AppTheme.obsidianMedium,
                          decoration: const InputDecoration(
                            labelText: 'Assign To Calling Employee',
                            prefixIcon: Icon(Icons.assignment_ind_outlined, size: 18),
                          ),
                          items: [
                            const DropdownMenuItem<String>(value: '', child: Text('Unassigned')),
                            ..._employees.map((emp) {
                              final id = emp['id'].toString();
                              final name = (emp['name'] ?? '').toString();
                              final email = (emp['email'] ?? '').toString();
                              return DropdownMenuItem<String>(
                                value: id,
                                child: Text('$name ($email)', overflow: TextOverflow.ellipsis),
                              );
                            }),
                          ],
                          onChanged: (v) => setDialogState(() => selectedAssignedTo = v ?? ''),
                        ),
                      ],
                      const SizedBox(height: 12),
                      // Next Follow-up Time Picker
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.obsidianLight,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.schedule, size: 18, color: AppTheme.royalGold),
                                const SizedBox(width: 8),
                                const Text(
                                  'Next Follow-up Time',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                                const Spacer(),
                                if (nextFollowup != null)
                                  TextButton(
                                    onPressed: () => setDialogState(() => nextFollowup = null),
                                    child: const Text('Clear', style: TextStyle(fontSize: 12)),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: pickFollowupDateTime,
                                  icon: const Icon(Icons.calendar_today, size: 14),
                                  label: Text(
                                    nextFollowup == null
                                        ? 'Select Date & Time'
                                        : formatDateTimeShort(nextFollowup!.toIso8601String()),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                ActionChip(
                                  label: const Text('+2 Hours', style: TextStyle(fontSize: 11)),
                                  onPressed: () => setDialogState(
                                    () => nextFollowup = DateTime.now().add(const Duration(hours: 2)),
                                  ),
                                ),
                                ActionChip(
                                  label: const Text('Tomorrow 11:00 AM', style: TextStyle(fontSize: 11)),
                                  onPressed: () {
                                    final t = DateTime.now().add(const Duration(days: 1));
                                    setDialogState(() => nextFollowup = DateTime(t.year, t.month, t.day, 11, 0));
                                  },
                                ),
                                ActionChip(
                                  label: const Text('+3 Days', style: TextStyle(fontSize: 11)),
                                  onPressed: () {
                                    final t = DateTime.now().add(const Duration(days: 3));
                                    setDialogState(() => nextFollowup = DateTime(t.year, t.month, t.day, 11, 0));
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Description / Call Summary',
                          hintText: 'Customer requirements, CIBIL remarks, income notes...',
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Attachments: Documents & Call Recordings
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.obsidianLight,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.attach_file, size: 18, color: AppTheme.royalGold),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'Documents & Call Recordings (Private R2 Storage)',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                ),
                                if (uploading)
                                  const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: uploading ? null : () => uploadAttachment('document'),
                                  icon: const Icon(Icons.upload_file, size: 16),
                                  label: const Text('Add Document'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: uploading ? null : () => uploadAttachment('call_recording'),
                                  icon: const Icon(Icons.mic_none, size: 16),
                                  label: const Text('Add Call Recording'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppTheme.emeraldGreen,
                                    side: const BorderSide(color: AppTheme.emeraldGreen),
                                  ),
                                ),
                              ],
                            ),
                            if (attachments.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              ...attachments.asMap().entries.map((entry) {
                                final idx = entry.key;
                                final att = entry.value;
                                final isAudio = att['kind'] == 'call_recording';
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        isAudio ? Icons.graphic_eq : Icons.description_outlined,
                                        size: 18,
                                        color: isAudio ? AppTheme.emeraldGreen : AppTheme.royalGold,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${isAudio ? "[Recording]" : "[Doc]"} ${att['name'] ?? 'Attachment'}',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: isAudio ? 'Play / Open Recording' : 'Open Document',
                                        icon: const Icon(Icons.open_in_new, size: 16, color: AppTheme.royalGold),
                                        onPressed: () => _openAttachment(att),
                                      ),
                                      IconButton(
                                        tooltip: 'Remove',
                                        icon: const Icon(Icons.delete_outline, size: 16, color: AppTheme.rubyRed),
                                        onPressed: () => setDialogState(() => attachments.removeAt(idx)),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                onPressed: (saving || uploading)
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setDialogState(() => saving = true);
                        try {
                          final payload = {
                            'name': nameCtrl.text.trim(),
                            'mobile_no': mobileCtrl.text.trim(),
                            'alternate_mobile_no': altMobileCtrl.text.trim(),
                            'loan_amount': stripIndianCommas(amountCtrl.text.trim()),
                            'loan_type': selectedLoanType,
                            'referred_by': referredByCtrl.text.trim(),
                            'description': descCtrl.text.trim(),
                            'next_followup_at': nextFollowup?.toUtc().toIso8601String() ?? '',
                            'status': selectedStatus,
                            'attachments': attachments,
                            if (ApiClient.isPrimaryAdmin) 'assigned_to': selectedAssignedTo,
                          };
                          if (isEdit) {
                            await _apiService.updateDailyLead(existing['id'].toString(), payload);
                          } else {
                            await _apiService.createDailyLead(payload);
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _loadLeads();
                          await _loadEmployees();
                          _toast(isEdit ? 'Daily lead updated!' : 'New daily lead added!');
                        } catch (e) {
                          _toast('Could not save lead: $e', error: true);
                          if (ctx.mounted) setDialogState(() => saving = false);
                        }
                      },
                icon: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.save, size: 18),
                label: Text(isEdit ? 'Save Changes' : 'Save Daily Lead'),
              ),
            ],
          );
        },
      ),
    );

    nameCtrl.dispose();
    mobileCtrl.dispose();
    altMobileCtrl.dispose();
    amountCtrl.dispose();
    referredByCtrl.dispose();
    descCtrl.dispose();
  }

  void _resetFilters() {
    setState(() {
      _searchController.clear();
      _searchQuery = '';
      _selectedStatus = 'All';
      _selectedLoanType = 'All';
      _selectedFollowup = 'All';
      _selectedAmountRange = 'All';
      _selectedAssignedTo = 'All';
      _selectedDateRange = null;
      _onlyWithAttachments = false;
    });
  }

  Future<void> _openLeadDetail(Map<String, dynamic> lead) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DailyLeadDetailPage(
          lead: lead,
          assignedEmployeeName: _employeeDisplayName(lead),
          assignedEmployeeMobile: _employeeAllottedMobile(lead),
          onConvertedToLoanPipeline: widget.onConvertedToLoanPipeline,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadLeads();
      await _loadEmployees();
    }
  }

  Future<void> _quickAssignSingleLead(Map<String, dynamic> lead, String employeeId) async {
    if (!ApiClient.isPrimaryAdmin) return;
    final id = (lead['id'] ?? '').toString();
    if (id.isEmpty) return;
    try {
      await _apiService.assignDailyLeads(
        mode: 'single',
        leadIds: [id],
        employeeId: employeeId.isEmpty ? null : employeeId,
      );
      await _loadLeads();
      await _loadEmployees();
      final empName = employeeId.isEmpty
          ? 'Unassigned'
          : (_employees.firstWhere(
                (e) => e['id'].toString() == employeeId,
                orElse: () => <String, dynamic>{'name': 'Employee'},
              )['name'] ??
              'Employee');
      _toast('Lead assigned to $empName.');
    } catch (e) {
      _toast('Could not assign lead: $e', error: true);
    }
  }

  /// Opens a multi-mode assignment dialog for selected leads:
  ///   1) Assign all selected leads to one employee (or unassign)
  ///   2) Equal Split (Round-Robin) across selected employees (e.g. all 5 staff)
  ///   3) Custom Counts per employee (e.g. Mayank: 20, Anil: 15, Pawan: 10...)
  Future<void> _showBulkAssignDialog({String initialMode = 'round_robin'}) async {
    if (!ApiClient.isPrimaryAdmin) return;
    if (_employees.isEmpty) {
      await _loadEmployees();
      if (!mounted) return;
      if (_employees.isEmpty) {
        _toast('No active CRM staff employees found.', error: true);
        return;
      }
    }
    final leadIds = _selectedLeadIds.isNotEmpty
        ? _selectedLeadIds.toList()
        : _filteredLeads.map((l) => (l['id'] ?? '').toString()).where((s) => s.isNotEmpty).toList();

    if (leadIds.isEmpty) {
      _toast('Select at least one lead to assign.', error: true);
      return;
    }

    String mode = initialMode;
    String singleEmployeeId = _employees.first['id'].toString();
    final Set<String> rrSelectedEmpIds = _employees.map((e) => e['id'].toString()).toSet();
    final Map<String, TextEditingController> customCountCtrls = {};
    final equalPreview = computeRoundRobinDistribution(leadIds.length, rrSelectedEmpIds.toList());
    for (final emp in _employees) {
      final id = emp['id'].toString();
      customCountCtrls[id] = TextEditingController(text: '${equalPreview[id] ?? 0}');
    }
    bool submitting = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final rrDist = computeRoundRobinDistribution(leadIds.length, rrSelectedEmpIds.toList());
          int customTotal = 0;
          for (final ctrl in customCountCtrls.values) {
            customTotal += int.tryParse(ctrl.text.trim()) ?? 0;
          }

          Future<void> submit() async {
            if (submitting) return;
            if (mode == 'round_robin' && rrSelectedEmpIds.isEmpty) {
              _toast('Select at least one employee to split leads.', error: true);
              return;
            }
            if (mode == 'custom_counts') {
              if (customTotal <= 0) {
                _toast('Enter lead count greater than 0 for at least one employee.', error: true);
                return;
              }
              if (customTotal > leadIds.length) {
                _toast('Total count ($customTotal) exceeds selected leads (${leadIds.length}).', error: true);
                return;
              }
            }
            setDialogState(() => submitting = true);
            setState(() => _isAssigning = true);
            try {
              Map<String, dynamic> res;
              if (mode == 'single') {
                res = await _apiService.assignDailyLeads(
                  mode: 'single',
                  leadIds: leadIds,
                  employeeId: singleEmployeeId.isEmpty ? null : singleEmployeeId,
                );
              } else if (mode == 'round_robin') {
                res = await _apiService.assignDailyLeads(
                  mode: 'round_robin',
                  leadIds: leadIds,
                  employeeIds: rrSelectedEmpIds.toList(),
                );
              } else {
                final counts = <String, int>{};
                for (final entry in customCountCtrls.entries) {
                  final n = int.tryParse(entry.value.text.trim()) ?? 0;
                  if (n > 0) counts[entry.key] = n;
                }
                res = await _apiService.assignDailyLeads(
                  mode: 'custom_counts',
                  leadIds: leadIds,
                  customCounts: counts,
                );
              }
              if (ctx.mounted) Navigator.pop(ctx);
              setState(() => _selectedLeadIds.clear());
              await _loadLeads();
              await _loadEmployees();
              final updated = res['updated_count'] ?? leadIds.length;
              _toast('Successfully assigned $updated leads for calling!');
            } catch (e) {
              _toast('Lead assignment failed: $e', error: true);
              if (ctx.mounted) setDialogState(() => submitting = false);
            } finally {
              if (mounted) setState(() => _isAssigning = false);
            }
          }

          return AlertDialog(
            backgroundColor: AppTheme.obsidianMedium,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                const Icon(Icons.assignment_ind, color: PolicyPalette.primaryFg),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Assign ${leadIds.length} ${leadIds.length == 1 ? 'Lead' : 'Leads'} to Employees',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      const Text(
                        'Distribute calling leads to one employee, split equally across staff, or specify custom counts per employee.',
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
              width: ResponsiveUtils.dialogWidth(ctx, 640),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Equal Split (Round-Robin)'),
                          selected: mode == 'round_robin',
                          onSelected: (_) => setDialogState(() => mode = 'round_robin'),
                        ),
                        ChoiceChip(
                          label: const Text('Custom Count per Employee'),
                          selected: mode == 'custom_counts',
                          onSelected: (_) => setDialogState(() => mode = 'custom_counts'),
                        ),
                        ChoiceChip(
                          label: const Text('Single Employee'),
                          selected: mode == 'single',
                          onSelected: (_) => setDialogState(() => mode = 'single'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (mode == 'single') ...[
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: singleEmployeeId,
                        dropdownColor: AppTheme.obsidianMedium,
                        decoration: const InputDecoration(
                          labelText: 'Select Employee',
                          prefixIcon: Icon(Icons.person_outline, size: 18),
                        ),
                        items: [
                          const DropdownMenuItem<String>(value: '', child: Text('Unassign (Remove Assignee)')),
                          ..._employees.map((e) => DropdownMenuItem<String>(
                                value: e['id'].toString(),
                                child: Text('${e['name']} (${e['email']})', overflow: TextOverflow.ellipsis),
                              )),
                        ],
                        onChanged: (v) => setDialogState(() => singleEmployeeId = v ?? ''),
                      ),
                    ] else if (mode == 'round_robin') ...[
                      const Text(
                        'Select employees to equally split the selected calling leads:',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                      ),
                      const SizedBox(height: 8),
                      ..._employees.map((emp) {
                        final id = emp['id'].toString();
                        final checked = rrSelectedEmpIds.contains(id);
                        final share = rrDist[id] ?? 0;
                        return CheckboxListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                          value: checked,
                          title: Text('${emp['name']} (${emp['email']})', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            checked ? 'Will receive $share calling leads' : 'Not included in this split',
                            style: TextStyle(fontSize: 11.5, color: checked ? AppTheme.emeraldGreen : AppTheme.textSecondary),
                          ),
                          onChanged: (v) {
                            setDialogState(() {
                              if (v == true) {
                                rrSelectedEmpIds.add(id);
                              } else {
                                rrSelectedEmpIds.remove(id);
                              }
                            });
                          },
                        );
                      }),
                    ] else ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Enter exact number of leads for each employee:',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: customTotal > leadIds.length ? PolicyPalette.negativeBg : PolicyPalette.positiveBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: customTotal > leadIds.length ? PolicyPalette.negativeBorder : PolicyPalette.positiveBorder,
                              ),
                            ),
                            child: Text(
                              'Allocated: $customTotal / ${leadIds.length}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: customTotal > leadIds.length ? PolicyPalette.negativeFg : PolicyPalette.positiveFg,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ..._employees.map((emp) {
                        final id = emp['id'].toString();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text((emp['name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                    Text((emp['email'] ?? '').toString(), style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 130,
                                child: TextField(
                                  controller: customCountCtrls[id],
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Leads Count', isDense: true),
                                  onChanged: (_) => setDialogState(() {}),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                onPressed: submitting ? null : submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.emeraldGreen,
                  foregroundColor: Colors.white,
                ),
                icon: submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.check, size: 18),
                label: Text(submitting ? 'Assigning...' : 'Confirm Assignment'),
              ),
            ],
          );
        },
      ),
    );

    for (final c in customCountCtrls.values) {
      c.dispose();
    }
  }

  Future<void> _callLeadMobile(String rawMobile) async {
    final digits = rawMobile.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: digits);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      _toast('Phone dialer not available on this device. Mobile: $rawMobile');
    }
  }

  Future<void> _showExcelImportDialog() async {
    bool isParsing = false;
    bool isImporting = false;
    bool skipDuplicates = true;
    String? fileName;
    String? parseError;
    List<int>? lastPickedBytes;
    String altMobileColSelection = 'auto'; // 'auto' | 'none' | column index as string
    String defaultLoanType = dailyLeadLoanTypes.first;
    final sourceCtrl = TextEditingController(text: 'Excel Import');
    Map<String, dynamic>? parseResult;
    String importAssignMode = 'unassigned'; // 'unassigned' | 'single' | 'split'
    String importSingleEmpId = _employees.isNotEmpty ? _employees.first['id'].toString() : '';
    final Set<String> importSplitEmpIds = _employees.map((e) => e['id'].toString()).toSet();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final parsedLeads = (parseResult?['leads'] is List)
              ? (parseResult!['leads'] as List).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
              : <Map<String, dynamic>>[];
          final invalidRows = (parseResult?['invalid_rows'] is List)
              ? (parseResult!['invalid_rows'] as List).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
              : <Map<String, dynamic>>[];
          final sheetColumns = (parseResult?['columns'] is List)
              ? (parseResult!['columns'] as List).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
              : <Map<String, dynamic>>[];
          final detectedCols = (parseResult?['detected_columns'] is Map)
              ? (parseResult!['detected_columns'] as Map).cast<String, dynamic>()
              : <String, dynamic>{};
          final detectedPrimaryCol = (detectedCols['mobile_no'] as num?)?.toInt();
          final detectedAltCol = (detectedCols['alternate_mobile_no'] as num?)?.toInt();
          final altMobileCount = (parseResult?['alternate_mobile_count'] ?? 0) as num;
          final existingDups = (parseResult?['existing_duplicates'] ?? 0) as num;
          final fileDups = (parseResult?['file_duplicates'] ?? 0) as num;
          final readyToImportCount = skipDuplicates
              ? parsedLeads
                  .where((l) => l['is_existing_duplicate'] != true && l['is_file_duplicate'] != true)
                  .length
              : parsedLeads.length;

          Future<void> parseBytes(List<int> bytes, {required String altCol}) async {
            setDialogState(() {
              isParsing = true;
              parseError = null;
            });
            try {
              final res = await _apiService.parseDailyLeadsSpreadsheet(
                bytes,
                altMobileCol: altCol,
              );
              if (!ctx.mounted) return;
              setDialogState(() {
                parseResult = res;
                isParsing = false;
              });
            } catch (e) {
              if (!ctx.mounted) return;
              setDialogState(() {
                isParsing = false;
                parseError = e.toString();
              });
            }
          }

          Future<void> pickAndParseSpreadsheet() async {
            try {
              final picked = await FilePicker.pickFile(
                type: FileType.custom,
                allowedExtensions: const ['xlsx', 'csv', 'tsv', 'xls', 'txt'],
              );
              if (picked == null) return;
              final bytes = await picked.readAsBytes();
              setDialogState(() {
                fileName = picked.name;
                lastPickedBytes = bytes;
                altMobileColSelection = 'auto';
                parseResult = null;
              });
              await parseBytes(bytes, altCol: 'auto');
            } catch (e) {
              if (!ctx.mounted) return;
              setDialogState(() {
                isParsing = false;
                parseError = e.toString();
              });
            }
          }

          Future<void> confirmBulkImport() async {
            if (parsedLeads.isEmpty || isImporting) return;
            setDialogState(() => isImporting = true);
            try {
              final res = await _apiService.bulkImportDailyLeads(
                leads: parsedLeads,
                defaults: {
                  'loan_type': defaultLoanType,
                  'referred_by': sourceCtrl.text.trim().isEmpty ? 'Excel Import' : sourceCtrl.text.trim(),
                  if (ApiClient.isPrimaryAdmin && importAssignMode == 'single' && importSingleEmpId.isNotEmpty)
                    'assigned_to': importSingleEmpId,
                },
                skipDuplicates: skipDuplicates,
                distributeTo: (ApiClient.isPrimaryAdmin && importAssignMode == 'split' && importSplitEmpIds.isNotEmpty)
                    ? importSplitEmpIds.toList()
                    : null,
              );
              final imported = res['imported_count'] ?? 0;
              final skipped = res['skipped_duplicates'] ?? 0;
              if (ctx.mounted) Navigator.pop(ctx);
              await _loadLeads();
              await _loadEmployees();
              _toast(
                'Imported $imported leads into Daily Leads!${skipped > 0 ? ' ($skipped duplicates skipped)' : ''}',
              );
            } catch (e) {
              if (!ctx.mounted) return;
              setDialogState(() => isImporting = false);
              _toast('Bulk import failed: $e', error: true);
            }
          }

          return AlertDialog(
            backgroundColor: AppTheme.obsidianMedium,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                const Icon(Icons.table_view_outlined, color: PolicyPalette.primaryFg),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Import Daily Leads from Excel / CSV',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      Text(
                        'Upload an Excel (.xlsx) or CSV sheet with Name & Mobile Number (plus optional Loan Type, Amount, Remarks).',
                        style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: isImporting ? null : () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                ),
              ],
            ),
            content: SizedBox(
              width: ResponsiveUtils.dialogWidth(ctx, 720),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Upload box
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: PolicyPalette.subtleSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: PolicyPalette.cardBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.upload_file, size: 28, color: PolicyPalette.primaryFg),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  fileName ?? 'Select Excel (.xlsx) or CSV File',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppTheme.textPrimary),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'Columns auto-detected: Name, Mobile Number, Alternate Mobile (Next Column), Loan Amount, Loan Type, Referred By, Remarks (Max 2,000 rows)',
                                  style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          ElevatedButton.icon(
                            onPressed: (isParsing || isImporting) ? null : pickAndParseSpreadsheet,
                            icon: isParsing
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                : const Icon(Icons.folder_open, size: 16),
                            label: Text(isParsing ? 'Reading...' : (fileName == null ? 'Choose Excel File' : 'Change File')),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Default values for imported leads
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            value: defaultLoanType,
                            dropdownColor: AppTheme.obsidianMedium,
                            decoration: const InputDecoration(
                              labelText: 'Default Loan Type (if missing in sheet)',
                              isDense: true,
                            ),
                            items: dailyLeadLoanTypes
                                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                                .toList(),
                            onChanged: (v) => setDialogState(() => defaultLoanType = v ?? dailyLeadLoanTypes.first),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: sourceCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Default Source / Referred By',
                              hintText: 'e.g. Excel Calling List - Dec',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Skip duplicate mobile numbers already in Daily Leads or repeated in file',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                      ),
                      value: skipDuplicates,
                      activeColor: AppTheme.emeraldGreen,
                      onChanged: (v) => setDialogState(() => skipDuplicates = v),
                    ),
                    if (ApiClient.isPrimaryAdmin && _employees.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: PolicyPalette.primaryBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: PolicyPalette.primaryBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Assign Imported Calling Leads to Employees:',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: PolicyPalette.primaryFg),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                ChoiceChip(
                                  label: const Text('Keep Unassigned', style: TextStyle(fontSize: 11.5)),
                                  selected: importAssignMode == 'unassigned',
                                  onSelected: (_) => setDialogState(() => importAssignMode = 'unassigned'),
                                ),
                                ChoiceChip(
                                  label: const Text('Split Equally Across Employees', style: TextStyle(fontSize: 11.5)),
                                  selected: importAssignMode == 'split',
                                  onSelected: (_) => setDialogState(() => importAssignMode = 'split'),
                                ),
                                ChoiceChip(
                                  label: const Text('Single Employee', style: TextStyle(fontSize: 11.5)),
                                  selected: importAssignMode == 'single',
                                  onSelected: (_) => setDialogState(() => importAssignMode = 'single'),
                                ),
                              ],
                            ),
                            if (importAssignMode == 'single') ...[
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                isExpanded: true,
                                value: importSingleEmpId,
                                dropdownColor: AppTheme.obsidianMedium,
                                decoration: const InputDecoration(
                                  labelText: 'Assign All Imported Leads To',
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                ),
                                items: _employees
                                    .map((e) => DropdownMenuItem<String>(
                                          value: e['id'].toString(),
                                          child: Text('${e['name']} (${e['email']})', overflow: TextOverflow.ellipsis),
                                        ))
                                    .toList(),
                                onChanged: (v) => setDialogState(() => importSingleEmpId = v ?? ''),
                              ),
                            ] else if (importAssignMode == 'split') ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: _employees.map((e) {
                                  final id = e['id'].toString();
                                  final sel = importSplitEmpIds.contains(id);
                                  return FilterChip(
                                    label: Text((e['name'] ?? '').toString(), style: const TextStyle(fontSize: 11.5)),
                                    selected: sel,
                                    onSelected: (v) {
                                      setDialogState(() {
                                        if (v) {
                                          importSplitEmpIds.add(id);
                                        } else {
                                          importSplitEmpIds.remove(id);
                                        }
                                      });
                                    },
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],

                    if (parseError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: PolicyPalette.negativeBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: PolicyPalette.negativeBorder),
                        ),
                        child: Text(parseError!, style: const TextStyle(color: PolicyPalette.negativeFg, fontSize: 12)),
                      ),
                    ],

                    if (parseResult != null) ...[
                      if (sheetColumns.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: PolicyPalette.subtleSurface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: PolicyPalette.cardBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.phone_forwarded_outlined, size: 17, color: AppTheme.emeraldGreen),
                                  const SizedBox(width: 6),
                                  const Expanded(
                                    child: Text(
                                      'Alternate Mobile Number Column (Same Person — Next Column / Custom)',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Builder(builder: (_) {
                                final altColItems = <DropdownMenuItem<String>>[
                                  DropdownMenuItem<String>(
                                    value: 'auto',
                                    child: Text(
                                      detectedAltCol != null
                                          ? 'Auto-Detected (Column ${sheetColumns.where((c) => (c['index'] as num?)?.toInt() == detectedAltCol).map((c) => (c['letter'] ?? '').toString() + ((c['header'] ?? '').toString().isNotEmpty ? ' — ${c['header']}' : '')).join('')})'
                                          : 'Auto-Detect (None detected in sheet)',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const DropdownMenuItem<String>(
                                    value: 'none',
                                    child: Text('Do Not Import Alternate Mobile'),
                                  ),
                                  ...sheetColumns
                                      .where((c) => (c['index'] as num?)?.toInt() != detectedPrimaryCol)
                                      .map((c) {
                                    final idxStr = '${c['index']}';
                                    final letter = (c['letter'] ?? '').toString();
                                    final header = (c['header'] ?? '').toString().trim();
                                    final label = header.isNotEmpty
                                        ? 'Column $letter — $header'
                                        : 'Column $letter (No Header)';
                                    return DropdownMenuItem<String>(
                                      value: idxStr,
                                      child: Text(label, overflow: TextOverflow.ellipsis),
                                    );
                                  }),
                                ];
                                final validValues = altColItems.map((i) => i.value).toSet();
                                final currentVal = validValues.contains(altMobileColSelection)
                                    ? altMobileColSelection
                                    : 'auto';
                                return DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  value: currentVal,
                                  dropdownColor: AppTheme.obsidianMedium,
                                  decoration: const InputDecoration(
                                    labelText: 'Select Alternate Mobile Column',
                                    isDense: true,
                                    filled: true,
                                    fillColor: Colors.white,
                                  ),
                                  items: altColItems,
                                  onChanged: (isParsing || isImporting || lastPickedBytes == null)
                                      ? null
                                      : (v) async {
                                          if (v == null || v == altMobileColSelection) return;
                                          setDialogState(() => altMobileColSelection = v);
                                          await parseBytes(lastPickedBytes!, altCol: v);
                                        },
                                );
                              }),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _importBadge('Total Rows: ${parseResult!['total_rows'] ?? 0}', PolicyPalette.neutralFg, PolicyPalette.neutralBg, PolicyPalette.neutralBorder),
                          _importBadge('Valid Leads: ${parsedLeads.length}', PolicyPalette.positiveFg, PolicyPalette.positiveBg, PolicyPalette.positiveBorder),
                          _importBadge('Ready to Import: $readyToImportCount', PolicyPalette.primaryFg, PolicyPalette.primaryBg, PolicyPalette.primaryBorder),
                          if (altMobileCount > 0)
                            _importBadge('With Alt Mobile: $altMobileCount', PolicyPalette.positiveFg, PolicyPalette.positiveBg, PolicyPalette.positiveBorder),
                          if (existingDups > 0 || fileDups > 0)
                            _importBadge('Duplicates: ${existingDups + fileDups}', PolicyPalette.cautionFg, PolicyPalette.cautionBg, PolicyPalette.cautionBorder),
                          if (invalidRows.isNotEmpty)
                            _importBadge('Invalid Rows: ${invalidRows.length}', PolicyPalette.negativeFg, PolicyPalette.negativeBg, PolicyPalette.negativeBorder),
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (parsedLeads.isNotEmpty) ...[
                        Text(
                          'Preview (Showing first ${parsedLeads.length > 50 ? 50 : parsedLeads.length} of ${parsedLeads.length} valid leads):',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 240),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: PolicyPalette.cardBorder),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: parsedLeads.length > 50 ? 50 : parsedLeads.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, color: PolicyPalette.cardBorder),
                            itemBuilder: (_, idx) {
                              final item = parsedLeads[idx];
                              final isDup = item['is_existing_duplicate'] == true || item['is_file_duplicate'] == true;
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 44,
                                      child: Text(
                                        '#${item['rowNumber'] ?? idx + 1}',
                                        style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        (item['name'] ?? '').toString(),
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            (item['mobile_no'] ?? '').toString(),
                                            style: const TextStyle(fontSize: 12, color: PolicyPalette.primaryFg, fontWeight: FontWeight.w600),
                                          ),
                                          if ((item['alternate_mobile_no'] ?? '').toString().trim().isNotEmpty)
                                            Text(
                                              'Alt: ${item['alternate_mobile_no']}',
                                              style: const TextStyle(fontSize: 11, color: AppTheme.emeraldGreen, fontWeight: FontWeight.w600),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        (item['loan_type'] ?? '').toString().isNotEmpty
                                            ? item['loan_type'].toString()
                                            : defaultLoanType,
                                        style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (isDup)
                                      _importBadge(
                                        skipDuplicates ? 'Will Skip' : 'Duplicate',
                                        PolicyPalette.cautionFg,
                                        PolicyPalette.cautionBg,
                                        PolicyPalette.cautionBorder,
                                      )
                                    else
                                      _importBadge(
                                        'Ready',
                                        PolicyPalette.positiveFg,
                                        PolicyPalette.positiveBg,
                                        PolicyPalette.positiveBorder,
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],

                      if (invalidRows.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Skipped Invalid Rows (${invalidRows.length}):',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: PolicyPalette.negativeFg),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 110),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: PolicyPalette.negativeBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: PolicyPalette.negativeBorder),
                          ),
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: invalidRows.length > 20 ? 20 : invalidRows.length,
                            itemBuilder: (_, idx) {
                              final r = invalidRows[idx];
                              return Text(
                                'Row ${r['rowNumber']}: "${r['name'] ?? ''}" / "${r['mobile_no'] ?? ''}" — ${r['reason'] ?? 'Invalid'}',
                                style: const TextStyle(fontSize: 11, color: PolicyPalette.negativeFg),
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isImporting ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                onPressed: (readyToImportCount == 0 || isImporting || isParsing) ? null : confirmBulkImport,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.emeraldGreen,
                  foregroundColor: Colors.white,
                ),
                icon: isImporting
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.playlist_add_check, size: 18),
                label: Text(
                  isImporting
                      ? 'Importing Leads...'
                      : 'Import $readyToImportCount ${readyToImportCount == 1 ? 'Lead' : 'Leads'} to Calling List',
                ),
              ),
            ],
          );
        },
      ),
    );

    sourceCtrl.dispose();
  }

  Widget _importBadge(String text, Color fg, Color bg, Color border) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg)),
    );
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'converted':
        return AppTheme.emeraldGreen;
      case 'interested':
        return AppTheme.brightGold;
      case 'follow-up':
        return Colors.orange;
      case 'not interested':
        return AppTheme.rubyRed;
      default:
        return AppTheme.royalGold;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredLeads;
    final isMobile = ResponsiveUtils.isMobile(context);

    return Stack(
      children: [
        CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Header, Summary Stats, Filters & Selection bar scroll up automatically
            // as the user scrolls through the leads list, maximizing visible leads.
            SliverPadding(
              padding: isMobile
                  ? const EdgeInsets.fromLTRB(12, 12, 12, 8)
                  : const EdgeInsets.fromLTRB(24, 24, 24, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header + Add button
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ApiClient.isPrimaryAdmin
                                  ? 'Daily Leads Intake & Calling Distribution Desk'
                                  : 'My Assigned Daily Calling Leads',
                              style: TextStyle(
                                fontSize: isMobile ? 18 : 22,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ApiClient.isPrimaryAdmin
                                  ? 'Capture daily enquiries, import Excel sheets, assign & split multiple leads across all employees, and convert to Loan Pipeline.'
                                  : 'Call your assigned leads, update follow-ups & call recordings, and convert interested customers to Loan Pipeline.',
                              style: TextStyle(
                                fontSize: isMobile ? 12 : 13,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => setState(() => _filtersExpanded = !_filtersExpanded),
                              icon: Icon(_filtersExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 18),
                              label: Text(_filtersExpanded ? 'Hide Filters' : 'Show Filters'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () {
                                _loadEmployees();
                                _loadLeads();
                              },
                              icon: const Icon(Icons.refresh, size: 18),
                              label: const Text('Refresh'),
                            ),
                            if (ApiClient.isPrimaryAdmin)
                              OutlinedButton.icon(
                                onPressed: _showEmployeeMobileAllotmentDialog,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.emeraldGreen,
                                  side: const BorderSide(color: AppTheme.emeraldGreen),
                                ),
                                icon: const Icon(Icons.phone_android_outlined, size: 18),
                                label: Text(isMobile ? 'Allot Mobiles' : 'Allot Employee Mobiles'),
                              ),
                            if (ApiClient.isPrimaryAdmin)
                              OutlinedButton.icon(
                                onPressed: _isAssigning ? null : () => _showBulkAssignDialog(initialMode: 'round_robin'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: PolicyPalette.primaryFg,
                                  side: const BorderSide(color: PolicyPalette.primaryBorder),
                                ),
                                icon: const Icon(Icons.assignment_ind_outlined, size: 18),
                                label: Text(
                                  _selectedLeadIds.isEmpty
                                      ? 'Assign / Split Leads'
                                      : 'Assign ${_selectedLeadIds.length} Selected',
                                ),
                              ),
                            ElevatedButton.icon(
                              onPressed: _showExcelImportDialog,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.emeraldGreen,
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.upload_file, size: 18),
                              label: const Text('Import Excel / CSV'),
                            ),
                            ElevatedButton.icon(
                              onPressed: () => _showLeadFormDialog(),
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Add Daily Lead'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    if (_filtersExpanded) ...[
                      // Summary stat cards
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _miniStat('Total Daily Leads', '${_leads.length}', Icons.people_outline, AppTheme.royalGold),
                          _miniStat('Due Today / Overdue', '$_dueTodayOrOverdueCount', Icons.notifications_active_outlined, Colors.orange),
                          _miniStat('Converted to Pipeline', '$_convertedCount', Icons.check_circle_outline, AppTheme.emeraldGreen),
                          _miniStat('Call Recordings', '$_recordingsCount', Icons.mic_none, AppTheme.brightGold),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Filter card
                      GlassCard(
                        padding: 16.0,
                        color: Colors.white,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                SizedBox(
                                  width: ResponsiveUtils.fieldWidth(context, 260),
                                  child: TextField(
                                    controller: _searchController,
                                    decoration: const InputDecoration(
                                      hintText: 'Search name, mobile, referrer...',
                                      prefixIcon: Icon(Icons.search, size: 18),
                                      isDense: true,
                                    ),
                                    onChanged: (v) => setState(() => _searchQuery = v),
                                  ),
                                ),
                                SizedBox(
                                  width: ResponsiveUtils.fieldWidth(context, 170),
                                  child: DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    value: _selectedLoanType,
                                    decoration: const InputDecoration(labelText: 'Loan Type', isDense: true),
                                    items: ['All', ...dailyLeadLoanTypes]
                                        .map((t) => DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis)))
                                        .toList(),
                                    onChanged: (v) => setState(() => _selectedLoanType = v ?? 'All'),
                                  ),
                                ),
                                SizedBox(
                                  width: ResponsiveUtils.fieldWidth(context, 155),
                                  child: DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    value: _selectedFollowup,
                                    decoration: const InputDecoration(labelText: 'Follow-up', isDense: true),
                                    items: const ['All', 'Overdue', 'Today', 'Upcoming', 'No Follow-up']
                                        .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                                        .toList(),
                                    onChanged: (v) => setState(() => _selectedFollowup = v ?? 'All'),
                                  ),
                                ),
                                SizedBox(
                                  width: ResponsiveUtils.fieldWidth(context, 145),
                                  child: DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    value: _selectedAmountRange,
                                    decoration: const InputDecoration(labelText: 'Loan Amount', isDense: true),
                                    items: const ['All', '< 5L', '5L - 15L', '15L - 50L', '> 50L']
                                        .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                                        .toList(),
                                    onChanged: (v) => setState(() => _selectedAmountRange = v ?? 'All'),
                                  ),
                                ),
                                if (ApiClient.isPrimaryAdmin && _employees.isNotEmpty)
                                  SizedBox(
                                    width: 185,
                                    child: DropdownButtonFormField<String>(
                                      isExpanded: true,
                                      value: (_selectedAssignedTo == 'All' ||
                                              _selectedAssignedTo == 'Unassigned' ||
                                              _employees.any((e) => e['id'].toString() == _selectedAssignedTo))
                                          ? _selectedAssignedTo
                                          : 'All',
                                      decoration: const InputDecoration(labelText: 'Assigned Employee', isDense: true),
                                      items: [
                                        const DropdownMenuItem(value: 'All', child: Text('All Employees')),
                                        const DropdownMenuItem(value: 'Unassigned', child: Text('Unassigned Only')),
                                        ..._employees.map((e) => DropdownMenuItem(
                                              value: e['id'].toString(),
                                              child: Text((e['name'] ?? '').toString(), overflow: TextOverflow.ellipsis),
                                            )),
                                      ],
                                      onChanged: (v) => setState(() => _selectedAssignedTo = v ?? 'All'),
                                    ),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    final picked = await showDateRangePicker(
                                      context: context,
                                      firstDate: DateTime(2024),
                                      lastDate: DateTime.now().add(const Duration(days: 365)),
                                      initialDateRange: _selectedDateRange,
                                    );
                                    if (picked != null) setState(() => _selectedDateRange = picked);
                                  },
                                  icon: const Icon(Icons.date_range, size: 16),
                                  label: Text(
                                    _selectedDateRange == null
                                        ? 'Date Range'
                                        : '${_selectedDateRange!.start.day}/${_selectedDateRange!.start.month} - ${_selectedDateRange!.end.day}/${_selectedDateRange!.end.month}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                FilterChip(
                                  label: const Text('With Attachments', style: TextStyle(fontSize: 12)),
                                  selected: _onlyWithAttachments,
                                  onSelected: (v) => setState(() => _onlyWithAttachments = v),
                                ),
                                TextButton.icon(
                                  onPressed: _resetFilters,
                                  icon: const Icon(Icons.clear_all, size: 16),
                                  label: const Text('Reset'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: ['All', ...dailyLeadStatuses].map((status) {
                                final selected = _selectedStatus == status;
                                return ChoiceChip(
                                  label: Text(status, style: const TextStyle(fontSize: 12)),
                                  selected: selected,
                                  onSelected: (_) => setState(() => _selectedStatus = status),
                                );
                              }).toList(),
                            ),
                            if (ApiClient.isPrimaryAdmin && _employees.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text('Calling Queue:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppTheme.textSecondary)),
                                  ChoiceChip(
                                    label: Text(
                                      'Unassigned (${_leads.where((l) => (l['assigned_to'] ?? '').toString().trim().isEmpty).length})',
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                    selected: _selectedAssignedTo == 'Unassigned',
                                    onSelected: (v) => setState(() => _selectedAssignedTo = v ? 'Unassigned' : 'All'),
                                  ),
                                  ..._employees.map((emp) {
                                    final empId = emp['id'].toString();
                                    final count = _leads
                                        .where((l) => (l['assigned_to'] ?? '').toString().trim() == empId)
                                        .length;
                                    return ChoiceChip(
                                      label: Text('${emp['name']} ($count)', style: const TextStyle(fontSize: 11.5)),
                                      selected: _selectedAssignedTo == empId,
                                      onSelected: (v) => setState(() => _selectedAssignedTo = v ? empId : 'All'),
                                    );
                                  }),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (ApiClient.isPrimaryAdmin && filtered.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: _selectedLeadIds.isNotEmpty ? PolicyPalette.primaryBg : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _selectedLeadIds.isNotEmpty ? PolicyPalette.primaryBorder : PolicyPalette.cardBorder,
                          ),
                        ),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Checkbox(
                                  value: filtered.isNotEmpty &&
                                      filtered.every((l) => _selectedLeadIds.contains((l['id'] ?? '').toString())),
                                  onChanged: (checked) {
                                    setState(() {
                                      if (checked == true) {
                                        for (final l in filtered) {
                                          final lid = (l['id'] ?? '').toString();
                                          if (lid.isNotEmpty) _selectedLeadIds.add(lid);
                                        }
                                      } else {
                                        for (final l in filtered) {
                                          _selectedLeadIds.remove((l['id'] ?? '').toString());
                                        }
                                      }
                                    });
                                  },
                                ),
                                Text(
                                  _selectedLeadIds.isEmpty
                                      ? 'Select Leads for Multi-Employee Assignment (${filtered.length} shown)'
                                      : '${_selectedLeadIds.length} Lead(s) Selected',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                                ),
                              ],
                            ),
                            if (_selectedLeadIds.isNotEmpty) ...[
                              ElevatedButton.icon(
                                onPressed: _isAssigning ? null : () => _showBulkAssignDialog(initialMode: 'single'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: PolicyPalette.primaryFg,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                ),
                                icon: const Icon(Icons.person_add_alt, size: 15),
                                label: const Text('Assign to One', style: TextStyle(fontSize: 12)),
                              ),
                              ElevatedButton.icon(
                                onPressed: _isAssigning ? null : () => _showBulkAssignDialog(initialMode: 'round_robin'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.emeraldGreen,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                ),
                                icon: const Icon(Icons.call_split, size: 15),
                                label: const Text('Split Across Employees', style: TextStyle(fontSize: 12)),
                              ),
                              OutlinedButton.icon(
                                onPressed: _isAssigning ? null : () => _showBulkAssignDialog(initialMode: 'custom_counts'),
                                icon: const Icon(Icons.tune, size: 15),
                                label: const Text('Custom Split', style: TextStyle(fontSize: 12)),
                              ),
                              TextButton(
                                onPressed: () => setState(() => _selectedLeadIds.clear()),
                                child: const Text('Clear', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Leads Sliver List
            if (_isLoading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.contact_phone_outlined, size: 54, color: AppTheme.textSecondary.withOpacity(0.4)),
                      const SizedBox(height: 12),
                      const Text('No daily leads match the current filters.', style: TextStyle(color: AppTheme.textSecondary)),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: () => _showLeadFormDialog(),
                        icon: const Icon(Icons.add),
                        label: const Text('Add First Daily Lead'),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: isMobile
                    ? const EdgeInsets.fromLTRB(12, 0, 12, 24)
                    : const EdgeInsets.fromLTRB(24, 0, 24, 32),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _buildLeadCard(filtered[index]),
                    ),
                    childCount: filtered.length,
                  ),
                ),
              ),
          ],
        ),
        if (_showBackToFiltersBtn)
          Positioned(
            right: isMobile ? 12 : 24,
            bottom: isMobile ? 12 : 24,
            child: isMobile
                ? FloatingActionButton.small(
                    heroTag: 'daily_leads_back_to_filters',
                    tooltip: 'Back to Filters & Top',
                    onPressed: () {
                      _scrollController.animateTo(
                        0,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutCubic,
                      );
                    },
                    backgroundColor: AppTheme.royalGold,
                    foregroundColor: Colors.white,
                    child: const Icon(Icons.vertical_align_top, size: 20),
                  )
                : FloatingActionButton.extended(
                    heroTag: 'daily_leads_back_to_filters',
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
                    label: const Text('Filters & Top', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
          ),
      ],
    );
  }

  Widget _miniStat(String title, String value, IconData icon, Color color) {
    final isMobile = ResponsiveUtils.isMobile(context);
    final mobileCardWidth = ((ResponsiveUtils.screenWidth(context) - 36) / 2).clamp(135.0, 210.0);
    return Container(
      width: isMobile ? mobileCardWidth : 210,
      padding: EdgeInsets.all(isMobile ? 10 : 14),
      decoration: AppTheme.glassDecoration(borderRadius: 12),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(isMobile ? 8 : 10),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: isMobile ? 18 : 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: isMobile ? 17 : 20,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary,
                  ),
                ),
                Text(title, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary), overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeadCard(Map<String, dynamic> lead) {
    final id = (lead['id'] ?? '').toString();
    final leadId = (lead['lead_id'] ?? '').toString();
    final status = (lead['status'] ?? 'New').toString();
    final isConverted = status.toLowerCase() == 'converted' || (lead['converted_loan_id'] ?? '').toString().isNotEmpty;
    final converting = _convertingIds.contains(id);
    final bucket = classifyFollowupBucket(lead['next_followup_at']);
    final atts = (lead['attachments'] is List)
        ? (lead['attachments'] as List).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
        : <Map<String, dynamic>>[];

    Color followupColor = AppTheme.textSecondary;
    if (bucket == 'overdue' && !isConverted) followupColor = AppTheme.rubyRed;
    if (bucket == 'today' && !isConverted) followupColor = Colors.orange.shade800;
    if (bucket == 'upcoming' && !isConverted) followupColor = AppTheme.emeraldGreen;

    final isMobile = ResponsiveUtils.isMobile(context);
    final actionsWrap = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if ((lead['mobile_no'] ?? '').toString().trim().isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => _callLeadMobile((lead['mobile_no'] ?? '').toString()),
            style: OutlinedButton.styleFrom(
              foregroundColor: PolicyPalette.primaryFg,
              side: const BorderSide(color: PolicyPalette.primaryBorder),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            icon: const Icon(Icons.call, size: 15),
            label: const Text('Call', style: TextStyle(fontSize: 12)),
          ),
        if ((lead['alternate_mobile_no'] ?? '').toString().trim().isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => _callLeadMobile((lead['alternate_mobile_no'] ?? '').toString()),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.emeraldGreen,
              side: const BorderSide(color: AppTheme.emeraldGreen),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            icon: const Icon(Icons.phone_forwarded_outlined, size: 15),
            label: const Text('Call Alt', style: TextStyle(fontSize: 12)),
          ),
        if (!isConverted)
          ElevatedButton.icon(
            onPressed: converting ? null : () => _convertOneClick(lead),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.emeraldGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            icon: converting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Icon(Icons.transform, size: 16),
            label: Text(
              isMobile ? 'Convert' : 'Convert to Loan Pipeline',
              style: const TextStyle(fontSize: 12),
            ),
          )
        else
          OutlinedButton.icon(
            onPressed: widget.onConvertedToLoanPipeline,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.emeraldGreen,
              side: const BorderSide(color: AppTheme.emeraldGreen),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            icon: const Icon(Icons.open_in_new, size: 15),
            label: const Text('View in Loan Pipeline', style: TextStyle(fontSize: 12)),
          ),
        if (!isConverted)
          PopupMenuButton<String>(
            tooltip: 'Change Status',
            onSelected: (val) => _quickStatusChange(lead, val),
            itemBuilder: (_) => dailyLeadStatuses
                .map((s) => PopupMenuItem(value: s, child: Text(s)))
                .toList(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFE2E8F0)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Status', style: TextStyle(fontSize: 12)),
                  Icon(Icons.arrow_drop_down, size: 18),
                ],
              ),
            ),
          ),
        if (ApiClient.isPrimaryAdmin && _employees.isNotEmpty)
          PopupMenuButton<String>(
            tooltip: 'Assign / Reassign Calling Employee',
            onSelected: (empId) => _quickAssignSingleLead(lead, empId),
            itemBuilder: (_) => [
              const PopupMenuItem<String>(value: '', child: Text('Unassign')),
              ..._employees.map((e) => PopupMenuItem<String>(
                    value: e['id'].toString(),
                    child: Text('Assign to ${e['name']}'),
                  )),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
              decoration: BoxDecoration(
                color: PolicyPalette.primaryBg,
                border: Border.all(color: PolicyPalette.primaryBorder),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.assignment_ind_outlined, size: 15, color: PolicyPalette.primaryFg),
                  SizedBox(width: 4),
                  Text('Assign', style: TextStyle(fontSize: 12, color: PolicyPalette.primaryFg, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        IconButton(
          tooltip: 'Edit Lead & Attachments',
          icon: const Icon(Icons.edit_outlined, size: 19, color: AppTheme.royalGold),
          onPressed: () => _showLeadFormDialog(existing: lead),
        ),
        if (ApiClient.isPrimaryAdmin)
          IconButton(
            tooltip: 'Delete Lead',
            icon: const Icon(Icons.delete_outline, size: 19, color: AppTheme.rubyRed),
            onPressed: () => _confirmDelete(lead),
          ),
      ],
    );

    return InkWell(
      onTap: () => _openLeadDetail(lead),
      borderRadius: BorderRadius.circular(16),
      child: GlassCard(
        padding: isMobile ? 12.0 : 16.0,
        color: Colors.white,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (ApiClient.isPrimaryAdmin)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Checkbox(
                    value: _selectedLeadIds.contains(id),
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selectedLeadIds.add(id);
                        } else {
                          _selectedLeadIds.remove(id);
                        }
                      });
                    },
                  ),
                ),
              CircleAvatar(
                backgroundColor: _statusColor(status).withOpacity(0.12),
                child: Text(
                  ((lead['name'] ?? 'L').toString().isNotEmpty ? (lead['name'] ?? 'L').toString()[0].toUpperCase() : 'L'),
                  style: TextStyle(color: _statusColor(status), fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          (lead['name'] ?? 'Unnamed Lead').toString(),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                        ),
                        if (leadId.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.obsidianLight,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text('#$leadId', style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: _statusColor(status).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _statusColor(status)),
                          ),
                        ),
                        Builder(builder: (_) {
                          final assignee = _employeeDisplayName(lead);
                          final hasAssignee = assignee.isNotEmpty;
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: hasAssignee ? PolicyPalette.primaryBg : PolicyPalette.cautionBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: hasAssignee ? PolicyPalette.primaryBorder : PolicyPalette.cautionBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.assignment_ind_outlined,
                                  size: 12,
                                  color: hasAssignee ? PolicyPalette.primaryFg : PolicyPalette.cautionFg,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  hasAssignee ? 'Assigned: $assignee' : 'Unassigned',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: hasAssignee ? PolicyPalette.primaryFg : PolicyPalette.cautionFg,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      children: [
                        _infoPill(Icons.phone, (lead['mobile_no'] ?? '-').toString()),
                        if ((lead['alternate_mobile_no'] ?? '').toString().trim().isNotEmpty)
                          _infoPill(Icons.phone_forwarded_outlined, 'Alt: ${lead['alternate_mobile_no']}'),
                        _infoPill(Icons.currency_rupee, formatIndianAmount(lead['loan_amount'], emptyFallback: 'Not specified')),
                        _infoPill(Icons.category_outlined, (lead['loan_type'] ?? 'Personal Loan').toString()),
                        _infoPill(Icons.person_pin_outlined, 'Ref: ${(lead['referred_by'] ?? '').toString().isEmpty ? 'Direct' : lead['referred_by']}'),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.schedule, size: 14, color: followupColor),
                            const SizedBox(width: 4),
                            Text(
                              'Follow-up: ${formatDateTimeShort(lead['next_followup_at'])}',
                              style: TextStyle(fontSize: 12, color: followupColor, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!isMobile) ...[
                const SizedBox(width: 10),
                actionsWrap,
              ],
            ],
          ),
          if (isMobile) ...[
            const Divider(color: Color(0xFFE2E8F0), height: 18),
            actionsWrap,
          ],
          if ((lead['description'] ?? '').toString().trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.obsidianLight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                lead['description'].toString(),
                style: const TextStyle(fontSize: 13, color: AppTheme.textPrimary),
              ),
            ),
          ],
          if (atts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: atts.map((att) {
                final isAudio = att['kind'] == 'call_recording';
                return ActionChip(
                  avatar: Icon(
                    isAudio ? Icons.graphic_eq : Icons.description_outlined,
                    size: 16,
                    color: isAudio ? AppTheme.emeraldGreen : AppTheme.royalGold,
                  ),
                  label: Text(
                    (att['name'] ?? (isAudio ? 'Call Recording' : 'Document')).toString(),
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () => _openAttachment(att),
                );
              }).toList(),
            ),
          ],
        ],
      ),
      ),
    );
  }

  Widget _infoPill(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppTheme.textSecondary),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary)),
      ],
    );
  }
}
