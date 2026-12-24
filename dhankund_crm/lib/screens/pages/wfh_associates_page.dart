import 'package:flutter/material.dart';

import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../theme/app_theme.dart';
import '../../utils/indian_currency.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/glass_card.dart';

/// CRM Admin view of all Work From Home (WFH) Job Executives & WFH Partners
/// registered from https://www.dhankund.com/work-from-home.
class WfhAssociatesPage extends StatefulWidget {
  const WfhAssociatesPage({super.key});

  @override
  State<WfhAssociatesPage> createState() => _WfhAssociatesPageState();
}

class _WfhAssociatesPageState extends State<WfhAssociatesPage> {
  final ApiService _api = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  bool _loading = true;
  String? _error;
  String _modeFilter = 'all'; // 'all' | 'job' | 'partner'
  String _searchQuery = '';

  int _totalAssociates = 0;
  int _jobCount = 0;
  int _partnerCount = 0;
  int _presentTodayCount = 0;
  String _monthLabel = '';
  List<Map<String, dynamic>> _associates = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.fetchWfhAssociates();
      if (!mounted) return;
      final list = (data['associates'] is List)
          ? (data['associates'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _totalAssociates = (data['total_associates'] as num?)?.toInt() ?? list.length;
        _jobCount = (data['job_count'] as num?)?.toInt() ?? 0;
        _partnerCount = (data['partner_count'] as num?)?.toInt() ?? 0;
        _presentTodayCount = (data['present_today_count'] as num?)?.toInt() ?? 0;
        _monthLabel = (data['month'] ?? '').toString();
        _associates = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _searchQuery.trim().toLowerCase();
    return _associates.where((a) {
      if (_modeFilter != 'all' &&
          (a['work_mode'] ?? 'job').toString().toLowerCase() != _modeFilter) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay = [
          a['name'],
          a['email'],
          a['mobile'],
          a['wfh_code'],
          a['city'],
          a['state'],
        ].map((v) => (v ?? '').toString().toLowerCase()).join(' ');
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveUtils.isMobile(context);
    final rows = _filtered;

    return Padding(
      padding: EdgeInsets.all(isMobile ? 12 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                    'Work From Home Job & Partner Associates',
                    style: TextStyle(
                      fontSize: isMobile ? 18 : 22,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Monitor WFH Job Executives & Partners registered via www.dhankund.com/work-from-home${_monthLabel.isNotEmpty ? ' • Month: $_monthLabel' : ''}.',
                    style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh, size: 17),
                label: const Text('Refresh'),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Summary Stats
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _statCard('Total WFH Members', '$_totalAssociates', Icons.groups_outlined, AppTheme.royalGold),
              _statCard('WFH Job Executives', '$_jobCount', Icons.badge_outlined, AppTheme.emeraldGreen),
              _statCard('WFH Partners', '$_partnerCount', Icons.handshake_outlined, Colors.indigo),
              _statCard('Present Today', '$_presentTodayCount', Icons.check_circle_outline, Colors.teal),
            ],
          ),
          const SizedBox(height: 14),

          // Search & Filter bar
          GlassCard(
            padding: 14,
            color: Colors.white,
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: ResponsiveUtils.fieldWidth(context, 300),
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Search name, WFH code, mobile, city...',
                      prefixIcon: Icon(Icons.search, size: 18),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                ),
                ChoiceChip(
                  label: Text('All ($_totalAssociates)'),
                  selected: _modeFilter == 'all',
                  onSelected: (_) => setState(() => _modeFilter = 'all'),
                ),
                ChoiceChip(
                  label: Text('WFH Job ($_jobCount)'),
                  selected: _modeFilter == 'job',
                  onSelected: (_) => setState(() => _modeFilter = 'job'),
                ),
                ChoiceChip(
                  label: Text('WFH Partner ($_partnerCount)'),
                  selected: _modeFilter == 'partner',
                  onSelected: (_) => setState(() => _modeFilter = 'partner'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!, style: const TextStyle(color: AppTheme.rubyRed)))
                    : rows.isEmpty
                        ? const Center(
                            child: Text(
                              'No Work From Home associates registered yet.',
                              style: TextStyle(color: AppTheme.textSecondary),
                            ),
                          )
                        : ListView.builder(
                            itemCount: rows.length,
                            itemBuilder: (_, idx) => _buildAssociateCard(rows[idx]),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _statCard(String label, String val, IconData icon, Color color) {
    return Container(
      width: 205,
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.glassDecoration(borderRadius: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(val, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
                Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary), overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssociateCard(Map<String, dynamic> a) {
    final isJob = (a['work_mode'] ?? 'job').toString().toLowerCase() == 'job';
    final presentToday = a['present_today'] == true;
    final name = (a['name'] ?? 'Associate').toString();
    final wfhCode = (a['wfh_code'] ?? '').toString();
    final cityState = [a['city'], a['state']]
        .map((v) => (v ?? '').toString().trim())
        .where((s) => s.isNotEmpty)
        .join(', ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        padding: 16,
        color: Colors.white,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                CircleAvatar(
                  backgroundColor: (isJob ? AppTheme.emeraldGreen : AppTheme.royalGold).withOpacity(0.14),
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : 'W',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isJob ? AppTheme.emeraldGreen : AppTheme.royalGold,
                    ),
                  ),
                ),
                Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
                if (wfhCode.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: PolicyPalette.primaryBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: PolicyPalette.primaryBorder),
                    ),
                    child: Text(wfhCode, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: PolicyPalette.primaryFg)),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: isJob ? PolicyPalette.positiveBg : PolicyPalette.neutralBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: isJob ? PolicyPalette.positiveBorder : PolicyPalette.neutralBorder),
                  ),
                  child: Text(
                    isJob ? 'WFH Job Executive' : 'WFH Partner',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isJob ? PolicyPalette.positiveFg : PolicyPalette.neutralFg,
                    ),
                  ),
                ),
                if (presentToday)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.emeraldGreen.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      '✓ Present Today',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.emeraldGreen),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                Text('Mobile: ${a['mobile'] ?? '-'}', style: const TextStyle(fontSize: 12.5, color: AppTheme.textPrimary)),
                Text('Email: ${a['email'] ?? '-'}', style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary)),
                if (cityState.isNotEmpty)
                  Text('Location: $cityState', style: const TextStyle(fontSize: 12.5, color: AppTheme.textPrimary)),
                Text(
                  'Attendance (Month): ${a['month_attendance_days'] ?? 0} days',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.emeraldGreen),
                ),
                Text(
                  'Daily Leads: ${a['daily_leads_count'] ?? 0}',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: PolicyPalette.primaryFg),
                ),
                Text(
                  'Referrals: ${a['referrals_count'] ?? 0} (${a['disbursed_count'] ?? 0} disbursed)',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.royalGold),
                ),
                Text(
                  'Est. Commission: ${formatIndianAmount(a['estimated_commission'] ?? 0)}',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.emeraldGreen),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
