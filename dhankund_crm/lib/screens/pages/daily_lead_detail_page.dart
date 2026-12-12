import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../cloudflare_r2_service.dart';
import '../../daily_leads_helpers.dart';
import '../../utils/indian_currency.dart';
import '../../theme/app_theme.dart';
import '../../whatsapp_service.dart';
import '../../widgets/document_actions.dart';
import '../../widgets/glass_card.dart';

/// Builds a clean, personalized First-Time Greeting message for a Daily Lead.
String buildFirstTimeGreetingMessage({
  required String customerName,
  String loanType = 'Loan',
  String loanAmount = '',
  String executiveName = 'Dhankund Loan Advisor',
}) {
  final name = customerName.trim().isEmpty ? 'Sir/Ma\'am' : customerName.trim();
  final type = loanType.trim().isEmpty ? 'Loan' : loanType.trim();
  final amtPart = loanAmount.trim().isNotEmpty ? ' of ${formatIndianAmount(loanAmount.trim())}' : '';
  final exec = executiveName.trim().isEmpty ? 'Dhankund Loan Team' : executiveName.trim();
  return 'Namaste $name ji,\n\n'
      'Greetings from *Dhankund Global Private Limited*! '
      'Thank you for your interest in a *$type*$amtPart.\n\n'
      'I am $exec, your dedicated Loan Advisor. '
      'We offer fast loan approvals, lowest interest rates, and seamless documentation support across leading Banks & NBFCs.\n\n'
      'Please reply with a convenient time to connect, or share your basic requirement here on WhatsApp.\n\n'
      'Regards,\n$exec\nDhankund Global Private Limited\nhttps://www.dhankund.com';
}

/// Normalizes an Indian mobile number into WhatsApp digits (e.g. 919876543210).
String normalizeWhatsAppPhone(String rawMobile) {
  final digits = rawMobile.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 10) return '91$digits';
  if (digits.startsWith('0') && digits.length == 11) return '91${digits.substring(1)}';
  return digits;
}

class DailyLeadDetailPage extends StatefulWidget {
  final Map<String, dynamic> lead;
  final String assignedEmployeeName;
  final VoidCallback? onConvertedToLoanPipeline;

  const DailyLeadDetailPage({
    super.key,
    required this.lead,
    this.assignedEmployeeName = '',
    this.onConvertedToLoanPipeline,
  });

  @override
  State<DailyLeadDetailPage> createState() => _DailyLeadDetailPageState();
}

class _DailyLeadDetailPageState extends State<DailyLeadDetailPage> {
  final ApiService _apiService = ApiService();
  final WhatsAppService _waService = WhatsAppService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  late Map<String, dynamic> _lead;
  late TextEditingController _greetingController;
  bool _sendingWaApi = false;
  bool _updatingStatus = false;
  bool _converting = false;
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    _lead = Map<String, dynamic>.from(widget.lead);
    _greetingController = TextEditingController(
      text: buildFirstTimeGreetingMessage(
        customerName: (_lead['name'] ?? '').toString(),
        loanType: (_lead['loan_type'] ?? 'Personal Loan').toString(),
        loanAmount: (_lead['loan_amount'] ?? '').toString(),
        executiveName: widget.assignedEmployeeName.isNotEmpty
            ? widget.assignedEmployeeName
            : 'Dhankund Loan Advisor',
      ),
    );
  }

  @override
  void dispose() {
    _greetingController.dispose();
    super.dispose();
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

  Future<void> _callLead() async {
    final mobile = (_lead['mobile_no'] ?? '').toString();
    final digits = mobile.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: digits);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      _toast('Phone dialer not available. Mobile: $mobile');
    }
  }

  Future<void> _sendGreetingViaWhatsAppWeb() async {
    final phone = normalizeWhatsAppPhone((_lead['mobile_no'] ?? '').toString());
    if (phone.length < 10) {
      _toast('Valid mobile number is required for WhatsApp.', error: true);
      return;
    }
    final text = _greetingController.text.trim();
    final uri = Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(text)}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      _toast('WhatsApp opened with First-Time Greeting message!');
    } else {
      _toast('Could not launch WhatsApp link.', error: true);
    }
  }

  Future<void> _sendGreetingViaCrmWhatsAppApi() async {
    if (_sendingWaApi) return;
    final phone = normalizeWhatsAppPhone((_lead['mobile_no'] ?? '').toString());
    final text = _greetingController.text.trim();
    if (phone.length < 10) {
      _toast('Valid mobile number is required.', error: true);
      return;
    }
    if (text.isEmpty) {
      _toast('Greeting message cannot be empty.', error: true);
      return;
    }
    setState(() => _sendingWaApi = true);
    try {
      await _waService.sendText(phone, text);
      if (!mounted) return;
      _toast('First-Time Greeting sent directly via CRM WhatsApp!');
    } catch (e) {
      if (!mounted) return;
      _toast('CRM WhatsApp API failed ($e). Opening direct WhatsApp instead...', error: true);
      await _sendGreetingViaWhatsAppWeb();
    } finally {
      if (mounted) setState(() => _sendingWaApi = false);
    }
  }

  Future<void> _changeStatus(String newStatus) async {
    final id = (_lead['id'] ?? '').toString();
    if (id.isEmpty || _updatingStatus) return;
    if (newStatus == 'Converted') {
      await _convertToLoan();
      return;
    }
    setState(() => _updatingStatus = true);
    try {
      final res = await _apiService.updateDailyLeadStatus(id, newStatus);
      if (!mounted) return;
      setState(() {
        if (res['lead'] is Map) {
          _lead = (res['lead'] as Map).cast<String, dynamic>();
        } else {
          _lead['status'] = newStatus;
        }
        _hasChanges = true;
      });
      _toast('Lead status updated to $newStatus.');
    } catch (e) {
      _toast('Status update failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _convertToLoan() async {
    final id = (_lead['id'] ?? '').toString();
    if (id.isEmpty || _converting) return;
    setState(() => _converting = true);
    try {
      final res = await _apiService.convertDailyLeadToLoan(id);
      if (!mounted) return;
      setState(() {
        if (res['lead'] is Map) {
          _lead = (res['lead'] as Map).cast<String, dynamic>();
        } else {
          _lead['status'] = 'Converted';
        }
        _hasChanges = true;
      });
      _toast('Lead converted to Loan Pipeline!');
      widget.onConvertedToLoanPipeline?.call();
    } catch (e) {
      _toast('Conversion failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _converting = false);
    }
  }

  Future<void> _openAttachment(Map<String, dynamic> att) async {
    final rawUrl = (att['url'] ?? '').toString().trim();
    if (rawUrl.isEmpty) return;
    try {
      final signed = (rawUrl.startsWith('http://') || rawUrl.startsWith('https://'))
          ? rawUrl
          : await _r2Service.getBankerDocumentUrl(rawUrl);
      if (!mounted) return;
      if (signed == null || signed.isEmpty) {
        _toast('Could not generate secure link.', error: true);
        return;
      }
      await openDocumentLink(context, signed);
    } catch (e) {
      _toast('Could not open attachment: $e', error: true);
    }
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'converted':
        return AppTheme.emeraldGreen;
      case 'interested':
        return AppTheme.brightGold;
      case 'follow-up':
        return Colors.orange;
      case 'not interested':
        return AppTheme.rubyRed;
      default:
        return AppTheme.royalGold;
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = (_lead['name'] ?? 'Unnamed Lead').toString();
    final mobile = (_lead['mobile_no'] ?? '').toString();
    final leadId = (_lead['lead_id'] ?? '').toString();
    final loanType = (_lead['loan_type'] ?? 'Personal Loan').toString();
    final loanAmount = (_lead['loan_amount'] ?? '').toString();
    final referredBy = (_lead['referred_by'] ?? '').toString();
    final description = (_lead['description'] ?? '').toString();
    final status = (_lead['status'] ?? 'New').toString();
    final assignee = (_lead['assigned_to_name'] ?? widget.assignedEmployeeName).toString().trim();
    final isConverted = status.toLowerCase() == 'converted' || (_lead['converted_loan_id'] ?? '').toString().isNotEmpty;
    final atts = (_lead['attachments'] is List)
        ? (_lead['attachments'] as List).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
        : <Map<String, dynamic>>[];

    return Scaffold(
      backgroundColor: AppTheme.obsidianDark,
      appBar: AppBar(
        backgroundColor: AppTheme.obsidianMedium,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.textPrimary),
          onPressed: () => Navigator.of(context).pop(_hasChanges),
        ),
        title: Row(
          children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppTheme.textPrimary)),
            if (leadId.isNotEmpty) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: PolicyPalette.primaryBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: PolicyPalette.primaryBorder),
                ),
                child: Text('#$leadId', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: PolicyPalette.primaryFg)),
              ),
            ],
          ],
        ),
        actions: [
          if (mobile.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              child: OutlinedButton.icon(
                onPressed: _callLead,
                icon: const Icon(Icons.call, size: 16),
                label: const Text('Call Now'),
              ),
            ),
          if (!isConverted)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
              child: ElevatedButton.icon(
                onPressed: _converting ? null : _convertToLoan,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.emeraldGreen,
                  foregroundColor: Colors.white,
                ),
                icon: _converting
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.transform, size: 16),
                label: const Text('Convert to Loan Pipeline'),
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Complete Lead Information Card
                GlassCard(
                  padding: 20,
                  color: Colors.white,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: _statusColor(status).withOpacity(0.14),
                            child: Text(
                              name.isNotEmpty ? name[0].toUpperCase() : 'L',
                              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: _statusColor(status)),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: _statusColor(status).withOpacity(0.14),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(status, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _statusColor(status))),
                                    ),
                                    if (assignee.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: PolicyPalette.primaryBg,
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(color: PolicyPalette.primaryBorder),
                                        ),
                                        child: Text(
                                          'Assigned: $assignee',
                                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: PolicyPalette.primaryFg),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Created: ${formatDateTimeShort(_lead['created_at'])}  •  Created By: ${_lead['created_by_name'] ?? 'CRM Staff'}',
                                  style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          if (!isConverted)
                            PopupMenuButton<String>(
                              onSelected: _changeStatus,
                              itemBuilder: (_) => dailyLeadStatuses
                                  .map((s) => PopupMenuItem<String>(value: s, child: Text(s)))
                                  .toList(),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  border: Border.all(color: PolicyPalette.cardBorder),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('Update Status', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                    Icon(Icons.arrow_drop_down, size: 18),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const Divider(height: 26, color: PolicyPalette.cardBorder),
                      Wrap(
                        spacing: 24,
                        runSpacing: 16,
                        children: [
                          _detailBlock('Mobile Number', mobile.isEmpty ? 'Not provided' : mobile, Icons.phone),
                          _detailBlock('Loan Type', loanType, Icons.category_outlined),
                          _detailBlock('Loan Amount', loanAmount.isEmpty ? 'Not specified' : formatIndianAmount(loanAmount), Icons.currency_rupee),
                          _detailBlock('Referred By / Source', referredBy.isEmpty ? 'Direct' : referredBy, Icons.group_outlined),
                          _detailBlock('Next Follow-up', formatDateTimeShort(_lead['next_followup_at']), Icons.schedule),
                          _detailBlock('Assigned Employee', assignee.isEmpty ? 'Unassigned' : assignee, Icons.assignment_ind_outlined),
                        ],
                      ),
                      if (description.trim().isNotEmpty) ...[
                        const SizedBox(height: 18),
                        const Text('Description / Call Summary', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textSecondary)),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.obsidianLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(description, style: const TextStyle(fontSize: 13.5, color: AppTheme.textPrimary, height: 1.45)),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 2. One-Click First-Time Greeting & Direct WhatsApp Desk
                GlassCard(
                  padding: 20,
                  color: Colors.white,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF25D366).withOpacity(0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.chat, color: Color(0xFF128C7E), size: 22),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'One-Click First-Time Greeting & WhatsApp',
                                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                                ),
                                Text(
                                  'Send a personalized Dhankund welcome message directly to the lead on WhatsApp in one click.',
                                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              setState(() {
                                _greetingController.text = buildFirstTimeGreetingMessage(
                                  customerName: name,
                                  loanType: loanType,
                                  loanAmount: loanAmount,
                                  executiveName: assignee.isNotEmpty ? assignee : 'Dhankund Loan Advisor',
                                );
                              });
                            },
                            icon: const Icon(Icons.refresh, size: 15),
                            label: const Text('Reset Greeting', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _greetingController,
                        maxLines: 6,
                        decoration: InputDecoration(
                          labelText: 'First-Time Greeting Message (Editable)',
                          alignLabelWithHint: true,
                          filled: true,
                          fillColor: PolicyPalette.subtleSurface,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          ElevatedButton.icon(
                            onPressed: _sendingWaApi ? null : _sendGreetingViaCrmWhatsAppApi,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF128C7E),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                            ),
                            icon: _sendingWaApi
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                : const Icon(Icons.send, size: 17),
                            label: Text(_sendingWaApi ? 'Sending...' : 'Send First-Time Greeting (CRM WhatsApp)'),
                          ),
                          ElevatedButton.icon(
                            onPressed: _sendGreetingViaWhatsAppWeb,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF25D366),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                            ),
                            icon: const Icon(Icons.open_in_new, size: 17),
                            label: const Text('Send Directly on WhatsApp (1-Click)'),
                          ),
                          if (mobile.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: _callLead,
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                              ),
                              icon: const Icon(Icons.call, size: 17),
                              label: Text('Call $mobile'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                // 3. Attachments & Call Recordings
                if (atts.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  GlassCard(
                    padding: 20,
                    color: Colors.white,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Documents & Call Recordings',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: atts.map((att) {
                            final isAudio = att['kind'] == 'call_recording';
                            return ActionChip(
                              avatar: Icon(
                                isAudio ? Icons.graphic_eq : Icons.description_outlined,
                                size: 16,
                                color: isAudio ? AppTheme.emeraldGreen : AppTheme.royalGold,
                              ),
                              label: Text((att['name'] ?? (isAudio ? 'Call Recording' : 'Document')).toString()),
                              onPressed: () => _openAttachment(att),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _detailBlock(String label, String value, IconData icon) {
    return SizedBox(
      width: 240,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppTheme.royalGold),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
