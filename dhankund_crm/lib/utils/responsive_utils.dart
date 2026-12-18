import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Shared responsive layout helpers for Dhankund CRM Web.
///
/// Desktop viewports (`width > 1000`) retain the exact original desktop
/// dimensions, spacing, and layout. Mobile and tablet viewports (such as
/// mobile Google Chrome) adapt gracefully without RenderFlex overflows.
class ResponsiveUtils {
  static const double mobileBreakpoint = 720.0;
  static const double desktopBreakpoint = 1000.0;

  static double screenWidth(BuildContext context) =>
      MediaQuery.sizeOf(context).width;

  static bool isMobile(BuildContext context) =>
      screenWidth(context) < mobileBreakpoint;

  static bool isTablet(BuildContext context) {
    final w = screenWidth(context);
    return w >= mobileBreakpoint && w <= desktopBreakpoint;
  }

  static bool isDesktop(BuildContext context) =>
      screenWidth(context) > desktopBreakpoint;

  static bool isCompact(BuildContext context) =>
      screenWidth(context) <= desktopBreakpoint;

  /// Preserves [desktopWidth] on desktop viewports while capping dialog width
  /// cleanly inside narrow mobile viewports.
  static double dialogWidth(BuildContext context, double desktopWidth) {
    final w = screenWidth(context);
    if (w > desktopBreakpoint) return desktopWidth;
    final horizontalChrome = w < mobileBreakpoint ? 56.0 : 96.0;
    final available = math.max(240.0, w - horizontalChrome);
    return math.min(desktopWidth, available);
  }

  /// Preserves [desktopWidth] on desktop viewports while clamping filter/input
  /// widths safely inside mobile viewports so controls never overflow.
  static double fieldWidth(
    BuildContext context,
    double desktopWidth, {
    double mobileHorizontalInset = 64.0,
  }) {
    final w = screenWidth(context);
    if (w > desktopBreakpoint) return desktopWidth;
    if (w < mobileBreakpoint) {
      return math.max(180.0, w - mobileHorizontalInset);
    }
    final available = math.max(180.0, w - 72.0);
    return math.min(desktopWidth, available);
  }

  /// Returns [desktop] padding on desktop and [mobile] padding on mobile.
  static double pagePadding(
    BuildContext context, {
    double desktop = 24.0,
    double mobile = 12.0,
  }) {
    return isMobile(context) ? mobile : desktop;
  }
}
