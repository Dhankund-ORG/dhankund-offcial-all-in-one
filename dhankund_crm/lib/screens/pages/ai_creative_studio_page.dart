import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../cloudflare_r2_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/ai_promo_video_renderer.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/banner_image_editor_dialog.dart';
import '../../widgets/glass_card.dart';

/// AI Mobile App Banner & Promo Video Generator Studio.
/// Generates both a high-impact Mobile App Banner and a multi-scene Promo Video
/// from a single prompt using Cloudflare Workers AI + Cloudflare R2, with
/// one-click publishing directly into Mobile App Banners & Home Promo Video.
class AiCreativeStudioPage extends StatefulWidget {
  final VoidCallback? onOpenAppBanners;

  const AiCreativeStudioPage({super.key, this.onOpenAppBanners});

  @override
  State<AiCreativeStudioPage> createState() => _AiCreativeStudioPageState();
}

class _AiCreativeStudioPageState extends State<AiCreativeStudioPage> {
  final ApiService _api = ApiService();
  final CloudflareR2Service _r2 = CloudflareR2Service();

  final TextEditingController _promptCtrl = TextEditingController();
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _subtitleCtrl = TextEditingController();
  final TextEditingController _ctaCtrl = TextEditingController();

  String _lang = 'en'; // 'en' | 'hi'
  String _style = 'corporate_gold';
  bool _includeBanner = true;
  bool _includeVideo = true;

  bool _isGenerating = false;
  bool _isRenderingVideo = false;
  bool _isPublishingBanner = false;
  bool _isPublishingVideo = false;
  String _statusMessage = '';
  String? _engineUsed;

  String _selectedColorHex = '0xFF093A7A';
  String _accentColorHex = '0xFFD4AF37';
  String? _aiRawBannerUrl;
  String? _finalBannerUrl;
  Uint8List? _renderedBannerBytes;

  List<Map<String, dynamic>> _videoScenes = [];
  String? _generatedVideoUrl;
  int? _generatedVideoBytes;
  String? _generatedVideoExt;

  static const List<Map<String, String>> _stylePresets = [
    {'id': 'corporate_gold', 'label': 'Corporate Navy & Gold'},
    {'id': 'festive_offer', 'label': 'Festive Crimson & Gold'},
    {'id': 'emerald_growth', 'label': 'Emerald Financial Growth'},
    {'id': 'royal_purple', 'label': 'Modern Royal Indigo'},
  ];

  static const List<String> _quickPrompts = [
    'Home Loan special festive offer starting 8.35% p.a. with fast doorstep approval',
    'Business Loan up to ₹75 Lakh unsecured funding with minimal documents for MSMEs',
    'Instant Personal Loan for salaried professionals at lowest ROI across 50+ banks',
    'Join Dhankund DSA Partner Network & earn highest commission payouts on every disbursal',
    'होम लोन स्पेशल ऑफर — कम ब्याज दर और तेज़ स्वीकृति, अभी धनकुंड ऐप पर आवेदन करें',
  ];

  @override
  void dispose() {
    _promptCtrl.dispose();
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _ctaCtrl.dispose();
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

  Color _parseColor(String raw, {Color fallback = const Color(0xFF093A7A)}) {
    final s = raw.trim();
    if (s.startsWith('#') && s.length == 7) {
      final v = int.tryParse('FF${s.substring(1)}', radix: 16);
      if (v != null) return Color(v);
    }
    final v = int.tryParse(s);
    return v != null ? Color(v) : fallback;
  }

  Future<void> _generateFromPrompt() async {
    final prompt = _promptCtrl.text.trim();
    if (prompt.length < 3) {
      _toast('Please enter a prompt describing your Mobile App Banner & Video.', error: true);
      return;
    }
    if (!_includeBanner && !_includeVideo) {
      _toast('Select at least Banner or Promo Video to generate.', error: true);
      return;
    }

    setState(() {
      _isGenerating = true;
      _statusMessage = 'Generating AI copy, artwork & video scenes on Cloudflare Workers AI...';
      _renderedBannerBytes = null;
      _finalBannerUrl = null;
      _generatedVideoUrl = null;
      _generatedVideoBytes = null;
      _generatedVideoExt = null;
    });

    try {
      final res = await _api.generateAiBannerAndVideo(
        prompt: prompt,
        lang: _lang,
        style: _style,
        generateBanner: _includeBanner,
        generateVideo: _includeVideo,
      );
      if (!mounted) return;

      final banner = (res['banner'] is Map)
          ? (res['banner'] as Map).cast<String, dynamic>()
          : <String, dynamic>{};
      final video = (res['video'] is Map)
          ? (res['video'] as Map).cast<String, dynamic>()
          : <String, dynamic>{};
      final scenesRaw = (video['scenes'] is List) ? (video['scenes'] as List) : const [];
      final scenes = scenesRaw
          .whereType<Map>()
          .map((s) => s.cast<String, dynamic>())
          .toList();

      final title = (banner['title'] ?? video['title'] ?? prompt).toString();
      final subtitle = (banner['subtitle'] ?? video['subtitle'] ?? '').toString();
      final cta = (banner['cta'] ?? video['cta'] ?? 'Apply Now • 9669084666').toString();
      final colorHex = (banner['color_hex'] ?? '0xFF093A7A').toString();
      final accentHex = (banner['accent_hex'] ?? '0xFFD4AF37').toString();
      final aiBannerUrl = banner['image_url']?.toString();

      setState(() {
        _engineUsed = (res['engine'] ?? '').toString();
        _titleCtrl.text = title;
        _subtitleCtrl.text = subtitle;
        _ctaCtrl.text = cta;
        _selectedColorHex = colorHex;
        _accentColorHex = accentHex;
        _aiRawBannerUrl = aiBannerUrl;
        _finalBannerUrl = aiBannerUrl;
        _videoScenes = scenes;
      });

      // Render composited branded Banner PNG & Motion Promo Video on Flutter Web
      if (kIsWeb) {
        if (_includeBanner) {
          await _renderAndUploadBrandedBanner();
        }
        if (_includeVideo) {
          await _renderAndUploadPromoVideo();
        }
      }

      if (mounted) {
        setState(() {
          _isGenerating = false;
          _statusMessage = 'AI Banner & Promo Video ready! Review and publish in 1 click.';
        });
        _toast('AI Mobile App Banner & Video generated successfully!');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isGenerating = false;
          _statusMessage = '';
        });
        _toast('AI generation failed: $e', error: true);
      }
    }
  }

  Future<void> _renderAndUploadBrandedBanner() async {
    if (!kIsWeb) return;
    setState(() => _statusMessage = 'Compositing HD branded Mobile App Banner (1200×480)...');
    try {
      final rendered = await renderAiBannerPng({
        'title': _titleCtrl.text.trim(),
        'subtitle': _subtitleCtrl.text.trim(),
        'cta': _ctaCtrl.text.trim(),
        'color_hex': _selectedColorHex,
        'accent_hex': _accentColorHex,
        'image_url': ApiClient.resolveMediaUrl(_aiRawBannerUrl),
      });
      if (rendered == null || rendered.bytes.isEmpty) return;
      final r2Key = 'banners/ai_composed_${DateTime.now().millisecondsSinceEpoch}.${rendered.ext}';
      final uploaded = await _r2.uploadDocument(
        r2Key,
        rendered.bytes,
        contentType: rendered.mime,
      );
      if (!mounted) return;
      setState(() {
        _renderedBannerBytes = rendered.bytes;
        if (uploaded != null && uploaded.isNotEmpty) {
          _finalBannerUrl = uploaded;
        }
      });
    } catch (e) {
      debugPrint('Banner PNG render warning: $e');
    }
  }

  Future<void> _renderAndUploadPromoVideo() async {
    if (!kIsWeb) {
      _toast('Promo video rendering requires Chrome / Edge Web browser.', error: true);
      return;
    }
    setState(() {
      _isRenderingVideo = true;
      _statusMessage = 'Rendering animated HD Promo Video (1280×720) & uploading to Cloudflare R2...';
    });
    try {
      final resolvedScenes = _videoScenes.map((s) {
        return {
          'headline': (s['headline'] ?? _titleCtrl.text).toString(),
          'subtext': (s['subtext'] ?? _subtitleCtrl.text).toString(),
          'image_url': ApiClient.resolveMediaUrl(s['image_url'] ?? _aiRawBannerUrl),
        };
      }).toList();

      final rendered = await renderAiPromoVideo({
        'title': _titleCtrl.text.trim(),
        'subtitle': _subtitleCtrl.text.trim(),
        'cta': _ctaCtrl.text.trim(),
        'color_hex': _selectedColorHex,
        'accent_hex': _accentColorHex,
        'image_url': ApiClient.resolveMediaUrl(_aiRawBannerUrl),
        'scenes': resolvedScenes,
      });
      if (rendered == null || rendered.bytes.isEmpty) {
        throw Exception('Browser returned empty video bytes.');
      }

      final r2Key = 'app_videos/ai_promo_${DateTime.now().millisecondsSinceEpoch}.${rendered.ext}';
      final uploadedUrl = await _r2.uploadDocument(
        r2Key,
        rendered.bytes,
        contentType: rendered.mime,
      );
      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        throw Exception('Could not upload generated promo video to Cloudflare R2.');
      }
      if (!mounted) return;
      setState(() {
        _generatedVideoUrl = uploadedUrl;
        _generatedVideoBytes = rendered.bytes.length;
        _generatedVideoExt = rendered.ext.toUpperCase();
        _isRenderingVideo = false;
        _statusMessage = 'Promo video uploaded to Cloudflare R2 and ready to publish!';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _isRenderingVideo = false);
        _toast('Video render failed: $e', error: true);
      }
    }
  }

  Future<void> _cropBanner() async {
    final source = _renderedBannerBytes;
    if (source == null || source.isEmpty) {
      _toast('Generate a banner first before cropping.', error: true);
      return;
    }
    final edited = await BannerImageEditorDialog.show(
      context,
      sourceBytes: source,
      backgroundColor: _parseColor(_selectedColorHex),
    );
    if (edited == null || edited.isEmpty) return;
    setState(() => _renderedBannerBytes = edited);
    final key = 'banners/ai_edited_${DateTime.now().millisecondsSinceEpoch}.png';
    final url = await _r2.uploadDocument(key, edited, contentType: 'image/png');
    if (url != null && url.isNotEmpty && mounted) {
      setState(() => _finalBannerUrl = url);
      _toast('Edited AI banner saved to Cloudflare R2!');
    }
  }

  Future<void> _publishBannerToApp() async {
    if (_isPublishingBanner) return;
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      _toast('Banner title is required.', error: true);
      return;
    }
    setState(() => _isPublishingBanner = true);
    try {
      await _api.createBanner(
        title: title,
        subtitle: _subtitleCtrl.text.trim(),
        colorHex: _selectedColorHex,
        imageUrl: _finalBannerUrl,
      );
      if (!mounted) return;
      _toast('AI Mobile App Banner published live to Dhankund Mobile App!');
    } catch (e) {
      _toast('Publish banner failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _isPublishingBanner = false);
    }
  }

  Future<void> _publishVideoToApp() async {
    if (_isPublishingVideo) return;
    if (_generatedVideoUrl == null || _generatedVideoUrl!.isEmpty) {
      _toast('Please generate/render the promo video first.', error: true);
      return;
    }
    setState(() => _isPublishingVideo = true);
    try {
      await _api.createPromoVideo(
        title: _titleCtrl.text.trim().isEmpty ? 'AI Promo Video' : _titleCtrl.text.trim(),
        subtitle: _subtitleCtrl.text.trim(),
        videoUrl: _generatedVideoUrl!,
        isActive: true,
      );
      if (!mounted) return;
      _toast('AI Promo Video published & activated on Mobile App My Loan screen!');
    } catch (e) {
      _toast('Publish promo video failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _isPublishingVideo = false);
    }
  }

  Future<void> _publishBoth() async {
    if (_includeBanner && _titleCtrl.text.trim().isNotEmpty) {
      await _publishBannerToApp();
    }
    if (_includeVideo && _generatedVideoUrl != null && _generatedVideoUrl!.isNotEmpty) {
      await _publishVideoToApp();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveUtils.isMobile(context);
    final hasResult = _titleCtrl.text.trim().isNotEmpty || _videoScenes.isNotEmpty;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 12.0 : 24.0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.royalGold.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.auto_awesome, color: AppTheme.royalGold, size: 22),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              'AI Mobile App Banner & Video Studio',
                              style: TextStyle(
                                fontSize: isMobile ? 18 : 22,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Enter one prompt to automatically create both a Mobile App Banner and a Promo Video using Cloudflare Workers AI & R2.',
                        style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                  if (widget.onOpenAppBanners != null)
                    OutlinedButton.icon(
                      onPressed: widget.onOpenAppBanners,
                      icon: const Icon(Icons.view_carousel_outlined, size: 17),
                      label: const Text('Manage Live Banners & Videos'),
                    ),
                ],
              ),
              const SizedBox(height: 18),

              // 1. Prompt Input Card
              GlassCard(
                padding: isMobile ? 14 : 20,
                color: Colors.white,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '1. Single Prompt for Banner & Promo Video',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _promptCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Describe your offer, campaign, or announcement *',
                        hintText: 'e.g. Diwali Home Loan offer @ 8.35% p.a. with zero processing fee & instant approval across 50+ banks',
                        alignLabelWithHint: true,
                        filled: true,
                        fillColor: PolicyPalette.subtleSurface,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _quickPrompts.map((q) {
                        return ActionChip(
                          avatar: const Icon(Icons.bolt, size: 14, color: AppTheme.royalGold),
                          label: Text(
                            q.length > 52 ? '${q.substring(0, 52)}...' : q,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onPressed: _isGenerating ? null : () => setState(() => _promptCtrl.text = q),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 16,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: ResponsiveUtils.fieldWidth(context, 180),
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            value: _lang,
                            decoration: const InputDecoration(
                              labelText: 'Language',
                              isDense: true,
                            ),
                            items: const [
                              DropdownMenuItem(value: 'en', child: Text('English')),
                              DropdownMenuItem(value: 'hi', child: Text('हिंदी (Hindi)')),
                            ],
                            onChanged: _isGenerating ? null : (v) => setState(() => _lang = v ?? 'en'),
                          ),
                        ),
                        SizedBox(
                          width: ResponsiveUtils.fieldWidth(context, 230),
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            value: _style,
                            decoration: const InputDecoration(
                              labelText: 'Visual Brand Style',
                              isDense: true,
                            ),
                            items: _stylePresets
                                .map((s) => DropdownMenuItem(value: s['id']!, child: Text(s['label']!)))
                                .toList(),
                            onChanged: _isGenerating ? null : (v) => setState(() => _style = v ?? 'corporate_gold'),
                          ),
                        ),
                        FilterChip(
                          label: const Text('Generate Mobile App Banner'),
                          selected: _includeBanner,
                          onSelected: _isGenerating ? null : (v) => setState(() => _includeBanner = v),
                        ),
                        FilterChip(
                          label: const Text('Generate Promo Video'),
                          selected: _includeVideo,
                          onSelected: _isGenerating ? null : (v) => setState(() => _includeVideo = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          onPressed: (_isGenerating || _isRenderingVideo) ? null : _generateFromPrompt,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.royalGold,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                          ),
                          icon: (_isGenerating || _isRenderingVideo)
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Icon(Icons.auto_awesome, size: 18),
                          label: Text(
                            _isGenerating
                                ? 'Generating with AI...'
                                : (_isRenderingVideo ? 'Rendering Video...' : 'Generate Banner & Video with AI'),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (hasResult && !_isGenerating && !_isRenderingVideo)
                          ElevatedButton.icon(
                            onPressed: (_isPublishingBanner || _isPublishingVideo) ? null : _publishBoth,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.emeraldGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                            ),
                            icon: const Icon(Icons.rocket_launch_outlined, size: 18),
                            label: const Text('Publish Both to Mobile App', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                      ],
                    ),
                    if (_statusMessage.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: PolicyPalette.primaryBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: PolicyPalette.primaryBorder),
                        ),
                        child: Row(
                          children: [
                            if (_isGenerating || _isRenderingVideo)
                              const Padding(
                                padding: EdgeInsets.only(right: 10),
                                child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                              )
                            else
                              const Padding(
                                padding: EdgeInsets.only(right: 8),
                                child: Icon(Icons.check_circle, size: 16, color: AppTheme.emeraldGreen),
                              ),
                            Expanded(
                              child: Text(
                                _engineUsed != null && _engineUsed!.isNotEmpty
                                    ? '$_statusMessage ($_engineUsed)'
                                    : _statusMessage,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PolicyPalette.primaryFg),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (hasResult) ...[
                const SizedBox(height: 18),
                // Editable AI Copy
                GlassCard(
                  padding: isMobile ? 14 : 20,
                  color: Colors.white,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '2. Customize Generated Text (Optional before Publishing)',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: ResponsiveUtils.fieldWidth(context, 340),
                            child: TextField(
                              controller: _titleCtrl,
                              decoration: const InputDecoration(labelText: 'Headline / Banner Title', isDense: true),
                            ),
                          ),
                          SizedBox(
                            width: ResponsiveUtils.fieldWidth(context, 380),
                            child: TextField(
                              controller: _subtitleCtrl,
                              decoration: const InputDecoration(labelText: 'Subtitle / Offer Details', isDense: true),
                            ),
                          ),
                          SizedBox(
                            width: ResponsiveUtils.fieldWidth(context, 320),
                            child: TextField(
                              controller: _ctaCtrl,
                              decoration: const InputDecoration(labelText: 'Call-to-Action (CTA)', isDense: true),
                            ),
                          ),
                        ],
                      ),
                      if (kIsWeb) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: (_isGenerating || _isRenderingVideo) ? null : _renderAndUploadBrandedBanner,
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Re-Render Banner with Edited Text'),
                            ),
                            OutlinedButton.icon(
                              onPressed: (_isGenerating || _isRenderingVideo) ? null : _renderAndUploadPromoVideo,
                              icon: const Icon(Icons.movie_creation_outlined, size: 16),
                              label: const Text('Re-Render Promo Video with Edited Text'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Generated Banner & Video Results Side-by-Side (or Stacked on Mobile)
                if (isMobile)
                  Column(
                    children: [
                      if (_includeBanner) _buildBannerOutputCard(),
                      if (_includeBanner && _includeVideo) const SizedBox(height: 16),
                      if (_includeVideo) _buildVideoOutputCard(),
                    ],
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_includeBanner) Expanded(child: _buildBannerOutputCard()),
                      if (_includeBanner && _includeVideo) const SizedBox(width: 18),
                      if (_includeVideo) Expanded(child: _buildVideoOutputCard()),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBannerOutputCard() {
    final resolvedUrl = ApiClient.resolveMediaUrl(_finalBannerUrl);
    return GlassCard(
      padding: 18,
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.image_outlined, color: AppTheme.royalGold, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Generated Mobile App Banner',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 2.5,
              child: _renderedBannerBytes != null
                  ? Image.memory(_renderedBannerBytes!, fit: BoxFit.cover)
                  : (resolvedUrl != null && resolvedUrl.isNotEmpty)
                      ? Image.network(
                          resolvedUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _bannerGradientFallback(),
                        )
                      : _bannerGradientFallback(),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _isPublishingBanner ? null : _publishBannerToApp,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.emeraldGreen,
                  foregroundColor: Colors.white,
                ),
                icon: _isPublishingBanner
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.publish, size: 17),
                label: Text(_isPublishingBanner ? 'Publishing...' : 'Publish to App Banners'),
              ),
              if (_renderedBannerBytes != null)
                OutlinedButton.icon(
                  onPressed: _cropBanner,
                  icon: const Icon(Icons.crop, size: 16),
                  label: const Text('Crop / Adjust'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bannerGradientFallback() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [_parseColor(_selectedColorHex), const Color(0xFF0F172A)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            _titleCtrl.text.trim().isEmpty ? 'Mobile App Banner' : _titleCtrl.text.trim(),
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (_subtitleCtrl.text.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _subtitleCtrl.text.trim(),
              style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVideoOutputCard() {
    final resolvedVideoUrl = ApiClient.resolveMediaUrl(_generatedVideoUrl);
    return GlassCard(
      padding: 18,
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.movie_filter_outlined, color: AppTheme.royalGold, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Generated Mobile App Promo Video (16:9)',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                ),
              ),
              if (_generatedVideoBytes != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: PolicyPalette.positiveBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PolicyPalette.positiveBorder),
                  ),
                  child: Text(
                    '${_generatedVideoExt ?? 'VIDEO'} • ${(_generatedVideoBytes! / (1024 * 1024)).toStringAsFixed(2)} MB',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: PolicyPalette.positiveFg),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // 3 AI Storyboard Scenes Preview
          if (_videoScenes.isNotEmpty)
            Column(
              children: _videoScenes.asMap().entries.map((entry) {
                final idx = entry.key;
                final s = entry.value;
                final imgUrl = ApiClient.resolveMediaUrl(s['image_url']);
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PolicyPalette.subtleSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: PolicyPalette.cardBorder),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 72,
                          height: 44,
                          child: (imgUrl != null && imgUrl.isNotEmpty)
                              ? Image.network(imgUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: _parseColor(_selectedColorHex)))
                              : Container(
                                  color: _parseColor(_selectedColorHex),
                                  alignment: Alignment.center,
                                  child: Text('S${idx + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Scene ${idx + 1}: ${(s['headline'] ?? '').toString()}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              (s['subtext'] ?? '').toString(),
                              style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: (_isPublishingVideo || _generatedVideoUrl == null) ? null : _publishVideoToApp,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.emeraldGreen,
                  foregroundColor: Colors.white,
                ),
                icon: _isPublishingVideo
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.play_circle_fill, size: 17),
                label: Text(_isPublishingVideo ? 'Publishing...' : 'Publish to App Promo Video'),
              ),
              if (resolvedVideoUrl != null && resolvedVideoUrl.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () async {
                    final uri = Uri.tryParse(resolvedVideoUrl);
                    if (uri != null && await canLaunchUrl(uri)) {
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                  },
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Preview / Download Video'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
