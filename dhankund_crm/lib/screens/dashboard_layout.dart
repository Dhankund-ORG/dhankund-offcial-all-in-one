import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../api_service.dart';
import '../bank_policy_helpers.dart';
import '../utils/indian_currency.dart';
import '../utils/responsive_utils.dart';
import '../theme/app_theme.dart';
import '../theme/crm_theme_controller.dart';
import 'pages/overview_page.dart';
import 'pages/registrations_page.dart';
import 'pages/kyc_bank_page.dart';
import 'pages/loans_page.dart';
import 'pages/referrals_page.dart';
import 'pages/community_page.dart';
import 'pages/broadcast_page.dart';
import 'pages/leads_report_page.dart';
import 'pages/banker_policies_page.dart';
import 'pages/app_uploaded_policies_page.dart';
import 'pages/share_files_with_bankers_page.dart';
import 'pages/blog_posts_page.dart';
import 'pages/banners_page.dart';
import 'pages/whatsapp_page.dart';
import 'pages/insurance_applications_page.dart';
import 'pages/daily_leads_page.dart';
import 'pages/office_chat_page.dart';
import 'pages/employee_targets_page.dart';
import 'pages/code_list_page.dart';
import 'pages/attendance_leaves_page.dart';
import 'pages/salary_slips_page.dart';
import 'pages/career_applications_page.dart';
import 'pages/ai_creative_studio_page.dart';
import 'pages/wfh_associates_page.dart';
import 'pages/cibil_analyzer_page.dart';

class DashboardLayout extends StatefulWidget {
  final Map<String, dynamic>? user;
  final VoidCallback? onSignedOut;

  const DashboardLayout({super.key, this.user, this.onSignedOut});

  @override
  State<DashboardLayout> createState() => _DashboardLayoutState();
}

class _DashboardLayoutState extends State<DashboardLayout> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ApiService _apiService = ApiService();
  int _activeTabIndex = 0;
  int _loansRefreshVersion = 0;
  List<Map<String, dynamic>> _crmEmployees = [];
  Map<String, dynamic>? _currentMonthTarget;
  List<Map<String, dynamic>> _teamTargetSnapshots = [];
  bool _showTargetPopup = true;
  bool _mobileTargetPopupExpanded = false;
  bool _teamPanelExpanded = true;

  // Mobile bottom navigation tabs: Overview, Daily Leads, Loans, Chat + More (Drawer)
  static const List<int> _mobileNavTabIndices = [0, 15, 3, 16];

  final List<String> _tabsTitles = [
    'Overview Metrics',
    'B2B Registrations',
    'KYC & Bank Accounts',
    'Loan Pipelines',
    'Payouts & Referrals',
    'Community Network',
    'Broadcast',
    'Leads Report',
    'Banker Policies',
    'App Uploaded Policy',
    'Share Files with Bankers',
    'Blog Posts',
    'App Banners',
    'WhatsApp',
    'Insurance Leads',
    'Daily Leads',
    'Office Chat',
    'Employee Targets',
    'Code List',
    'Attendance & Leaves',
    'Salary Slips',
    'Career Applications',
    'AI Banner & Video Studio',
    'WFH Associates',
    'CIBIL PDF Analyzer',
  ];

  final List<IconData> _tabsIcons = [
    Icons.dashboard_outlined,
    Icons.how_to_reg_outlined,
    Icons.verified_user_outlined,
    Icons.assignment_outlined,
    Icons.account_balance_wallet_outlined,
    Icons.forum_outlined,
    Icons.campaign_outlined,
    Icons.analytics_outlined,
    Icons.policy_outlined,
    Icons.approval_outlined,
    Icons.forward_to_inbox_outlined,
    Icons.article_outlined,
    Icons.view_carousel_outlined,
    Icons.chat_bubble_outline,
    Icons.health_and_safety_outlined,
    Icons.contact_phone_outlined,
    Icons.mark_chat_unread_outlined,
    Icons.track_changes_outlined,
    Icons.qr_code_2_outlined,
    Icons.fingerprint,
    Icons.receipt_long_outlined,
    Icons.work_outline,
    Icons.auto_awesome_outlined,
    Icons.home_work_outlined,
    Icons.document_scanner_outlined,
  ];

  // Pages are built lazily: building all up front fired every page's
  // initState (and the WhatsApp poller) on login, even for tabs never opened.
  final Map<int, Widget> _pages = {};

  @override
  void initState() {
    super.initState();
    _pages[0] = _buildPage(0);
    _loadHeaderAndTeamContext();
  }

  Future<void> _loadHeaderAndTeamContext() async {
    try {
      final results = await Future.wait<dynamic>([
        _apiService.fetchCrmEmployees(includeAdmin: false).catchError((_) => <Map<String, dynamic>>[]),
        _apiService.fetchEmployeeTargets(status: 'active').catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      final emps = (results[0] is List<Map<String, dynamic>>)
          ? results[0] as List<Map<String, dynamic>>
          : <Map<String, dynamic>>[];
      final targetData = (results[1] is Map<String, dynamic>)
          ? results[1] as Map<String, dynamic>
          : <String, dynamic>{};
      final curMonth = (targetData['current_month'] is Map)
          ? (targetData['current_month'] as Map).cast<String, dynamic>()
          : null;
      final teamEmps = (targetData['employees'] is List)
          ? (targetData['employees'] as List)
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _crmEmployees = emps;
        _currentMonthTarget = curMonth;
        _teamTargetSnapshots = teamEmps;
      });
    } catch (_) {}
  }

  Future<void> _showEditEmployeeDialog(Map<String, dynamic> emp) async {
    if (!ApiClient.isPrimaryAdmin) return;
    final nameCtrl = TextEditingController(text: (emp['name'] ?? '').toString());
    final desigCtrl = TextEditingController(text: (emp['designation'] ?? 'Relationship Executive').toString());
    final mobileCtrl = TextEditingController(text: (emp['mobile'] ?? '').toString());
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.manage_accounts, color: AppTheme.royalGold),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Edit Employee Profile & Mobile Allotment',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                ),
              ),
              IconButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(ctx, 440),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Email: ${emp['email'] ?? ''}',
                    style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Employee Name *',
                      prefixIcon: Icon(Icons.person_outline, size: 18),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: desigCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Designation *',
                      hintText: 'e.g. Senior Loan Advisor, Telecaller, Team Lead',
                      prefixIcon: Icon(Icons.work_outline, size: 18),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: mobileCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Allotted Official Mobile Number',
                      hintText: 'e.g. 9876543210 (used in Daily Leads WhatsApp greeting)',
                      prefixIcon: Icon(Icons.phone_android_outlined, size: 18),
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
                      final newName = nameCtrl.text.trim();
                      final newDesig = desigCtrl.text.trim();
                      final newMobile = mobileCtrl.text.trim();
                      if (newName.isEmpty) return;
                      setDialogState(() => saving = true);
                      try {
                        await _apiService.updateCrmEmployee(
                          emp['id'].toString(),
                          name: newName,
                          designation: newDesig.isEmpty ? 'Relationship Executive' : newDesig,
                          mobile: newMobile,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadHeaderAndTeamContext();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                newMobile.isNotEmpty
                                    ? 'Updated $newName ($newDesig) • Allotted Mobile: $newMobile'
                                    : 'Updated $newName ($newDesig) successfully!',
                              ),
                              backgroundColor: AppTheme.emeraldGreen,
                            ),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Update failed: $e'),
                              backgroundColor: AppTheme.rubyRed,
                            ),
                          );
                        }
                        if (ctx.mounted) setDialogState(() => saving = false);
                      }
                    },
              icon: saving
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.save, size: 16),
              label: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    desigCtrl.dispose();
    mobileCtrl.dispose();
  }

  void _selectTab(int index) {
    if (index < 0 || index >= _tabsTitles.length) return;
    _pages[index] ??= _buildPage(index);
    setState(() {
      _activeTabIndex = index;
    });
  }

  void _openLoanPipelineRefreshed() {
    setState(() {
      _loansRefreshVersion++;
      _pages[3] = LoansPage(key: ValueKey('loans_$_loansRefreshVersion'));
      _activeTabIndex = 3;
    });
  }

  Widget _buildPage(int index) {
    switch (index) {
      case 0:
        return OverviewPage(onNavigateToTab: _selectTab);
      case 1:
        return const RegistrationsPage();
      case 2:
        return const KycBankPage();
      case 3:
        return LoansPage(key: ValueKey('loans_$_loansRefreshVersion'));
      case 4:
        return ReferralsPage(onNavigateToLoanPipeline: _openLoanPipelineRefreshed);
      case 5:
        return const CommunityPage();
      case 6:
        return const BroadcastPage();
      case 7:
        return const LeadsReportPage();
      case 8:
        return const BankerPoliciesPage();
      case 9:
        return const AppUploadedPoliciesPage();
      case 10:
        return const ShareFilesWithBankersPage();
      case 11:
        return const BlogPostsPage();
      case 12:
        return const BannersPage();
      case 13:
        return const WhatsappPage();
      case 14:
        return const InsuranceApplicationsPage();
      case 15:
        return DailyLeadsPage(onConvertedToLoanPipeline: _openLoanPipelineRefreshed);
      case 16:
        return OfficeChatPage(currentUser: widget.user);
      case 17:
        return const EmployeeTargetsPage();
      case 18:
        return const CodeListPage();
      case 19:
        return const AttendanceLeavesPage();
      case 20:
        return const SalarySlipsPage();
      case 21:
        return const CareerApplicationsPage();
      case 22:
        return AiCreativeStudioPage(onOpenAppBanners: () => _selectTab(12));
      case 23:
        return const WfhAssociatesPage();
      case 24:
        return const CibilAnalyzerPage();
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = ResponsiveUtils.screenWidth(context);
    final isDesktop = screenWidth > ResponsiveUtils.desktopBreakpoint;
    final isMobile = screenWidth < ResponsiveUtils.mobileBreakpoint;
    final showPopup = _currentMonthTarget != null &&
        (isMobile ? _mobileTargetPopupExpanded : _showTargetPopup);

    return ValueListenableBuilder<CrmThemePreset>(
      valueListenable: CrmThemeController.current,
      builder: (context, preset, _) {
        return CrmPatternBackground(
          preset: preset,
          child: Scaffold(
            key: _scaffoldKey,
            backgroundColor: Colors.transparent,
            drawer: !isDesktop
                ? Drawer(
                    width: math.min(304.0, screenWidth * 0.85),
                    backgroundColor: preset.sidebarBg,
                    child: SafeArea(child: _buildSidebar(isDrawer: true, preset: preset)),
                  )
                : null,
            bottomNavigationBar: isMobile ? _buildMobileBottomNav(preset) : null,
            body: SafeArea(
              bottom: !isMobile,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Sidebar for Larger Screens
                  if (isDesktop)
                    SizedBox(
                      width: 280,
                      child: _buildSidebar(isDrawer: false, preset: preset),
                    ),

                  // Main content region
                  Expanded(
                    child: Column(
                      children: [
                        // Top App Header bar
                        _buildHeader(isDesktop: isDesktop, isMobile: isMobile, preset: preset),

                        // Top Motivational Current Month Target, Till-Date Achievement & Salary Popup
                        if (showPopup)
                          _buildTopTargetPopup(isMobile: isMobile),

                        // Current page panel
                        Expanded(
                          child: IndexedStack(
                            index: _activeTabIndex,
                            children: List.generate(
                              _tabsTitles.length,
                              (i) => _pages[i] ?? const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMobileBottomNav(CrmThemePreset preset) {
    final navMatch = _mobileNavTabIndices.indexOf(_activeTabIndex);
    final selectedNavIndex = navMatch >= 0 ? navMatch : _mobileNavTabIndices.length;

    return Container(
      decoration: BoxDecoration(
        color: preset.headerBg,
        border: Border(
          top: BorderSide(color: preset.cardBorder, width: 1.0),
        ),
      ),
      child: SafeArea(
        top: false,
        child: NavigationBar(
          height: 62,
          elevation: 0,
          backgroundColor: preset.headerBg,
          indicatorColor: preset.primary.withOpacity(0.16),
          selectedIndex: selectedNavIndex,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (idx) {
            if (idx < _mobileNavTabIndices.length) {
              _selectTab(_mobileNavTabIndices[idx]);
            } else {
              _scaffoldKey.currentState?.openDrawer();
            }
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.dashboard_outlined, size: 22),
              selectedIcon: Icon(Icons.dashboard, size: 22, color: preset.primary),
              label: 'Overview',
            ),
            NavigationDestination(
              icon: const Icon(Icons.contact_phone_outlined, size: 22),
              selectedIcon: Icon(Icons.contact_phone, size: 22, color: preset.primary),
              label: 'Daily Leads',
            ),
            NavigationDestination(
              icon: const Icon(Icons.assignment_outlined, size: 22),
              selectedIcon: Icon(Icons.assignment, size: 22, color: preset.primary),
              label: 'Loans',
            ),
            NavigationDestination(
              icon: const Icon(Icons.mark_chat_unread_outlined, size: 22),
              selectedIcon: Icon(Icons.mark_chat_unread, size: 22, color: preset.primary),
              label: 'Chat',
            ),
            NavigationDestination(
              icon: const Icon(Icons.menu_rounded, size: 22),
              selectedIcon: Icon(Icons.menu_open_rounded, size: 22, color: preset.primary),
              label: 'More',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar({required bool isDrawer, required CrmThemePreset preset}) {
    final accentOnSidebar = preset.sidebarIsDark ? Colors.white : preset.primary;
    final activeBg = preset.sidebarIsDark
        ? Colors.white.withOpacity(0.14)
        : preset.primary.withOpacity(0.09);
    final activeBorder = preset.sidebarIsDark
        ? Colors.white.withOpacity(0.28)
        : preset.primary.withOpacity(0.24);

    return Container(
      decoration: BoxDecoration(
        color: preset.sidebarBg,
        border: Border(
          right: BorderSide(
            color: preset.sidebarBorder,
            width: 1.0,
          ),
        ),
      ),
      child: Column(
        children: [
          // Logo & Title Section
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accentOnSidebar.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: accentOnSidebar.withOpacity(0.32)),
                  ),
                  child: Icon(
                    Icons.account_balance,
                    color: accentOnSidebar,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'DHANKUND',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: preset.sidebarText,
                          letterSpacing: 1.0,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'CRM CONTROL CENTER',
                        style: TextStyle(
                          fontSize: 9,
                          color: preset.sidebarIsDark ? preset.sidebarTextMuted : preset.primary,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(color: preset.sidebarBorder, height: 1),

          // Employees Name & Designation panel directly below DHANKUND CRM CONTROL CENTER
          _buildSidebarTeamPanel(),
          Divider(color: preset.sidebarBorder, height: 1),
          const SizedBox(height: 10),

          // Sidebar Tab items
          Expanded(
            child: ListView.builder(
              itemCount: _tabsTitles.length,
              itemBuilder: (context, index) {
                if ((index == 21 || index == 23) && !_isAdminUser) {
                  return const SizedBox.shrink();
                }
                final isSelected = _activeTabIndex == index;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                  child: InkWell(
                    onTap: () {
                      _selectTab(index);
                      if (isDrawer) {
                        Navigator.of(context).pop(); // Close drawer on mobile selection
                      }
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: isSelected
                          ? BoxDecoration(
                              color: activeBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: activeBorder,
                                width: 1.0,
                              ),
                            )
                          : null,
                      child: Row(
                        children: [
                          Icon(
                            _tabsIcons[index],
                            color: isSelected ? accentOnSidebar : preset.sidebarTextMuted,
                            size: 20,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              _tabsTitles[index],
                              style: TextStyle(
                                color: isSelected ? preset.sidebarText : preset.sidebarTextMuted,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                fontSize: 14,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Admin profile card at bottom of sidebar
          Divider(color: preset.sidebarBorder, height: 1),
          Padding(
            padding: const EdgeInsets.all(20.0),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: accentOnSidebar.withOpacity(0.16),
                  child: Text(
                    _initials,
                    style: TextStyle(
                      color: accentOnSidebar,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _displayName,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: preset.sidebarText,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        _displayEmail,
                        style: TextStyle(color: preset.sidebarTextMuted, fontSize: 11),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Change Theme',
                  icon: Icon(Icons.palette_outlined, size: 18, color: preset.sidebarTextMuted),
                  onPressed: () {
                    if (isDrawer) Navigator.of(context).pop();
                    showCrmThemePickerDialog(context);
                  },
                ),
                IconButton(
                  tooltip: 'Sign out',
                  icon: Icon(Icons.logout, size: 18, color: preset.sidebarTextMuted),
                  onPressed: _signOut,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String get _displayName {
    final name = widget.user?['name']?.toString().trim() ?? '';
    return name.isEmpty ? 'Administrator' : name;
  }

  String get _displayEmail => widget.user?['email']?.toString() ?? '';

  String get _initials {
    final parts = _displayName.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'AD';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  Future<void> _signOut() async {
    await ApiService().logout();
    if (!mounted) return;
    widget.onSignedOut?.call();
  }

  String get _todayLabel {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    final now = DateTime.now();
    return '${months[now.month - 1]} ${now.day}, ${now.year}';
  }

  Widget _buildHeader({required bool isDesktop, required bool isMobile, required CrmThemePreset preset}) {
    if (isMobile) {
      final pct = ((_currentMonthTarget?['overall_pct'] as num?)?.toDouble() ?? 0)
          .toStringAsFixed(0);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
        decoration: BoxDecoration(
          color: preset.headerBg,
          border: Border(
            bottom: BorderSide(color: preset.cardBorder, width: 1.0),
          ),
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Open Menu',
              icon: Icon(Icons.menu, color: preset.primary),
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            ),
            Expanded(
              child: Text(
                _tabsTitles[_activeTabIndex],
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: 'Change CRM Theme',
              icon: Icon(Icons.palette_outlined, color: preset.primary, size: 21),
              onPressed: () => showCrmThemePickerDialog(context),
            ),
            if (_currentMonthTarget != null) ...[
              const SizedBox(width: 4),
              InkWell(
                onTap: () => setState(
                  () => _mobileTargetPopupExpanded = !_mobileTargetPopupExpanded,
                ),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: PolicyPalette.positiveBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: PolicyPalette.positiveBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.emoji_events_outlined,
                        color: PolicyPalette.positiveFg,
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$pct%',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: PolicyPalette.positiveFg,
                        ),
                      ),
                      Icon(
                        _mobileTargetPopupExpanded
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        size: 15,
                        color: PolicyPalette.positiveFg,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(width: 4),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
      decoration: BoxDecoration(
        color: preset.headerBg,
        border: Border(
          bottom: BorderSide(
            color: preset.cardBorder,
            width: 1.0,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                if (!isDesktop)
                  IconButton(
                    icon: Icon(Icons.menu, color: preset.primary),
                    onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tabsTitles[_activeTabIndex],
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          // Clock, Theme Switcher, Target Motivation Pill & Status badges
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () => showCrmThemePickerDialog(context),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: preset.primary.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: preset.primary.withOpacity(0.28)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.palette_outlined, color: preset.primary, size: 15),
                      const SizedBox(width: 6),
                      Text(
                        'Theme',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: preset.primary),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (_currentMonthTarget != null) ...[
                InkWell(
                  onTap: () => setState(() => _showTargetPopup = !_showTargetPopup),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: PolicyPalette.positiveBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: PolicyPalette.positiveBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.emoji_events_outlined, color: PolicyPalette.positiveFg, size: 15),
                        const SizedBox(width: 6),
                        Text(
                          _headerTargetPillText,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: PolicyPalette.positiveFg),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          _showTargetPopup ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                          size: 16,
                          color: PolicyPalette.positiveFg,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              if (isDesktop) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: preset.primary.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: preset.cardBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.lock, color: preset.primary, size: 14),
                      const SizedBox(width: 6),
                      Text(
                        'SECURE CHANNEL',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: preset.primary, letterSpacing: 0.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
              ],
              Text(
                _todayLabel,
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String get _headerTargetPillText {
    final cm = _currentMonthTarget;
    if (cm == null) return 'Monthly Target';
    final month = (cm['month_label'] ?? 'This Month').toString();
    final pct = ((cm['overall_pct'] as num?)?.toDouble() ?? 0).toStringAsFixed(0);
    final salary = (cm['target_salary'] as num?)?.toDouble() ?? 0;
    final salPart = salary > 0 ? ' • ${formatIndianAmount(salary)} Salary' : '';
    return ApiClient.isPrimaryAdmin
        ? 'Team $month: $pct%$salPart'
        : '$month Target: $pct%$salPart';
  }

  bool get _isAdminUser {
    final role = (widget.user?['role'] ?? ApiClient.currentUserRole ?? '')
        .toString()
        .trim()
        .toLowerCase();
    return ApiClient.isPrimaryAdmin || role == 'admin';
  }

  String get _loggedInEmployeeName {
    final myEmail = _displayEmail.toLowerCase();
    final myId = (widget.user?['id'] ?? ApiClient.currentUserId ?? '').toString().trim();
    for (final emp in _crmEmployees) {
      final empEmail = (emp['email'] ?? '').toString().trim().toLowerCase();
      final empId = (emp['id'] ?? '').toString().trim();
      if ((myEmail.isNotEmpty && empEmail == myEmail) ||
          (myId.isNotEmpty && empId == myId)) {
        final matchedName = (emp['name'] ?? '').toString().trim();
        if (matchedName.isNotEmpty) return matchedName;
      }
    }
    return _displayName;
  }

  Widget _buildSidebarTeamPanel() {
    if (!_isAdminUser) {
      final empName = _loggedInEmployeeName;
      return Container(
        width: double.infinity,
        color: PolicyPalette.subtleSurface,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: AppTheme.royalGold.withOpacity(0.14),
              child: Text(
                empName.isNotEmpty ? empName[0].toUpperCase() : 'E',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.royalGold,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                empName,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }

    final myEmail = _displayEmail.toLowerCase();
    return Container(
      color: PolicyPalette.subtleSurface,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _teamPanelExpanded = !_teamPanelExpanded),
            child: Row(
              children: [
                const Icon(Icons.groups_outlined, size: 15, color: PolicyPalette.primaryFg),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'CRM TEAM (${_crmEmployees.length})',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: PolicyPalette.primaryFg,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                Icon(
                  _teamPanelExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
              ],
            ),
          ),
          if (_teamPanelExpanded) ...[
            const SizedBox(height: 6),
            if (_crmEmployees.isEmpty)
              Text(
                '$_displayName • ${(widget.user?['designation'] ?? 'Administrator').toString()}',
                style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                overflow: TextOverflow.ellipsis,
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 155),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _crmEmployees.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 4),
                  itemBuilder: (_, i) {
                    final emp = _crmEmployees[i];
                    final name = (emp['name'] ?? 'Employee').toString();
                    final desig = (emp['designation'] ?? 'Relationship Executive').toString();
                    final mobile = (emp['mobile'] ?? '').toString().trim();
                    final isMe = (emp['email'] ?? '').toString().toLowerCase() == myEmail;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: isMe ? PolicyPalette.primaryBg : Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isMe ? PolicyPalette.primaryBorder : PolicyPalette.cardBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 11,
                            backgroundColor: AppTheme.royalGold.withOpacity(0.14),
                            child: Text(
                              name.isNotEmpty ? name[0].toUpperCase() : 'E',
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.royalGold),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  mobile.isNotEmpty ? '$desig • $mobile' : desig,
                                  style: const TextStyle(fontSize: 10, color: AppTheme.textSecondary),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (ApiClient.isPrimaryAdmin)
                            IconButton(
                              tooltip: 'Edit Profile & Allot Mobile Number',
                              constraints: const BoxConstraints(),
                              padding: const EdgeInsets.all(2),
                              icon: const Icon(Icons.edit_outlined, size: 14, color: PolicyPalette.primaryFg),
                              onPressed: () => _showEditEmployeeDialog(emp),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildTopTargetPopup({required bool isMobile}) {
    final cm = _currentMonthTarget!;
    final monthLabel = (cm['month_label'] ?? 'Current Month').toString();
    final hasTarget = cm['has_target'] == true;
    final overallPct = (cm['overall_pct'] as num?)?.toDouble() ?? 0.0;
    final tCalls = (cm['target_calls'] as num?)?.toInt() ?? 0;
    final aCalls = (cm['achieved_calls'] as num?)?.toInt() ?? 0;
    final tLeads = (cm['target_leads'] as num?)?.toInt() ?? 0;
    final aLeads = (cm['achieved_leads'] as num?)?.toInt() ?? 0;
    final tConv = (cm['target_conversions'] as num?)?.toInt() ?? 0;
    final aConv = (cm['achieved_conversions'] as num?)?.toInt() ?? 0;
    final tAmt = (cm['target_loan_amount'] as num?)?.toDouble() ?? 0;
    final aAmt = (cm['achieved_loan_amount'] as num?)?.toDouble() ?? 0;
    final targetSalary = (cm['target_salary'] as num?)?.toDouble() ?? 0;

    return Container(
      margin: isMobile
          ? const EdgeInsets.fromLTRB(10, 6, 10, 4)
          : const EdgeInsets.fromLTRB(20, 10, 20, 4),
      padding: isMobile
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFEEF2FF), Color(0xFFECFDF5)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PolicyPalette.primaryBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withOpacity(0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.emoji_events, color: Color(0xFFD97706), size: 20),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      ApiClient.isPrimaryAdmin
                          ? '$monthLabel Team Target & Till-Date Achievement'
                          : '$monthLabel Target & Till-Date Achievement — $_displayName',
                      style: TextStyle(
                        fontSize: isMobile ? 12.5 : 13.5,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    if (hasTarget)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: PolicyPalette.primaryFg,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          '${overallPct.toStringAsFixed(1)}% Achieved Till Date',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ),
                    if (targetSalary > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppTheme.emeraldGreen,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          'Target Achievement Salary: ${formatIndianAmount(targetSalary)}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh Target Progress',
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.all(4),
                icon: const Icon(Icons.refresh, size: 17, color: AppTheme.textSecondary),
                onPressed: _loadHeaderAndTeamContext,
              ),
              if (!isMobile)
                TextButton(
                  onPressed: () => _selectTab(17),
                  child: const Text('Open Targets', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                ),
              IconButton(
                tooltip: 'Hide Popup',
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.all(4),
                icon: const Icon(Icons.close, size: 17, color: AppTheme.textSecondary),
                onPressed: () => setState(() {
                  if (isMobile) {
                    _mobileTargetPopupExpanded = false;
                  } else {
                    _showTargetPopup = false;
                  }
                }),
              ),
            ],
          ),
          if (isMobile) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  setState(() => _mobileTargetPopupExpanded = false);
                  _selectTab(17);
                },
                icon: const Icon(Icons.open_in_new, size: 13),
                label: const Text('Open Targets', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (!hasTarget)
            const Text(
              'No target assigned for the current month yet. Admin can assign monthly targets & salary rewards in Employee Targets.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            )
          else ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (overallPct / 100.0).clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: Colors.white,
                valueColor: AlwaysStoppedAnimation<Color>(
                  overallPct >= 80 ? AppTheme.emeraldGreen : AppTheme.royalGold,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _popupMetricChip(Icons.call_outlined, 'Calls: $aCalls / $tCalls'),
                _popupMetricChip(Icons.people_outline, 'Leads: $aLeads / $tLeads'),
                _popupMetricChip(Icons.check_circle_outline, 'Conversions: $aConv / $tConv'),
                _popupMetricChip(Icons.currency_rupee, 'Volume: ${formatIndianAmount(aAmt)} / ${formatIndianAmount(tAmt)}'),
              ],
            ),
            if (ApiClient.isPrimaryAdmin && _teamTargetSnapshots.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: _teamTargetSnapshots.map((emp) {
                  final empMonth = (emp['current_month'] is Map)
                      ? (emp['current_month'] as Map).cast<String, dynamic>()
                      : const <String, dynamic>{};
                  final pct = ((empMonth['overall_pct'] as num?)?.toDouble() ?? 0).toStringAsFixed(0);
                  final sal = (empMonth['target_salary'] as num?)?.toDouble() ?? 0;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: PolicyPalette.cardBorder),
                    ),
                    child: Text(
                      '${emp['name']}: $pct%${sal > 0 ? ' (${formatIndianAmount(sal)})' : ''}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _popupMetricChip(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: PolicyPalette.primaryFg),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
      ],
    );
  }
}
