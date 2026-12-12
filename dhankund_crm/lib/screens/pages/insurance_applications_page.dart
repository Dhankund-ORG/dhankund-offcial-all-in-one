import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/partner_id_badge.dart';

/// Admin view for insurance applications submitted from the DSA app.
///
/// The applications were already stored in D1, but the CRM had no screen for
/// them, so nobody could call the customer or move the case forward.
class InsuranceApplicationsPage extends StatefulWidget {
  const InsuranceApplicationsPage({super.key});

  @override
  State<InsuranceApplicationsPage> createState() => _InsuranceApplicationsPageState();
}

class _InsuranceApplicationsPageState extends State<InsuranceApplicationsPage> {
  final ApiService _api = ApiService();
  List<Map<String, dynamic>> _applications = [];
  bool _isLoading = true;
  String? _loadError;
  String _statusFilter = 'All';
  String _search = '';

  static const List<String> _statuses = ['Pending', 'Contacted', 'Quoted', 'Converted', 'Rejected'];

  @override
  void initState() {
    super.initState();
    _loadApplications();
  }

  Future<void> _loadApplications() async {
    setState(() => _isLoading = true);
    try {
      final list = await _api.fetchInsuranceApplications();
      if (!mounted) return;
      setState(() {
        _applications = list;
        _loadError = null;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _visibleApplications {
    final query = _search.trim().toLowerCase();
    return _applications.where((app) {
      final status = (app['status'] ?? 'Pending').toString();
      if (_statusFilter != 'All' && status.toLowerCase() != _statusFilter.toLowerCase()) return false;
      if (query.isEmpty) return true;
      final haystack = [
        app['name'],
        app['partner_id'],
        app['custom_id'],
        app['mobile_number'],
        app['email'],
        app['insurance_type'],
      ].map((value) => (value ?? '').toString().toLowerCase()).join(' ');
      return haystack.contains(query);
    }).toList();
  }

  int _countFor(String status) {
    if (status == 'All') return _applications.length;
    return _applications.where((app) => (app['status'] ?? 'Pending').toString().toLowerCase() == status.toLowerCase()).length;
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'converted':
        return AppTheme.emeraldGreen;
      case 'quoted':
        return AppTheme.royalGold;
      case 'contacted':
        return Colors.blue;
      case 'rejected':
        return AppTheme.rubyRed;
      default:
        return Colors.orange;
    }
  }

  Future<void> _updateStatus(Map<String, dynamic> application, String status) async {
    final id = (application['id'] ?? '').toString();
    if (id.isEmpty) return;
    final previous = (application['status'] ?? 'Pending').toString();
    if (previous.toLowerCase() == status.toLowerCase()) return;
    setState(() => application['status'] = status);
    try {
      await _api.updateInsuranceStatus(id, status);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Insurance application marked $status.'), backgroundColor: AppTheme.emeraldGreen),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => application['status'] = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update status: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  String _formatDate(Object? raw) {
    final value = (raw ?? '').toString();
    if (value.length < 10) return value.isEmpty ? '—' : value;
    return value.substring(0, 10);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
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
                  Text('Insurance Leads', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text('Applications submitted from the DSA app, with their current follow-up status.', style: TextStyle(color: AppTheme.textSecondary)),
                ],
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _loadApplications,
                icon: const Icon(Icons.refresh, color: AppTheme.royalGold),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['All', ..._statuses].map((status) {
              final selected = _statusFilter == status;
              return ChoiceChip(
                label: Text('$status (${_countFor(status)})'),
                selected: selected,
                onSelected: (_) => setState(() => _statusFilter = status),
                selectedColor: AppTheme.royalGold.withOpacity(0.12),
                labelStyle: TextStyle(
                  color: selected ? AppTheme.royalGold : AppTheme.textSecondary,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
                side: BorderSide(color: selected ? AppTheme.royalGold.withOpacity(0.4) : const Color(0xFFE2E8F0)),
                backgroundColor: Colors.white,
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (value) => setState(() => _search = value),
            decoration: const InputDecoration(
              hintText: 'Search by name, mobile, email or insurance type',
              prefixIcon: Icon(Icons.search, color: AppTheme.royalGold),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: AppTheme.royalGold));
    if (_loadError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: AppTheme.rubyRed),
            const SizedBox(height: 12),
            Text(_loadError!, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.textSecondary)),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadApplications, child: const Text('Retry')),
          ],
        ),
      );
    }
    final visible = _visibleApplications;
    if (visible.isEmpty) {
      return Center(
        child: Text(
          _applications.isEmpty ? 'No insurance applications yet.' : 'No applications match this filter.',
          style: const TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadApplications,
      color: AppTheme.royalGold,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: visible.length,
        itemBuilder: (context, index) => _buildCard(visible[index]),
      ),
    );
  }

  Widget _buildCard(Map<String, dynamic> app) {
    final status = (app['status'] ?? 'Pending').toString();
    final color = _statusColor(status);
    final name = (app['name'] ?? 'Applicant').toString();
    final type = (app['insurance_type'] ?? 'Insurance').toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
                        PartnerIdBadge(partnerId: extractPartnerId(app)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(type, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
                child: Text(status, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 20,
            runSpacing: 6,
            children: [
              _info('Mobile', app['mobile_number']),
              _info('Email', app['email']),
              _info('Yearly income', app['yearly_income']),
              _info('Dependents', app['dependents']),
              _info('Occupation', app['occupation']),
              _info('Received', _formatDate(app['created_at'])),
            ],
          ),
          if ((app['address'] ?? '').toString().trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Address: ${app['address']}', style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('Status:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textSecondary)),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _statuses.firstWhere((value) => value.toLowerCase() == status.toLowerCase(), orElse: () => 'Pending'),
                underline: const SizedBox.shrink(),
                items: _statuses.map((value) => DropdownMenuItem(value: value, child: Text(value, style: const TextStyle(fontSize: 13)))).toList(),
                onChanged: (value) {
                  if (value != null) _updateStatus(app, value);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _info(String label, Object? value) {
    final text = (value ?? '').toString().trim();
    return Text(
      '$label: ${text.isEmpty ? '—' : text}',
      style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
    );
  }
}
