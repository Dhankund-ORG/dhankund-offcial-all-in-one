import 'package:flutter/material.dart';
import 'package:my_flutter_app/services/api_service.dart';
import 'package:my_flutter_app/presentation/b2b_network/banker_policy_upload_screen.dart';

class NotificationsScreen extends StatefulWidget {
  final Map<String, dynamic> userProfile;
  final VoidCallback? onOpenProfile;

  const NotificationsScreen({
    super.key,
    required this.userProfile,
    this.onOpenProfile,
  });

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final ApiService _api = ApiService();
  bool _loading = true;
  List<Map<String, dynamic>> _notifications = [];
  List<Map<String, dynamic>> _pendingActions = [];
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final bundle = await _api.fetchNotifications();
      if (!mounted) return;
      final notifs = (bundle['notifications'] is List)
          ? (bundle['notifications'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
          : <Map<String, dynamic>>[];
      final pending = (bundle['pendingActions'] is List)
          ? (bundle['pendingActions'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _notifications = notifs;
        _pendingActions = pending;
        _unreadCount = (bundle['unreadCount'] as num?)?.toInt() ?? 0;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markAllRead() async {
    try {
      await _api.markAllNotificationsRead();
      if (!mounted) return;
      setState(() {
        _unreadCount = 0;
        for (final n in _notifications) {
          n['isRead'] = true;
        }
      });
    } catch (_) {}
  }

  void _handleActionRoute(String? route) {
    final r = (route ?? '').trim();
    if (r == '/banker/upload-policy') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BankerPolicyUploadScreen(initialProfile: widget.userProfile),
        ),
      ).then((_) => _load());
      return;
    }
    if (r == '/profile/kyc-bank') {
      Navigator.of(context).pop();
      widget.onOpenProfile?.call();
    }
  }

  IconData _iconForCategory(String category) {
    switch (category) {
      case 'banker_policy_pending':
        return Icons.policy_outlined;
      case 'bank_pending':
        return Icons.account_balance_outlined;
      case 'kyc_pending':
      case 'kyc_bank_pending':
        return Icons.verified_user_outlined;
      default:
        return Icons.notifications_active_outlined;
    }
  }

  Color _colorForCategory(String category) {
    switch (category) {
      case 'banker_policy_pending':
        return const Color(0xFF093A7A);
      case 'bank_pending':
        return Colors.teal.shade700;
      case 'kyc_pending':
      case 'kyc_bank_pending':
        return Colors.orange.shade800;
      default:
        return const Color(0xFF093A7A);
    }
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return '';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day}/${dt.month}/${dt.year} • $h:$m';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text('Notifications & Reminders'),
        actions: [
          if (_unreadCount > 0)
            TextButton(
              onPressed: _markAllRead,
              child: const Text('Mark all read', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: const Color(0xFF093A7A),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : (_pendingActions.isEmpty && _notifications.isEmpty)
                ? ListView(
                    children: [
                      const SizedBox(height: 140),
                      Icon(Icons.notifications_none_rounded, size: 68, color: Colors.grey[350]),
                      const SizedBox(height: 12),
                      const Text(
                        'You are all caught up!',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1A1D1F)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'No pending KYC, Bank linking, or policy notifications.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      if (_pendingActions.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8, left: 4),
                          child: Text(
                            'ACTION REQUIRED',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF64748B),
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        ..._pendingActions.map((act) {
                          final cat = (act['category'] ?? '').toString();
                          final color = _colorForCategory(cat);
                          final route = act['actionRoute']?.toString();
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: color.withOpacity(0.35), width: 1.2),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 18,
                                        backgroundColor: color.withOpacity(0.12),
                                        child: Icon(_iconForCategory(cat), color: color, size: 20),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          (act['title'] ?? 'Reminder').toString(),
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14.5,
                                            color: color,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    (act['body'] ?? '').toString(),
                                    style: const TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.4),
                                  ),
                                  const SizedBox(height: 10),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: color,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      ),
                                      onPressed: () => _handleActionRoute(route),
                                      icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                                      label: Text(
                                        cat == 'banker_policy_pending'
                                            ? 'Upload Policy Now'
                                            : 'Complete Now',
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                        const SizedBox(height: 10),
                      ],
                      if (_notifications.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8, left: 4),
                          child: Text(
                            'RECENT NOTIFICATIONS',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF64748B),
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        ..._notifications.map((n) {
                          final isRead = n['isRead'] == true;
                          final cat = (n['category'] ?? '').toString();
                          final color = _colorForCategory(cat);
                          return Card(
                            color: isRead ? Colors.white : const Color(0xFFEEF2FF),
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              leading: CircleAvatar(
                                backgroundColor: color.withOpacity(0.12),
                                child: Icon(_iconForCategory(cat), color: color, size: 20),
                              ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      (n['title'] ?? 'Notification').toString(),
                                      style: TextStyle(
                                        fontWeight: isRead ? FontWeight.w600 : FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  if (!isRead)
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF093A7A),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Text(
                                    (n['body'] ?? '').toString(),
                                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569), height: 1.35),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _formatDate(n['createdAt']),
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                                  ),
                                ],
                              ),
                              onTap: () async {
                                if (!isRead && n['id'] != null) {
                                  setState(() {
                                    n['isRead'] = true;
                                    if (_unreadCount > 0) _unreadCount--;
                                  });
                                  try {
                                    await _api.markNotificationRead(n['id'].toString());
                                  } catch (_) {}
                                }
                                _handleActionRoute(n['actionRoute']?.toString());
                              },
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
      ),
    );
  }
}
