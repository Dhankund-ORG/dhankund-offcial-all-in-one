import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../theme/app_theme.dart';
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
  List<Map<String, dynamic>> _recentDsa = [];
  List<Map<String, dynamic>> _recentBankers = [];
  List<double> _signupSeries = [];
  List<String> _signupLabels = [];

  @override
  void initState() {
    super.initState();
    _loadOverviewData();
  }

  Future<void> _loadOverviewData() async {
    setState(() => _isLoading = true);
    try {
      final metrics = await _apiService.fetchOverviewMetrics();
      final dsaList = await _apiService.fetchRegistrations('DSA');
      final bankerList = await _apiService.fetchRegistrations('Banker');

      final registrations = [...dsaList, ...bankerList];
      final now = DateTime.now();
      final series = <double>[];
      final labels = <String>[];
      const monthNames = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
      ];
      for (int i = 5; i >= 0; i--) {
        final month = DateTime(now.year, now.month - i, 1);
        var count = 0;
        for (final reg in registrations) {
          final raw = (reg['created_at'] ?? reg['timestamp'])?.toString();
          final date = raw == null ? null : DateTime.tryParse(raw);
          if (date != null &&
              date.year == month.year &&
              date.month == month.month) {
            count++;
          }
        }
        series.add(count.toDouble());
        labels.add(monthNames[month.month - 1]);
      }

      setState(() {
        _metrics = metrics;
        _recentDsa = dsaList.where((e) => e['status'] == 'pending').take(3).toList();
        _recentBankers = bankerList.where((e) => e['status'] == 'pending').take(3).toList();
        _signupSeries = series;
        _signupLabels = labels;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint("Error loading overview details: $e");
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.royalGold),
      );
    }

    // The Worker returns plain JS numbers, so jsonDecode gives `int` for whole
    // rupees. Casting through `num` avoids a runtime type error in build().
    final double disbursedVal = (_metrics['disbursedCommission'] as num?)?.toDouble() ?? 0;
    final double pendingVal = (_metrics['pendingCommission'] as num?)?.toDouble() ?? 0;

    return RefreshIndicator(
      onRefresh: _loadOverviewData,
      color: AppTheme.royalGold,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Overview Dashboard',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Real-time stats and partner registrations tracker.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _loadOverviewData,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Refresh Data'),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Stat Cards Grid
            LayoutBuilder(
              builder: (context, constraints) {
                int crossAxisCount = constraints.maxWidth > 1200 ? 4 : (constraints.maxWidth > 700 ? 2 : 1);
                return GridView.count(
                  crossAxisCount: crossAxisCount,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 1.5,
                  children: [
                    StatCard(
                      title: 'TOTAL REGISTERED USERS',
                      value: '${_metrics['totalUsers']}',
                      subtitle: 'Active B2B Directory users',
                      icon: Icons.people,
                      iconColor: AppTheme.royalGold,
                    ),
                    StatCard(
                      title: 'PENDING REGISTRATIONS',
                      value: '${_metrics['pendingApprovals']}',
                      subtitle: 'Requires immediate review',
                      icon: Icons.pending_actions,
                      iconColor: Colors.amber,
                      trendText: 'New',
                      isTrendingUp: true,
                    ),
                    StatCard(
                      title: 'LOAN APPLICATIONS',
                      value: '${_metrics['totalLoans']}',
                      subtitle: 'Personal, Business & Home loans',
                      icon: Icons.monetization_on,
                      iconColor: AppTheme.emeraldGreen,
                    ),
                    StatCard(
                      title: 'TOTAL DISBURSED PAYOUT',
                      value: '₹${disbursedVal.toStringAsFixed(0)}',
                      subtitle: '₹${pendingVal.toStringAsFixed(0)} Processing',
                      icon: Icons.account_balance_wallet,
                      iconColor: Colors.lightBlueAccent,
                      trendText: 'Wallet',
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),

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
                      const SizedBox(width: 24),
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
                      const SizedBox(height: 24),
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

  Widget _buildChartContainer() {
    return GlassCard(
      padding: 24.0,
      child: SizedBox(
        height: 350,
        child: _signupSeries.isEmpty
            ? const Center(
                child: Text(
                  'No signup data yet.',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              )
            : CustomChart(
                title: 'New Registrations (last 6 months)',
                data: _signupSeries,
                labels: _signupLabels,
              ),
      ),
    );
  }

  Widget _buildQuickActionsPanel() {
    return GlassCard(
      padding: 20.0,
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
          const SizedBox(height: 16),
          if (_recentDsa.isEmpty && _recentBankers.isEmpty) ...[
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 32.0),
                child: Text(
                  'All caught up! No pending registrations.',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            ),
          ] else ...[
            ..._recentDsa.map((dsa) {
              final pid = extractPartnerId(dsa);
              return _buildAlertItem(
                context: context,
                title: 'New DSA Register Request',
                subtitle: '${dsa['name']}${pid.isNotEmpty ? ' [$pid]' : ''} (${dsa['company'] ?? 'Individual'})',
                icon: Icons.person_add,
                onTap: () => widget.onNavigateToTab(1), // Navigates to registrations
              );
            }),
            ..._recentBankers.map((banker) {
              final pid = extractPartnerId(banker);
              return _buildAlertItem(
                context: context,
                title: 'New Banker Register Request',
                subtitle: '${banker['name']}${pid.isNotEmpty ? ' [$pid]' : ''} (${banker['company']})',
                icon: Icons.business,
                onTap: () => widget.onNavigateToTab(1), // Navigates to registrations
              );
            }),
          ],
          const Divider(color: Colors.white10, height: 24),
          Material(
            color: Colors.transparent,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: AppTheme.royalGold.withOpacity(0.1),
                child: const Icon(Icons.verified_user, color: AppTheme.royalGold),
              ),
              title: const Text('Verify KYC Submissions'),
              subtitle: const Text('Check identity card uploads'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: AppTheme.textSecondary),
              onTap: () => widget.onNavigateToTab(2), // Navigates to KYC
            ),
          ),
          Material(
            color: Colors.transparent,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: AppTheme.emeraldGreen.withOpacity(0.1),
                child: const Icon(Icons.account_balance, color: AppTheme.emeraldGreen),
              ),
              title: const Text('Manage Loan Lead Pipelines'),
              subtitle: const Text('View and update loan states'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: AppTheme.textSecondary),
              onTap: () => widget.onNavigateToTab(3), // Navigates to Loans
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
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Colors.amber.withOpacity(0.25)),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          leading: Icon(icon, color: Colors.amber),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
          trailing: const Icon(Icons.arrow_forward_ios, size: 12, color: AppTheme.textSecondary),
          onTap: onTap,
        ),
      ),
    );
  }
}
