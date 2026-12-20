import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../theme/app_theme.dart';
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
  late TabController _tabController;

  bool _loading = true;
  bool _generating = false;
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;
  String _selectedEmployeeId = 'all';

  List<Map<String, dynamic>> _profiles = [];
  List<Map<String, dynamic>> _slips = [];

  bool get _isAdmin => ApiClient.isAdmin;

  static const List<String> _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _isAdmin ? 2 : 1, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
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
        if (_isAdmin) _api.fetchSalaryProfiles(),
      ];
      final res = await Future.wait(futures);
      if (!mounted) return;

      final slipData = (res[0] is Map<String, dynamic>)
          ? res[0] as Map<String, dynamic>
          : <String, dynamic>{};
      final profiles = (_isAdmin && res.length > 1 && res[1] is List<Map<String, dynamic>>)
          ? res[1] as List<Map<String, dynamic>>
          : <Map<String, dynamic>>[];

      setState(() {
        _slips = (slipData['slips'] is List)
            ? (slipData['slips'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
            : [];
        _profiles = profiles;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load salary data: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  Future<void> _generateSlips({String? employeeId}) async {
    if (!_isAdmin || _generating) return;
    setState(() => _generating = true);
    try {
      final res = await _api.generateSalarySlips(
        year: _selectedYear,
        month: _selectedMonth,
        employeeId: employeeId ?? (_selectedEmployeeId == 'all' ? null : _selectedEmployeeId),
      );
      if (!mounted) return;
      final cnt = res['generated_count'] ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Generated $cnt salary slip(s) for ${_monthNames[_selectedMonth - 1]} $_selectedYear based on attendance!'),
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
    bool saving = false;

    String fmtDate(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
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
                      'Salary Setup — ${prof['employee_name']}',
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
            width: ResponsiveUtils.dialogWidth(ctx, 540),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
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
                          const SnackBar(content: Text('Please enter a valid Basic Salary.'), backgroundColor: AppTheme.rubyRed),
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
                          'bank_name': bankNameCtrl.text.trim(),
                          'bank_account_number': bankAccCtrl.text.trim(),
                          'bank_ifsc': bankIfscCtrl.text.trim(),
                          'pan_number': panCtrl.text.trim(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Salary profile saved! Auto salary slip generation is ready.'),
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
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.save, size: 17),
              label: const Text('Save One-Time Setup'),
            ),
          ],
        ),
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
                      onPressed: _generating ? null : () => _generateSlips(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.emeraldGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      ),
                      icon: _generating
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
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
                      ? 'No salary slips generated for ${_monthNames[_selectedMonth - 1]} $_selectedYear yet. Configure Basic Salary in Salary Setup and click Auto-Generate Slips.'
                      : 'No salary slips have been generated for you for ${_monthNames[_selectedMonth - 1]} $_selectedYear yet.',
                  style: const TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            )
          else
            ..._slips.map((s) {
              final net = (s['net_salary'] as num?)?.toDouble() ?? 0;
              final basic = (s['basic_salary'] as num?)?.toDouble() ?? 0;
              final ded = (s['total_deductions'] as num?)?.toDouble() ?? 0;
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
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${s['employee_name'] ?? 'Employee'}  •  ${s['period_label'] ?? ''}',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                                ),
                                Text(
                                  '${s['designation'] ?? ''} | Code: ${s['employee_code'] ?? '-'} | DOJ: ${s['date_of_joining'] ?? '-'}',
                                  style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                                ),
                              ],
                            ),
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
                          _statChip('Absent / Unpaid', '${((s['unpaid_leave_days'] as num?) ?? 0) + ((s['absent_days'] as num?) ?? 0)} d', AppTheme.rubyRed),
                          _statChip('Payable Days', '${s['payable_days']} / ${s['total_days_in_month']}', AppTheme.emeraldGreen),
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
            'One-Time Employee Salary & Date of Joining Setup (Admin Only)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 4),
          const Text(
            'Set each employee\'s Basic Salary & Date of Joining once. Monthly Salary Slips will automatically calculate payable days from Attendance + 1 Paid Sick Leave/Month.',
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
              return Card(
                color: AppTheme.obsidianMedium,
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: (configured ? AppTheme.emeraldGreen : AppTheme.royalGold).withValues(alpha: 0.2),
                    child: Icon(
                      configured ? Icons.check_circle_outline : Icons.pending_outlined,
                      color: configured ? AppTheme.emeraldGreen : AppTheme.royalGold,
                    ),
                  ),
                  title: Text(
                    '${p['employee_name']} (${p['designation'] ?? p['role']})',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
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

  @override
  Widget build(BuildContext context) {
    final nowYear = DateTime.now().year;
    final years = [nowYear - 1, nowYear, nowYear + 1];

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(_isAdmin ? 'Salary Setup & Auto Salary Slips' : 'My Salary Slips'),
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
        bottom: _isAdmin
            ? TabBar(
                controller: _tabController,
                indicatorColor: AppTheme.royalGold,
                labelColor: AppTheme.royalGold,
                unselectedLabelColor: AppTheme.textSecondary,
                tabs: const [
                  Tab(text: 'Salary Slips'),
                  Tab(text: 'Salary Setup (One-Time)'),
                ],
              )
            : null,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
          : _isAdmin
              ? TabBarView(
                  controller: _tabController,
                  children: [
                    _buildSlipsListTab(),
                    _buildSalarySetupTab(),
                  ],
                )
              : _buildSlipsListTab(),
    );
  }
}
