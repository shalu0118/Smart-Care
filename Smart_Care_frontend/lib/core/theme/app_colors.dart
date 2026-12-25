import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'theme_notifier.dart';

class AppColors {
  final Color background;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color primary;
  final Color primaryContainer;
  final Color secondary;
  final Color secondaryContainer;
  final Color cardBorder;

  const AppColors({
    required this.background,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.primary,
    required this.primaryContainer,
    required this.secondary,
    required this.secondaryContainer,
    required this.cardBorder,
  });

  static const dark = AppColors(
    background: Color(0xFF0B1325),
    surfaceContainerLow: Color(0xFF131B2D),
    surfaceContainer: Color(0xFF171F32),
    surfaceContainerHigh: Color(0xFF222A3D),
    surfaceContainerHighest: Color(0xFF2D3448),
    onSurface: Color(0xFFDBE2FB),
    onSurfaceVariant: Color(0xFFBCC9CD),
    primary: Color(0xFF4CD7F6),
    primaryContainer: Color(0xFF06B6D4),
    secondary: Color(0xFF4FDBC8),
    secondaryContainer: Color(0xFF04B4A2),
    cardBorder: Color(0xFF222A3D),
  );

  static const light = AppColors(
    background: Color(0xFFF8FAFC),
    surfaceContainerLow: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFFFFFFF),
    surfaceContainerHigh: Color(0xFFF1F5F9),
    surfaceContainerHighest: Color(0xFFF8FAFC),
    onSurface: Color(0xFF0F172A),
    onSurfaceVariant: Color(0xFF64748B),
    primary: Color(0xFF0284C7),
    primaryContainer: Color(0xFF06B6D4),
    secondary: Color(0xFF0D9488),
    secondaryContainer: Color(0xFF10B981),
    cardBorder: Color(0xFFE2E8F0),
  );

  // High contrast: pure black or white background, strong text, bright accents.
  static const darkHighContrast = AppColors(
    background: Color(0xFF000000),
    surfaceContainerLow: Color(0xFF0A0A0A),
    surfaceContainer: Color(0xFF111111),
    surfaceContainerHigh: Color(0xFF1F1F1F),
    surfaceContainerHighest: Color(0xFF333333),
    onSurface: Color(0xFFFFFFFF),
    onSurfaceVariant: Color(0xFFEDEDED),
    primary: Color(0xFF5CE1FF),
    primaryContainer: Color(0xFF5CE1FF),
    secondary: Color(0xFF5CFFE6),
    secondaryContainer: Color(0xFF5CFFE6),
    cardBorder: Color(0xFFFFFFFF),
  );

  static const lightHighContrast = AppColors(
    background: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFFFFFFF),
    surfaceContainerHigh: Color(0xFFE8E8E8),
    surfaceContainerHighest: Color(0xFFD6D6D6),
    onSurface: Color(0xFF000000),
    onSurfaceVariant: Color(0xFF1A1A1A),
    primary: Color(0xFF00497A),
    primaryContainer: Color(0xFF00497A),
    secondary: Color(0xFF005248),
    secondaryContainer: Color(0xFF005248),
    cardBorder: Color(0xFF000000),
  );

  static AppColors of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Listening here makes every screen redraw when high contrast changes.
    final highContrast = Provider.of<ThemeNotifier>(context).highContrast;
    if (highContrast) return isDark ? darkHighContrast : lightHighContrast;
    return isDark ? dark : light;
  }
}
