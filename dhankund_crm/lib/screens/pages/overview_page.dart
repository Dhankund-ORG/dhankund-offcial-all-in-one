import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../utils/indian_currency.dart';
import '../../theme/app_theme.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/document_actions.dart';
import '../../widgets/partner_id_badge.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/custom_chart.dart';

class OverviewPage extends StatefulWidget {
  final Function(int) onNavigateToTab;

  const OverviewPage({super.key, required this.onNavigateToTab});

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  final ApiService _apiService = ApiService();
  bool _isLoading = true;
  Map<String, dynamic> _metrics = {};
  List<Map<String, dynamic>> _recentPending = [];
  List<double> _signupSeries = [];
  List<String> _signupLabels = [];

  int _reportYear = DateTime.now().year;
  int _reportMonth = DateTime.now().month;
  String _selectedReportType = 'complete_monthly';
  String? _downloadingReportType;

  static const List<Map<String, String>> _monthlyReportOptions = [
    {
      'id': 'complete_monthly',
      'title': 'Complete Monthly Master Report',
      'subtitle': 'All-in-One multi-sheet workbook (Summary, Channel, Disbursed, Sanctioned, Leads, Staff)',
    },
    {
      'id': 'leads_generated',
      'title': 'Monthly Total Leads Generated',
      'subtitle': 'Loan Pipeline + Daily Calling Leads + App Referrals created in selected month',
    },
    {
      'id': 'disbursed_cases',
      'title': 'Monthly Disbursed Cases',
      'subtitle': 'All Disbursed & Partially Disbursed loan cases with Bank, Referrer & Volume',
    },
    {
      'id': 'sanctioned_cases',
      'title': 'Monthly Sanctioned Cases',
      'subtitle': 'All Sanctioned files with CIBIL, Bank, Executive & Sanctioned Amount',
    },
    {
      'id': 'channel_disbursement',
      'title': 'Channel Disbursement (Connector, Banker & DSA)',
      'subtitle': 'Channel-wise summary, Partner Leaderboard & Disbursed Case breakdown',
    },
    {
      'id': 'pipeline_funnel',
      'title': 'Pipeline Stage & Loan Product Breakdown',
      'subtitle': 'Stage-wise funnel and Product mix (HL, LAP, PL, BL, Car, CV, CC/OD)',
    },
    {
      'id': 'employee_performance',
      'title': 'Employee Calling & Targets Performance',
      'subtitle': 'Staff-wise assigned leads, conversions, targets & loan volumes',
    },
    {
      'id': 'monthly_registrations',
      'title': 'Monthly New Registrations (B2B & Customer)',
      'subtitle': 'New DSAs, Bankers, Connectors & Customers with KYC/Bank verification status',
    },
  ];

  static const List<String> _monthLabels = [
    'All Months (Full Year)',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  void initState() {
    super.initState();
    _loadOverviewData();
  }

  Future<void> _loadOverviewData() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait<dynamic>([
        _apiService.fetchOverviewMetrics(),
        _apiService.fetchRegistrations('All').catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      final metrics = (results[0] is Map<String, dynamic>)
          ? results[0] as Map<String, dynamic>
          : <String, dynamic>{};
      final allRegs = (results[1] is List<Map<String, dynamic>>)
          ? results[1] as List<Map<String, dynamic>>
          : <Map<String, dynamic>>[];

      final series = <double>[];
      final labels = <String>[];
      final serverMonthly = metrics['monthlyRegistrations'];
      if (serverMonthly is List && serverMonthly.isNotEmpty) {
        for (final item in serverMonthly) {
          if (item is Map) {
            labels.add((item['label'] ?? '').toString());
            series.add(((item['count'] as num?) ?? 0).toDouble());
          }
        }
      } else {
        final now = DateTime.now();
        const monthNames = [
          'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
        ];
        for (int i = 5; i >= 0; i--) {
          final month = DateTime(now.year, now.month - i, 1);
          var count = 0;
          for (final reg in allRegs) {
            final raw = (reg['created_at'] ?? reg['timestamp'])?.toString();
            final date = raw == null ? null : DateTime.tryParse(raw);
            if (date != null && date.year == month.year && date.month == month.month) {
              count++;
            }
          }
          series.add(count.toDouble());
          labels.add(monthNames[month.month - 1]);
        }
      }

      final pending = allRegs
          .where((e) => (e['status'] ?? 'pending').toString().toLowerCase() == 'pending')
          .take(6)
          .toList();

      setState(() {
        _metrics = metrics;
        _recentPending = pending;
        _signupSeries = series;
        _signupLabels = labels;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading overview details: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _downloadUsersExcel() async {
    try {
      final url = await _apiService.createRegisteredUsersExportUrl();
      if (!mounted) return;
      await openDocumentLink(context, url);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Excel export failed: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  Future<void> _downloadMonthlyReport(String reportType) async {
    if (_downloadingReportType != null) return;
    setState(() => _downloadingReportType = reportType);
    try {
      final url = await _apiService.createMonthlyReportExportUrl(
        reportType: reportType,
        year: _reportYear,
        month: _reportMonth,
      );
      if (!mounted) return;
      await openDocumentLink(context, url);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Monthly Excel (.xlsx) report download started!'),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Report download failed: $e'), backgroundColor: AppTheme.rubyRed),
      );
    } finally {
      if (mounted) setState(() => _downloadingReportType = null);
    }
  }

  void _showStatDetailDialog({
    required String title,
    required IconData icon,
    required Color color,
    required List<MapEntry<String, String>> rows,
    required String actionLabel,
    required int targetTab,
    bool showExcelDownload = false,
  }) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.obsidianMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close, color: AppTheme.textSecondary),
            ),
          ],
        ),
        content: SizedBox(
          width: ResponsiveUtils.dialogWidth(ctx, 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: rows.map((entry) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: PolicyPalette.subtleSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: PolicyPalette.cardBorder),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          entry.key,
                          style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        entry.value,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        actions: [
          if (showExcelDownload)
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _downloadUsersExcel();
              },
              icon: const Icon(Icons.download, size: 16),
              label: const Text('Download Excel'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              widget.onNavigateToTab(targetTab);
            },
            icon: const Icon(Icons.open_in_new, size: 16),
            label: Text(actionLabel),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.royalGold),
      );
    }

    final int totalUsers = (_metrics['totalUsers'] as num?)?.toInt() ?? 0;
    final int pendingApprovals = (_metrics['pendingApprovals'] as num?)?.toInt() ?? 0;
    final int totalLoans = (_metrics['totalLoans'] as num?)?.toInt() ?? 0;
    final int activeLoans = (_metrics['activeLoans'] as num?)?.toInt() ?? 0;
    final int disbursedLoansCount = (_metrics['disbursedLoansCount'] as num?)?.toInt() ?? 0;
    final double disbursedLoanVolume = (_metrics['disbursedLoanVolume'] as num?)?.toDouble() ?? 0;
    final double disbursedVal = (_metrics['disbursedCommission'] as num?)?.toDouble() ?? 0;
    final double pendingVal = (_metrics['pendingCommission'] as num?)?.toDouble() ?? 0;
    final int totalReferrals = (_metrics['totalReferrals'] as num?)?.toInt() ?? 0;

    final roleBreakdown = (_metrics['roleBreakdown'] is Map)
        ? (_metrics['roleBreakdown'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final pendingByRole = (_metrics['pendingByRole'] is Map)
        ? (_metrics['pendingByRole'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};

    final isMobile = ResponsiveUtils.isMobile(context);

    return RefreshIndicator(
      onRefresh: _loadOverviewData,
      color: AppTheme.royalGold,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(isMobile ? 12.0 : 20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isMobile)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Overview Dashboard',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.3,
                                fontSize: 19,
                              ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                        onPressed: _loadOverviewData,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Refresh', style: TextStyle(fontSize: 13)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Accurate real-time metrics — tap any card below for complete breakdown.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.textSecondary),
                  ),
                ],
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Overview Dashboard',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.3,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Accurate real-time metrics — click any card below for complete breakdown.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _loadOverviewData,
                    icon: const Icon(Icons.refresh, size: 17),
                    label: const Text('Refresh Data'),
                  ),
                ],
              ),
            const SizedBox(height: 16),

            // Compact Clickable 4 Stat Cards Grid
            LayoutBuilder(
              builder: (context, constraints) {
                final int crossAxisCount = constraints.maxWidth > 1100 ? 4 : (constraints.maxWidth > 650 ? 2 : 1);
                final double ratio = constraints.maxWidth > 1100 ? 2.15 : (constraints.maxWidth > 650 ? 2.4 : 2.8);
                return GridView.count(
                  crossAxisCount: crossAxisCount,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: ratio,
                  children: [
                    StatCard(
                      title: 'TOTAL REGISTERED USERS',
                      value: '$totalUsers',
                      subtitle: 'DSA ${roleBreakdown['dsa'] ?? 0} • Banker ${roleBreakdown['banker'] ?? 0} • Cust ${roleBreakdown['customer'] ?? 0}',
                      icon: Icons.people,
                      iconColor: AppTheme.royalGold,
                      onTap: () => _showStatDetailDialog(
                        title: 'Total Registered Users Breakdown',
                        icon: Icons.people,
                        color: AppTheme.royalGold,
                        rows: [
                          MapEntry('Total Registered App Users', '$totalUsers'),
                          MapEntry('DSAs (Direct Sales Agents)', '${roleBreakdown['dsa'] ?? 0}'),
                          MapEntry('Bankers (Financial Officers)', '${roleBreakdown['banker'] ?? 0}'),
                          MapEntry('Partners / Connectors', '${roleBreakdown['partner'] ?? 0}'),
                          MapEntry('Customers (Mobile App)', '${roleBreakdown['customer'] ?? 0}'),
                        ],
                        actionLabel: 'Open Registrations',
                        targetTab: 1,
                        showExcelDownload: true,
                      ),
                    ),
                    StatCard(
                      title: 'PENDING REGISTRATIONS',
                      value: '$pendingApprovals',
                      subtitle: pendingApprovals > 0 ? '$pendingApprovals waiting approval' : 'All caught up',
                      icon: Icons.pending_actions,
                      iconColor: Colors.amber.shade700,
                      trendText: pendingApprovals > 0 ? 'Action' : '',
                      isTrendingUp: true,
                      onTap: () => _showStatDetailDialog(
                        title: 'Pending Registrations for Approval',
                        icon: Icons.pending_actions,
                        color: Colors.amber.shade700,
                        rows: [
                          MapEntry('Total Pending Approvals', '$pendingApprovals'),
                          MapEntry('Pending DSAs', '${pendingByRole['dsa'] ?? 0}'),
                          MapEntry('Pending Bankers', '${pendingByRole['banker'] ?? 0}'),
                          MapEntry('Pending Partners / Connectors', '${pendingByRole['partner'] ?? 0}'),
                          MapEntry('Pending Customers', '${pendingByRole['customer'] ?? 0}'),
                        ],
                        actionLabel: 'Review Registrations',
                        targetTab: 1,
                      ),
                    ),
                    StatCard(
                      title: 'LOAN APPLICATIONS',
                      value: '$totalLoans',
                      subtitle: '$activeLoans Active • $disbursedLoansCount Disbursed',
                      icon: Icons.monetization_on,
                      iconColor: AppTheme.emeraldGreen,
                      onTap: () => _showStatDetailDialog(
                        title: 'Loan Applications Overview',
                        icon: Icons.monetization_on,
                        color: AppTheme.emeraldGreen,
                        rows: [
                          MapEntry('Total Loan Applications', '$totalLoans'),
                          MapEntry('Active Pipeline Files (excl. Disbursed/Rejected)', '$activeLoans'),
                          MapEntry('Disbursed Loan Files', '$disbursedLoansCount'),
                          MapEntry('Total Disbursed Loan Volume', formatIndianAmount(disbursedLoanVolume)),
                          MapEntry('Total Referrals Submitted', '$totalReferrals'),
                        ],
                        actionLabel: 'Open Loan Pipelines',
                        targetTab: 3,
                      ),
                    ),
                    StatCard(
                      title: 'TOTAL DISBURSED PAYOUT',
                      value: formatIndianAmount(disbursedVal),
                      subtitle: '${formatIndianAmount(pendingVal)} Processing • $disbursedLoansCount Disbursed',
                      icon: Icons.account_balance_wallet,
                      iconColor: Colors.lightBlue.shade600,
                      trendText: 'Payout',
                      onTap: () => _showStatDetailDialog(
                        title: 'Disbursed Payout & Commission Details',
                        icon: Icons.account_balance_wallet,
                        color: Colors.lightBlue.shade600,
                        rows: [
                          MapEntry('Total Disbursed Referral Payout', formatIndianAmount(disbursedVal)),
                          MapEntry('Processing / Approved Payout', formatIndianAmount(pendingVal)),
                          MapEntry('Total Disbursed Loan Cases', '$disbursedLoansCount'),
                          MapEntry('Total Disbursed Loan Volume', formatIndianAmount(disbursedLoanVolume)),
                        ],
                        actionLabel: 'Open Payouts & Referrals',
                        targetTab: 4,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),

            // Monthly Excel Reports Download Center (.xlsx)
            _buildMonthlyReportsPanel(isMobile: isMobile),
            const SizedBox(height: 18),

            // Chart & Action Row
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth > 950) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: _buildChartContainer(),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        flex: 3,
                        child: _buildQuickActionsPanel(),
                      ),
                    ],
                  );
                } else {
                  return Column(
                    children: [
                      _buildChartContainer(),
                      const SizedBox(height: 20),
                      _buildQuickActionsPanel(),
                    ],
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthlyReportsPanel({required bool isMobile}) {
    final currentYear = DateTime.now().year;
    final years = List<int>.generate(6, (i) => currentYear + 1 - i);
    final selectedMeta = _monthlyReportOptions.firstWhere(
      (o) => o['id'] == _selectedReportType,
      orElse: () => _monthlyReportOptions.first,
    );
    final isBusy = _downloadingReportType != null;

    return GlassCard(
      padding: isMobile ? 14.0 : 20.0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppTheme.emeraldGreen.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.emeraldGreen.withOpacity(0.3)),
                ),
                child: const Icon(Icons.table_chart_outlined, color: AppTheme.emeraldGreen, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Monthly Excel Reports (.xlsx)',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.textPrimary,
                          ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Download genuine .xlsx Excel workbooks for leads, disbursements, sanctions & channel-wise performance.',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: ResponsiveUtils.fieldWidth(context, 195),
                child: DropdownButtonFormField<int>(
                  isExpanded: true,
                  value: _reportMonth,
                  decoration: const InputDecoration(
                    labelText: 'Month',
                    isDense: true,
                    prefixIcon: Icon(Icons.calendar_month_outlined, size: 18),
                  ),
                  items: List.generate(
                    _monthLabels.length,
                    (idx) => DropdownMenuItem(value: idx, child: Text(_monthLabels[idx], overflow: TextOverflow.ellipsis)),
                  ),
                  onChanged: (v) {
                    if (v != null) setState(() => _reportMonth = v);
                  },
                ),
              ),
              SizedBox(
                width: ResponsiveUtils.fieldWidth(context, 130),
                child: DropdownButtonFormField<int>(
                  isExpanded: true,
                  value: years.contains(_reportYear) ? _reportYear : currentYear,
                  decoration: const InputDecoration(
                    labelText: 'Year',
                    isDense: true,
                  ),
                  items: years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _reportYear = v);
                  },
                ),
              ),
              SizedBox(
                width: ResponsiveUtils.fieldWidth(context, 340),
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: _selectedReportType,
                  decoration: const InputDecoration(
                    labelText: 'Report Type',
                    isDense: true,
                    prefixIcon: Icon(Icons.assessment_outlined, size: 18),
                  ),
                  items: _monthlyReportOptions
                      .map((opt) => DropdownMenuItem<String>(
                            value: opt['id'],
                            child: Text(opt['title']!, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedReportType = v);
                  },
                ),
              ),
              ElevatedButton.icon(
                onPressed: isBusy ? null : () => _downloadMonthlyReport(_selectedReportType),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.emeraldGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                ),
                icon: _downloadingReportType == _selectedReportType
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.download_rounded, size: 18),
                label: Text(_downloadingReportType == _selectedReportType ? 'Generating...' : 'Download Excel (.xlsx)'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            selectedMeta['subtitle'] ?? '',
            style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary, fontStyle: FontStyle.italic),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _quickReportChip('complete_monthly', 'Master Summary', Icons.dashboard_customize_outlined),
              _quickReportChip('leads_generated', 'Total Leads', Icons.leaderboard_outlined),
              _quickReportChip('disbursed_cases', 'Disbursed Cases', Icons.payments_outlined),
              _quickReportChip('sanctioned_cases', 'Sanctioned Cases', Icons.verified_outlined),
              _quickReportChip('channel_disbursement', 'Connector / Banker / DSA', Icons.hub_outlined),
              _quickReportChip('pipeline_funnel', 'Product & Funnel', Icons.pie_chart_outline),
              _quickReportChip('employee_performance', 'Staff Targets', Icons.groups_outlined),
              _quickReportChip('monthly_registrations', 'New Registrations', Icons.person_add_outlined),
            ],
          ),
        ],
      ),
    );
  }

  Widget _quickReportChip(String id, String label, IconData icon) {
    final loadingThis = _downloadingReportType == id;
    return ActionChip(
      avatar: loadingThis
          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(icon, size: 15, color: Theme.of(context).colorScheme.primary),
      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      onPressed: _downloadingReportType != null
          ? null
          : () {
              setState(() => _selectedReportType = id);
              _downloadMonthlyReport(id);
            },
    );
  }

  Widget _buildChartContainer() {
    final totalLast6Months = _signupSeries.fold<double>(0, (sum, v) => sum + v).round();
    return GlassCard(
      padding: 20.0,
      child: SizedBox(
        height: 320,
        child: _signupSeries.isEmpty
            ? const Center(
                child: Text(
                  'No signup data yet.',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              )
            : CustomChart(
                title: 'New Registrations (Last 6 Months — Total: $totalLast6Months)',
                data: _signupSeries,
                labels: _signupLabels,
              ),
      ),
    );
  }

  Widget _buildQuickActionsPanel() {
    return GlassCard(
      padding: 18.0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick Action Alerts',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.royalGold,
                ),
          ),
          const SizedBox(height: 12),
          if (_recentPending.isEmpty) ...[
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 28.0),
                child: Text(
                  'All caught up! No pending registrations.',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            ),
          ] else ...[
            ..._recentPending.map((reg) {
              final pid = extractPartnerId(reg);
              final roleLabel = (reg['role'] ?? 'User').toString().toUpperCase();
              final company = (reg['company'] ?? '').toString().trim();
              return _buildAlertItem(
                context: context,
                title: 'Pending $roleLabel Registration',
                subtitle: '${reg['name'] ?? 'New User'}${pid.isNotEmpty ? ' [$pid]' : ''}${company.isNotEmpty ? ' ($company)' : ''}',
                icon: roleLabel == 'BANKER'
                    ? Icons.business
                    : (roleLabel == 'CUSTOMER' ? Icons.person_outline : Icons.person_add),
                onTap: () => widget.onNavigateToTab(1),
              );
            }),
          ],
          const Divider(color: Color(0xFFE2E8F0), height: 20),
          Material(
            color: Colors.transparent,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: AppTheme.royalGold.withOpacity(0.1),
                child: const Icon(Icons.verified_user, color: AppTheme.royalGold, size: 18),
              ),
              title: const Text('Verify KYC & Bank Submissions', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: const Text('Review proofs or send back for correction', style: TextStyle(fontSize: 11.5)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 13, color: AppTheme.textSecondary),
              onTap: () => widget.onNavigateToTab(2),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: AppTheme.emeraldGreen.withOpacity(0.1),
                child: const Icon(Icons.account_balance, color: AppTheme.emeraldGreen, size: 18),
              ),
              title: const Text('Manage Active Loan Pipelines', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: const Text('Track active & disbursed files', style: TextStyle(fontSize: 11.5)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 13, color: AppTheme.textSecondary),
              onTap: () => widget.onNavigateToTab(3),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertItem({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Card(
      color: AppTheme.obsidianMedium,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Colors.amber.withOpacity(0.3)),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          dense: true,
          leading: Icon(icon, color: Colors.amber.shade700, size: 20),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
          trailing: const Icon(Icons.chevron_right, size: 16, color: AppTheme.textSecondary),
          onTap: onTap,
        ),
      ),
    );
  }
}
