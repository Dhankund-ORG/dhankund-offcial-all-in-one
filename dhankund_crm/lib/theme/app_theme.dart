import 'package:flutter/material.dart';
import 'crm_theme_controller.dart';

class AppTheme {
  // Brand colors (Mapped to Clean Corporate Light Theme)
  static const Color obsidianDark = Color(0xFFF8F9FC);   // Scaffold background (Slate 50)
  static const Color obsidianMedium = Color(0xFFFFFFFF); // Card background (White)
  static const Color obsidianLight = Color(0xFFF1F5F9);  // Input background / Hover (Slate 100)
  static const Color royalGold = Color(0xFF4F46E5);      // Primary Accent (Indigo 600)
  static const Color brightGold = Color(0xFF2563EB);     // Secondary Accent (Blue 600)
  static const Color emeraldGreen = Color(0xFF10B981);   // Success status (Emerald 500)
  static const Color rubyRed = Color(0xFFEF4444);        // Error status (Rose 500)
  static const Color textPrimary = Color(0xFF0F172A);    // Primary Text (Slate 900)
  static const Color textSecondary = Color(0xFF64748B);  // Secondary Text (Slate 500)
  static const Color goldAccent = Color(0xFF818CF8);     // Highlight Accent

  // Background Solid / Soft Gradient
  static const BoxDecoration backgroundGradient = BoxDecoration(
    color: obsidianDark,
  );

  // Glassmorphic Decoration (Adapts dynamically to active CRM theme)
  static BoxDecoration glassDecoration({
    Color color = Colors.white,
    double borderRadius = 16.0,
    double borderWidth = 1.0,
    bool showBorder = true,
  }) {
    final preset = CrmThemeController.current.value;
    return BoxDecoration(
      color: color == Colors.white ? preset.cardBg : color,
      borderRadius: BorderRadius.circular(borderRadius),
      border: showBorder
          ? Border.all(
              color: preset.cardBorder,
              width: borderWidth,
            )
          : null,
      boxShadow: [
        BoxShadow(
          color: preset.primary.withOpacity(0.05),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  // Highlighted Glassmorphic Decoration (Active theme accent tint)
  static BoxDecoration goldGlassDecoration({
    double borderRadius = 16.0,
  }) {
    final preset = CrmThemeController.current.value;
    return BoxDecoration(
      color: preset.primary.withOpacity(0.06),
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(
        color: preset.primary.withOpacity(0.25),
        width: 1.0,
      ),
      boxShadow: [
        BoxShadow(
          color: preset.primary.withOpacity(0.03),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  static ThemeData get themeData => buildThemeData(CrmThemeController.current.value);

  static ThemeData buildThemeData(CrmThemePreset preset) {
    final primary = preset.primary;
    final secondary = preset.secondary;
    return ThemeData.light().copyWith(
      scaffoldBackgroundColor: preset.scaffoldBg,
      primaryColor: primary,
      colorScheme: const ColorScheme.light().copyWith(
        primary: primary,
        secondary: secondary,
        surface: preset.cardBg,
        error: rubyRed,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: preset.headerBg,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: textPrimary),
        titleTextStyle: const TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
      textTheme: TextTheme(
        headlineLarge: const TextStyle(color: textPrimary, fontSize: 32, fontWeight: FontWeight.bold, letterSpacing: 0.5),
        headlineMedium: const TextStyle(color: textPrimary, fontSize: 24, fontWeight: FontWeight.bold),
        titleLarge: const TextStyle(color: textPrimary, fontSize: 20, fontWeight: FontWeight.w600),
        titleMedium: const TextStyle(color: textPrimary, fontSize: 16, fontWeight: FontWeight.w500),
        bodyLarge: const TextStyle(color: textPrimary, fontSize: 16),
        bodyMedium: const TextStyle(color: textSecondary, fontSize: 14),
        labelLarge: TextStyle(color: primary, fontSize: 14, fontWeight: FontWeight.bold),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: preset.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: preset.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        labelStyle: const TextStyle(color: textSecondary),
        hintStyle: const TextStyle(color: textSecondary),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: BorderSide(color: primary),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      tabBarTheme: TabBarThemeData(
        indicatorColor: primary,
        labelColor: primary,
        unselectedLabelColor: textSecondary,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
      ),
    );
  }
}
