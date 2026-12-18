import 'package:flutter/material.dart';
import '../../api_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/partner_id_badge.dart';
import '../../widgets/glass_card.dart';

class CommunityPage extends StatefulWidget {
  const CommunityPage({super.key});

  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _apiService = ApiService();

  bool _isLoading = false;
  List<Map<String, dynamic>> _adminPosts = [];
  List<Map<String, dynamic>> _newsFeed = [];
  List<Map<String, dynamic>> _statuses = [];

  // Announcement Creator Fields
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final _imageUrlController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadCommunityData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleController.dispose();
    _contentController.dispose();
    _imageUrlController.dispose();
    super.dispose();
  }

  Future<void> _loadCommunityData() async {
    setState(() => _isLoading = true);
    try {
      final posts = await _apiService.fetchAdminPosts();
      final feeds = await _apiService.fetchNewsFeed();
      final stats = await _apiService.fetchStatuses();

      setState(() {
        _adminPosts = posts;
        _newsFeed = feeds;
        _statuses = stats;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint("Error loading community data: $e");
      setState(() => _isLoading = false);
    }
  }

  Future<bool> _confirmDelete(String title, String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.obsidianMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(message, style: const TextStyle(color: AppTheme.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: AppTheme.rubyRed, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _deleteAdminPost(Map<String, dynamic> post) async {
    final id = (post['id'] ?? '').toString();
    if (id.isEmpty) return;
    final confirmed = await _confirmDelete(
      'Delete Announcement',
      'This announcement will disappear from every user\'s app. Continue?',
    );
    if (!confirmed || !mounted) return;
    setState(() => _adminPosts.removeWhere((item) => (item['id'] ?? '').toString() == id));
    try {
      await _apiService.deleteAdminPost(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Announcement deleted.'), backgroundColor: AppTheme.emeraldGreen),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Announcement could not be deleted: $e'), backgroundColor: AppTheme.rubyRed),
      );
      await _loadCommunityData();
    }
  }

  Future<void> _deleteNewsFeedPost(Map<String, dynamic> feed) async {
    final id = (feed['id'] ?? '').toString();
    if (id.isEmpty) return;
    final confirmed = await _confirmDelete(
      'Delete Timeline Post',
      'This post, including its likes and comments, will be removed for everyone. Continue?',
    );
    if (!confirmed || !mounted) return;
    setState(() => _newsFeed.removeWhere((item) => (item['id'] ?? '').toString() == id));
    try {
      await _apiService.deleteNewsFeedPost(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Timeline post deleted.'), backgroundColor: AppTheme.emeraldGreen),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Post could not be deleted: $e'), backgroundColor: AppTheme.rubyRed),
      );
      await _loadCommunityData();
    }
  }

  Future<void> _deleteStatus(Map<String, dynamic> status) async {
    final id = (status['id'] ?? '').toString();
    if (id.isEmpty) return;
    final confirmed = await _confirmDelete(
      'Delete Status',
      'This story will be removed immediately for every user. Continue?',
    );
    if (!confirmed || !mounted) return;
    setState(() => _statuses.removeWhere((item) => (item['id'] ?? '').toString() == id));
    try {
      await _apiService.deleteStatus(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Status deleted.'), backgroundColor: AppTheme.emeraldGreen),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Status could not be deleted: $e'), backgroundColor: AppTheme.rubyRed),
      );
      await _loadCommunityData();
    }
  }

  Future<void> _publishAnnouncement() async {
    if (!_formKey.currentState!.validate()) return;
    
    setState(() => _isLoading = true);
    try {
      await _apiService.createAdminPost(
        _titleController.text.trim(),
        _contentController.text.trim(),
        _imageUrlController.text.trim(),
      );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Announcement successfully published to the B2B app network!'),
          backgroundColor: AppTheme.emeraldGreen,
        ),
      );

      _titleController.clear();
      _contentController.clear();
      _imageUrlController.clear();

      await _loadCommunityData();
    } catch (e) {
      debugPrint("Error publishing: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Announcement could not be published: $e'),
          backgroundColor: AppTheme.rubyRed,
        ),
      );
      setState(() => _isLoading = false);
    }
  }

  String _initial(dynamic name) {
    final text = (name ?? '').toString().trim();
    return text.isEmpty ? 'U' : text.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Community Network & Announcements'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: ResponsiveUtils.isMobile(context),
          indicatorColor: AppTheme.royalGold,
          labelColor: AppTheme.royalGold,
          unselectedLabelColor: AppTheme.textSecondary,
          tabs: const [
            Tab(text: 'Announcements (Admin)'),
            Tab(text: 'News Feed (B2B Wall)'),
            Tab(text: 'Statuses (Stories)'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildAnnouncementsTab(),
                _buildNewsFeedTab(),
                _buildStatusesTab(),
              ],
            ),
    );
  }

  Widget _buildAnnouncementsTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 900) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: _buildAnnouncementsList(),
              ),
              const SizedBox(width: 24),
              Expanded(
                flex: 3,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(top: 16, right: 16),
                  child: _buildCreateAnnouncementForm(),
                ),
              ),
            ],
          );
        } else {
          return SingleChildScrollView(
            child: Column(
              children: [
                _buildCreateAnnouncementForm(),
                const SizedBox(height: 24),
                _buildAnnouncementsList(),
              ],
            ),
          );
        }
      },
    );
  }

  Widget _buildCreateAnnouncementForm() {
    return GlassCard(
      padding: 24.0,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Publish Broad Announcement',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.royalGold),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Announcement Title',
                hintText: 'e.g. New Commission Payout Rules',
              ),
              validator: (val) => val == null || val.isEmpty ? 'Please enter a title' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _contentController,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Content / Message Body',
                hintText: 'Enter full announcement body description here...',
              ),
              validator: (val) => val == null || val.isEmpty ? 'Please enter content' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _imageUrlController,
              decoration: const InputDecoration(
                labelText: 'Banner Image Key (R2 key or public URL)',
                hintText: 'e.g. blog/banner.jpg',
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _publishAnnouncement,
                icon: const Icon(Icons.send),
                label: const Text('Publish Announcement'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnnouncementsList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _adminPosts.length,
      itemBuilder: (context, index) {
        final post = _adminPosts[index];
        return Card(
          color: AppTheme.obsidianMedium,
          margin: const EdgeInsets.only(bottom: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: AppTheme.royalGold.withOpacity(0.2)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        post['title'] ?? 'No Title',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                    ),
                    const Text(
                      'Official Admin Broadcast',
                      style: TextStyle(color: AppTheme.royalGold, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Delete announcement',
                      onPressed: () => _deleteAdminPost(post),
                      icon: const Icon(Icons.delete_outline, color: AppTheme.rubyRed, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'By Admin',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
                const Divider(color: Colors.white10, height: 24),
                Text(
                  post['content'] ?? '',
                  style: const TextStyle(color: AppTheme.textPrimary, height: 1.5),
                ),
                const SizedBox(height: 16),
                if (post['imageUrl'] != null && post['imageUrl'].toString().isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      constraints: const BoxConstraints(maxHeight: 300),
                      width: double.infinity,
                      color: AppTheme.obsidianLight,
                      child: Image.network(
                        post['imageUrl'].toString(),
                        fit: BoxFit.contain,
                        errorBuilder: (ctx, err, st) => const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text('Image attachment unavailable', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNewsFeedTab() {
    if (_newsFeed.isEmpty) {
      return const Center(child: Text('No timeline posts from partners found.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _newsFeed.length,
      itemBuilder: (context, index) {
        final feed = _newsFeed[index];
        final likes = (feed['likes'] as List?)?.length ?? 0;

        return Card(
          color: AppTheme.obsidianMedium,
          margin: const EdgeInsets.only(bottom: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.royalGold.withOpacity(0.1),
                    child: Text(
                      _initial(feed['name']),
                      style: const TextStyle(color: AppTheme.royalGold, fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(feed['name'] ?? 'User Post', style: const TextStyle(fontWeight: FontWeight.bold)),
                      PartnerIdBadge(partnerId: extractPartnerId(feed)),
                    ],
                  ),
                  subtitle: Text('${feed['role'] ?? 'DSA'} | ${feed['company'] ?? 'N/A'}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(feed['mobile'] ?? '', style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                      IconButton(
                        tooltip: 'Delete timeline post',
                        onPressed: () => _deleteNewsFeedPost(feed),
                        icon: const Icon(Icons.delete_outline, color: AppTheme.rubyRed, size: 18),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white10, height: 16),
                Text(
                  feed['content'] ?? '',
                  style: const TextStyle(color: AppTheme.textPrimary, height: 1.4),
                ),
                if (feed['imageUrl'] != null && feed['imageUrl'].toString().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      constraints: const BoxConstraints(maxHeight: 400),
                      width: double.infinity,
                      color: AppTheme.obsidianLight,
                      child: Image.network(
                        feed['imageUrl'].toString(),
                        fit: BoxFit.contain,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Container(
                            height: 200,
                            color: AppTheme.obsidianLight,
                            child: const Center(child: CircularProgressIndicator(color: AppTheme.royalGold)),
                          );
                        },
                        errorBuilder: (context, error, stackTrace) => Container(
                          padding: const EdgeInsets.all(16),
                          child: const Text('Could not load image', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.favorite, color: AppTheme.rubyRed, size: 16),
                    const SizedBox(width: 6),
                    Text('$likes Likes', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                    const SizedBox(width: 16),
                    const Icon(Icons.mode_comment_outlined, color: AppTheme.textSecondary, size: 15),
                    const SizedBox(width: 6),
                    Text('${(feed['comments'] as List?)?.length ?? 0} Comments', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusesTab() {
    if (_statuses.isEmpty) {
      return const Center(child: Text('No statuses/stories found.'));
    }

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 250,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 1.4,
      ),
      itemCount: _statuses.length,
      itemBuilder: (context, index) {
        final status = _statuses[index];
        final text = status['text'] ?? '';
        
        return GlassCard(
          isGold: true,
          padding: 16.0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: AppTheme.royalGold.withOpacity(0.2),
                    child: Text(
                      _initial(status['name']),
                      style: const TextStyle(color: AppTheme.royalGold, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          status['name'] ?? 'User',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                        PartnerIdBadge(partnerId: extractPartnerId(status), fontSize: 9.5),
                      ],
                    ),
                  ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Delete status',
                    onPressed: () => _deleteStatus(status),
                    icon: const Icon(Icons.delete_outline, color: AppTheme.rubyRed, size: 16),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${status['role'] ?? 'DSA'} - ${status['company'] ?? ''}',
                style: const TextStyle(fontSize: 10, color: AppTheme.textSecondary),
                overflow: TextOverflow.ellipsis,
              ),
              const Divider(color: Colors.white10, height: 16),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(fontSize: 12, height: 1.3),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
