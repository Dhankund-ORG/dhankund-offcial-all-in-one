import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../bank_policy_helpers.dart';
import '../theme/app_theme.dart';
import '../utils/responsive_utils.dart';

class BannerAspectPreset {
  final String label;
  final double aspectRatio;
  final int outputWidth;
  final int outputHeight;

  const BannerAspectPreset({
    required this.label,
    required this.aspectRatio,
    required this.outputWidth,
    required this.outputHeight,
  });
}

const List<BannerAspectPreset> bannerAspectPresets = [
  BannerAspectPreset(
    label: 'App Banner (2.5:1)',
    aspectRatio: 2.5,
    outputWidth: 1200,
    outputHeight: 480,
  ),
  BannerAspectPreset(
    label: 'Wide (3:1)',
    aspectRatio: 3.0,
    outputWidth: 1200,
    outputHeight: 400,
  ),
  BannerAspectPreset(
    label: 'Card (2:1)',
    aspectRatio: 2.0,
    outputWidth: 1200,
    outputHeight: 600,
  ),
  BannerAspectPreset(
    label: 'HD (16:9)',
    aspectRatio: 16 / 9,
    outputWidth: 1280,
    outputHeight: 720,
  ),
];

/// Pure-Flutter interactive banner image crop & edit studio.
/// Supports aspect-ratio presets, pan/reposition, zoom, 90-degree rotation,
/// fill-vs-fit mode, and background color fill, exporting crisp PNG bytes
/// ready for Cloudflare R2 upload on Web, Android, and iOS.
class BannerImageEditorDialog extends StatefulWidget {
  final Uint8List sourceBytes;
  final Color initialBackgroundColor;

  const BannerImageEditorDialog({
    super.key,
    required this.sourceBytes,
    this.initialBackgroundColor = const Color(0xFF093A7A),
  });

  static Future<Uint8List?> show(
    BuildContext context, {
    required Uint8List sourceBytes,
    Color backgroundColor = const Color(0xFF093A7A),
  }) {
    return showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BannerImageEditorDialog(
        sourceBytes: sourceBytes,
        initialBackgroundColor: backgroundColor,
      ),
    );
  }

  @override
  State<BannerImageEditorDialog> createState() => _BannerImageEditorDialogState();
}

class _BannerImageEditorDialogState extends State<BannerImageEditorDialog> {
  ui.Image? _decodedImage;
  String? _decodeError;
  bool _isExporting = false;

  BannerAspectPreset _preset = bannerAspectPresets.first;
  double _zoom = 1.0;
  Offset _panNormalized = Offset.zero; // fraction of viewport width/height
  int _quarterTurns = 0; // 0, 1, 2, 3
  bool _fitCover = true; // true = fill banner frame, false = fit full image inside frame

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _decodedImage?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.sourceBytes);
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _decodedImage = frame.image;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _decodeError = 'Unable to decode selected image: $e';
      });
    }
  }

  void _resetTransforms() {
    setState(() {
      _zoom = 1.0;
      _panNormalized = Offset.zero;
      _quarterTurns = 0;
      _fitCover = true;
    });
  }

  Future<void> _exportCroppedPng() async {
    final img = _decodedImage;
    if (img == null || _isExporting) return;
    setState(() => _isExporting = true);
    try {
      final outW = _preset.outputWidth;
      final outH = _preset.outputHeight;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()));
      _paintBannerCanvas(
        canvas: canvas,
        size: Size(outW.toDouble(), outH.toDouble()),
        image: img,
        backgroundColor: widget.initialBackgroundColor,
        zoom: _zoom,
        panNormalized: _panNormalized,
        quarterTurns: _quarterTurns,
        fitCover: _fitCover,
        drawGrid: false,
      );
      final picture = recorder.endRecording();
      final rendered = await picture.toImage(outW, outH);
      final byteData = await rendered.toByteData(format: ui.ImageByteFormat.png);
      rendered.dispose();
      picture.dispose();

      if (byteData == null) {
        throw Exception('Failed to encode cropped banner image.');
      }
      final pngBytes = byteData.buffer.asUint8List();
      if (!mounted) return;
      Navigator.of(context).pop(pngBytes);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isExporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Image export failed: $e'), backgroundColor: AppTheme.rubyRed),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final img = _decodedImage;

    return AlertDialog(
      backgroundColor: AppTheme.obsidianMedium,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          const Icon(Icons.crop_outlined, color: PolicyPalette.primaryFg),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Edit & Crop App Banner Image',
                  style: TextStyle(color: AppTheme.textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Drag image to reposition, adjust zoom/rotation, and crop to exact mobile banner size.',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 11.5),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _isExporting ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, color: AppTheme.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: ResponsiveUtils.dialogWidth(context, 680),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Aspect Ratio Selector
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Banner Size:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
                  ...bannerAspectPresets.map((p) {
                    final selected = _preset.label == p.label;
                    return ChoiceChip(
                      label: Text('${p.label} (${p.outputWidth}×${p.outputHeight})', style: const TextStyle(fontSize: 11)),
                      selected: selected,
                      selectedColor: PolicyPalette.primaryFg,
                      labelStyle: TextStyle(color: selected ? Colors.white : AppTheme.textPrimary, fontWeight: FontWeight.w600),
                      onSelected: (_) => setState(() {
                        _preset = p;
                        _panNormalized = Offset.zero;
                      }),
                    );
                  }),
                ],
              ),
              const SizedBox(height: 14),

              // Interactive Crop Viewport
              if (_decodeError != null)
                Container(
                  height: 220,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: PolicyPalette.negativeBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: PolicyPalette.negativeBorder),
                  ),
                  child: Text(_decodeError!, style: const TextStyle(color: PolicyPalette.negativeFg)),
                )
              else if (img == null)
                const SizedBox(
                  height: 240,
                  child: Center(child: CircularProgressIndicator(color: AppTheme.royalGold)),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final viewportW = constraints.maxWidth;
                    final viewportH = (viewportW / _preset.aspectRatio).clamp(160.0, 320.0);
                    final actualW = viewportH * _preset.aspectRatio;

                    return Center(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: GestureDetector(
                          onPanUpdate: (details) {
                            setState(() {
                              _panNormalized = Offset(
                                (_panNormalized.dx + details.delta.dx / actualW).clamp(-1.5, 1.5),
                                (_panNormalized.dy + details.delta.dy / viewportH).clamp(-1.5, 1.5),
                              );
                            });
                          },
                          child: Container(
                            width: actualW,
                            height: viewportH,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppTheme.royalGold, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: CustomPaint(
                                size: Size(actualW, viewportH),
                                painter: _BannerCropPainter(
                                  image: img,
                                  backgroundColor: widget.initialBackgroundColor,
                                  zoom: _zoom,
                                  panNormalized: _panNormalized,
                                  quarterTurns: _quarterTurns,
                                  fitCover: _fitCover,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),

              const SizedBox(height: 16),

              // Editing Controls: Zoom, Rotate, Fit/Fill, Reset
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: PolicyPalette.subtleSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PolicyPalette.cardBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.zoom_in, size: 18, color: PolicyPalette.primaryFg),
                        const SizedBox(width: 8),
                        const Text('Zoom', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                        Expanded(
                          child: Slider(
                            value: _zoom,
                            min: 0.5,
                            max: 4.0,
                            divisions: 70,
                            activeColor: AppTheme.royalGold,
                            label: '${_zoom.toStringAsFixed(2)}x',
                            onChanged: (v) => setState(() => _zoom = v),
                          ),
                        ),
                        SizedBox(
                          width: 46,
                          child: Text(
                            '${_zoom.toStringAsFixed(1)}x',
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _quarterTurns = (_quarterTurns + 3) % 4),
                          icon: const Icon(Icons.rotate_left, size: 16),
                          label: const Text('Rotate Left', style: TextStyle(fontSize: 12)),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _quarterTurns = (_quarterTurns + 1) % 4),
                          icon: const Icon(Icons.rotate_right, size: 16),
                          label: const Text('Rotate Right', style: TextStyle(fontSize: 12)),
                        ),
                        ChoiceChip(
                          label: Text(_fitCover ? 'Mode: Fill Banner' : 'Mode: Fit Full Photo', style: const TextStyle(fontSize: 11.5)),
                          selected: _fitCover,
                          selectedColor: PolicyPalette.primaryBg,
                          onSelected: (_) => setState(() {
                            _fitCover = !_fitCover;
                            _zoom = 1.0;
                            _panNormalized = Offset.zero;
                          }),
                        ),
                        TextButton.icon(
                          onPressed: _resetTransforms,
                          icon: const Icon(Icons.restart_alt, size: 16),
                          label: const Text('Reset', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (img != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Source: ${img.width}×${img.height}px  →  Output Banner: ${_preset.outputWidth}×${_preset.outputHeight}px (PNG)',
                  style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isExporting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          onPressed: (_decodedImage == null || _isExporting) ? null : _exportCroppedPng,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.emeraldGreen,
            foregroundColor: Colors.white,
          ),
          icon: _isExporting
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Icon(Icons.check, size: 18),
          label: Text(_isExporting ? 'Processing Banner...' : 'Apply Crop & Use Banner'),
        ),
      ],
    );
  }
}

void _paintBannerCanvas({
  required Canvas canvas,
  required Size size,
  required ui.Image image,
  required Color backgroundColor,
  required double zoom,
  required Offset panNormalized,
  required int quarterTurns,
  required bool fitCover,
  required bool drawGrid,
}) {
  canvas.save();
  canvas.clipRect(Offset.zero & size);

  // Fill background color (visible when Fit mode or zoomed out)
  canvas.drawRect(Offset.zero & size, Paint()..color = backgroundColor);

  final isRotatedOdd = quarterTurns.isOdd;
  final imgW = image.width.toDouble();
  final imgH = image.height.toDouble();
  final effW = isRotatedOdd ? imgH : imgW;
  final effH = isRotatedOdd ? imgW : imgH;

  final scaleX = size.width / effW;
  final scaleY = size.height / effH;
  final baseScale = fitCover ? math.max(scaleX, scaleY) : math.min(scaleX, scaleY);
  final finalScale = baseScale * zoom;

  canvas.save();
  canvas.translate(
    size.width / 2 + panNormalized.dx * size.width,
    size.height / 2 + panNormalized.dy * size.height,
  );
  if (quarterTurns != 0) {
    canvas.rotate(quarterTurns * math.pi / 2);
  }
  canvas.scale(finalScale, finalScale);

  final paint = Paint()
    ..filterQuality = FilterQuality.high
    ..isAntiAlias = true;
  canvas.drawImage(image, Offset(-imgW / 2, -imgH / 2), paint);
  canvas.restore();

  if (drawGrid) {
    final gridPaint = Paint()
      ..color = Colors.white.withOpacity(0.35)
      ..strokeWidth = 1.0;
    // Rule-of-thirds guides
    for (int i = 1; i <= 2; i++) {
      final dx = size.width * i / 3;
      final dy = size.height * i / 3;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), gridPaint);
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), gridPaint);
    }
  }

  canvas.restore();
}

class _BannerCropPainter extends CustomPainter {
  final ui.Image image;
  final Color backgroundColor;
  final double zoom;
  final Offset panNormalized;
  final int quarterTurns;
  final bool fitCover;

  _BannerCropPainter({
    required this.image,
    required this.backgroundColor,
    required this.zoom,
    required this.panNormalized,
    required this.quarterTurns,
    required this.fitCover,
  });

  @override
  void paint(Canvas canvas, Size size) {
    _paintBannerCanvas(
      canvas: canvas,
      size: size,
      image: image,
      backgroundColor: backgroundColor,
      zoom: zoom,
      panNormalized: panNormalized,
      quarterTurns: quarterTurns,
      fitCover: fitCover,
      drawGrid: true,
    );
  }

  @override
  bool shouldRepaint(covariant _BannerCropPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.zoom != zoom ||
        oldDelegate.panNormalized != panNormalized ||
        oldDelegate.quarterTurns != quarterTurns ||
        oldDelegate.fitCover != fitCover;
  }
}
