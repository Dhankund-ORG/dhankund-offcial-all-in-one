import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../api_service.dart';
import '../../utils/responsive_utils.dart';

class BroadcastPage extends StatefulWidget {
  const BroadcastPage({super.key});

  @override
  State<BroadcastPage> createState() => _BroadcastPageState();
}

class _BroadcastPageState extends State<BroadcastPage> {
  final ApiService _apiService = ApiService();
  
  // WhatsApp now has its own section; this page only sends email and push.
  static const bool _sendWhatsapp = false;
  bool _sendEmail = true;
  
  final Map<String, bool> _audiences = {
    'DSAs': false,
    'Bankers': false,
    'Builder Partners': false,
    'Customers': false,
  };

  final TextEditingController _subjectController = TextEditingController();
  final TextEditingController _messageController = TextEditingController();
  
  bool _isSending = false;
  List<Map<String, dynamic>> _broadcastHistory = [];
  bool _isLoadingHistory = true;

  // Automatic Mobile App Reminders state (KYC/Bank + Banker Policy)
  bool _loadingAutoNotify = true;
  bool _savingAutoNotify = false;
  bool _runningAutoNotify = false;
  bool _autoEnabled = true;
  bool _autoKycBankEnabled = true;
  bool _autoBankerPolicyEnabled = true;
  int _autoCooldownHours = 24;
  int _kycBankEligible = 0;
  int _bankerPolicyEligible = 0;
  String? _lastAutoRunAt;

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _loadAutoNotificationStatus();
    // Rebuild UI when text changes for live preview
    _messageController.addListener(() {
      setState(() {});
    });
  }

  Future<void> _loadAutoNotificationStatus() async {
    setState(() => _loadingAutoNotify = true);
    try {
      final res = await _apiService.fetchAutoNotificationStatus();
      if (!mounted) return;
      final s = (res['settings'] is Map) ? (res['settings'] as Map) : const {};
      final c = (res['eligibleCounts'] is Map) ? (res['eligibleCounts'] as Map) : const {};
      setState(() {
        _autoEnabled = s['enabled'] != false;
        _autoKycBankEnabled = s['kycBankEnabled'] != false;
        _autoBankerPolicyEnabled = s['bankerPolicyEnabled'] != false;
        _autoCooldownHours = (s['cooldownHours'] as num?)?.toInt() ?? 24;
        _lastAutoRunAt = s['lastRunAt']?.toString();
        _kycBankEligible = (c['kycBankIncomplete'] as num?)?.toInt() ?? 0;
        _bankerPolicyEligible = (c['bankersWithoutPolicy'] as num?)?.toInt() ?? 0;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingAutoNotify = false);
    }
  }

  Future<void> _saveAutoNotifySettings({
    bool? enabled,
    bool? kycBankEnabled,
    bool? bankerPolicyEnabled,
    int? cooldownHours,
  }) async {
    setState(() => _savingAutoNotify = true);
    try {
      await _apiService.updateAutoNotificationSettings({
        'enabled': enabled ?? _autoEnabled,
        'kycBankEnabled': kycBankEnabled ?? _autoKycBankEnabled,
        'bankerPolicyEnabled': bankerPolicyEnabled ?? _autoBankerPolicyEnabled,
        'cooldownHours': cooldownHours ?? _autoCooldownHours,
      });
      await _loadAutoNotificationStatus();
    } catch (e) {
      if (mounted) _showError('Could not update auto-notification settings: $e');
    } finally {
      if (mounted) setState(() => _savingAutoNotify = false);
    }
  }

  Future<void> _triggerAutoRemindersNow() async {
    setState(() => _runningAutoNotify = true);
    try {
      final res = await _apiService.runAutoNotificationsNow();
      if (!mounted) return;
      final sum = (res['summary'] is Map) ? (res['summary'] as Map) : const {};
      final inApp = sum['inAppCreated'] ?? 0;
      final push = sum['pushSent'] ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Automated reminders sent! In-App: $inApp • FCM Push: $push'),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );
      await _loadAutoNotificationStatus();
    } catch (e) {
      if (mounted) _showError('Auto reminder trigger failed: $e');
    } finally {
      if (mounted) setState(() => _runningAutoNotify = false);
    }
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoadingHistory = true);
    try {
      final history = await _apiService.fetchBroadcastHistory();
      if (!mounted) return;
      setState(() => _broadcastHistory = history);
    } catch (e) {
      debugPrint('Error loading broadcast history: $e');
      if (mounted) _showError('Could not load broadcast history: $e');
    } finally {
      if (mounted) setState(() => _isLoadingHistory = false);
    }
  }

  Future<int> _audienceCount(String audience) async {
    switch (audience) {
      case 'DSAs':
        return (await _apiService.fetchRegistrations('DSA')).length;
      case 'Bankers':
        return (await _apiService.fetchRegistrations('Banker')).length;
      case 'Builder Partners':
        return (await _apiService.fetchRegistrations('Partner')).length;
      case 'Customers':
        final users = await _apiService.fetchKycBankUsers();
        return users
            .where((u) => (u['role'] ?? '').toString().toLowerCase() == 'customer')
            .length;
      default:
        return 0;
    }
  }

  Future<int> _countSelectedAudience(List<String> selected) async {
    var total = 0;
    for (final audience in selected) {
      total += await _audienceCount(audience);
    }
    return total;
  }

  Future<void> _sendBroadcast() async {
    // Validation
    final selectedAudiences = _audiences.entries.where((e) => e.value).map((e) => e.key).toList();
    if (selectedAudiences.isEmpty) {
      _showError('Please select at least one target audience.');
      return;
    }
    if (!_sendWhatsapp && !_sendEmail) {
      _showError('Please select at least one communication channel.');
      return;
    }
    if (_sendEmail && _subjectController.text.trim().isEmpty) {
      _showError('Email subject is required.');
      return;
    }
    if (_messageController.text.trim().isEmpty) {
      _showError('Message body cannot be empty.');
      return;
    }

    setState(() => _isSending = true);

    try {
      final recipientCount = await _countSelectedAudience(selectedAudiences);
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Send Email Broadcast?', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold)),
          content: Text(
            recipientCount > 0
                ? 'This will email up to $recipientCount matching users. It cannot be undone.'
                : 'No users matched the selected audiences. The server will confirm before sending anything.',
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Send', style: TextStyle(color: AppTheme.royalGold, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        if (mounted) setState(() => _isSending = false);
        return;
      }

      final result = await _apiService.createBroadcast(
        audiences: selectedAudiences,
        sendWhatsapp: _sendWhatsapp,
        sendEmail: _sendEmail,
        subject: _subjectController.text.trim(),
        message: _messageController.text.trim(),
      );

      final sent = (result['email_sent'] as num?)?.toInt() ?? 0;
      final failed = (result['email_failed'] as num?)?.toInt() ?? 0;
      final skipped = (result['email_skipped'] as num?)?.toInt() ?? 0;

      _subjectController.clear();
      _messageController.clear();
      if (mounted) {
        setState(() {
          _audiences.updateAll((key, value) => false);
        });
      }

      final parts = <String>['Email sent to $sent recipient${sent == 1 ? '' : 's'}'];
      if (failed > 0) parts.add('$failed failed');
      if (skipped > 0) parts.add('$skipped beyond the per-send limit, send again for the rest');
      final messageText = parts.join(' • ');

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(messageText),
          backgroundColor: failed > 0 ? Colors.orange.shade800 : AppTheme.emeraldGreen,
        ),
      );

      _loadHistory();
    } catch (e) {
      if (mounted) _showError('Failed to send broadcast: $e');
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppTheme.rubyRed),
    );
  }

  Widget _buildAutoNotificationPanel() {
    return Container(
      padding: const EdgeInsets.all(20.0),
      margin: const EdgeInsets.only(bottom: 20),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_active_outlined, color: AppTheme.royalGold, size: 24),
                  SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Automatic Mobile App Reminders (FCM + In-App)',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      Text(
                        'Automatically notifies users with incomplete KYC/Bank linking & bankers who have not uploaded bank policy.',
                        style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: (_runningAutoNotify || _loadingAutoNotify) ? null : _triggerAutoRemindersNow,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.emeraldGreen,
                  foregroundColor: Colors.white,
                ),
                icon: _runningAutoNotify
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.send_rounded, size: 17),
                label: Text(_runningAutoNotify ? 'Sending...' : 'Run Reminders Now'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_loadingAutoNotify)
            const LinearProgressIndicator()
          else ...[
            Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                Chip(
                  avatar: const Icon(Icons.verified_user_outlined, size: 16, color: Colors.orange),
                  label: Text(
                    'Pending KYC / Bank Users: $_kycBankEligible',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
                Chip(
                  avatar: const Icon(Icons.policy_outlined, size: 16, color: AppTheme.royalGold),
                  label: Text(
                    'Bankers Without Policy: $_bankerPolicyEligible',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
                if (_lastAutoRunAt != null && _lastAutoRunAt!.isNotEmpty)
                  Chip(
                    avatar: const Icon(Icons.schedule, size: 16, color: AppTheme.emeraldGreen),
                    label: Text(
                      'Last Run: ${_lastAutoRunAt!.replaceFirst('T', ' ').split('.').first}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 18,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: _autoEnabled,
                      activeColor: AppTheme.royalGold,
                      onChanged: _savingAutoNotify ? null : (v) => _saveAutoNotifySettings(enabled: v),
                    ),
                    const Text('Auto Cron Active', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: _autoKycBankEnabled,
                      activeColor: AppTheme.royalGold,
                      onChanged: _savingAutoNotify ? null : (v) => _saveAutoNotifySettings(kycBankEnabled: v),
                    ),
                    const Text('KYC & Bank Reminders', style: TextStyle(fontSize: 13)),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: _autoBankerPolicyEnabled,
                      activeColor: AppTheme.royalGold,
                      onChanged: _savingAutoNotify ? null : (v) => _saveAutoNotifySettings(bankerPolicyEnabled: v),
                    ),
                    const Text('Banker Policy Reminders', style: TextStyle(fontSize: 13)),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Repeat Every: ', style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary)),
                    DropdownButton<int>(
                      value: const [12, 24, 48, 72].contains(_autoCooldownHours) ? _autoCooldownHours : 24,
                      items: const [
                        DropdownMenuItem(value: 12, child: Text('12 Hours')),
                        DropdownMenuItem(value: 24, child: Text('24 Hours (Daily)')),
                        DropdownMenuItem(value: 48, child: Text('48 Hours')),
                        DropdownMenuItem(value: 72, child: Text('72 Hours')),
                      ],
                      onChanged: _savingAutoNotify
                          ? null
                          : (v) {
                              if (v != null) _saveAutoNotifySettings(cooldownHours: v);
                            },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveUtils.isMobile(context);
    final composeCard = Container(
      padding: EdgeInsets.all(isMobile ? 14.0 : 24.0),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.campaign, color: AppTheme.royalGold, size: 28),
              SizedBox(width: 12),
              Expanded(
                child: Text('Compose Broadcast', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
              ),
            ],
          ),
                    const SizedBox(height: 8),
                    const Text(
                      'Email the selected partner and customer groups. WhatsApp campaigns are sent from the WhatsApp section.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 14),
                    ),
                    const SizedBox(height: 32),
            
                    // Target Audience
                    const Text('1. TARGET AUDIENCE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.royalGold, letterSpacing: 1.0)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: _audiences.keys.map((key) {
                        final isSelected = _audiences[key]!;
                        return InkWell(
                          onTap: () => setState(() => _audiences[key] = !isSelected),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: isSelected ? AppTheme.royalGold.withOpacity(0.15) : AppTheme.obsidianLight,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: isSelected ? AppTheme.royalGold : Colors.white10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(isSelected ? Icons.check_circle : Icons.circle_outlined, 
                                     color: isSelected ? AppTheme.royalGold : AppTheme.textSecondary, size: 18),
                                const SizedBox(width: 8),
                                Text(key, style: TextStyle(
                                  color: isSelected ? AppTheme.textPrimary : AppTheme.textSecondary,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                )),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 32),
            
                    // Channels
                    const Text('2. DELIVERY CHANNELS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.royalGold, letterSpacing: 1.0)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: [
                        _buildChannelToggle('Email Blast', Icons.email, _sendEmail, (val) => setState(() => _sendEmail = val)),
                      ],
                    ),
                    const SizedBox(height: 32),
            
                    // Message Content
                    const Text('3. MESSAGE CONTENT', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.royalGold, letterSpacing: 1.0)),
                    const SizedBox(height: 12),
                    if (_sendEmail) ...[
                      TextFormField(
                        controller: _subjectController,
                        decoration: InputDecoration(
                          labelText: 'Email Subject',
                          hintText: 'e.g. Important Update: New Payout Slabs',
                          prefixIcon: const Icon(Icons.title, color: AppTheme.textSecondary),
                          filled: true,
                          fillColor: AppTheme.obsidianLight,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      controller: _messageController,
                      maxLines: 8,
                      decoration: InputDecoration(
                        labelText: 'Message Body',
                        alignLabelWithHint: true,
                        hintText: 'Type your message here. Variables like {{name}} will be dynamically replaced.',
                        filled: true,
                        fillColor: AppTheme.obsidianLight,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 24),
                    
                    // Action Button
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: _isSending ? null : _sendBroadcast,
                        icon: _isSending ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: AppTheme.obsidianDark, strokeWidth: 2)) : const Icon(Icons.send_rounded),
                        label: Text(
                          _isSending ? 'DISPATCHING...' : 'SEND BULK BROADCAST',
                          style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.0, fontSize: 16),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.royalGold,
                          foregroundColor: AppTheme.obsidianDark,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
        ],
      ),
    );

    final previewCard = Container(
      padding: EdgeInsets.all(isMobile ? 14.0 : 24.0),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.preview_outlined, color: AppTheme.textSecondary, size: 20),
              SizedBox(width: 8),
              Text('EMAIL PREVIEW', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textSecondary, letterSpacing: 1.0)),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFFE2E8F0)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _subjectController.text.isEmpty ? 'Your subject will appear here' : _subjectController.text,
                  style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.bold),
                ),
                const Divider(height: 20),
                Text(
                  _messageController.text.isEmpty ? 'Your message will appear here...' : _messageController.text,
                  style: const TextStyle(color: Colors.black87, fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final historyListContent = Container(
      padding: EdgeInsets.all(isMobile ? 14.0 : 24.0),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('RECENT BROADCASTS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.royalGold, letterSpacing: 1.0)),
              Icon(Icons.history, color: AppTheme.royalGold, size: 18),
            ],
          ),
                        const SizedBox(height: 16),
                        Expanded(
                          child: _isLoadingHistory
                              ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
                              : _broadcastHistory.isEmpty
                                  ? const Center(child: Text('No broadcast history found.', style: TextStyle(color: AppTheme.textSecondary)))
                                  : ListView.separated(
                                      itemCount: _broadcastHistory.length,
                                      separatorBuilder: (_, __) => const Divider(color: Colors.white10),
                                      itemBuilder: (context, index) {
                                        final item = _broadcastHistory[index];
                                        final tsString = (item['timestamp'] == null) ? '' : item['timestamp'].toString();
                                        final parsed = DateTime.tryParse(tsString);
                                        final dateStr = parsed != null
                                          ? parsed.day.toString() + '/' + parsed.month.toString() + '/' + parsed.year.toString()
                                          : 'Just now';
                                        
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      item['subject']?.isNotEmpty == true ? item['subject'] : 'No Subject',
                                                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  Text(dateStr, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Row(
                                                children: [
                                                  if (item['send_whatsapp'] == true)
                                                    const Padding(
                                                      padding: EdgeInsets.only(right: 8.0),
                                                      child: Icon(Icons.chat, size: 14, color: AppTheme.emeraldGreen),
                                                    ),
                                                  if (item['send_email'] == true)
                                                    const Padding(
                                                      padding: EdgeInsets.only(right: 8.0),
                                                      child: Icon(Icons.email, size: 14, color: Colors.blue),
                                                    ),
                                                  Text(
                                                    _historyRecipientLabel(item),
                                                    style: const TextStyle(fontSize: 12, color: AppTheme.royalGold),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                        ),
        ],
      ),
    );

    if (isMobile) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildAutoNotificationPanel(),
            composeCard,
            const SizedBox(height: 16),
            previewCard,
            const SizedBox(height: 16),
            SizedBox(height: 360, child: historyListContent),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        children: [
          _buildAutoNotificationPanel(),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: SingleChildScrollView(child: composeCard),
                ),
                const SizedBox(width: 24),
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      previewCard,
                      const SizedBox(height: 20),
                      Expanded(child: historyListContent),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _historyRecipientLabel(Map<String, dynamic> item) {
    final sent = (item['email_sent'] as num?)?.toInt() ?? 0;
    final failed = (item['email_failed'] as num?)?.toInt() ?? 0;
    final skipped = (item['email_skipped'] as num?)?.toInt() ?? 0;
    final targeted = (item['recipient_count'] as num?)?.toInt() ?? 0;
    // Legacy rows predate the delivery counters and only have a target count.
    if (sent == 0 && failed == 0 && skipped == 0) return '$targeted Recipients';
    final parts = <String>['$sent delivered'];
    if (failed > 0) parts.add('$failed failed');
    if (skipped > 0) parts.add('$skipped skipped');
    return parts.join(' • ');
  }

  Widget _buildChannelToggle(String label, IconData icon, bool isActive, ValueChanged<bool> onChanged) {
    return InkWell(
      onTap: () => onChanged(!isActive),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isActive ? AppTheme.royalGold.withOpacity(0.15) : AppTheme.obsidianLight,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isActive ? AppTheme.royalGold : Colors.white10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: isActive ? AppTheme.royalGold : AppTheme.textSecondary, size: 20),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(
              color: isActive ? AppTheme.textPrimary : AppTheme.textSecondary,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
            )),
            const SizedBox(width: 12),
            Switch(
              value: isActive,
              onChanged: onChanged,
              activeColor: AppTheme.royalGold,
              activeTrackColor: AppTheme.royalGold.withOpacity(0.3),
            ),
          ],
        ),
      ),
    );
  }
}
