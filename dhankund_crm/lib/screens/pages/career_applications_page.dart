import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../cloudflare_r2_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/document_actions.dart';
import '../../widgets/secure_delete_dialog.dart';

class CareerApplicationsPage extends StatefulWidget {
  const CareerApplicationsPage({super.key});

  @override
  State<CareerApplicationsPage> createState() => _CareerApplicationsPageState();
}

class _CareerApplicationsPageState extends State<CareerApplicationsPage> {
  final ApiService _api = ApiService();
  final CloudflareR2Service _r2 = CloudflareR2Service();

  bool _loading = true;
  String _statusFilter = 'All';
  String _search = '';
  List<Map<String, dynamic>> _apps = [];

  static const List<String> _statuses = [
    'New',
    'Shortlisted',
    'Interview Scheduled',
    'Hired',
    'Rejected',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!ApiClient.isAdmin) {
      setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    try {
      final list = await _api.fetchCareerApplications(status: _statusFilter);
      if (!mounted) return;
      setState(() {
        _apps = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load career applications: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  Future<void> _updateStatus(Map<String, dynamic> app, String status) async {
    try {
      await _api.updateCareerApplicationStatus(app['id'].toString(), status);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Status updated to $status'), backgroundColor: AppTheme.emeraldGreen),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Status update failed: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  Future<void> _openResume(String rawUrl) async {
    final signed = await _r2.getBankerDocumentUrl(rawUrl);
    if (!mounted) return;
    if (signed == null || signed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open resume link.'), backgroundColor: AppTheme.rubyRed),
      );
      return;
    }
    await openDocumentLink(context, signed);
  }

  Future<void> _deleteApplication(Map<String, dynamic> app) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => SecureDeleteDialog(
        title: 'Delete Career Application',
        content: 'Permanently delete job application from ${app['name']}?',
        onDeleteConfirmed: () async {
          await _api.deleteCareerApplication(app['id'].toString());
        },
      ),
    );
    if (ok == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!ApiClient.isAdmin) {
      return const Center(
        child: Text(
          'Career Applications are restricted to Administrators only.',
          style: TextStyle(color: AppTheme.textSecondary, fontSize: 15),
        ),
      );
    }

    final q = _search.trim().toLowerCase();
    final filtered = _apps.where((a) {
      if (q.isEmpty) return true;
      final hay = [a['name'], a['position'], a['city'], a['mobile'], a['email']]
          .map((v) => (v ?? '').toString().toLowerCase())
          .join(' ');
      return hay.contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('Career Applications (${filtered.length})'),
        actions: [
          DropdownButton<String>(
            value: _statusFilter,
            dropdownColor: AppTheme.obsidianMedium,
            underline: const SizedBox(),
            items: ['All', ..._statuses]
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) {
              if (v != null) {
                setState(() => _statusFilter = v);
                _load();
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: AppTheme.royalGold),
            onPressed: _load,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search candidate by name, role, city, mobile...',
                prefixIcon: Icon(Icons.search, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
                : filtered.isEmpty
                    ? const Center(
                        child: Text('No career applications found.', style: TextStyle(color: AppTheme.textSecondary)),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: filtered.length,
                        itemBuilder: (ctx, i) {
                          final app = filtered[i];
                          final resumeUrl = (app['resume_url'] ?? '').toString();
                          final curStatus = (app['status'] ?? 'New').toString();
                          return Card(
                            color: AppTheme.obsidianMedium,
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${app['name']}  •  ${app['position']}',
                                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                                        ),
                                      ),
                                      DropdownButton<String>(
                                        value: _statuses.contains(curStatus) ? curStatus : 'New',
                                        dropdownColor: AppTheme.obsidianMedium,
                                        underline: const SizedBox(),
                                        items: _statuses
                                            .map((s) => DropdownMenuItem(value: s, child: Text(s, style: const TextStyle(fontSize: 13))))
                                            .toList(),
                                        onChanged: (v) {
                                          if (v != null && v != curStatus) _updateStatus(app, v);
                                        },
                                      ),
                                      if (ApiClient.isPrimaryAdmin)
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline, color: AppTheme.rubyRed, size: 19),
                                          onPressed: () => _deleteApplication(app),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Mobile: ${app['mobile']}  |  Email: ${app['email']}${(app['city'] ?? '').toString().isNotEmpty ? '  |  City: ${app['city']}' : ''}',
                                    style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                                  ),
                                  if ((app['experience'] ?? '').toString().isNotEmpty || (app['expected_ctc'] ?? '').toString().isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        'Exp: ${app['experience'] ?? '-'}  |  Current CTC: ${app['current_ctc'] ?? '-'}  |  Expected CTC: ${app['expected_ctc'] ?? '-'}  |  Notice: ${app['notice_period'] ?? '-'}',
                                        style: const TextStyle(fontSize: 12, color: AppTheme.royalGold),
                                      ),
                                    ),
                                  if ((app['cover_note'] ?? '').toString().isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        app['cover_note'].toString(),
                                        style: const TextStyle(fontSize: 13, color: AppTheme.textPrimary),
                                      ),
                                    ),
                                  if (resumeUrl.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: OutlinedButton.icon(
                                        onPressed: () => _openResume(resumeUrl),
                                        icon: const Icon(Icons.description_outlined, size: 17),
                                        label: Text('View / Download Resume (${app['resume_filename'] ?? 'Resume'})'),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
