import 'package:flutter/material.dart';

import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../utils/indian_currency.dart';
import '../../utils/responsive_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/secure_delete_dialog.dart';

class EmployeeTargetsPage extends StatefulWidget {
  const EmployeeTargetsPage({super.key});

  @override
  State<EmployeeTargetsPage> createState() => _EmployeeTargetsPageState();
}

class _EmployeeTargetsPageState extends State<EmployeeTargetsPage> {
  final ApiService _apiService = ApiService();

  bool _isLoading = true;
  bool _isPrimaryAdmin = ApiClient.isPrimaryAdmin;
  bool _filtersExpanded = true;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _targets = [];

  String _selectedEmployeeFilter = 'all';
  String _selectedPeriodFilter = 'all';
  String _selectedStatusFilter = 'active';

  static const List<String> _periodOptions = ['daily', 'weekly', 'monthly', 'custom'];
  static const List<String> _statusOptions = ['active', 'completed', 'archived'];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final data = await _apiService.fetchEmployeeTargets(
        employeeId: _selectedEmployeeFilter,
        periodType: _selectedPeriodFilter,
        status: _selectedStatusFilter,
      );
      if (!mounted) return;
      final empList = (data['employees'] is List)
          ? (data['employees'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
          : <Map<String, dynamic>>[];
      final targetList = (data['targets'] is List)
          ? (data['targets'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _isPrimaryAdmin = (data['is_primary_admin'] == true) || ApiClient.isPrimaryAdmin;
        _summary = (data['summary'] is Map)
            ? (data['summary'] as Map).cast<String, dynamic>()
            : <String, dynamic>{};
        _employees = empList;
        _targets = targetList;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast('Could not load employee targets: $e', error: true);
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

  String _fmtDateYmd(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  DateTimeRange _defaultRangeForPeriod(String periodType) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (periodType == 'daily') {
      return DateTimeRange(start: today, end: today);
    }
    if (periodType == 'weekly') {
      final start = today.subtract(Duration(days: today.weekday - 1));
      final end = start.add(const Duration(days: 6));
      return DateTimeRange(start: start, end: end);
    }
    final monthStart = DateTime(now.year, now.month, 1);
    final monthEnd = DateTime(now.year, now.month + 1, 0);
    return DateTimeRange(start: monthStart, end: monthEnd);
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }

  Future<void> _confirmDeleteTarget(Map<String, dynamic> target) async {
    final id = (target['id'] ?? '').toString();
    final empName = (target['employee_name'] ?? 'Employee').toString();
    final label = (target['period_label'] ?? '').toString();
    await showDialog<bool>(
      context: context,
      builder: (_) => SecureDeleteDialog(
        title: 'Delete Employee Target',
        content: 'Permanently delete target "$label" for $empName?',
        onDeleteConfirmed: () async {
          await _apiService.deleteEmployeeTarget(id);
          await _loadData();
        },
      ),
    );
  }

  Future<void> _showSingleTargetDialog({
    Map<String, dynamic>? existing,
    String? presetEmployeeId,
  }) async {
    if (!_isPrimaryAdmin) return;
    final isEdit = existing != null;
    if (!isEdit && _employees.isEmpty) {
      _toast('No active CRM staff employees found.', error: true);
      return;
    }

    final formKey = GlobalKey<FormState>();
    String selectedEmpId = isEdit
        ? (existing['employee_id'] ?? '').toString()
        : (presetEmployeeId ?? (_employees.first['id'] ?? '').toString());
    if (_employees.isNotEmpty && !_employees.any((e) => e['id'].toString() == selectedEmpId)) {
      selectedEmpId = _employees.first['id'].toString();
    }

    String periodType = isEdit
        ? (existing['period_type'] ?? 'monthly').toString()
        : 'monthly';
    if (!_periodOptions.contains(periodType)) periodType = 'monthly';

    String status = isEdit ? (existing['status'] ?? 'active').toString() : 'active';
    if (!_statusOptions.contains(status)) status = 'active';

    final defaultRange = _defaultRangeForPeriod(periodType);
    DateTime startDate = (isEdit && existing['start_date'] != null)
        ? (DateTime.tryParse(existing['start_date'].toString()) ?? defaultRange.start)
        : defaultRange.start;
    DateTime endDate = (isEdit && existing['end_date'] != null)
        ? (DateTime.tryParse(existing['end_date'].toString()) ?? defaultRange.end)
        : defaultRange.end;

    final labelCtrl = TextEditingController(text: (existing?['period_label'] ?? '').toString());
    final callsCtrl = TextEditingController(text: '${existing?['target_calls'] ?? 100}');
    final leadsCtrl = TextEditingController(text: '${existing?['target_leads'] ?? 100}');
    final convCtrl = TextEditingController(text: '${existing?['target_conversions'] ?? 10}');
    final amountCtrl = TextEditingController(
      text: existing != null && (existing['target_loan_amount'] as num? ?? 0) > 0
          ? formatIndianInput((existing['target_loan_amount'] as num).round())
          : formatIndianInput(2500000),
    );
    final salaryCtrl = TextEditingController(
      text: existing != null && (existing['target_salary'] as num? ?? 0) > 0
          ? formatIndianInput((existing['target_salary'] as num).round())
          : formatIndianInput(25000),
    );
    final notesCtrl = TextEditingController(text: (existing?['notes'] ?? '').toString());
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> pickRange() async {
            final picked = await showDateRangePicker(
              context: ctx,
              firstDate: DateTime(2024),
              lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
              initialDateRange: DateTimeRange(start: startDate, end: endDate),
            );
            if (picked != null) {
              setDialogState(() {
                startDate = picked.start;
                endDate = picked.end;
              });
            }
          }

          return AlertDialog(
            backgroundColor: AppTheme.obsidianMedium,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Icon(isEdit ? Icons.edit_note : Icons.track_changes, color: AppTheme.royalGold),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isEdit ? 'Edit Employee Target' : 'Assign Target to Employee',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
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
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_employees.isNotEmpty)
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          value: selectedEmpId,
                          dropdownColor: AppTheme.obsidianMedium,
                          decoration: const InputDecoration(
                            labelText: 'Select Employee *',
                            prefixIcon: Icon(Icons.badge_outlined, size: 18),
                          ),
                          items: _employees.map((e) {
                            final id = e['id'].toString();
                            final name = (e['name'] ?? '').toString();
                            final email = (e['email'] ?? '').toString();
                            return DropdownMenuItem<String>(
                              value: id,
                              child: Text('$name ($email)', overflow: TextOverflow.ellipsis),
                            );
                          }).toList(),
                          onChanged: (v) {
                            if (v != null) setDialogState(() => selectedEmpId = v);
                          },
                        ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              isExpanded: true,
                              value: periodType,
                              dropdownColor: AppTheme.obsidianMedium,
                              decoration: const InputDecoration(
                                labelText: 'Target Period Type',
                                prefixIcon: Icon(Icons.calendar_view_month, size: 18),
                              ),
                              items: _periodOptions
                                  .map((p) => DropdownMenuItem(value: p, child: Text(_capitalize(p))))
                                  .toList(),
                              onChanged: (v) {
                                if (v == null) return;
                                final range = _defaultRangeForPeriod(v);
                                setDialogState(() {
                                  periodType = v;
                                  if (!isEdit && v != 'custom') {
                                    startDate = range.start;
                                    endDate = range.end;
                                  }
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: labelCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Period Label (Optional)',
                                hintText: 'e.g. Dec 2026 Calling Target',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: PolicyPalette.subtleSurface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: PolicyPalette.cardBorder),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.date_range, size: 18, color: PolicyPalette.primaryFg),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Target Window: ${_fmtDateYmd(startDate)}  to  ${_fmtDateYmd(endDate)}',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                              ),
                            ),
                            OutlinedButton(
                              onPressed: pickRange,
                              child: const Text('Change Dates', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: callsCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Calling Target (Calls)',
                                prefixIcon: Icon(Icons.call_outlined, size: 18),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: leadsCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Leads Target (Count)',
                                prefixIcon: Icon(Icons.people_outline, size: 18),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: convCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Conversions Target',
                                prefixIcon: Icon(Icons.check_circle_outline, size: 18),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: amountCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: const [IndianNumberInputFormatter()],
                              decoration: const InputDecoration(
                                labelText: 'Loan Volume Target (₹)',
                                prefixIcon: Icon(Icons.currency_rupee, size: 18),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: salaryCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: const [IndianNumberInputFormatter()],
                        decoration: const InputDecoration(
                          labelText: 'Salary on Target Achievement (₹)',
                          hintText: 'e.g. 25,000 (shown to employee for motivation)',
                          prefixIcon: Icon(Icons.payments_outlined, size: 18),
                        ),
                      ),
                      if (isEdit) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          value: status,
                          dropdownColor: AppTheme.obsidianMedium,
                          decoration: const InputDecoration(
                            labelText: 'Target Status',
                            prefixIcon: Icon(Icons.flag_outlined, size: 18),
                          ),
                          items: _statusOptions
                              .map((s) => DropdownMenuItem(value: s, child: Text(_capitalize(s))))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setDialogState(() => status = v);
                          },
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: notesCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Admin Instructions / Notes',
                          hintText: 'Focus on Personal & Business loan follow-ups...',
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
                onPressed: saving
                    ? null
                    : () async {
                        final calls = int.tryParse(callsCtrl.text.trim()) ?? 0;
                        final leads = int.tryParse(leadsCtrl.text.trim()) ?? 0;
                        final convs = int.tryParse(convCtrl.text.trim()) ?? 0;
                        final amt = double.tryParse(amountCtrl.text.replaceAll(',', '').trim()) ?? 0;
                        final salary = double.tryParse(salaryCtrl.text.replaceAll(',', '').trim()) ?? 0;
                        if (calls <= 0 && leads <= 0 && convs <= 0 && amt <= 0) {
                          _toast('Enter at least one target metric greater than 0.', error: true);
                          return;
                        }
                        setDialogState(() => saving = true);
                        try {
                          final payload = <String, dynamic>{
                            'employee_id': selectedEmpId,
                            'period_type': periodType,
                            'period_label': labelCtrl.text.trim(),
                            'start_date': _fmtDateYmd(startDate),
                            'end_date': _fmtDateYmd(endDate),
                            'target_calls': calls,
                            'target_leads': leads,
                            'target_conversions': convs,
                            'target_loan_amount': amt,
                            'target_salary': salary,
                            'notes': notesCtrl.text.trim(),
                            'status': status,
                          };
                          if (isEdit) {
                            await _apiService.updateEmployeeTarget(existing['id'].toString(), payload);
                          } else {
                            await _apiService.createEmployeeTarget(payload);
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _loadData();
                          _toast(isEdit ? 'Employee target updated!' : 'Target assigned successfully!');
                        } catch (e) {
                          _toast('Could not save target: $e', error: true);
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
                label: Text(isEdit ? 'Save Changes' : 'Assign Target'),
              ),
            ],
          );
        },
      ),
    );

    labelCtrl.dispose();
    callsCtrl.dispose();
    leadsCtrl.dispose();
    convCtrl.dispose();
    amountCtrl.dispose();
    salaryCtrl.dispose();
    notesCtrl.dispose();
  }

  /// Bulk dialog so dhankundloans@gmail.com can assign targets to ALL 5 employees in one go.
  Future<void> _showAssignAllEmployeesDialog() async {
    if (!_isPrimaryAdmin) return;
    if (_employees.isEmpty) {
      _toast('No active CRM staff employees found.', error: true);
      return;
    }

    String periodType = 'monthly';
    DateTimeRange range = _defaultRangeForPeriod(periodType);
    final labelCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final quickCallsCtrl = TextEditingController(text: '150');
    final quickLeadsCtrl = TextEditingController(text: '150');
    final quickConvCtrl = TextEditingController(text: '12');
    final quickAmtCtrl = TextEditingController(text: formatIndianInput(2500000));
    final quickSalaryCtrl = TextEditingController(text: formatIndianInput(25000));

    final Map<String, bool> selectedMap = {};
    final Map<String, TextEditingController> callsCtrls = {};
    final Map<String, TextEditingController> leadsCtrls = {};
    final Map<String, TextEditingController> convCtrls = {};
    final Map<String, TextEditingController> amtCtrls = {};
    final Map<String, TextEditingController> salaryCtrls = {};

    for (final emp in _employees) {
      final id = emp['id'].toString();
      selectedMap[id] = true;
      callsCtrls[id] = TextEditingController(text: '150');
      leadsCtrls[id] = TextEditingController(text: '150');
      convCtrls[id] = TextEditingController(text: '12');
      amtCtrls[id] = TextEditingController(text: formatIndianInput(2500000));
      salaryCtrls[id] = TextEditingController(text: formatIndianInput(25000));
    }

    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          void applySameToAll() {
            for (final emp in _employees) {
              final id = emp['id'].toString();
              callsCtrls[id]!.text = quickCallsCtrl.text.trim();
              leadsCtrls[id]!.text = quickLeadsCtrl.text.trim();
              convCtrls[id]!.text = quickConvCtrl.text.trim();
              amtCtrls[id]!.text = quickAmtCtrl.text.trim();
              salaryCtrls[id]!.text = quickSalaryCtrl.text.trim();
            }
            setDialogState(() {});
          }

          return AlertDialog(
            backgroundColor: AppTheme.obsidianMedium,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                const Icon(Icons.groups_outlined, color: PolicyPalette.primaryFg),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Assign Targets to All ${_employees.length} Employees',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      const Text(
                        'Set common or customized calling, leads, conversion & loan amount targets for each employee.',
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
              width: ResponsiveUtils.dialogWidth(ctx, 780),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Period + Date range
                    Row(
                      children: [
                        SizedBox(
                          width: 170,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            value: periodType,
                            dropdownColor: AppTheme.obsidianMedium,
                            decoration: const InputDecoration(labelText: 'Period Type', isDense: true),
                            items: _periodOptions
                                .map((p) => DropdownMenuItem(value: p, child: Text(_capitalize(p))))
                                .toList(),
                            onChanged: (v) {
                              if (v == null) return;
                              setDialogState(() {
                                periodType = v;
                                if (v != 'custom') range = _defaultRangeForPeriod(v);
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: labelCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Period Label (Optional)',
                              hintText: 'e.g. Dec 2026 Team Calling Target',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDateRangePicker(
                              context: ctx,
                              firstDate: DateTime(2024),
                              lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                              initialDateRange: range,
                            );
                            if (picked != null) setDialogState(() => range = picked);
                          },
                          icon: const Icon(Icons.date_range, size: 15),
                          label: Text(
                            '${_fmtDateYmd(range.start)} → ${_fmtDateYmd(range.end)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Quick Fill Row
                    Container(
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
                            'Quick Fill (Apply same target to all employees, then customize individually below):',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: PolicyPalette.primaryFg),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: quickCallsCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Calls', isDense: true, filled: true, fillColor: Colors.white),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: quickLeadsCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Leads', isDense: true, filled: true, fillColor: Colors.white),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: quickConvCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Conversions', isDense: true, filled: true, fillColor: Colors.white),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: quickAmtCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: const [IndianNumberInputFormatter()],
                                  decoration: const InputDecoration(labelText: 'Loan ₹', isDense: true, filled: true, fillColor: Colors.white),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: quickSalaryCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: const [IndianNumberInputFormatter()],
                                  decoration: const InputDecoration(labelText: 'Salary ₹', isDense: true, filled: true, fillColor: Colors.white),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: applySameToAll,
                                child: const Text('Apply All', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Per-employee editable rows
                    ..._employees.map((emp) {
                      final id = emp['id'].toString();
                      final name = (emp['name'] ?? 'Employee').toString();
                      final email = (emp['email'] ?? '').toString();
                      final checked = selectedMap[id] ?? true;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: checked ? Colors.white : PolicyPalette.subtleSurface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: checked ? PolicyPalette.primaryBorder : PolicyPalette.cardBorder,
                          ),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: checked,
                              onChanged: (v) => setDialogState(() => selectedMap[id] = v ?? false),
                            ),
                            SizedBox(
                              width: 155,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13), overflow: TextOverflow.ellipsis),
                                  Text(email, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary), overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: callsCtrls[id],
                                enabled: checked,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Calls', isDense: true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: leadsCtrls[id],
                                enabled: checked,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Leads', isDense: true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: convCtrls[id],
                                enabled: checked,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Conv.', isDense: true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: amtCtrls[id],
                                enabled: checked,
                                keyboardType: TextInputType.number,
                                inputFormatters: const [IndianNumberInputFormatter()],
                                decoration: const InputDecoration(labelText: 'Loan ₹', isDense: true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: salaryCtrls[id],
                                enabled: checked,
                                keyboardType: TextInputType.number,
                                inputFormatters: const [IndianNumberInputFormatter()],
                                decoration: const InputDecoration(labelText: 'Salary ₹', isDense: true),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Common Instructions / Notes for Team (Optional)',
                        isDense: true,
                      ),
                    ),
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
                        final batch = <Map<String, dynamic>>[];
                        for (final emp in _employees) {
                          final id = emp['id'].toString();
                          if (selectedMap[id] != true) continue;
                          final calls = int.tryParse(callsCtrls[id]!.text.trim()) ?? 0;
                          final leads = int.tryParse(leadsCtrls[id]!.text.trim()) ?? 0;
                          final convs = int.tryParse(convCtrls[id]!.text.trim()) ?? 0;
                          final amt = double.tryParse(amtCtrls[id]!.text.replaceAll(',', '').trim()) ?? 0;
                          final sal = double.tryParse(salaryCtrls[id]!.text.replaceAll(',', '').trim()) ?? 0;
                          if (calls <= 0 && leads <= 0 && convs <= 0 && amt <= 0) continue;
                          batch.add({
                            'employee_id': id,
                            'period_type': periodType,
                            'period_label': labelCtrl.text.trim(),
                            'start_date': _fmtDateYmd(range.start),
                            'end_date': _fmtDateYmd(range.end),
                            'target_calls': calls,
                            'target_leads': leads,
                            'target_conversions': convs,
                            'target_loan_amount': amt,
                            'target_salary': sal,
                            'notes': notesCtrl.text.trim(),
                            'status': 'active',
                          });
                        }
                        if (batch.isEmpty) {
                          _toast('Select at least one employee with target values greater than 0.', error: true);
                          return;
                        }
                        setDialogState(() => saving = true);
                        try {
                          final res = await _apiService.createBulkEmployeeTargets(batch);
                          final count = res['created_count'] ?? batch.length;
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _loadData();
                          _toast('Assigned targets to $count employees successfully!');
                        } catch (e) {
                          _toast('Bulk target assignment failed: $e', error: true);
                          if (ctx.mounted) setDialogState(() => saving = false);
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.emeraldGreen,
                  foregroundColor: Colors.white,
                ),
                icon: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.playlist_add_check, size: 18),
                label: Text('Assign Targets to ${selectedMap.values.where((v) => v).length} Employees'),
              ),
            ],
          );
        },
      ),
    );

    labelCtrl.dispose();
    notesCtrl.dispose();
    quickCallsCtrl.dispose();
    quickLeadsCtrl.dispose();
    quickConvCtrl.dispose();
    quickAmtCtrl.dispose();
    quickSalaryCtrl.dispose();
    for (final c in callsCtrls.values) {
      c.dispose();
    }
    for (final c in leadsCtrls.values) {
      c.dispose();
    }
    for (final c in convCtrls.values) {
      c.dispose();
    }
    for (final c in amtCtrls.values) {
      c.dispose();
    }
    for (final c in salaryCtrls.values) {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalTargetCalls = (_summary['total_target_calls'] as num?)?.toInt() ?? 0;
    final totalAchievedCalls = (_summary['total_achieved_calls'] as num?)?.toInt() ?? 0;
    final totalTargetLeads = (_summary['total_target_leads'] as num?)?.toInt() ?? 0;
    final totalAchievedLeads = (_summary['total_achieved_leads'] as num?)?.toInt() ?? 0;
    final totalTargetConv = (_summary['total_target_conversions'] as num?)?.toInt() ?? 0;
    final totalAchievedConv = (_summary['total_achieved_conversions'] as num?)?.toInt() ?? 0;
    final totalTargetAmt = (_summary['total_target_loan_amount'] as num?)?.toDouble() ?? 0;
    final totalAchievedAmt = (_summary['total_achieved_loan_amount'] as num?)?.toDouble() ?? 0;
    final activeCount = (_summary['active_targets'] as num?)?.toInt() ?? 0;

    final isMobile = ResponsiveUtils.isMobile(context);

    final headerAndFilters = <Widget>[
          // Header
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _isPrimaryAdmin ? 'Employee Targets & Performance Desk' : 'My Assigned Targets',
                        style: TextStyle(fontSize: isMobile ? 18 : 22, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      if (_isPrimaryAdmin)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: PolicyPalette.primaryBg,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: PolicyPalette.primaryBorder),
                          ),
                          child: const Text(
                            'Admin: dhankundloans@gmail.com',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: PolicyPalette.primaryFg),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isPrimaryAdmin
                        ? 'Assign calling, lead, conversion & loan volume targets to all ${_employees.isEmpty ? 5 : _employees.length} employees and track live progress.'
                        : 'Track your calling, assigned leads, conversions and loan disbursement targets assigned by Admin.',
                    style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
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
                    onPressed: _loadData,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Refresh'),
                  ),
                  if (_isPrimaryAdmin) ...[
                    ElevatedButton.icon(
                      onPressed: _showAssignAllEmployeesDialog,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.emeraldGreen,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.groups, size: 18),
                      label: Text('Assign All ${_employees.isEmpty ? 5 : _employees.length} Employees'),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _showSingleTargetDialog(),
                      icon: const Icon(Icons.add_task, size: 18),
                      label: const Text('Assign Target'),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (_filtersExpanded) ...[
            // KPI summary cards
            Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _kpiCard(
                _isPrimaryAdmin ? 'Active Targets (${_employees.length} Staff)' : 'Active Targets',
                '$activeCount',
                Icons.track_changes_outlined,
                AppTheme.royalGold,
              ),
              _kpiCard(
                'Calling Progress',
                '$totalAchievedCalls / $totalTargetCalls',
                Icons.call_outlined,
                AppTheme.brightGold,
              ),
              _kpiCard(
                'Leads Assigned',
                '$totalAchievedLeads / $totalTargetLeads',
                Icons.people_outline,
                Colors.orange.shade700,
              ),
              _kpiCard(
                'Conversions',
                '$totalAchievedConv / $totalTargetConv',
                Icons.check_circle_outline,
                AppTheme.emeraldGreen,
              ),
              _kpiCard(
                'Loan Volume',
                '${formatIndianAmount(totalAchievedAmt)} / ${formatIndianAmount(totalTargetAmt)}',
                Icons.currency_rupee,
                PolicyPalette.primaryFg,
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Primary Admin: 5-Employee Quick Overview Strip
          if (_isPrimaryAdmin && _employees.isNotEmpty) ...[
            GlassCard(
              padding: 14,
              color: Colors.white,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.badge_outlined, size: 16, color: PolicyPalette.primaryFg),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Team Overview (Click an employee to filter targets or assign quickly)',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: _employees.map((emp) {
                      final id = emp['id'].toString();
                      final name = (emp['name'] ?? 'Employee').toString();
                      final activeT = (emp['active_targets_count'] as num?)?.toInt() ?? 0;
                      final leadsCount = (emp['total_assigned_leads'] as num?)?.toInt() ?? 0;
                      final selected = _selectedEmployeeFilter == id;
                      return InkWell(
                        onTap: () {
                          setState(() {
                            _selectedEmployeeFilter = selected ? 'all' : id;
                          });
                          _loadData();
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: selected ? PolicyPalette.primaryBg : PolicyPalette.subtleSurface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected ? PolicyPalette.primaryFg : PolicyPalette.cardBorder,
                              width: selected ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: AppTheme.royalGold.withOpacity(0.14),
                                child: Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : 'E',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.royalGold),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
                                  Text(
                                    '$activeT targets • $leadsCount leads',
                                    style: const TextStyle(fontSize: 10.5, color: AppTheme.textSecondary),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                tooltip: 'Assign target to $name',
                                constraints: const BoxConstraints(),
                                padding: const EdgeInsets.all(4),
                                icon: const Icon(Icons.add_circle_outline, size: 17, color: AppTheme.emeraldGreen),
                                onPressed: () => _showSingleTargetDialog(presetEmployeeId: id),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Filters bar
          GlassCard(
            padding: 12,
            color: Colors.white,
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_isPrimaryAdmin)
                  SizedBox(
                    width: ResponsiveUtils.fieldWidth(context, 220),
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: (_selectedEmployeeFilter == 'all' ||
                              _employees.any((e) => e['id'].toString() == _selectedEmployeeFilter))
                          ? _selectedEmployeeFilter
                          : 'all',
                      decoration: const InputDecoration(labelText: 'Employee', isDense: true),
                      items: [
                        const DropdownMenuItem(value: 'all', child: Text('All Employees')),
                        ..._employees.map((e) => DropdownMenuItem(
                              value: e['id'].toString(),
                              child: Text((e['name'] ?? e['email'] ?? '').toString(), overflow: TextOverflow.ellipsis),
                            )),
                      ],
                      onChanged: (v) {
                        setState(() => _selectedEmployeeFilter = v ?? 'all');
                        _loadData();
                      },
                    ),
                  ),
                SizedBox(
                  width: ResponsiveUtils.fieldWidth(context, 165),
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    value: _selectedPeriodFilter,
                    decoration: const InputDecoration(labelText: 'Period Type', isDense: true),
                    items: [
                      const DropdownMenuItem(value: 'all', child: Text('All Periods')),
                      ..._periodOptions.map((p) => DropdownMenuItem(value: p, child: Text(_capitalize(p)))),
                    ],
                    onChanged: (v) {
                      setState(() => _selectedPeriodFilter = v ?? 'all');
                      _loadData();
                    },
                  ),
                ),
                SizedBox(
                  width: ResponsiveUtils.fieldWidth(context, 155),
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    value: _selectedStatusFilter,
                    decoration: const InputDecoration(labelText: 'Status', isDense: true),
                    items: [
                      const DropdownMenuItem(value: 'all', child: Text('All Statuses')),
                      ..._statusOptions.map((s) => DropdownMenuItem(value: s, child: Text(_capitalize(s)))),
                    ],
                    onChanged: (v) {
                      setState(() => _selectedStatusFilter = v ?? 'all');
                      _loadData();
                    },
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _selectedEmployeeFilter = 'all';
                      _selectedPeriodFilter = 'all';
                      _selectedStatusFilter = 'active';
                    });
                    _loadData();
                  },
                  icon: const Icon(Icons.clear_all, size: 16),
                  label: const Text('Reset'),
                ),
              ],
            ),
            ),
            const SizedBox(height: 14),
          ],
    ];

    final emptyStateWidget = Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.track_changes_outlined, size: 54, color: AppTheme.textSecondary.withOpacity(0.4)),
            const SizedBox(height: 12),
            Text(
              _isPrimaryAdmin
                  ? 'No employee targets assigned for the selected filters.'
                  : 'No targets have been assigned to you yet.',
              style: const TextStyle(color: AppTheme.textSecondary),
              textAlign: TextAlign.center,
            ),
            if (_isPrimaryAdmin) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _showAssignAllEmployeesDialog,
                icon: const Icon(Icons.groups),
                label: const Text('Assign Targets to All 5 Employees'),
              ),
            ],
          ],
        ),
      ),
    );

    if (isMobile) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...headerAndFilters,
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_targets.isEmpty)
              emptyStateWidget
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _targets.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, idx) => _buildTargetCard(_targets[idx]),
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...headerAndFilters,
          // Target cards list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _targets.isEmpty
                    ? emptyStateWidget
                    : ListView.separated(
                        itemCount: _targets.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, idx) => _buildTargetCard(_targets[idx]),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _kpiCard(String title, String value, IconData icon, Color color) {
    final isMobile = ResponsiveUtils.isMobile(context);
    final mobileWidth = ((ResponsiveUtils.screenWidth(context) - 36) / 2).clamp(140.0, 215.0);
    return Container(
      width: isMobile ? mobileWidth : 215,
      padding: EdgeInsets.all(isMobile ? 10 : 14),
      decoration: AppTheme.glassDecoration(borderRadius: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  title,
                  style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTargetCard(Map<String, dynamic> t) {
    final empName = (t['employee_name'] ?? 'Employee').toString();
    final empEmail = (t['employee_email'] ?? '').toString();
    final periodType = (t['period_type'] ?? 'monthly').toString();
    final periodLabel = (t['period_label'] ?? '').toString();
    final startDate = (t['start_date'] ?? '').toString();
    final endDate = (t['end_date'] ?? '').toString();
    final status = (t['status'] ?? 'active').toString();
    final overallPct = (t['overall_pct'] as num?)?.toDouble() ?? 0.0;
    final notes = (t['notes'] ?? '').toString().trim();
    final assignedByEmail = (t['assigned_by_email'] ?? 'dhankundloans@gmail.com').toString();

    final targetCalls = (t['target_calls'] as num?)?.toInt() ?? 0;
    final achievedCalls = (t['achieved_calls'] as num?)?.toInt() ?? 0;
    final targetLeads = (t['target_leads'] as num?)?.toInt() ?? 0;
    final achievedLeads = (t['achieved_leads'] as num?)?.toInt() ?? 0;
    final targetConv = (t['target_conversions'] as num?)?.toInt() ?? 0;
    final achievedConv = (t['achieved_conversions'] as num?)?.toInt() ?? 0;
    final targetAmt = (t['target_loan_amount'] as num?)?.toDouble() ?? 0;
    final achievedAmt = (t['achieved_loan_amount'] as num?)?.toDouble() ?? 0;
    final targetSalary = (t['target_salary'] as num?)?.toDouble() ?? 0;

    final Color pctColor = overallPct >= 80
        ? AppTheme.emeraldGreen
        : (overallPct >= 40 ? Colors.orange.shade700 : AppTheme.royalGold);

    return GlassCard(
      padding: 16,
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: pctColor.withOpacity(0.12),
                child: Text(
                  empName.isNotEmpty ? empName[0].toUpperCase() : 'E',
                  style: TextStyle(color: pctColor, fontWeight: FontWeight.bold),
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
                          empName,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                        ),
                        if (empEmail.isNotEmpty)
                          Text(empEmail, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                        _pill(_capitalize(periodType), PolicyPalette.primaryFg, PolicyPalette.primaryBg, PolicyPalette.primaryBorder),
                        _pill(_capitalize(status), status == 'completed' ? PolicyPalette.positiveFg : PolicyPalette.infoFg,
                            status == 'completed' ? PolicyPalette.positiveBg : PolicyPalette.infoBg,
                            status == 'completed' ? PolicyPalette.positiveBorder : PolicyPalette.infoBorder),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$periodLabel  •  $startDate to $endDate  •  Assigned by $assignedByEmail',
                      style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: pctColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${overallPct.toStringAsFixed(1)}% Overall',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: pctColor),
                ),
              ),
              if (targetSalary > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: PolicyPalette.positiveBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: PolicyPalette.positiveBorder),
                  ),
                  child: Text(
                    'Target Salary: ${formatIndianAmount(targetSalary)}',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: PolicyPalette.positiveFg),
                  ),
                ),
              ],
              if (_isPrimaryAdmin) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Edit Target',
                  icon: const Icon(Icons.edit_outlined, size: 19, color: AppTheme.royalGold),
                  onPressed: () => _showSingleTargetDialog(existing: t),
                ),
                IconButton(
                  tooltip: 'Delete Target',
                  icon: const Icon(Icons.delete_outline, size: 19, color: AppTheme.rubyRed),
                  onPressed: () => _confirmDeleteTarget(t),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 14,
            runSpacing: 12,
            children: [
              if (targetCalls > 0 || achievedCalls > 0)
                _metricProgress('Calling Target', '$achievedCalls / $targetCalls calls', achievedCalls, targetCalls, AppTheme.brightGold),
              if (targetLeads > 0 || achievedLeads > 0)
                _metricProgress('Assigned Leads', '$achievedLeads / $targetLeads leads', achievedLeads, targetLeads, Colors.orange.shade700),
              if (targetConv > 0 || achievedConv > 0)
                _metricProgress('Conversions', '$achievedConv / $targetConv loans', achievedConv, targetConv, AppTheme.emeraldGreen),
              if (targetAmt > 0 || achievedAmt > 0)
                _metricProgress(
                  'Loan Volume',
                  '${formatIndianAmount(achievedAmt)} / ${formatIndianAmount(targetAmt)}',
                  achievedAmt,
                  targetAmt,
                  PolicyPalette.primaryFg,
                ),
            ],
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.obsidianLight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('Notes: $notes', style: const TextStyle(fontSize: 12.5, color: AppTheme.textPrimary)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metricProgress(String label, String detail, num achieved, num target, Color color) {
    final ratio = target > 0 ? (achieved / target).clamp(0.0, 1.0).toDouble() : 0.0;
    final pct = target > 0 ? ((achieved / target) * 100).toStringAsFixed(0) : '0';
    return Container(
      width: 245,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: PolicyPalette.subtleSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PolicyPalette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppTheme.textSecondary)),
              Text('$pct%', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: color)),
            ],
          ),
          const SizedBox(height: 4),
          Text(detail, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(String text, Color fg, Color bg, Color border) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg)),
    );
  }
}
