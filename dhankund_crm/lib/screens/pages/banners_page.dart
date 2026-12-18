import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../cloudflare_r2_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/banner_image_editor_dialog.dart';
import '../../widgets/glass_card.dart';

class BannersPage extends StatefulWidget {
  const BannersPage({super.key});

  @override
  State<BannersPage> createState() => _BannersPageState();
}

class _BannersPageState extends State<BannersPage> {
  final ApiService _api = ApiService();
  final CloudflareR2Service _r2 = CloudflareR2Service();

  bool _isLoading = true;
  String? _loadError;
  List<Map<String, dynamic>> _banners = [];

  final List<String> _presetColors = [
    '0xFF093A7A', // Deep Navy
    '0xFF27AE60', // Emerald Green
    '0xFF0984E3', // Royal Blue
    '0xFF6C5CE7', // Purple
    '0xFFE17055', // Terracotta
    '0xFFD63031', // Crimson Red
  ];

  @override
  void initState() {
    super.initState();
    _loadBanners();
  }

  Future<void> _loadBanners() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final list = await _api.fetchBanners();
      if (mounted) {
        setState(() {
          _banners = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = e.toString();
        });
      }
    }
  }

  Color _parseColorHex(dynamic rawHex) {
    final s = (rawHex ?? '').toString().trim();
    if (s.isEmpty) return const Color(0xFF093A7A);
    if (s.startsWith('#')) {
      final hex = s.substring(1);
      final parsed = int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
      if (parsed != null) return Color(parsed);
    }
    return Color(int.tryParse(s) ?? 0xFF093A7A);
  }

  Future<void> _toggleStatus(String id, bool currentStatus) async {
    try {
      await _api.updateBannerStatus(id, !currentStatus);
      _loadBanners();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update status: $e')),
        );
      }
    }
  }

  Future<void> _deleteBanner(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.obsidianMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Banner', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold)),
        content: const Text('Are you sure you want to delete this promotional banner?', style: TextStyle(color: AppTheme.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _api.deleteBanner(id);
        _loadBanners();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Banner deleted successfully!')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to delete banner: $e')),
          );
        }
      }
    }
  }

  void _showAddBannerDialog() {
    final titleController = TextEditingController();
    final subtitleController = TextEditingController();
    String selectedColor = _presetColors.first;
    Uint8List? originalPickedBytes;
    Uint8List? croppedPreviewBytes;
    String? uploadedImageUrl;
    bool isUploadingImage = false;
    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> openCropAndUpload(Uint8List sourceBytes) async {
            final editedBytes = await BannerImageEditorDialog.show(
              context,
              sourceBytes: sourceBytes,
              backgroundColor: _parseColorHex(selectedColor),
            );
            if (editedBytes == null) return;
            setDialogState(() {
              croppedPreviewBytes = editedBytes;
              isUploadingImage = true;
            });
            try {
              final fileName = 'banners/${DateTime.now().millisecondsSinceEpoch}_banner.png';
              final url = await _r2.uploadDocument(fileName, editedBytes);
              if (url == null || url.isEmpty) {
                throw Exception('Upload returned empty URL.');
              }
              setDialogState(() {
                uploadedImageUrl = url;
                isUploadingImage = false;
              });
            } catch (e) {
              setDialogState(() => isUploadingImage = false);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Banner image upload failed: $e'), backgroundColor: AppTheme.rubyRed),
                );
              }
            }
          }

          Future<void> pickAndEditImage() async {
            try {
              final file = await FilePicker.pickFile(type: FileType.image);
              if (file == null) return;
              final bytes = await file.readAsBytes();
              if (bytes.isEmpty) return;
              originalPickedBytes = bytes;
              if (!context.mounted) return;
              await openCropAndUpload(bytes);
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Could not read image: $e'), backgroundColor: AppTheme.rubyRed),
                );
              }
            }
          }

          return AlertDialog(
            backgroundColor: AppTheme.obsidianMedium,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.add_photo_alternate_outlined, color: AppTheme.royalGold),
                SizedBox(width: 10),
                Text('Create New App Banner', style: TextStyle(color: AppTheme.textPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
              ],
            ),
            content: SizedBox(
              width: ResponsiveUtils.dialogWidth(context, 540),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Title / Offer Heading *', style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: titleController,
                      style: const TextStyle(color: AppTheme.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'e.g. Special Personal Loan Offer',
                        hintStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                        filled: true,
                        fillColor: AppTheme.obsidianLight,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
                      ),
                    ),
                    const SizedBox(height: 14),

                    const Text('Subtitle / Offer Description', style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: subtitleController,
                      style: const TextStyle(color: AppTheme.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'e.g. Lowest interest rates starting @ 10.49% p.a.',
                        hintStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                        filled: true,
                        fillColor: AppTheme.obsidianLight,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
                      ),
                    ),
                    const SizedBox(height: 16),

                    const Text('Theme Background Color', style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      children: _presetColors.map((hex) {
                        final c = _parseColorHex(hex);
                        final isSelected = selectedColor == hex;
                        return GestureDetector(
                          onTap: () => setDialogState(() => selectedColor = hex),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected ? AppTheme.royalGold : Colors.transparent,
                                width: 3.0,
                              ),
                              boxShadow: isSelected
                                  ? [BoxShadow(color: AppTheme.royalGold.withOpacity(0.4), blurRadius: 6, spreadRadius: 1)]
                                  : null,
                            ),
                            child: isSelected ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),

                    // Image Upload & Built-in Crop/Edit Section
                    const Text(
                      'Banner Image (Upload, Crop & Edit to Exact App Banner Size)',
                      style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    if (croppedPreviewBytes != null || uploadedImageUrl != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: AspectRatio(
                                  aspectRatio: 2.5,
                                  child: croppedPreviewBytes != null
                                      ? Image.memory(croppedPreviewBytes!, fit: BoxFit.cover, width: double.infinity)
                                      : Image.network(
                                          ApiClient.resolveMediaUrl(uploadedImageUrl) ?? '',
                                          fit: BoxFit.cover,
                                          width: double.infinity,
                                          errorBuilder: (_, __, ___) => Container(
                                            color: _parseColorHex(selectedColor),
                                            alignment: Alignment.center,
                                            child: const Text('Preview unavailable', style: TextStyle(color: Colors.white70)),
                                          ),
                                        ),
                                ),
                              ),
                              if (isUploadingImage)
                                Positioned.fill(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.black45,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          CircularProgressIndicator(color: Colors.white),
                                          SizedBox(height: 8),
                                          Text('Uploading cropped banner...', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (originalPickedBytes != null)
                                OutlinedButton.icon(
                                  onPressed: isUploadingImage ? null : () => openCropAndUpload(originalPickedBytes!),
                                  icon: const Icon(Icons.crop, size: 16),
                                  label: const Text('Edit / Re-Crop Banner'),
                                ),
                              OutlinedButton.icon(
                                onPressed: isUploadingImage ? null : pickAndEditImage,
                                icon: const Icon(Icons.swap_horiz, size: 16),
                                label: const Text('Change Photo'),
                              ),
                              TextButton.icon(
                                onPressed: isUploadingImage
                                    ? null
                                    : () => setDialogState(() {
                                          originalPickedBytes = null;
                                          croppedPreviewBytes = null;
                                          uploadedImageUrl = null;
                                        }),
                                icon: const Icon(Icons.delete_outline, size: 16, color: AppTheme.rubyRed),
                                label: const Text('Remove Image', style: TextStyle(color: AppTheme.rubyRed)),
                              ),
                            ],
                          ),
                        ],
                      )
                    else
                      ElevatedButton.icon(
                        onPressed: isUploadingImage ? null : pickAndEditImage,
                        icon: const Icon(Icons.crop_outlined, size: 18),
                        label: const Text('Select Photo & Crop to Banner Size'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.royalGold,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: (isSaving || isUploadingImage) ? null : () => Navigator.pop(context),
                child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
              ),
              ElevatedButton(
                onPressed: (isSaving || isUploadingImage)
                    ? null
                    : () async {
                        if (titleController.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Please enter a banner title!')),
                          );
                          return;
                        }

                        setDialogState(() => isSaving = true);
                        try {
                          await _api.createBanner(
                            title: titleController.text.trim(),
                            subtitle: subtitleController.text.trim(),
                            colorHex: selectedColor,
                            imageUrl: uploadedImageUrl,
                          );
                          if (context.mounted) {
                            Navigator.pop(context);
                            _loadBanners();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Banner published successfully!'),
                                backgroundColor: AppTheme.emeraldGreen,
                              ),
                            );
                          }
                        } catch (e) {
                          setDialogState(() => isSaving = false);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Failed to publish banner: $e'), backgroundColor: AppTheme.rubyRed),
                            );
                          }
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.emeraldGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: isSaving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Publish Banner', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBannerVisual(String? imageUrl, Color color, String title, String subtitle) {
    Widget fallbackCard() {
      return Container(
        color: color,
        padding: const EdgeInsets.all(14),
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              title.isNotEmpty ? title : 'Promotional Banner',
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 136,
        width: double.infinity,
        child: (imageUrl != null && imageUrl.isNotEmpty)
            ? Image.network(
                imageUrl,
                fit: BoxFit.cover,
                width: double.infinity,
                height: 136,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    color: color.withOpacity(0.15),
                    alignment: Alignment.center,
                    child: const CircularProgressIndicator(strokeWidth: 2, color: AppTheme.royalGold),
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      fallbackCard(),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'Image unavailable',
                            style: TextStyle(color: Colors.white, fontSize: 10),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              )
            : fallbackCard(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'App Promotional Banners',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.textPrimary,
                          ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Manage dynamic auto-sliding banners shown on the mobile app home screen. Upload and crop photos to exact banner proportions.',
                      style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _isLoading ? null : _loadBanners,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Refresh'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _showAddBannerDialog,
                    icon: const Icon(Icons.add_photo_alternate_outlined, color: Colors.white),
                    label: const Text('Add New Banner', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.royalGold,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          if (_loadError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PolicyPalette.negativeBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PolicyPalette.negativeBorder),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: PolicyPalette.negativeFg, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text('Could not load banners: $_loadError', style: const TextStyle(color: PolicyPalette.negativeFg, fontSize: 12))),
                    TextButton(onPressed: _loadBanners, child: const Text('Retry')),
                  ],
                ),
              ),
            ),

          // Content
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
                : _banners.isEmpty
                    ? Center(
                        child: GlassCard(
                          padding: 32.0,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.view_carousel_outlined, size: 48, color: AppTheme.textSecondary),
                              const SizedBox(height: 16),
                              const Text('No Promotional Banners Found', style: TextStyle(color: AppTheme.textPrimary, fontSize: 16, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 8),
                              const Text('Click "Add New Banner" above to publish your first mobile app offer banner.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: _showAddBannerDialog,
                                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.royalGold, foregroundColor: Colors.white),
                                child: const Text('Create Banner Now'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : GridView.builder(
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 460,
                          mainAxisExtent: 265,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                        ),
                        itemCount: _banners.length,
                        itemBuilder: (context, index) {
                          final banner = _banners[index];
                          final id = (banner['id'] ?? '').toString();
                          final title = (banner['title'] ?? '').toString();
                          final subtitle = (banner['subtitle'] ?? '').toString();
                          final color = _parseColorHex(banner['color_hex']);
                          final bool isActive = (banner['is_active'] == 1 || banner['is_active'] == true);
                          final String? imageUrl = ApiClient.resolveMediaUrl(banner['image_url'] ?? banner['imageUrl']);

                          return GlassCard(
                            padding: 14.0,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildBannerVisual(imageUrl, color, title, subtitle),
                                const SizedBox(height: 10),
                                Text(
                                  title.isNotEmpty ? title : 'Untitled Banner',
                                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (subtitle.isNotEmpty)
                                  Text(
                                    subtitle,
                                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11.5),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                const Spacer(),

                                // Actions & Status
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: isActive ? PolicyPalette.positiveBg : PolicyPalette.neutralBg,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: isActive ? PolicyPalette.positiveBorder : PolicyPalette.neutralBorder),
                                      ),
                                      child: Text(
                                        isActive ? 'Active on App' : 'Inactive',
                                        style: TextStyle(
                                          color: isActive ? PolicyPalette.positiveFg : AppTheme.textSecondary,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      icon: Icon(isActive ? Icons.visibility : Icons.visibility_off, color: isActive ? AppTheme.royalGold : Colors.grey, size: 20),
                                      tooltip: isActive ? 'Deactivate' : 'Activate',
                                      onPressed: () => _toggleStatus(id, isActive),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                      tooltip: 'Delete Banner',
                                      onPressed: () => _deleteBanner(id),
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
  }
}
