import 'package:flutter/material.dart';

/// Palet warna dari frame "Best Design" Pharmadex di Figma,
/// adaptif untuk tema terang (putih-biru) dan gelap (hitam-biru).
class AppColors {
  const AppColors._();

  // Brand blues (Best Design)
  static const Color primary = Color(0xFF2563EB);
  static const Color primaryDark = Color(0xFF3B82F6);
  static const Color primaryDeep = Color(0xFF1D4ED8);
  static const Color primarySoft = Color(0xFFEFF6FF);
  static const Color primarySoftDark = Color(0xFF172554);

  // Surfaces
  static const Color lightBackground = Color(0xFFF3F5FA);
  static const Color lightSurface = Colors.white;
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightText = Color(0xFF0F172A);
  static const Color lightMuted = Color(0xFF64748B);

  static const Color darkBackground = Color(0xFF050A14);
  static const Color darkSurface = Color(0xFF0D1526);
  static const Color darkSurfaceHigh = Color(0xFF132038);
  static const Color darkBorder = Color(0xFF1E3A5F);
  static const Color darkText = Color(0xFFF1F5F9);
  static const Color darkMuted = Color(0xFF94A3B8);

  // Semantic statuses
  static const Color safe = Color(0xFF10B981);
  static const Color safeText = Color(0xFF047857);
  static const Color safeBgLight = Color(0xFFECFDF5);
  static const Color safeBgDark = Color(0xFF064E3B);

  static const Color warning = Color(0xFFF59E0B);
  static const Color warningText = Color(0xFFB45309);
  static const Color warningBgLight = Color(0xFFFFFBEB);
  static const Color warningBgDark = Color(0xFF451A03);

  static const Color danger = Color(0xFFEF4444);
  static const Color dangerText = Color(0xFFDC2626);
  static const Color dangerBgLight = Color(0xFFFEF2F2);
  static const Color dangerBgDark = Color(0xFF450A0A);

  static Color safeBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? safeBgDark.withValues(alpha: 0.65)
      : safeBgLight;

  static Color safeFg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF34D399)
      : safeText;

  static Color warningBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? warningBgDark.withValues(alpha: 0.7)
      : warningBgLight;

  static Color warningFg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFFBBF24)
      : warningText;

  static Color dangerBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? dangerBgDark.withValues(alpha: 0.7)
      : dangerBgLight;

  static Color dangerFg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFF87171)
      : dangerText;

  static Color softBlueBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? primarySoftDark.withValues(alpha: 0.8)
      : primarySoft;
}
