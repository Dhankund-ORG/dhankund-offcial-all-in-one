import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'dart:io' as io;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shimmer/shimmer.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:my_flutter_app/services/api_service.dart';
import 'package:my_flutter_app/services/app_locale_controller.dart';
import 'package:my_flutter_app/services/auth_service.dart';
import 'package:my_flutter_app/services/cloudflare_r2_service.dart';
import 'package:my_flutter_app/services/push_notification_service.dart';
import 'package:my_flutter_app/presentation/shared/ai_loan_chatbot_sheet.dart';
import 'package:my_flutter_app/presentation/shared/my_profile_screen.dart';
import 'package:my_flutter_app/presentation/shared/notifications_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/banker_policy_upload_screen.dart';
import 'package:my_flutter_app/presentation/partner_app/refer_friend_form_screen.dart';
import 'package:my_flutter_app/presentation/partner_app/referral_dashboard_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/status_stories_widget.dart';
import 'package:my_flutter_app/presentation/shared/my_loan_dashboard_screen.dart';
import 'package:my_flutter_app/presentation/shared/my_earnings_screen.dart';

class NewHomeScreen extends StatefulWidget {
  const NewHomeScreen({super.key});
  @override
  State<NewHomeScreen> createState() => _NewHomeScreenState();
}

class _NewHomeScreenState extends State<NewHomeScreen> {
  int _selectedIndex = 0;
  String _userRole = 'Discover';
  bool _isRoleLoading = true;
  Map<String, dynamic> _currentUserProfile = {};
  List<Map<String, dynamic>> _statuses = [];
  List<Map<String, dynamic>> _newsFeed = [];
  List<Map<String, dynamic>> _announcements = [];
  bool _isAdmin = false;
  bool _isSocialLoading = true;
  int _notificationBadgeCount = 0;
  final _api = ApiService();

  @override
  void initState() {
    super.initState();
    _detectUserRole();
    _initNotifications();
  }

  Future<void> _initNotifications() async {
    PushNotificationService.onForegroundNotification = (title, body, data) {
      if (!mounted) return;
      _refreshNotificationBadge();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF093A7A),
          duration: const Duration(seconds: 5),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
              if (body.isNotEmpty)
                Text(body, style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
            ],
          ),
          action: SnackBarAction(
            label: 'OPEN',
            textColor: const Color(0xFFF1A00E),
            onPressed: () => _handleNotificationRoute(data['action_route']?.toString()),
          ),
        ),
      );
    };
    PushNotificationService.onNotificationTap = (data) {
      if (!mounted) return;
      _handleNotificationRoute(data['action_route']?.toString());
    };
    await PushNotificationService.syncDeviceToken();
    await _refreshNotificationBadge();
  }

  void _handleNotificationRoute(String? route) {
    final r = (route ?? '').trim();
    if (r == '/banker/upload-policy') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BankerPolicyUploadScreen(initialProfile: _currentUserProfile),
        ),
      ).then((_) => _refreshNotificationBadge());
    } else if (r == '/profile/kyc-bank') {
      setState(() => _selectedIndex = 4);
    } else {
      _openNotificationsScreen();
    }
  }

  Future<void> _refreshNotificationBadge() async {
    try {
      final bundle = await _api.fetchNotifications(limit: 20);
      if (!mounted) return;
      final unread = (bundle['unreadCount'] as num?)?.toInt() ?? 0;
      final pending = (bundle['pendingActions'] is List)
          ? (bundle['pendingActions'] as List).length
          : 0;
      setState(() {
        _notificationBadgeCount = unread > 0 ? unread : pending;
      });
    } catch (_) {}
  }

  void _openNotificationsScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(
          userProfile: _currentUserProfile,
          onOpenProfile: () {
            if (mounted) setState(() => _selectedIndex = 4);
          },
        ),
      ),
    ).then((_) => _refreshNotificationBadge());
  }

  Future<void> _detectUserRole() async {
    try {
      final p = await _api.fetchMyProfile();
      final role = (p['role'] ?? '').toString();
      final roleL = role.toLowerCase();
      if (!mounted) return;
      setState(() {
        _currentUserProfile = p;
        _userRole = role.isEmpty ? 'Customer' : role;
        _isAdmin = roleL == 'admin' || roleL == 'staff';
        _isRoleLoading = false;
      });
      _refreshAnnouncements();
    } catch (e) {
      if (mounted) {
        setState(() => _isRoleLoading = false);
        _refreshAnnouncements();
      }
    }
  }

  Future<void> _refreshSocial() async {
    if (_newsFeed.isEmpty) setState(() => _isSocialLoading = true);
    try {
      final results = await Future.wait([
        _api.fetchStatuses(),
        _api.fetchNewsFeed(),
      ]);
      if (mounted) setState(() { _statuses = results[0]; _newsFeed = results[1]; _isSocialLoading = false; });
    } catch (_) {
      if (mounted) setState(() => _isSocialLoading = false);
    }
  }
  Future<void> _refreshAnnouncements() async {
    try {
      final posts = await _api.fetchAdminPosts();
      if (mounted) setState(() => _announcements = posts);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocaleController.current,
      builder: (context, _, __) => Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white, elevation: 0,
        title: Text(
          _selectedIndex == 0 || _selectedIndex == 2
              ? AppLocaleController.tr('app_name')
              : _selectedIndex == 1
                  ? AppLocaleController.tr('my_referrals')
                  : _selectedIndex == 3
                      ? AppLocaleController.tr('my_earnings')
                      : AppLocaleController.tr('my_profile'),
          style: const TextStyle(color: Color(0xFF093A7A), fontWeight: FontWeight.bold, fontSize: 24, letterSpacing: -0.5),
        ),
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: AppLocaleController.tr('notifications'),
                icon: const Icon(Icons.notifications_outlined, color: Color(0xFF093A7A), size: 26),
                onPressed: _openNotificationsScreen,
              ),
              if (_notificationBadgeCount > 0)
                Positioned(
                  right: 7,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD63031),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                    child: Text(
                      _notificationBadgeCount > 9 ? '9+' : '$_notificationBadgeCount',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
          if (_selectedIndex != 4) ...[
            const SizedBox(width: 4),
            InkWell(onTap: () => setState(() => _selectedIndex = 4), borderRadius: BorderRadius.circular(18), child: CircleAvatar(radius: 18, backgroundColor: const Color(0xFF093A7A), backgroundImage: _currentUserProfile['profilePictureUrl'] != null ? NetworkImage(_currentUserProfile['profilePictureUrl']) : null, child: _currentUserProfile['profilePictureUrl'] == null ? const Icon(Icons.person, color: Colors.white, size: 20) : null)),
            const SizedBox(width: 14),
          ] else
            const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          IndexedStack(
            index: _selectedIndex,
            children: [
              MyLoanDashboardScreen(userRole: _userRole == 'Discover' ? null : _userRole),
              const ReferralDashboardScreen(),
              DefaultTabController(length: 2, child: Column(children: [
                _buildStatusBar(),
                Container(
                  color: Colors.white,
                  child: TabBar(
                    indicatorColor: const Color(0xFF093A7A),
                    labelColor: const Color(0xFF093A7A),
                    unselectedLabelColor: Colors.grey,
                    labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    tabs: [
                      Tab(text: AppLocaleController.tr('social_wall')),
                      Tab(text: AppLocaleController.tr('announcements')),
                    ],
                  ),
                ),
                Expanded(child: TabBarView(children: [_buildSocialWallFeedTab(), _buildAnnouncementsTab()])),
              ])),
              const MyEarningsScreen(),
              MyProfileScreen(onProfileUpdated: _detectUserRole),
            ],
          ),
          // Small circular AI Loan Chatbot popup right above the My Profile tab at bottom-right
          Positioned(
            right: 14,
            bottom: _selectedIndex == 0 ? 12 : 76,
            child: Tooltip(
              message: AppLocaleController.tr('ai_assistant'),
              child: Material(
                color: Colors.transparent,
                elevation: 6,
                shape: const CircleBorder(),
                shadowColor: const Color(0xFF093A7A).withOpacity(0.45),
                child: InkWell(
                  key: const Key('ai_chatbot_fab'),
                  customBorder: const CircleBorder(),
                  onTap: () => AiLoanChatbotSheet.show(context),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF093A7A), Color(0xFF2563EB)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(Icons.smart_toy_rounded, color: Colors.white, size: 22),
                        Positioned(
                          right: 6,
                          top: 6,
                          child: Icon(Icons.auto_awesome, color: Color(0xFFFDE047), size: 11),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: _selectedIndex == 0 ? null : (_isAdmin && _selectedIndex == 2
        ? FloatingActionButton.extended(onPressed: () => _showAddAdminPostDialog(context), backgroundColor: const Color(0xFF093A7A), icon: const Icon(Icons.campaign, color: Colors.white), label: Text(AppLocaleController.tr('add_announcement'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))
        : FloatingActionButton.extended(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ReferFriendFormScreen())), backgroundColor: const Color(0xFF093A7A), icon: const Icon(Icons.add, color: Colors.white), label: Text(AppLocaleController.tr('refer_a_lead'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex, onTap: (i) { setState(() => _selectedIndex = i); if (i == 2) { _refreshSocial(); _refreshAnnouncements(); } },
        selectedItemColor: const Color(0xFF093A7A), unselectedItemColor: const Color(0xFF94A3B8), type: BottomNavigationBarType.fixed,
        items: [
          BottomNavigationBarItem(icon: const Icon(Icons.account_balance_outlined), label: AppLocaleController.tr('my_loan')),
          BottomNavigationBarItem(icon: const Icon(Icons.group_add_outlined), label: AppLocaleController.tr('my_referral')),
          BottomNavigationBarItem(icon: const Icon(Icons.feed_outlined), label: AppLocaleController.tr('news_feed')),
          BottomNavigationBarItem(icon: const Icon(Icons.account_balance_wallet_outlined), label: AppLocaleController.tr('my_earnings')),
          BottomNavigationBarItem(icon: const Icon(Icons.person_outline), label: AppLocaleController.tr('my_profile')),
        ],
      ),
      ),
    );
  }

  void _openAddStatusDialog(String myUid) {
    showDialog(
      context: context,
      builder: (context) => AddStatusDialog(
        userProfile: _currentUserProfile,
        uid: myUid,
        onStatusAdded: _refreshSocial,
      ),
    );
  }

  void _openMyStatusViewer(List<Map<String, dynamic>> myStatuses, String myUid) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Status',
      barrierColor: Colors.black,
      pageBuilder: (context, _, __) => StatusViewerDialog(
        userName: (_currentUserProfile['name'] ?? 'Me').toString(),
        userRole: (_currentUserProfile['role'] ?? 'User').toString(),
        userCompany: (_currentUserProfile['company'] ?? '').toString(),
        statuses: myStatuses,
        currentUid: myUid,
        onDeleted: _refreshSocial,
        onAddMore: () => _openAddStatusDialog(myUid),
      ),
    );
  }

  Widget _buildStatusBar() {
    final myUid = ApiClient.currentUserId ?? '';
    final oneDayAgo = DateTime.now().subtract(const Duration(hours: 24));
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (var s in _statuses) {
      final ts = s['timestamp'];
      DateTime? dt;
      if (ts != null) { try { dt = DateTime.parse(ts.toString()); } catch (_) {} }
      if (dt != null && dt.isBefore(oneDayAgo)) continue;
      final uid = (s['uid'] ?? '').toString();
      grouped.putIfAbsent(uid, () => []).add(s);
    }
    final myStatuses = grouped[myUid] ?? [];
    final hasMyStatus = myStatuses.isNotEmpty;
    final otherUids = grouped.keys.where((u) => u != myUid).toList();
    return Container(height: 122, padding: const EdgeInsets.symmetric(vertical: 8), decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Color(0xFFEFEFEF), width: 1))), child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
      StatusCircle(label: AppLocaleController.tr('my_status'), hasActiveStatus: hasMyStatus, isMe: true, profilePictureUrl: _currentUserProfile['profilePictureUrl'], onTap: () {
        if (hasMyStatus) {
          showModalBottomSheet(
            context: context,
            backgroundColor: Colors.white,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
            builder: (ctx) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.play_circle_outline, color: Color(0xFF093A7A)),
                      title: Text(
                        AppLocaleController.pick(
                          'View My Status (${myStatuses.length})',
                          'मेरा स्टेटस देखें (${myStatuses.length})',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openMyStatusViewer(myStatuses, myUid);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.add_circle_outline, color: Color(0xFF27AE60)),
                      title: Text(
                        AppLocaleController.pick(
                          'Add Another Status (Text or Photo)',
                          'नया स्टेटस जोड़ें (टेक्स्ट या फ़ोटो)',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openAddStatusDialog(myUid);
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        } else {
          _openAddStatusDialog(myUid);
        }
      }),
      ...otherUids.map((uid) {
        final list = grouped[uid]!;
        final first = list.first;
        return StatusCircle(label: (first['name'] ?? 'User').toString(), hasActiveStatus: true, isMe: false, profilePictureUrl: first['profilePictureUrl'], onTap: () => showGeneralDialog(context: context, barrierDismissible: true, barrierLabel: 'Status', barrierColor: Colors.black, pageBuilder: (context, _, __) => StatusViewerDialog(userName: (first['name'] ?? 'User').toString(), userRole: (first['role'] ?? 'Partner').toString(), userCompany: (first['company'] ?? '').toString(), statuses: list, currentUid: myUid)));
      }),
    ]));
  }

  Widget _buildAnnouncementsTab() {
    if (_isRoleLoading && _announcements.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      color: const Color(0xFF093A7A),
      onRefresh: _refreshAnnouncements,
      child: _announcements.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 200),
                Center(
                  child: Column(
                    children: [
                      Icon(Icons.campaign_outlined, size: 64, color: Colors.grey[300]),
                      const SizedBox(height: 16),
                      Text(
                        'No announcements from Admin yet',
                        style: TextStyle(color: Colors.grey[500], fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: _announcements.length,
              itemBuilder: (context, index) {
                final data = _announcements[index];
                return _buildAdminPostCard(context, data, (data['id'] ?? '').toString());
              },
            ),
    );
  }

  Widget _buildAdminPostCard(BuildContext context, Map<String, dynamic> data, String docId) {
    final title = data['title'] ?? 'Announcement';
    final content = data['content'] ?? '';
    final imageUrl = data['imageUrl'] as String?;
    final authorName = data['name'] ?? 'Admin';
    final timestamp = data['timestamp'];
    String dateStr = 'Just now';
    if (timestamp != null) { try { final dt = DateTime.parse(timestamp.toString()); dateStr = '${dt.day}/${dt.month}/${dt.year}'; } catch (_) {} }
    return Container(margin: const EdgeInsets.only(bottom: 8), decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Color(0xFFEFEFEF), width: 1))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 8), child: Row(children: [
        const CircleAvatar(radius: 20, backgroundColor: Color(0xFF093A7A), child: Icon(Icons.campaign, color: Colors.white, size: 20)),
        const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(authorName.toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)), Text('Admin Announcement • $dateStr', style: const TextStyle(color: Colors.grey, fontSize: 12))])),
        if (_isAdmin)
          IconButton(
            icon: const Icon(Icons.more_horiz, color: Colors.grey),
            tooltip: 'Delete announcement',
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final confirm = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Delete Announcement'),
                  content: const Text('Are you sure you want to delete this announcement?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                    TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
                  ],
                ),
              );
              if (confirm != true) return;
              try {
                await _api.deleteAdminPost(docId);
                if (!mounted) return;
                messenger.showSnackBar(const SnackBar(content: Text('Announcement deleted.')));
                _refreshAnnouncements();
              } catch (e) {
                if (!mounted) return;
                messenger.showSnackBar(SnackBar(content: Text('Could not delete announcement. ${friendlyErrorMessage(e)}')));
              }
            },
          ),
      ])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title.toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1A1D1F))), const SizedBox(height: 4), ExpandableText(text: content.toString())])),
      const SizedBox(height: 8),
      if (imageUrl != null && imageUrl.isNotEmpty)
        GestureDetector(
          onTap: () => _viewFullPostImage(context, imageUrl.toString()),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 450),
            color: const Color(0xFFF8F9FA),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: CachedNetworkImage(
                imageUrl: imageUrl,
                width: double.infinity,
                fit: BoxFit.contain,
                memCacheWidth: 1080,
                placeholder: (context, url) => Shimmer.fromColors(
                  baseColor: Colors.grey[200]!,
                  highlightColor: Colors.grey[100]!,
                  child: Container(height: 250, color: Colors.white),
                ),
                errorWidget: (context, url, error) => const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      const SizedBox(height: 8),
    ]));
  }

  Widget _buildSocialWallFeedTab() {
    if (_newsFeed.isEmpty && _statuses.isEmpty && !_isSocialLoading) { _refreshSocial(); }
    final myUid = ApiClient.currentUserId ?? '';
    return RefreshIndicator(color: const Color(0xFF093A7A), onRefresh: _refreshSocial, child: _isSocialLoading
      ? ListView.builder(padding: const EdgeInsets.symmetric(vertical: 8), itemCount: 4, itemBuilder: (context, index) {
          if (index == 0) return _buildCreatePostHeader();
          return Shimmer.fromColors(baseColor: Colors.grey[200]!, highlightColor: Colors.grey[100]!, child: Container(margin: const EdgeInsets.only(bottom: 24, left: 16, right: 16), height: 350, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20))));
        })
      : _newsFeed.isEmpty
      ? ListView(children: [_buildCreatePostHeader(), const SizedBox(height: 100), Center(child: Column(children: [Icon(Icons.feed_outlined, size: 64, color: Colors.grey[300]), const SizedBox(height: 16), const Text('No posts on the Social Wall yet. Be the first to share!', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 16))]))])
      : ListView.builder(padding: const EdgeInsets.symmetric(vertical: 8), itemCount: _newsFeed.length + 1, itemBuilder: (context, index) {
          if (index == 0) return _buildCreatePostHeader();
          final postIndex = index - 1;
          return _buildSocialPostCard(context, _newsFeed[postIndex], (_newsFeed[postIndex]['id'] ?? '').toString(), myUid);
        })
    );
  }

  Widget _buildCreatePostHeader() {
    final name = _currentUserProfile['name'] ?? 'User';
    final profilePic = _currentUserProfile['profilePictureUrl'];
    return Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(16), decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Color(0xFFEFEFEF), width: 1))), child: Column(children: [
      Row(children: [
        InkWell(onTap: () => setState(() => _selectedIndex = 4), borderRadius: BorderRadius.circular(22), child: CircleAvatar(radius: 22, backgroundColor: const Color(0xFF093A7A).withOpacity(0.1), backgroundImage: profilePic != null ? CachedNetworkImageProvider(profilePic) : null, child: profilePic == null ? const Icon(Icons.person, color: Color(0xFF093A7A)) : null)),
        const SizedBox(width: 12), Expanded(child: InkWell(onTap: () => _showCreatePostDialog(context, startWithImage: false), borderRadius: BorderRadius.circular(25), child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), decoration: BoxDecoration(color: const Color(0xFFF5F7FA), borderRadius: BorderRadius.circular(25)), child: Text("What's on your mind, $name?", style: TextStyle(color: Colors.grey[600], fontSize: 14, fontWeight: FontWeight.w500))))),
      ]),
      const SizedBox(height: 16), const Divider(height: 1, thickness: 0.5), const SizedBox(height: 12),
      InkWell(onTap: () => _showCreatePostDialog(context, startWithImage: true), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.photo_library, color: Colors.green, size: 22), const SizedBox(width: 8), Text('Share a Photo', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.grey[700], fontSize: 14))])),
    ]));
  }

  void _showCreatePostDialog(BuildContext context, {bool startWithImage = false}) {
    showDialog(context: context, builder: (context) => CreatePostDialog(userProfile: _currentUserProfile, userRole: _userRole, startWithImage: startWithImage, onPosted: _refreshSocial));
  }

  void _showAddAdminPostDialog(BuildContext context) {
    showDialog(context: context, builder: (context) => AddAdminPostDialog(onPosted: _refreshAnnouncements));
  }

  Widget _buildSocialPostCard(BuildContext context, Map<String, dynamic> data, String docId, String myUid) {
    final authorName = data['name'] ?? 'User';
    final authorRole = data['role'] ?? 'Partner';
    final authorCompany = data['company'] ?? 'Independent';
    final profilePic = data['profilePictureUrl'];
    final content = data['content'] ?? '';
    final imageUrl = data['imageUrl'];
    final timestamp = data['timestamp'];
    final likes = List<String>.from((data['likes'] ?? []).map((e) => e.toString()));
    final comments = List<dynamic>.from(data['comments'] ?? []);
    final authorMobile = (data['mobile'] ?? '').toString();
    final isLiked = likes.contains(myUid);
    final postUid = (data['uid'] ?? '').toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFEFEFEF), width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                InkWell(
                  onTap: () {
                    if (postUid == myUid) setState(() => _selectedIndex = 4);
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: const Color(0xFF093A7A).withOpacity(0.1),
                    backgroundImage: profilePic != null ? CachedNetworkImageProvider(profilePic) : null,
                    child: profilePic == null ? const Icon(Icons.person, color: Color(0xFF093A7A), size: 20) : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(authorName.toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      Text('$authorRole • $authorCompany • ${_formatPostTime(timestamp)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                ),
                if (authorMobile.isNotEmpty && postUid != myUid)
                  IconButton(
                    icon: const Icon(Icons.chat_bubble, color: Color(0xFF27AE60), size: 20),
                    tooltip: 'WhatsApp Author',
                    onPressed: () => _contactAuthor(context, authorMobile, authorName.toString()),
                  ),
                if (postUid == myUid || _isAdmin)
                  IconButton(
                    icon: const Icon(Icons.more_horiz, color: Colors.grey),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Delete Post'),
                          content: const Text('Are you sure you want to delete this post?'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        setState(() => _newsFeed.removeWhere((item) => (item['id'] ?? '').toString() == docId));
                        try {
                          await _api.deleteNewsFeedPost(docId);
                        } catch (e) {
                          if (!mounted) return;
                          messenger.showSnackBar(SnackBar(content: Text('Could not delete post. ${friendlyErrorMessage(e)}')));
                          _refreshSocial();
                        }
                      }
                    },
                  ),
              ],
            ),
          ),
          if (content.toString().isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: ExpandableText(text: content.toString()),
            ),
          const SizedBox(height: 8),
          if (imageUrl != null && imageUrl.toString().isNotEmpty)
            GestureDetector(
              onTap: () => _viewFullPostImage(context, imageUrl.toString()),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 480),
                color: const Color(0xFFF8F9FA),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: CachedNetworkImage(
                    imageUrl: imageUrl.toString(),
                    width: double.infinity,
                    fit: BoxFit.contain,
                    memCacheWidth: 1080,
                    placeholder: (context, url) => Shimmer.fromColors(
                      baseColor: Colors.grey[200]!,
                      highlightColor: Colors.grey[100]!,
                      child: Container(height: 250, color: Colors.white),
                    ),
                    errorWidget: (context, url, error) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (likes.isNotEmpty || comments.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  if (likes.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(color: Color(0xFFE0245E), shape: BoxShape.circle),
                      child: const Icon(Icons.favorite, color: Colors.white, size: 11),
                    ),
                    const SizedBox(width: 6),
                    Text('${likes.length}', style: TextStyle(color: Colors.grey[700], fontSize: 13, fontWeight: FontWeight.bold)),
                  ],
                  const Spacer(),
                  if (comments.isNotEmpty)
                    InkWell(
                      onTap: () => _openCommentsModal(context, docId, data),
                      child: Text('${comments.length} Comments', style: TextStyle(color: Colors.grey[600], fontSize: 12, fontWeight: FontWeight.w500)),
                    ),
                ],
              ),
            ),
          const Divider(height: 1, thickness: 0.5, color: Color(0xFFEFEFEF)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Love reaction
                Expanded(
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        final l = List<dynamic>.from(data['likes'] ?? []);
                        if (isLiked) {
                          l.remove(myUid);
                        } else {
                          l.add(myUid);
                        }
                        data['likes'] = l;
                      });
                      _api.toggleNewsFeedLike(docId).catchError((_) {
                        setState(() {
                          final l = List<dynamic>.from(data['likes'] ?? []);
                          if (isLiked) {
                            l.add(myUid);
                          } else {
                            l.remove(myUid);
                          }
                          data['likes'] = l;
                        });
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isLiked ? Icons.favorite : Icons.favorite_border,
                            color: isLiked ? const Color(0xFFE0245E) : Colors.grey[600],
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Love',
                            style: TextStyle(
                              color: isLiked ? const Color(0xFFE0245E) : Colors.grey[700],
                              fontWeight: isLiked ? FontWeight.bold : FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Comment
                Expanded(
                  child: InkWell(
                    onTap: () => _openCommentsModal(context, docId, data),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.mode_comment_outlined, color: Colors.grey[600], size: 19),
                          const SizedBox(width: 6),
                          Text(
                            comments.isNotEmpty ? 'Comment (${comments.length})' : 'Comment',
                            style: TextStyle(color: Colors.grey[700], fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Share
                Expanded(
                  child: InkWell(
                    onTap: () => _sharePost(context, data),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.share_outlined, color: Colors.grey[600], size: 19),
                          const SizedBox(width: 6),
                          Text(
                            'Share',
                            style: TextStyle(color: Colors.grey[700], fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openCommentsModal(BuildContext context, String docId, Map<String, dynamic> postData) {
    final TextEditingController commentCtrl = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final comments = List<Map<String, dynamic>>.from((postData['comments'] ?? []).map((e) => Map<String, dynamic>.from(e)));
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: Container(
              height: MediaQuery.of(context).size.height * 0.65,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2))),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Comments (${comments.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                    ],
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: comments.isEmpty
                        ? const Center(child: Text('No comments yet. Be the first to comment!', style: TextStyle(color: Colors.grey)))
                        : ListView.builder(
                            itemCount: comments.length,
                            itemBuilder: (context, idx) {
                              final c = comments[idx];
                              final cName = c['name'] ?? 'User';
                              final cText = c['text'] ?? '';
                              final cRole = c['role'] ?? 'Partner';
                              final cPic = c['profilePictureUrl'];
                              final cTime = _formatPostTime(c['timestamp']);
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                      radius: 16,
                                      backgroundColor: const Color(0xFF093A7A).withOpacity(0.1),
                                      backgroundImage: cPic != null ? CachedNetworkImageProvider(cPic) : null,
                                      child: cPic == null ? const Icon(Icons.person, color: Color(0xFF093A7A), size: 16) : null,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(color: const Color(0xFFF5F7FA), borderRadius: BorderRadius.circular(12)),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Text(cName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                                Text(cTime, style: const TextStyle(color: Colors.grey, fontSize: 10)),
                                              ],
                                            ),
                                            Text(cRole, style: const TextStyle(color: Colors.grey, fontSize: 10)),
                                            const SizedBox(height: 4),
                                            Text(cText, style: const TextStyle(fontSize: 13, color: Colors.black87)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: commentCtrl,
                            decoration: InputDecoration(
                              hintText: 'Write a comment...',
                              hintStyle: const TextStyle(fontSize: 13),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              filled: true,
                              fillColor: const Color(0xFFF5F7FA),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: isSubmitting
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.send, color: Color(0xFF093A7A)),
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  final text = commentCtrl.text.trim();
                                  if (text.isEmpty) return;
                                  setModalState(() => isSubmitting = true);
                                  try {
                                    final res = await _api.addNewsFeedComment(docId, text);
                                    commentCtrl.clear();
                                    final newComment = res['comment'];
                                    if (newComment != null) {
                                      final currentComments = List<dynamic>.from(postData['comments'] ?? []);
                                      currentComments.add(newComment);
                                      setState(() {
                                        postData['comments'] = currentComments;
                                      });
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to add comment: $e')));
                                    }
                                  } finally {
                                    setModalState(() => isSubmitting = false);
                                  }
                                },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _sharePost(BuildContext context, Map<String, dynamic> data) {
    final authorName = data['name'] ?? 'User';
    final content = data['content'] ?? '';
    final imageUrl = data['imageUrl'] as String?;
    final shareText = "Dhankund Social Wall Post by $authorName:\n\n$content" +
        (imageUrl != null && imageUrl.isNotEmpty ? "\n\nPhoto: $imageUrl" : "") +
        "\n\nDownload Dhankund App: https://dhankund.com";

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 16),
              const Text('Share Post', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(color: Color(0xFF25D366), shape: BoxShape.circle),
                  child: const Icon(Icons.chat, color: Colors.white, size: 20),
                ),
                title: const Text('Share via WhatsApp', style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('Send this post directly to WhatsApp contacts or groups'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final encoded = Uri.encodeComponent(shareText);
                  final uri = Uri.parse("https://wa.me/?text=$encoded");
                  try {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open WhatsApp')));
                    }
                  }
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: const Color(0xFF093A7A).withOpacity(0.1), shape: BoxShape.circle),
                  child: const Icon(Icons.copy, color: Color(0xFF093A7A), size: 20),
                ),
                title: const Text('Copy Post Text & Link', style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('Copy to clipboard to share anywhere'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Clipboard.setData(ClipboardData(text: shareText));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Post copied to clipboard!')));
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _contactAuthor(BuildContext context, String mobile, String name) async {
    String cleanNumber = mobile.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanNumber.length == 10) cleanNumber = '91$cleanNumber';
    final text = Uri.encodeComponent("Hello $name, I saw your post on Dhankund Feed!");
    final Uri whatsappUri = Uri.parse("https://wa.me/$cleanNumber?text=$text");
    try { await launchUrl(whatsappUri, mode: LaunchMode.externalApplication); } catch (e) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open WhatsApp. Please try again.'))); }
  }

  void _viewFullPostImage(BuildContext context, String imageUrl) {
    showDialog(context: context, builder: (context) => Dialog(backgroundColor: Colors.transparent, insetPadding: const EdgeInsets.all(12), child: InteractiveViewer(child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.network(imageUrl, fit: BoxFit.contain)))));
  }

  String _formatPostTime(dynamic timestamp) {
    if (timestamp == null) return 'Just now';
    DateTime dateTime;
    try { dateTime = DateTime.parse(timestamp.toString()); } catch (_) { return 'Just now'; }
    final diff = DateTime.now().difference(dateTime);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dateTime.day}/${dateTime.month}/${dateTime.year}';
  }
}

class AddAdminPostDialog extends StatefulWidget {
  final VoidCallback? onPosted;
  const AddAdminPostDialog({super.key, this.onPosted});
  @override
  State<AddAdminPostDialog> createState() => _AddAdminPostDialogState();
}

class _AddAdminPostDialogState extends State<AddAdminPostDialog> {
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  String? _uploadedImageUrl;
  bool _isUploadingImage = false;
  bool _isSaving = false;
  final _api = ApiService();

  @override
  void dispose() { _titleController.dispose(); _contentController.dispose(); super.dispose(); }

  Future<void> _pickAndUploadImage() async {
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file != null) {
        setState(() => _isUploadingImage = true);
        final extension = file.extension ?? 'jpg';
        final bytes = await file.readAsBytes();
        final url = await CloudflareR2Service().uploadFile(bytes: bytes, folderPath: 'admin_posts_images', extension: extension);
        setState(() { _uploadedImageUrl = url; _isUploadingImage = false; });
      }
    } catch (e) { setState(() => _isUploadingImage = false); if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to upload image. ' + friendlyErrorMessage(e)))); }
  }

  Future<void> _savePost() async {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    if (title.isEmpty || content.isEmpty) return;
    setState(() => _isSaving = true);
    try {
      await _api.createAdminPost(title: title, content: content, imageUrl: _uploadedImageUrl);
      if (mounted) { Navigator.pop(context); widget.onPosted?.call(); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Announcement posted successfully!'))); }
    } catch (e) { if (mounted) { setState(() => _isSaving = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to save announcement. ' + friendlyErrorMessage(e)))); } }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)), child: Padding(padding: const EdgeInsets.all(20), child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('New Admin Announcement', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF093A7A))),
      const SizedBox(height: 16),
      TextField(controller: _titleController, decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: _contentController, maxLines: 4, decoration: const InputDecoration(labelText: 'Content', border: OutlineInputBorder())),
      const SizedBox(height: 16),
      if (_isUploadingImage) const Center(child: CircularProgressIndicator())
      else if (_uploadedImageUrl != null) Column(children: [ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(_uploadedImageUrl!, height: 100, fit: BoxFit.cover)), TextButton(onPressed: _pickAndUploadImage, child: const Text('Change Image'))])
      else OutlinedButton.icon(onPressed: _pickAndUploadImage, icon: const Icon(Icons.add_a_photo), label: const Text('Add Banner Image (Optional)')),
      const SizedBox(height: 24),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), const SizedBox(width: 12), ElevatedButton(onPressed: _isSaving ? null : _savePost, style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF093A7A)), child: _isSaving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white)) : const Text('Publish', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))]),
    ]))));
  }
}

class CreatePostDialog extends StatefulWidget {
  final Map<String, dynamic> userProfile;
  final String userRole;
  final bool startWithImage;
  final VoidCallback? onPosted;
  const CreatePostDialog({super.key, required this.userProfile, required this.userRole, required this.startWithImage, this.onPosted});
  @override
  State<CreatePostDialog> createState() => _CreatePostDialogState();
}

class _CreatePostDialogState extends State<CreatePostDialog> {
  final _contentController = TextEditingController();
  PlatformFile? _selectedFile;
  Uint8List? _selectedBytes;
  bool _isSaving = false;
  final _api = ApiService();

  @override
  void initState() { super.initState(); if (widget.startWithImage) { WidgetsBinding.instance.addPostFrameCallback((_) => _pickImage()); } }
  @override
  void dispose() { _contentController.dispose(); super.dispose(); }

  Future<void> _pickImage() async {
    try { final file = await FilePicker.pickFile(type: FileType.image); if (file != null) { final bytes = await file.readAsBytes(); if (mounted) setState(() { _selectedFile = file; _selectedBytes = bytes; }); } } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to pick image. ' + friendlyErrorMessage(e)))); }
  }

  Future<void> _submitPost() async {
    final text = _contentController.text.trim();
    if (text.isEmpty && _selectedFile == null) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter some text or add an image'))); return; }
    setState(() => _isSaving = true);
    String? imageUrl;
    try {
      if (_selectedFile != null) {
        final extension = _selectedFile!.extension ?? 'jpg';
        final fileBytes = _selectedBytes ?? await _selectedFile!.readAsBytes();
        imageUrl = await CloudflareR2Service().uploadFile(bytes: fileBytes, folderPath: 'news_feed_images', extension: extension);
      }
      await _api.createNewsFeedPost(content: text, imageUrl: imageUrl);
      if (mounted) { Navigator.pop(context); widget.onPosted?.call(); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Post published successfully!'))); }
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to publish post. ' + friendlyErrorMessage(e)))); }
    finally { if (mounted) setState(() => _isSaving = false); }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.userProfile['name'] ?? 'User';
    final profilePic = widget.userProfile['profilePictureUrl'];
    return Dialog(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)), child: Container(padding: const EdgeInsets.all(20), width: MediaQuery.of(context).size.width * 0.9, constraints: const BoxConstraints(maxHeight: 520), child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Create Post', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF093A7A))), IconButton(icon: const Icon(Icons.close, color: Colors.grey), onPressed: () => Navigator.pop(context))]),
      const Divider(),
      Row(children: [CircleAvatar(radius: 20, backgroundColor: const Color(0xFF093A7A).withOpacity(0.1), backgroundImage: profilePic != null ? NetworkImage(profilePic) : null, child: profilePic == null ? const Icon(Icons.person, color: Color(0xFF093A7A)) : null), const SizedBox(width: 12), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name.toString(), style: const TextStyle(fontWeight: FontWeight.bold)), Text(widget.userRole, style: TextStyle(color: Colors.grey[600], fontSize: 12))])]),
      const SizedBox(height: 16),
      TextField(controller: _contentController, maxLines: 4, decoration: const InputDecoration(hintText: "What's on your mind?", border: InputBorder.none)),
      const SizedBox(height: 16),
      if (_selectedFile != null && _selectedBytes != null) Column(children: [Stack(children: [ClipRRect(borderRadius: BorderRadius.circular(10), child: kIsWeb ? Image.memory(_selectedBytes!, height: 150, width: double.infinity, fit: BoxFit.cover) : Image.file(io.File(_selectedFile!.path!), height: 150, width: double.infinity, fit: BoxFit.cover)), Positioned(right: 8, top: 8, child: GestureDetector(onTap: () => setState(() { _selectedFile = null; _selectedBytes = null; }), child: Container(decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle), padding: const EdgeInsets.all(4), child: const Icon(Icons.close, color: Colors.white, size: 18))))]), const SizedBox(height: 8)]),
      OutlinedButton.icon(onPressed: _pickImage, icon: const Icon(Icons.photo_library, color: Colors.green), label: const Text('Add Photo'), style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), foregroundColor: Colors.black87)),
      const SizedBox(height: 24),
      ElevatedButton(onPressed: _isSaving ? null : _submitPost, style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF093A7A), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), minimumSize: const Size(double.infinity, 48)), child: _isSaving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text('Post', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16))),
    ]))));
  }
}

class ExpandableText extends StatefulWidget {
  final String text;
  final int maxLines;
  const ExpandableText({super.key, required this.text, this.maxLines = 3});
  @override
  State<ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<ExpandableText> {
  bool _isExpanded = false;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, size) {
      final span = TextSpan(text: widget.text, style: const TextStyle(fontSize: 15, color: Colors.black87, height: 1.4));
      final tp = TextPainter(text: span, maxLines: widget.maxLines, textDirection: TextDirection.ltr);
      tp.layout(maxWidth: size.maxWidth);
      if (tp.didExceedMaxLines) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.text, maxLines: _isExpanded ? null : widget.maxLines, overflow: _isExpanded ? TextOverflow.visible : TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, color: Colors.black87, height: 1.4)),
          InkWell(onTap: () => setState(() => _isExpanded = !_isExpanded), child: Padding(padding: const EdgeInsets.only(top: 4, bottom: 4), child: Text(_isExpanded ? 'Show less' : 'More', style: const TextStyle(color: Color(0xFF093A7A), fontWeight: FontWeight.bold, fontSize: 14))))
        ]);
      } else {
        return Text(widget.text, style: const TextStyle(fontSize: 15, color: Colors.black87, height: 1.4));
      }
    });
  }
}
