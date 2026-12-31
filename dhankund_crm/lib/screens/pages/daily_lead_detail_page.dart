import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../cloudflare_r2_service.dart';
import '../../daily_leads_helpers.dart';
import '../../utils/indian_currency.dart';
import '../../utils/responsive_utils.dart';
import '../../theme/app_theme.dart';
import '../../whatsapp_service.dart';
import '../../widgets/document_actions.dart';
import '../../widgets/glass_card.dart';

const String kDefaultGreetingAppDownloadLink =
    'https://play.google.com/store/apps/details?id=com.dhankund.banker';

/// Builds a clean, personalized First-Time Greeting message for a Daily Lead,
/// including the employee's allotted mobile number and editable Mobile App download link.
String buildFirstTimeGreetingMessage({
  required String customerName,
  String loanType = 'Loan',
  String loanAmount = '',
  String executiveName = 'Dhankund Loan Advisor',
  String executiveMobile = '',
  String appDownloadLink = kDefaultGreetingAppDownloadLink,
}) {
  final name = customerName.trim().isEmpty ? 'Sir/Ma\'am' : customerName.trim();
  final type = loanType.trim().isEmpty ? 'Loan' : loanType.trim();
  final amtPart = loanAmount.trim().isNotEmpty ? ' of ${formatIndianAmount(loanAmount.trim())}' : '';
  final exec = executiveName.trim().isEmpty ? 'Dhankund Loan Team' : executiveName.trim();
  final mobile = executiveMobile.trim();
  final link = appDownloadLink.trim().isEmpty ? kDefaultGreetingAppDownloadLink : appDownloadLink.trim();
  final mobileLine = mobile.isNotEmpty ? '\nDirect Mobile: $mobile' : '';

  return 'Namaste $name ji,\n\n'
      'Greetings from *Dhankund Global Private Limited*! '
      'Thank you for your interest in a *$type*$amtPart.\n\n'
      'I am $exec, your dedicated Loan Advisor. '
      'We offer fast loan approvals, lowest interest rates, and seamless documentation support across 50+ leading Banks & NBFCs.\n\n'
      'Download our Mobile App to apply, track your loan & check offers:\n$link\n\n'
      'Please reply with a convenient time to connect, or share your basic requirement here on WhatsApp.\n\n'
      'Regards,\n$exec$mobileLine\nDhankund Global Private Limited\nhttps://www.dhankund.com';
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
  final String assignedEmployeeMobile;
  final VoidCallback? onConvertedToLoanPipeline;

  const DailyLeadDetailPage({
    super.key,
    required this.lead,
    this.assignedEmployeeName = '',
    this.assignedEmployeeMobile = '',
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
  late TextEditingController _appLinkController;
  String _executiveName = 'Dhankund Loan Advisor';
  String _executiveMobile = '';
  String _savedAppLink = kDefaultGreetingAppDownloadLink;
  bool _savingAppLink = false;
  bool _sendingWaApi = false;
  bool _updatingStatus = false;
  bool _converting = false;
  bool _hasChanges = false;
  bool _useAlternateForWhatsApp = false;

  @override
  void initState() {
    super.initState();
    _lead = Map<String, dynamic>.from(widget.lead);
    _executiveName = _resolveInitialExecutiveName();
    _executiveMobile = _resolveInitialExecutiveMobile();
    _appLinkController = TextEditingController(text: _savedAppLink);
    _greetingController = TextEditingController(text: _buildCurrentGreeting());
    _hydrateGreetingContext();
  }

  String _resolveInitialExecutiveName() {
    final assigned = (_lead['assigned_to_name'] ?? widget.assignedEmployeeName).toString().trim();
    if (assigned.isNotEmpty) return assigned;
    final meName = (ApiClient.currentUserName ?? '').trim();
    if (meName.isNotEmpty) return meName;
    final creator = (_lead['created_by_name'] ?? '').toString().trim();
    if (creator.isNotEmpty) return creator;
    return 'Dhankund Loan Advisor';
  }

  String _resolveInitialExecutiveMobile() {
    final fromLead = (_lead['assigned_to_mobile'] ?? '').toString().trim();
    if (fromLead.isNotEmpty) return fromLead;
    final fromWidget = widget.assignedEmployeeMobile.trim();
    if (fromWidget.isNotEmpty) return fromWidget;
    final fromMe = (ApiClient.currentUserMobile ?? '').trim();
    if (fromMe.isNotEmpty) return fromMe;
    final fromCreator = (_lead['created_by_mobile'] ?? '').toString().trim();
    if (fromCreator.isNotEmpty) return fromCreator;
    return '';
  }

  String _buildCurrentGreeting() {
    return buildFirstTimeGreetingMessage(
      customerName: (_lead['name'] ?? '').toString(),
      loanType: (_lead['loan_type'] ?? 'Personal Loan').toString(),
      loanAmount: (_lead['loan_amount'] ?? '').toString(),
      executiveName: _executiveName,
      executiveMobile: _executiveMobile,
      appDownloadLink: _appLinkController.text.trim().isNotEmpty
          ? _appLinkController.text.trim()
          : _savedAppLink,
    );
  }

  Future<void> _hydrateGreetingContext() async {
    try {
      final results = await Future.wait<dynamic>([
        _apiService.fetchDailyLeadGreetingSettings().catchError((_) => <String, dynamic>{}),
        if (_executiveMobile.isEmpty)
          _apiService.me().catchError((_) => null)
        else
          Future<Map<String, dynamic>?>.value(null),
      ]);
      if (!mounted) return;
      final settings = (results[0] is Map<String, dynamic>)
          ? results[0] as Map<String, dynamic>
          : <String, dynamic>{};
      final me = (results[1] is Map<String, dynamic>)
          ? results[1] as Map<String, dynamic>
          : null;

      bool changed = false;
      final fetchedLink = (settings['greeting_link'] ?? '').toString().trim();
      if (fetchedLink.isNotEmpty && fetchedLink != _savedAppLink) {
        _savedAppLink = fetchedLink;
        _appLinkController.text = fetchedLink;
        changed = true;
      }
      if (_executiveMobile.isEmpty && me != null) {
        final myMob = (me['mobile'] ?? '').toString().trim();
        if (myMob.isNotEmpty) {
          _executiveMobile = myMob;
          changed = true;
        }
        if (_executiveName == 'Dhankund Loan Advisor') {
          final myName = (me['name'] ?? '').toString().trim();
          if (myName.isNotEmpty) {
            _executiveName = myName;
            changed = true;
          }
        }
      }
      if (changed) {
        setState(() {
          _greetingController.text = _buildCurrentGreeting();
        });
      }
    } catch (_) {}
  }

  Future<void> _saveGreetingAppLink() async {
    final raw = _appLinkController.text.trim();
    if (raw.isEmpty || (!raw.startsWith('https://') && !raw.startsWith('http://'))) {
      _toast('Please enter a valid link starting with https:// or http://', error: true);
      return;
    }
    setState(() => _savingAppLink = true);
    try {
      final res = await _apiService.updateDailyLeadGreetingLink(raw);
      if (!mounted) return;
      final saved = (res['greeting_link'] ?? raw).toString().trim();
      setState(() {
        _savedAppLink = saved;
        _appLinkController.text = saved;
        _greetingController.text = _buildCurrentGreeting();
      });
      _toast('Greeting Mobile App download link updated for all employees!');
    } catch (e) {
      _toast('Could not save link: $e', error: true);
    } finally {
      if (mounted) setState(() => _savingAppLink = false);
    }
  }

  @override
  void dispose() {
    _greetingController.dispose();
    _appLinkController.dispose();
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

  String get _activeWhatsAppMobile {
    final alt = (_lead['alternate_mobile_no'] ?? '').toString().trim();
    if (_useAlternateForWhatsApp && alt.isNotEmpty) return alt;
    return (_lead['mobile_no'] ?? '').toString().trim();
  }

  Future<void> _callLead({bool alternate = false}) async {
    final mobile = alternate
        ? (_lead['alternate_mobile_no'] ?? '').toString()
        : (_lead['mobile_no'] ?? '').toString();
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
    final phone = normalizeWhatsAppPhone(_activeWhatsAppMobile);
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
    final phone = normalizeWhatsAppPhone(_activeWhatsAppMobile);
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
      _toast('CRM WhatsApp API unavailable for first-time chat; opening direct WhatsApp...', error: true);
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
    final isMobile = ResponsiveUtils.isMobile(context);
    final name = (_lead['name'] ?? 'Unnamed Lead').toString();
    final mobile = (_lead['mobile_no'] ?? '').toString();
    final altMobile = (_lead['alternate_mobile_no'] ?? '').toString().trim();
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
        leadingWidth: isMobile ? 56 : 56,
        leading: IconButton(
          tooltip: 'Back to Daily Leads',
          icon: const Icon(Icons.arrow_back, color: AppTheme.textPrimary),
          onPressed: () => Navigator.of(context).pop(_hasChanges),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                name,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: isMobile ? 16 : 18,
                  color: AppTheme.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (!isMobile && leadId.isNotEmpty) ...[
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
        // On mobile Chrome keep AppBar free of wide buttons so the Back arrow is never overlapped.
        actions: isMobile
            ? null
            : [
                if (mobile.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                    child: OutlinedButton.icon(
                      onPressed: () => _callLead(),
                      icon: const Icon(Icons.call, size: 16),
                      label: const Text('Call Now'),
                    ),
                  ),
                if (altMobile.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    child: OutlinedButton.icon(
                      onPressed: () => _callLead(alternate: true),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.emeraldGreen,
                        side: const BorderSide(color: AppTheme.emeraldGreen),
                      ),
                      icon: const Icon(Icons.phone_forwarded_outlined, size: 16),
                      label: const Text('Call Alt'),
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 12 : 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isMobile) ...[
                    // Clear dedicated mobile action bar below AppBar so Back never collides with Save/Convert
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).pop(_hasChanges),
                            icon: const Icon(Icons.arrow_back, size: 16),
                            label: const Text('Back to Leads'),
                          ),
                          if (mobile.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: () => _callLead(),
                              icon: const Icon(Icons.call, size: 16),
                              label: const Text('Call Now'),
                            ),
                          if (altMobile.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: () => _callLead(alternate: true),
                              icon: const Icon(Icons.phone_forwarded_outlined, size: 16),
                              label: const Text('Call Alt'),
                            ),
                          if (!isConverted)
                            ElevatedButton.icon(
                              onPressed: _converting ? null : _convertToLoan,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.emeraldGreen,
                                foregroundColor: Colors.white,
                              ),
                              icon: _converting
                                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                  : const Icon(Icons.transform, size: 16),
                              label: const Text('Convert to Pipeline'),
                            ),
                        ],
                      ),
                    ),
                  ],

                  // 1. Complete Lead Information Card
                  GlassCard(
                    padding: isMobile ? 14 : 20,
                    color: Colors.white,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: isMobile ? 20 : 26,
                              backgroundColor: _statusColor(status).withOpacity(0.14),
                              child: Text(
                                name.isNotEmpty ? name[0].toUpperCase() : 'L',
                                style: TextStyle(fontSize: isMobile ? 18 : 22, fontWeight: FontWeight.bold, color: _statusColor(status)),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Text(name, style: TextStyle(fontSize: isMobile ? 17 : 20, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
                                      if (isMobile && leadId.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: PolicyPalette.primaryBg,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text('#$leadId', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: PolicyPalette.primaryFg)),
                                        ),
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
                                            _executiveMobile.isNotEmpty ? 'Assigned: $assignee ($_executiveMobile)' : 'Assigned: $assignee',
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
                            if (!isConverted && !isMobile)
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
                        if (!isConverted && isMobile) ...[
                          const SizedBox(height: 10),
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
                                  Text('Update Lead Status', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                  Icon(Icons.arrow_drop_down, size: 18),
                                ],
                              ),
                            ),
                          ),
                        ],
                        const Divider(height: 26, color: PolicyPalette.cardBorder),
                        Wrap(
                          spacing: 24,
                          runSpacing: 16,
                          children: [
                            _detailBlock('Mobile Number', mobile.isEmpty ? 'Not provided' : mobile, Icons.phone),
                            if (altMobile.isNotEmpty)
                              _detailBlock('Alternate Mobile Number', altMobile, Icons.phone_forwarded_outlined),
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
                    padding: isMobile ? 14 : 20,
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
                                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                                  ),
                                  Text(
                                    'Personalized greeting with Employee Allotted Mobile Number & Mobile App Download Link.',
                                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () {
                                setState(() {
                                  _greetingController.text = _buildCurrentGreeting();
                                });
                              },
                              icon: const Icon(Icons.refresh, size: 15),
                              label: const Text('Reset', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Employee Allotted Mobile Badge
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: _executiveMobile.isNotEmpty ? PolicyPalette.positiveBg : PolicyPalette.cautionBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _executiveMobile.isNotEmpty ? PolicyPalette.positiveBorder : PolicyPalette.cautionBorder,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _executiveMobile.isNotEmpty ? Icons.verified_user_outlined : Icons.warning_amber_rounded,
                                size: 16,
                                color: _executiveMobile.isNotEmpty ? PolicyPalette.positiveFg : PolicyPalette.cautionFg,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _executiveMobile.isNotEmpty
                                      ? 'Sender: $_executiveName • Allotted Mobile: $_executiveMobile'
                                      : 'Sender: $_executiveName • No official mobile allotted yet (Admin can allot mobile in CRM Team / Daily Leads).',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _executiveMobile.isNotEmpty ? PolicyPalette.positiveFg : PolicyPalette.cautionFg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Editable Mobile App Download Link row
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: PolicyPalette.subtleSurface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: PolicyPalette.cardBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Mobile App Download Link (Editable for Greeting Message)',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _appLinkController,
                                      keyboardType: TextInputType.url,
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        hintText: kDefaultGreetingAppDownloadLink,
                                        prefixIcon: Icon(Icons.link, size: 18),
                                        filled: true,
                                        fillColor: Colors.white,
                                      ),
                                      onChanged: (_) {
                                        setState(() {
                                          _greetingController.text = _buildCurrentGreeting();
                                        });
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    onPressed: _savingAppLink ? null : _saveGreetingAppLink,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.royalGold,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                    ),
                                    icon: _savingAppLink
                                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                        : const Icon(Icons.save_outlined, size: 16),
                                    label: Text(isMobile ? 'Save' : 'Save Link'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        TextField(
                          controller: _greetingController,
                          maxLines: 8,
                          decoration: InputDecoration(
                            labelText: 'First-Time Greeting Message (Editable)',
                            alignLabelWithHint: true,
                            filled: true,
                            fillColor: PolicyPalette.subtleSurface,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (altMobile.isNotEmpty) ...[
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text(
                                'Send Greeting To:',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textSecondary),
                              ),
                              ChoiceChip(
                                label: Text('Primary ($mobile)', style: const TextStyle(fontSize: 12)),
                                selected: !_useAlternateForWhatsApp,
                                onSelected: (_) => setState(() => _useAlternateForWhatsApp = false),
                              ),
                              ChoiceChip(
                                label: Text('Alternate ($altMobile)', style: const TextStyle(fontSize: 12)),
                                selected: _useAlternateForWhatsApp,
                                onSelected: (_) => setState(() => _useAlternateForWhatsApp = true),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                        Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          children: [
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
                            if (mobile.isNotEmpty)
                              OutlinedButton.icon(
                                onPressed: () => _callLead(),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                                ),
                                icon: const Icon(Icons.call, size: 17),
                                label: Text('Call $mobile'),
                              ),
                            if (altMobile.isNotEmpty)
                              OutlinedButton.icon(
                                onPressed: () => _callLead(alternate: true),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.emeraldGreen,
                                  side: const BorderSide(color: AppTheme.emeraldGreen),
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                                ),
                                icon: const Icon(Icons.phone_forwarded_outlined, size: 17),
                                label: Text('Call Alt $altMobile'),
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
                      padding: isMobile ? 14 : 20,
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
