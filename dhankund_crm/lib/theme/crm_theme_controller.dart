import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum CrmBackgroundPattern {
  dotGrid,
  diagonalLines,
  diamondLattice,
  hexMesh,
  concentricWaves,
}

class CrmThemePreset {
  final String id;
  final String name;
  final String subtitle;
  final CrmBackgroundPattern pattern;
  final Color scaffoldBg;
  final Color cardBg;
  final Color cardBorder;
  final Color primary;
  final Color secondary;
  final Color sidebarBg;
  final Color sidebarText;
  final Color sidebarTextMuted;
  final Color sidebarBorder;
  final bool sidebarIsDark;
  final Color headerBg;
  final Color patternColor;
  final List<Color> previewGradient;

  const CrmThemePreset({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.pattern,
    required this.scaffoldBg,
    required this.cardBg,
    required this.cardBorder,
    required this.primary,
    required this.secondary,
    required this.sidebarBg,
    required this.sidebarText,
    required this.sidebarTextMuted,
    required this.sidebarBorder,
    required this.sidebarIsDark,
    required this.headerBg,
    required this.patternColor,
    required this.previewGradient,
  });
}

class CrmThemes {
  static const CrmThemePreset corporateIndigo = CrmThemePreset(
    id: 'corporate_indigo',
    name: 'Corporate Indigo',
    subtitle: 'Classic Slate & Royal Indigo • Dot Grid',
    pattern: CrmBackgroundPattern.dotGrid,
    scaffoldBg: Color(0xFFF4F6FB),
    cardBg: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE2E8F0),
    primary: Color(0xFF4F46E5),
    secondary: Color(0xFF2563EB),
    sidebarBg: Color(0xFFFFFFFF),
    sidebarText: Color(0xFF0F172A),
    sidebarTextMuted: Color(0xFF64748B),
    sidebarBorder: Color(0xFFE2E8F0),
    sidebarIsDark: false,
    headerBg: Color(0xFFFFFFFF),
    patternColor: Color(0xFF4F46E5),
    previewGradient: [Color(0xFF4F46E5), Color(0xFF2563EB)],
  );

  static const CrmThemePreset royalEmerald = CrmThemePreset(
    id: 'royal_emerald',
    name: 'Royal Emerald Finance',
    subtitle: 'Deep Forest Sidebar & Mint Canvas • Diagonal Lines',
    pattern: CrmBackgroundPattern.diagonalLines,
    scaffoldBg: Color(0xFFECFDF5),
    cardBg: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFA7F3D0),
    primary: Color(0xFF047857),
    secondary: Color(0xFF0D9488),
    sidebarBg: Color(0xFF064E3B),
    sidebarText: Color(0xFFECFDF5),
    sidebarTextMuted: Color(0xFFA7F3D0),
    sidebarBorder: Color(0xFF065F46),
    sidebarIsDark: true,
    headerBg: Color(0xFFF7FEFA),
    patternColor: Color(0xFF059669),
    previewGradient: [Color(0xFF064E3B), Color(0xFF10B981)],
  );

  static const CrmThemePreset imperialGold = CrmThemePreset(
    id: 'imperial_gold',
    name: 'Imperial Gold & Ivory',
    subtitle: 'Luxury Espresso & Warm Gold • Diamond Lattice',
    pattern: CrmBackgroundPattern.diamondLattice,
    scaffoldBg: Color(0xFFFFFBEB),
    cardBg: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFFDE68A),
    primary: Color(0xFFB45309),
    secondary: Color(0xFFD97706),
    sidebarBg: Color(0xFF1C1917),
    sidebarText: Color(0xFFFFFBEB),
    sidebarTextMuted: Color(0xFFD6D3D1),
    sidebarBorder: Color(0xFF292524),
    sidebarIsDark: true,
    headerBg: Color(0xFFFFFDF7),
    patternColor: Color(0xFFD97706),
    previewGradient: [Color(0xFF78350F), Color(0xFFF59E0B)],
  );

  static const CrmThemePreset midnightSapphire = CrmThemePreset(
    id: 'midnight_sapphire',
    name: 'Midnight Sapphire',
    subtitle: 'Deep Navy Sidebar & Ice Canvas • Hexagonal Mesh',
    pattern: CrmBackgroundPattern.hexMesh,
    scaffoldBg: Color(0xFFEFF6FF),
    cardBg: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFBFDBFE),
    primary: Color(0xFF1D4ED8),
    secondary: Color(0xFF0284C7),
    sidebarBg: Color(0xFF0F172A),
    sidebarText: Color(0xFFF8FAFC),
    sidebarTextMuted: Color(0xFF94A3B8),
    sidebarBorder: Color(0xFF1E293B),
    sidebarIsDark: true,
    headerBg: Color(0xFFF8FAFC),
    patternColor: Color(0xFF2563EB),
    previewGradient: [Color(0xFF0F172A), Color(0xFF2563EB)],
  );

  static const CrmThemePreset crimsonVelvet = CrmThemePreset(
    id: 'crimson_velvet',
    name: 'Crimson Velvet Rose',
    subtitle: 'Burgundy Executive & Rose Canvas • Geometric Waves',
    pattern: CrmBackgroundPattern.concentricWaves,
    scaffoldBg: Color(0xFFFFF1F2),
    cardBg: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFFECDD3),
    primary: Color(0xFFBE123C),
    secondary: Color(0xFF9333EA),
    sidebarBg: Color(0xFF4C0519),
    sidebarText: Color(0xFFFFF1F2),
    sidebarTextMuted: Color(0xFFFDA4AF),
    sidebarBorder: Color(0xFF881337),
    sidebarIsDark: true,
    headerBg: Color(0xFFFFF8F9),
    patternColor: Color(0xFFE11D48),
    previewGradient: [Color(0xFF881337), Color(0xFFF43F5E)],
  );

  static const List<CrmThemePreset> all = [
    corporateIndigo,
    royalEmerald,
    imperialGold,
    midnightSapphire,
    crimsonVelvet,
  ];

  static CrmThemePreset byId(String? id) {
    for (final preset in all) {
      if (preset.id == id) return preset;
    }
    return corporateIndigo;
  }
}

class CrmThemeController {
  static const String _prefsKey = 'dhankund_crm_theme_id';

  static final ValueNotifier<CrmThemePreset> current =
      ValueNotifier<CrmThemePreset>(CrmThemes.corporateIndigo);

  static Future<void> loadSavedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedId = prefs.getString(_prefsKey);
      if (savedId != null && savedId.isNotEmpty) {
        current.value = CrmThemes.byId(savedId);
      }
    } catch (_) {}
  }

  static Future<void> setTheme(CrmThemePreset preset) async {
    current.value = preset;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, preset.id);
    } catch (_) {}
  }
}

class CrmPatternBackground extends StatelessWidget {
  final CrmThemePreset preset;
  final Widget child;

  const CrmPatternBackground({
    super.key,
    required this.preset,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: preset.scaffoldBg,
      child: CustomPaint(
        painter: _CrmBackgroundPatternPainter(
          pattern: preset.pattern,
          color: preset.patternColor,
        ),
        child: child,
      ),
    );
  }
}

class _CrmBackgroundPatternPainter extends CustomPainter {
  final CrmBackgroundPattern pattern;
  final Color color;

  const _CrmBackgroundPatternPainter({
    required this.pattern,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withOpacity(0.08)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    switch (pattern) {
      case CrmBackgroundPattern.dotGrid:
        final dotPaint = Paint()
          ..color = color.withOpacity(0.11)
          ..style = PaintingStyle.fill;
        const spacing = 26.0;
        for (double y = 12; y < size.height; y += spacing) {
          for (double x = 12; x < size.width; x += spacing) {
            canvas.drawCircle(Offset(x, y), 1.4, dotPaint);
          }
        }
        break;

      case CrmBackgroundPattern.diagonalLines:
        const step = 28.0;
        for (double i = -size.height; i < size.width + size.height; i += step) {
          canvas.drawLine(
            Offset(i, 0),
            Offset(i + size.height, size.height),
            paint,
          );
        }
        break;

      case CrmBackgroundPattern.diamondLattice:
        const step = 36.0;
        for (double y = 0; y < size.height + step; y += step) {
          for (double x = 0; x < size.width + step; x += step) {
            final path = Path()
              ..moveTo(x, y - step / 2)
              ..lineTo(x + step / 2, y)
              ..lineTo(x, y + step / 2)
              ..lineTo(x - step / 2, y)
              ..close();
            canvas.drawPath(path, paint);
          }
        }
        break;

      case CrmBackgroundPattern.hexMesh:
        const r = 24.0;
        final dx = r * 1.5;
        final dy = r * math.sqrt(3);
        int col = 0;
        for (double x = 0; x < size.width + r * 2; x += dx) {
          final yOffset = (col % 2 == 0) ? 0.0 : dy / 2;
          for (double y = -dy; y < size.height + dy; y += dy) {
            final cx = x;
            final cy = y + yOffset;
            final path = Path();
            for (int k = 0; k < 6; k++) {
              final angle = (math.pi / 3) * k;
              final px = cx + r * math.cos(angle);
              final py = cy + r * math.sin(angle);
              if (k == 0) {
                path.moveTo(px, py);
              } else {
                path.lineTo(px, py);
              }
            }
            path.close();
            canvas.drawPath(path, paint);
          }
          col++;
        }
        break;

      case CrmBackgroundPattern.concentricWaves:
        const spacing = 52.0;
        final wavePaint = Paint()
          ..color = color.withOpacity(0.085)
          ..strokeWidth = 1.2
          ..style = PaintingStyle.stroke;
        for (double y = 0; y < size.height + spacing; y += spacing) {
          final path = Path()..moveTo(0, y);
          for (double x = 0; x <= size.width + 60; x += 60) {
            path.quadraticBezierTo(x + 15, y - 12, x + 30, y);
            path.quadraticBezierTo(x + 45, y + 12, x + 60, y);
          }
          canvas.drawPath(path, wavePaint);
        }
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _CrmBackgroundPatternPainter oldDelegate) {
    return oldDelegate.pattern != pattern || oldDelegate.color != color;
  }
}

/// Interactive theme picker dialog displaying all 5 CRM themes with live
/// color combination swatches & geometric pattern previews.
Future<void> showCrmThemePickerDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return ValueListenableBuilder<CrmThemePreset>(
        valueListenable: CrmThemeController.current,
        builder: (ctx, active, _) {
          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: active.primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.palette_outlined, color: active.primary, size: 22),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CRM Theme & Pattern',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      Text(
                        'Choose a color combination & background pattern',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                ),
              ],
            ),
            content: SizedBox(
              width: math.min(540.0, math.max(260.0, MediaQuery.sizeOf(ctx).width - 56)),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: CrmThemes.all.map((preset) {
                    final isSelected = active.id == preset.id;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => CrmThemeController.setTheme(preset),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isSelected ? preset.primary.withOpacity(0.06) : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected ? preset.primary : const Color(0xFFE2E8F0),
                              width: isSelected ? 2.0 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              // Mini visual preview of sidebar + patterned canvas
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 74,
                                  height: 50,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 22,
                                        color: preset.sidebarBg,
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Container(
                                              width: 10,
                                              height: 4,
                                              decoration: BoxDecoration(
                                                color: preset.primary,
                                                borderRadius: BorderRadius.circular(2),
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Container(
                                              width: 12,
                                              height: 3,
                                              color: preset.sidebarTextMuted.withOpacity(0.5),
                                            ),
                                            const SizedBox(height: 3),
                                            Container(
                                              width: 10,
                                              height: 3,
                                              color: preset.sidebarTextMuted.withOpacity(0.35),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Expanded(
                                        child: CrmPatternBackground(
                                          preset: preset,
                                          child: Center(
                                            child: Container(
                                              width: 28,
                                              height: 16,
                                              decoration: BoxDecoration(
                                                color: preset.cardBg,
                                                borderRadius: BorderRadius.circular(4),
                                                border: Border.all(color: preset.cardBorder),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            preset.name,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                        ),
                                        Container(
                                          width: 14,
                                          height: 14,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: LinearGradient(colors: preset.previewGradient),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      preset.subtitle,
                                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                                color: isSelected ? preset.primary : const Color(0xFFCBD5E1),
                                size: 22,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: active.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Done'),
              ),
            ],
          );
        },
      );
    },
  );
}
