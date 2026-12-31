import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/responsive_utils.dart';

class AttendanceLeavesPage extends StatefulWidget {
  const AttendanceLeavesPage({super.key});

  @override
  State<AttendanceLeavesPage> createState() => _AttendanceLeavesPageState();
}

class _AttendanceLeavesPageState extends State<AttendanceLeavesPage>
    with SingleTickerProviderStateMixin {
  final ApiService _api = ApiService();
  late TabController _tabController;

  bool _loading = true;
  bool _submittingAttendance = false;
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;
  final String _selectedEmpFilter = 'all';
  final String _leaveStatusFilter = 'all';

  String _todayDate = '';
  Map<String, dynamic>? _myTodayAttendance;
  List<Map<String, dynamic>> _attendanceRecords = [];
  List<Map<String, dynamic>> _todayTeamRecords = [];
  List<Map<String, dynamic>> _leaves = [];
  List<Map<String, dynamic>> _regularizations = [];
  List<Map<String, dynamic>> _employees = [];

  int _paidSickQuota = 1;
  int _paidSickUsed = 0;
  int _paidSickRemaining = 1;
  int _pendingLeavesCount = 0;
  int _pendingRegularizationsCount = 0;

  String _selectedTodayStatus = 'present';
  final TextEditingController _todayNotesCtrl = TextEditingController();

  bool get _isAdmin => ApiClient.isAdmin;

  static const List<String> _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _isAdmin ? 4 : 1, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _todayNotesCtrl.dispose();
    super.dispose();
  }

  String get _ymPrefix =>
      '${_selectedYear.toString().padLeft(4, '0')}-${_selectedMonth.toString().padLeft(2, '0')}';

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final futures = <Future<dynamic>>[
        _api.fetchAttendance(
          year: _selectedYear,
          month: _selectedMonth,
          employeeId: _isAdmin ? _selectedEmpFilter : null,
        ),
        _api.fetchLeaves(
          status: _leaveStatusFilter,
          employeeId: _isAdmin ? _selectedEmpFilter : null,
          monthPrefix: _ymPrefix,
        ),
        _api.fetchAttendanceRegularizations(
          employeeId: _isAdmin ? _selectedEmpFilter : null,
          monthPrefix: _ymPrefix,
        ),
        if (_isAdmin) _api.fetchCrmEmployees(includeAdmin: true),
      ];
      final res = await Future.wait(futures);
      if (!mounted) return;

      final attData = (res[0] is Map<String, dynamic>)
          ? res[0] as Map<String, dynamic>
          : <String, dynamic>{};
      final lvData = (res[1] is Map<String, dynamic>)
          ? res[1] as Map<String, dynamic>
          : <String, dynamic>{};
      final regData = (res[2] is Map<String, dynamic>)
          ? res[2] as Map<String, dynamic>
          : <String, dynamic>{};
      final emps = (_isAdmin && res.length > 3 && res[3] is List<Map<String, dynamic>>)
          ? res[3] as List<Map<String, dynamic>>
          : <Map<String, dynamic>>[];

      final myToday = (attData['my_today'] is Map)
          ? (attData['my_today'] as Map).cast<String, dynamic>()
          : null;

      setState(() {
        _todayDate = (attData['today_date'] ?? '').toString();
        _myTodayAttendance = myToday;
        if (myToday != null && myToday['status'] != null) {
          final st = myToday['status'].toString();
          if (['present', 'half_day', 'wfh'].contains(st)) {
            _selectedTodayStatus = st;
          }
        }
        _attendanceRecords = (attData['records'] is List)
            ? (attData['records'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
            : [];
        _todayTeamRecords = (attData['today_records'] is List)
            ? (attData['today_records'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
            : [];
        _leaves = (lvData['leaves'] is List)
            ? (lvData['leaves'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
            : [];
        _regularizations = (regData['regularizations'] is List)
            ? (regData['regularizations'] as List)
                .whereType<Map>()
                .map((e) => e.cast<String, dynamic>())
                .toList()
            : [];
        _paidSickQuota = (lvData['paid_sick_quota'] as num?)?.toInt() ?? 1;
        _paidSickUsed = (lvData['paid_sick_used'] as num?)?.toInt() ?? 0;
        _paidSickRemaining = (lvData['paid_sick_remaining'] as num?)?.toInt() ?? 1;
        _pendingLeavesCount = (lvData['pending_count'] as num?)?.toInt() ?? 0;
        _pendingRegularizationsCount = (regData['pending_count'] as num?)?.toInt() ?? 0;
        _employees = emps;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load attendance data: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  Future<void> _markMyAttendance({String? action}) async {
    if (_submittingAttendance) return;
    setState(() => _submittingAttendance = true);
    try {
      await _api.markAttendance(
        status: _selectedTodayStatus,
        action: action,
        notes: _todayNotesCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(action == 'check_out'
              ? 'Check-Out recorded successfully!'
              : 'Daily attendance marked successfully!'),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );
      await _loadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Attendance failed: $e'), backgroundColor: AppTheme.rubyRed),
      );
    } finally {
      if (mounted) setState(() => _submittingAttendance = false);
    }
  }

  Future<void> _showApplyLeaveDialog() async {
    String leaveType = _paidSickRemaining > 0 ? 'paid_sick' : 'casual';
    DateTime startDate = DateTime.now();
    DateTime endDate = DateTime.now();
    final reasonCtrl = TextEditingController();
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
              const Icon(Icons.event_note_outlined, color: AppTheme.royalGold),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Apply for Leave',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                ),
              ),
              IconButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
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
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (_paidSickRemaining > 0 ? AppTheme.emeraldGreen : AppTheme.royalGold).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: (_paidSickRemaining > 0 ? AppTheme.emeraldGreen : AppTheme.royalGold).withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      _paidSickRemaining > 0
                          ? 'Paid Sick Leave Available: $_paidSickRemaining / $_paidSickQuota this month (No salary deduction)'
                          : 'Paid Sick Leave Quota Used ($_paidSickUsed / $_paidSickQuota) for $_ymPrefix. You can apply for Casual / Unpaid Leave.',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _paidSickRemaining > 0 ? AppTheme.emeraldGreen : AppTheme.royalGold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: leaveType,
                    dropdownColor: AppTheme.obsidianMedium,
                    decoration: const InputDecoration(
                      labelText: 'Leave Type *',
                      prefixIcon: Icon(Icons.category_outlined, size: 18),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'paid_sick',
                        child: Text('Paid Sick Leave (1/Month — Paid)'),
                      ),
                      DropdownMenuItem(
                        value: 'casual',
                        child: Text('Casual Leave (Unpaid)'),
                      ),
                      DropdownMenuItem(
                        value: 'unpaid',
                        child: Text('Unpaid Leave'),
                      ),
                      DropdownMenuItem(
                        value: 'half_day',
                        child: Text('Half-Day Leave'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setDlg(() {
                        leaveType = v;
                        if (v == 'paid_sick' || v == 'half_day') {
                          endDate = startDate;
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: startDate,
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030),
                            );
                            if (picked != null) {
                              setDlg(() {
                                startDate = picked;
                                if (leaveType == 'paid_sick' || leaveType == 'half_day' || endDate.isBefore(startDate)) {
                                  endDate = startDate;
                                }
                              });
                            }
                          },
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: Text('From: ${fmtDate(startDate)}'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: (leaveType == 'paid_sick' || leaveType == 'half_day')
                              ? null
                              : () async {
                                  final picked = await showDatePicker(
                                    context: ctx,
                                    initialDate: endDate.isBefore(startDate) ? startDate : endDate,
                                    firstDate: startDate,
                                    lastDate: DateTime(2030),
                                  );
                                  if (picked != null) {
                                    setDlg(() => endDate = picked);
                                  }
                                },
                          icon: const Icon(Icons.event, size: 16),
                          label: Text('To: ${fmtDate(endDate)}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Reason for Leave *',
                      hintText: 'Mention illness / personal reason...',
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
                      final reason = reasonCtrl.text.trim();
                      if (reason.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter a leave reason.'), backgroundColor: AppTheme.rubyRed),
                        );
                        return;
                      }
                      setDlg(() => saving = true);
                      try {
                        await _api.applyLeave(
                          leaveType: leaveType,
                          startDate: fmtDate(startDate),
                          endDate: fmtDate(endDate),
                          reason: reason,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Leave application submitted successfully!'),
                              backgroundColor: AppTheme.emeraldGreen,
                            ),
                          );
                        }
                        await _loadAll();
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Leave failed: $e'), backgroundColor: AppTheme.rubyRed),
                          );
                        }
                        if (ctx.mounted) setDlg(() => saving = false);
                      }
                    },
              icon: saving
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.send, size: 16),
              label: const Text('Submit Leave'),
            ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
  }

  Future<void> _showRegularizeAttendanceDialog({
    DateTime? initialDate,
    String? initialStatus,
  }) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime selectedDate = initialDate ?? today;
    if (selectedDate.isAfter(today)) selectedDate = today;

    String requestedStatus = (initialStatus != null && ['present', 'half_day', 'wfh'].contains(initialStatus))
        ? initialStatus
        : 'present';
    TimeOfDay? checkInTime = const TimeOfDay(hour: 10, minute: 0);
    TimeOfDay? checkOutTime = const TimeOfDay(hour: 18, minute: 30);
    final reasonCtrl = TextEditingController();
    bool saving = false;

    String fmtDate(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    String fmtTime24(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    String fmtTime12(TimeOfDay? t) {
      if (t == null) return 'Not set';
      final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
      final m = t.minute.toString().padLeft(2, '0');
      final period = t.period == DayPeriod.am ? 'AM' : 'PM';
      return '$h:$m $period';
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.history_toggle_off, color: AppTheme.royalGold),
              const SizedBox(width: 8),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Regularize Attendance',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    ),
                    Text(
                      'Request correction for missed punch-in, missed check-out, or field visit.',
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
            width: ResponsiveUtils.dialogWidth(ctx, 500),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.royalGold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.royalGold.withValues(alpha: 0.45)),
                    ),
                    child: Text(
                      _isAdmin
                          ? 'Admin regularization requests are applied immediately to the attendance register.'
                          : 'Your request will be sent to Admin for approval. Once approved, attendance & salary calculation update automatically.',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.royalGold),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2024),
                          lastDate: today,
                        );
                        if (picked != null) {
                          setDlg(() => selectedDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today, size: 16),
                      label: Text('Attendance Date *: ${fmtDate(selectedDate)}'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: requestedStatus,
                    dropdownColor: AppTheme.obsidianMedium,
                    decoration: const InputDecoration(
                      labelText: 'Requested Attendance Status *',
                      prefixIcon: Icon(Icons.fact_check_outlined, size: 18),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'present', child: Text('Present (Full Day)')),
                      DropdownMenuItem(value: 'half_day', child: Text('Half Day')),
                      DropdownMenuItem(value: 'wfh', child: Text('Work From Home (WFH)')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlg(() => requestedStatus = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: checkInTime ?? const TimeOfDay(hour: 10, minute: 0),
                            );
                            if (picked != null) setDlg(() => checkInTime = picked);
                          },
                          icon: const Icon(Icons.login, size: 16),
                          label: Text('In: ${fmtTime12(checkInTime)}'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: checkOutTime ?? const TimeOfDay(hour: 18, minute: 30),
                            );
                            if (picked != null) setDlg(() => checkOutTime = picked);
                          },
                          icon: const Icon(Icons.logout, size: 16),
                          label: Text('Out: ${fmtTime12(checkOutTime)}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      'Forgot to Punch In',
                      'Missed Check-Out',
                      'Client / Field Visit',
                      'Network / App Issue',
                    ].map((quickReason) {
                      return ActionChip(
                        label: Text(quickReason, style: const TextStyle(fontSize: 11.5)),
                        onPressed: () {
                          setDlg(() {
                            reasonCtrl.text = quickReason;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Reason for Regularization *',
                      hintText: 'Explain why attendance needs to be regularized...',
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
                      final reason = reasonCtrl.text.trim();
                      if (reason.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Please enter a reason for regularization.'),
                            backgroundColor: AppTheme.rubyRed,
                          ),
                        );
                        return;
                      }
                      if (checkInTime != null && checkOutTime != null) {
                        final inMins = checkInTime!.hour * 60 + checkInTime!.minute;
                        final outMins = checkOutTime!.hour * 60 + checkOutTime!.minute;
                        if (outMins < inMins) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Check-Out time cannot be earlier than Check-In time.'),
                              backgroundColor: AppTheme.rubyRed,
                            ),
                          );
                          return;
                        }
                      }
                      setDlg(() => saving = true);
                      try {
                        await _api.requestAttendanceRegularization(
                          attendanceDate: fmtDate(selectedDate),
                          requestedStatus: requestedStatus,
                          requestedCheckIn: checkInTime != null ? fmtTime24(checkInTime!) : null,
                          requestedCheckOut: checkOutTime != null ? fmtTime24(checkOutTime!) : null,
                          reason: reason,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                _isAdmin
                                    ? 'Attendance regularized & updated successfully!'
                                    : 'Attendance regularization request submitted for Admin approval!',
                              ),
                              backgroundColor: AppTheme.emeraldGreen,
                            ),
                          );
                        }
                        await _loadAll();
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Regularization failed: $e'), backgroundColor: AppTheme.rubyRed),
                          );
                        }
                        if (ctx.mounted) setDlg(() => saving = false);
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.royalGold,
                foregroundColor: Colors.black,
              ),
              icon: saving
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2),
                    )
                  : const Icon(Icons.send, size: 16),
              label: const Text('Submit Regularization'),
            ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
  }

  Future<void> _reviewRegularization(Map<String, dynamic> reg, String newStatus) async {
    String? remarks;
    if (newStatus == 'rejected') {
      final remarkCtrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Text('Reject Regularization Request', style: TextStyle(color: AppTheme.textPrimary)),
          content: TextField(
            controller: remarkCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Rejection Remarks (Optional)',
              hintText: 'Reason for rejecting...',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.rubyRed, foregroundColor: Colors.white),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      remarks = remarkCtrl.text.trim();
      remarkCtrl.dispose();
      if (confirmed != true) return;
    }

    try {
      await _api.updateAttendanceRegularizationStatus(
        reg['id'].toString(),
        status: newStatus,
        reviewRemarks: remarks,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newStatus == 'approved'
                ? 'Regularization APPROVED & attendance updated!'
                : 'Regularization REJECTED.',
          ),
          backgroundColor: newStatus == 'approved' ? AppTheme.emeraldGreen : AppTheme.rubyRed,
        ),
      );
      await _loadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Review failed: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  Future<void> _showAdminMarkAttendanceDialog() async {
    if (!_isAdmin || _employees.isEmpty) return;
    String selectedEmpId = _employees.first['id'].toString();
    DateTime pickedDate = DateTime.now();
    String selectedStatus = 'present';
    final notesCtrl = TextEditingController();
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
          title: const Text(
            'Mark / Update Employee Attendance',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(ctx, 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: selectedEmpId,
                  dropdownColor: AppTheme.obsidianMedium,
                  decoration: const InputDecoration(labelText: 'Employee *'),
                  items: _employees
                      .map((e) => DropdownMenuItem(
                            value: e['id'].toString(),
                            child: Text('${e['name']} (${e['role']})'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => selectedEmpId = v);
                  },
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: pickedDate,
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2030),
                    );
                    if (d != null) setDlg(() => pickedDate = d);
                  },
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text('Date: ${fmtDate(pickedDate)}'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: selectedStatus,
                  dropdownColor: AppTheme.obsidianMedium,
                  decoration: const InputDecoration(labelText: 'Attendance Status *'),
                  items: const [
                    DropdownMenuItem(value: 'present', child: Text('Present')),
                    DropdownMenuItem(value: 'half_day', child: Text('Half Day')),
                    DropdownMenuItem(value: 'wfh', child: Text('Work From Home (WFH)')),
                    DropdownMenuItem(value: 'on_leave', child: Text('On Leave')),
                    DropdownMenuItem(value: 'absent', child: Text('Absent')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlg(() => selectedStatus = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Remarks (Optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDlg(() => saving = true);
                      try {
                        await _api.markAttendance(
                          employeeId: selectedEmpId,
                          attendanceDate: fmtDate(pickedDate),
                          status: selectedStatus,
                          notes: notesCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadAll();
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed: $e'), backgroundColor: AppTheme.rubyRed),
                          );
                        }
                        if (ctx.mounted) setDlg(() => saving = false);
                      }
                    },
              child: const Text('Save Attendance'),
            ),
          ],
        ),
      ),
    );
    notesCtrl.dispose();
  }

  Future<void> _reviewLeave(Map<String, dynamic> lv, String newStatus) async {
    try {
      await _api.updateLeaveStatus(
        lv['id'].toString(),
        status: newStatus,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Leave marked as ${newStatus.toUpperCase()}'),
          backgroundColor: newStatus == 'approved' ? AppTheme.emeraldGreen : AppTheme.rubyRed,
        ),
      );
      await _loadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Review failed: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  String _formatTime(dynamic iso) {
    if (iso == null) return '-';
    final s = iso.toString();
    final dt = DateTime.tryParse(s);
    if (dt == null) return s;
    final ist = dt.toUtc().add(const Duration(hours: 5, minutes: 30));
    final h = ist.hour % 12 == 0 ? 12 : ist.hour % 12;
    final m = ist.minute.toString().padLeft(2, '0');
    final ampm = ist.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $ampm';
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'present':
      case 'approved':
        return AppTheme.emeraldGreen;
      case 'half_day':
      case 'wfh':
      case 'pending':
        return AppTheme.royalGold;
      case 'on_leave':
        return Colors.lightBlueAccent;
      case 'absent':
      case 'rejected':
      default:
        return AppTheme.rubyRed;
    }
  }

  String _leaveTypeLabel(String type) {
    switch (type.toLowerCase()) {
      case 'paid_sick':
        return 'Paid Sick Leave';
      case 'casual':
        return 'Casual Leave';
      case 'half_day':
        return 'Half-Day Leave';
      case 'unpaid':
      default:
        return 'Unpaid Leave';
    }
  }

  Widget _buildMyAttendanceActionCard() {
    final marked = _myTodayAttendance != null;
    final checkedOut = marked && _myTodayAttendance!['check_out_at'] != null;

    return Card(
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
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.fingerprint, color: AppTheme.royalGold, size: 24),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Today\'s Attendance (${_todayDate.isEmpty ? 'Today' : _todayDate})',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                        ),
                        Text(
                          marked
                              ? 'Status: ${_myTodayAttendance!['status'].toString().toUpperCase()} • Check-In: ${_formatTime(_myTodayAttendance!['check_in_at'])} • Check-Out: ${_formatTime(_myTodayAttendance!['check_out_at'])}'
                              : 'You have not marked your attendance today.',
                          style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => _showRegularizeAttendanceDialog(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.royalGold,
                        foregroundColor: Colors.black,
                      ),
                      icon: const Icon(Icons.history_toggle_off, size: 17),
                      label: const Text('Regularize Attendance'),
                    ),
                    ElevatedButton.icon(
                      onPressed: _showApplyLeaveDialog,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.indigo,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.event_busy_outlined, size: 17),
                      label: Text('Apply Leave (Paid Sick Left: $_paidSickRemaining)'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _selectedTodayStatus,
                    dropdownColor: AppTheme.obsidianMedium,
                    decoration: const InputDecoration(labelText: 'Status', isDense: true),
                    items: const [
                      DropdownMenuItem(value: 'present', child: Text('Present')),
                      DropdownMenuItem(value: 'half_day', child: Text('Half Day')),
                      DropdownMenuItem(value: 'wfh', child: Text('Work From Home')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedTodayStatus = v);
                    },
                  ),
                ),
                SizedBox(
                  width: 240,
                  child: TextField(
                    controller: _todayNotesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Note (Optional)',
                      isDense: true,
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _submittingAttendance ? null : () => _markMyAttendance(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.emeraldGreen,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.check_circle_outline, size: 17),
                  label: Text(marked ? 'Update Today\'s Attendance' : 'Mark Daily Attendance'),
                ),
                if (marked && !checkedOut)
                  OutlinedButton.icon(
                    onPressed: _submittingAttendance ? null : () => _markMyAttendance(action: 'check_out'),
                    icon: const Icon(Icons.logout, size: 17),
                    label: const Text('Mark Check-Out'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMyTab() {
    final myUid = ApiClient.currentUserId ?? '';
    final myAttendance = _isAdmin
        ? _attendanceRecords.where((r) => r['employee_id'].toString() == myUid).toList()
        : _attendanceRecords;
    final myLeaves = _isAdmin
        ? _leaves.where((l) => l['employee_id'].toString() == myUid).toList()
        : _leaves;
    final myRegularizations = _isAdmin
        ? _regularizations.where((r) => r['employee_id'].toString() == myUid).toList()
        : _regularizations;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildMyAttendanceActionCard(),
          const SizedBox(height: 18),
          Text(
            'My Attendance Log (${_monthNames[_selectedMonth - 1]} $_selectedYear) — ${myAttendance.length} days',
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 8),
          if (myAttendance.isEmpty)
            const Card(
              color: AppTheme.obsidianMedium,
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No attendance records for this month yet.', style: TextStyle(color: AppTheme.textSecondary)),
              ),
            )
          else
            ...myAttendance.map((r) {
              final st = (r['status'] ?? 'present').toString();
              final c = _statusColor(st);
              return Card(
                color: AppTheme.obsidianMedium,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: c.withValues(alpha: 0.2),
                    child: Icon(Icons.calendar_today, color: c, size: 18),
                  ),
                  title: Text(
                    '${r['attendance_date']}  •  ${st.toUpperCase()}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  ),
                  subtitle: Text(
                    'In: ${_formatTime(r['check_in_at'])}  |  Out: ${_formatTime(r['check_out_at'])}${(r['notes'] ?? '').toString().isNotEmpty ? '  •  ${r['notes']}' : ''}',
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
                  ),
                  trailing: TextButton.icon(
                    onPressed: () {
                      final parsedDt = DateTime.tryParse((r['attendance_date'] ?? '').toString());
                      _showRegularizeAttendanceDialog(
                        initialDate: parsedDt,
                        initialStatus: st,
                      );
                    },
                    icon: const Icon(Icons.edit_calendar_outlined, size: 15, color: AppTheme.royalGold),
                    label: const Text('Regularize', style: TextStyle(fontSize: 12, color: AppTheme.royalGold)),
                  ),
                ),
              );
            }),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'My Attendance Regularization Requests (${myRegularizations.length})',
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
              ),
              TextButton.icon(
                onPressed: () => _showRegularizeAttendanceDialog(),
                icon: const Icon(Icons.add_circle_outline, size: 16, color: AppTheme.royalGold),
                label: const Text('New Request', style: TextStyle(color: AppTheme.royalGold)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (myRegularizations.isEmpty)
            const Card(
              color: AppTheme.obsidianMedium,
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'No attendance regularization requests for this month.',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            )
          else
            ...myRegularizations.map((reg) => _buildRegularizationCard(reg, showActions: false)),
          const SizedBox(height: 20),
          Text(
            'My Leave Applications (${myLeaves.length})',
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 8),
          if (myLeaves.isEmpty)
            const Card(
              color: AppTheme.obsidianMedium,
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No leave applications yet.', style: TextStyle(color: AppTheme.textSecondary)),
              ),
            )
          else
            ...myLeaves.map((lv) => _buildLeaveCard(lv, showActions: false)),
        ],
      ),
    );
  }

  Widget _buildTeamAttendanceTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: _showAdminMarkAttendanceDialog,
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.royalGold, foregroundColor: Colors.black),
                icon: const Icon(Icons.edit_calendar, size: 17),
                label: const Text('Mark / Edit Employee Attendance'),
              ),
              Text(
                'Marked Today ($_todayDate): ${_todayTeamRecords.length}',
                style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.emeraldGreen),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_attendanceRecords.isEmpty)
            const Card(
              color: AppTheme.obsidianMedium,
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No team attendance records found for this period.', style: TextStyle(color: AppTheme.textSecondary)),
              ),
            )
          else
            ..._attendanceRecords.map((r) {
              final st = (r['status'] ?? 'present').toString();
              final c = _statusColor(st);
              return Card(
                color: AppTheme.obsidianMedium,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: c.withValues(alpha: 0.2),
                    child: Icon(Icons.person_outline, color: c, size: 19),
                  ),
                  title: Text(
                    '${r['employee_name'] ?? 'Employee'}  •  ${r['attendance_date']}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  ),
                  subtitle: Text(
                    '${r['employee_email'] ?? ''}  |  In: ${_formatTime(r['check_in_at'])}  |  Out: ${_formatTime(r['check_out_at'])}${(r['notes'] ?? '').toString().isNotEmpty ? '  •  ${r['notes']}' : ''}',
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      st.toUpperCase(),
                      style: TextStyle(color: c, fontWeight: FontWeight.bold, fontSize: 11.5),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildLeaveApprovalsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_leaves.isEmpty)
            const Card(
              color: AppTheme.obsidianMedium,
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No leave applications found.', style: TextStyle(color: AppTheme.textSecondary)),
              ),
            )
          else
            ..._leaves.map((lv) => _buildLeaveCard(lv, showActions: true)),
        ],
      ),
    );
  }

  Widget _buildRegularizationApprovalsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_regularizations.isEmpty)
            const Card(
              color: AppTheme.obsidianMedium,
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No attendance regularization requests found for this period.',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            )
          else
            ..._regularizations.map((reg) => _buildRegularizationCard(reg, showActions: true)),
        ],
      ),
    );
  }

  Widget _buildRegularizationCard(Map<String, dynamic> reg, {required bool showActions}) {
    final st = (reg['status'] ?? 'pending').toString().toLowerCase();
    final reqStatus = (reg['requested_status'] ?? 'present').toString().toUpperCase();
    final c = _statusColor(st);
    final remarks = (reg['review_remarks'] ?? '').toString().trim();

    return Card(
      color: AppTheme.obsidianMedium,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${reg['employee_name'] ?? 'Employee'}  •  Date: ${reg['attendance_date'] ?? '-'}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: AppTheme.textPrimary),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.royalGold.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    reqStatus,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.royalGold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    st.toUpperCase(),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Requested Timing — In: ${_formatTime(reg['requested_check_in'])}  |  Out: ${_formatTime(reg['requested_check_out'])}',
              style: const TextStyle(fontSize: 12.5, color: AppTheme.royalGold, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Reason: ${reg['reason'] ?? '-'}',
              style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
            ),
            if (remarks.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Admin Remarks: $remarks',
                style: TextStyle(fontSize: 12, color: c, fontWeight: FontWeight.w600),
              ),
            ],
            if (showActions && _isAdmin && st == 'pending') ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _reviewRegularization(reg, 'rejected'),
                    style: OutlinedButton.styleFrom(foregroundColor: AppTheme.rubyRed),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Reject'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: () => _reviewRegularization(reg, 'approved'),
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emeraldGreen, foregroundColor: Colors.white),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Approve & Regularize'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLeaveCard(Map<String, dynamic> lv, {required bool showActions}) {
    final st = (lv['status'] ?? 'pending').toString().toLowerCase();
    final c = _statusColor(st);
    final isPaid = lv['is_paid'] == 1 || lv['is_paid'] == true;

    return Card(
      color: AppTheme.obsidianMedium,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${lv['employee_name'] ?? 'Employee'}  •  ${_leaveTypeLabel((lv['leave_type'] ?? '').toString())}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: AppTheme.textPrimary),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (isPaid ? AppTheme.emeraldGreen : Colors.orange).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isPaid ? 'PAID' : 'UNPAID',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: isPaid ? AppTheme.emeraldGreen : Colors.orangeAccent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    st.toUpperCase(),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: c),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Dates: ${lv['start_date']} to ${lv['end_date']} (${lv['days_count']} day${lv['days_count'] == 1 ? '' : 's'})',
              style: const TextStyle(fontSize: 12.5, color: AppTheme.royalGold, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Reason: ${lv['reason'] ?? '-'}',
              style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
            ),
            if (showActions && _isAdmin && st == 'pending') ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _reviewLeave(lv, 'rejected'),
                    style: OutlinedButton.styleFrom(foregroundColor: AppTheme.rubyRed),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Reject'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: () => _reviewLeave(lv, 'approved'),
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emeraldGreen, foregroundColor: Colors.white),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Approve Leave'),
                  ),
                ],
              ),
            ],
          ],
        ),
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
        title: const Text('Daily Attendance & Leaves'),
        actions: [
          DropdownButton<int>(
            value: _selectedMonth,
            dropdownColor: AppTheme.obsidianMedium,
            underline: const SizedBox(),
            items: List.generate(
              12,
              (i) => DropdownMenuItem(value: i + 1, child: Text(_monthNames[i])),
            ),
            onChanged: (v) {
              if (v != null) {
                setState(() => _selectedMonth = v);
                _loadAll();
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
                _loadAll();
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: AppTheme.royalGold),
            onPressed: _loadAll,
          ),
        ],
        bottom: _isAdmin
            ? TabBar(
                controller: _tabController,
                isScrollable: true,
                indicatorColor: AppTheme.royalGold,
                labelColor: AppTheme.royalGold,
                unselectedLabelColor: AppTheme.textSecondary,
                tabs: [
                  const Tab(text: 'My Attendance & Leaves'),
                  const Tab(text: 'Team Attendance'),
                  Tab(text: 'Leave Approvals${_pendingLeavesCount > 0 ? ' ($_pendingLeavesCount)' : ''}'),
                  Tab(text: 'Regularizations${_pendingRegularizationsCount > 0 ? ' ($_pendingRegularizationsCount)' : ''}'),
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
                    _buildMyTab(),
                    _buildTeamAttendanceTab(),
                    _buildLeaveApprovalsTab(),
                    _buildRegularizationApprovalsTab(),
                  ],
                )
              : _buildMyTab(),
    );
  }
}
