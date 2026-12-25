import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/body_metrics.dart';

enum AppAccentPreset {
  teal('青碧', Color(0xFF0D9488)),
  indigo('晴靛', Color(0xFF2563EB)),
  terracotta('暖陶', Color(0xFFD97706)),
  graphite('石墨', Color(0xFF52525B));

  const AppAccentPreset(this.label, this.seedColor);
  final String label;
  final Color seedColor;
}

/// Ensures nested radii stay concentric: inner = max(0, outer - inset).
double concentricRadius(double outerRadius, double inset) =>
    math.max(0.0, outerRadius - inset);

/// WCAG 2.2 AA adaptive foreground brightness lift for dark surfaces.
Color resolveAdaptivePrimary(Color seedAccent, {required bool isDark}) {
  if (!isDark) return seedAccent;
  final hsl = HSLColor.fromColor(seedAccent);
  if (hsl.saturation < 0.15) {
    return hsl.withLightness(math.max(hsl.lightness, 0.80)).toColor();
  }
  return hsl
      .withLightness(math.max(hsl.lightness, 0.66))
      .withSaturation(math.min(hsl.saturation, 0.85))
      .toColor();
}

/// Returns high-contrast foreground text color for any filled button/badge.
Color resolveOnColor(Color background) {
  return background.computeLuminance() > 0.45
      ? const Color(0xFF111318)
      : const Color(0xFFFFFFFF);
}

/// Avatar palette for distinguishing family members.
const List<Color> kMemberAvatarColors = [
  Color(0xFF0D9488),
  Color(0xFF2563EB),
  Color(0xFFD97706),
  Color(0xFFDB2777),
  Color(0xFF7C3AED),
  Color(0xFF059669),
];

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.isDark,
    required this.canvas,
    required this.surface,
    required this.surfaceSubtle,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.adaptiveAccent,
    required this.onAccent,
    required this.accentSoft,
    required this.good,
    required this.goodSoft,
    required this.info,
    required this.infoSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
  });

  final bool isDark;
  final Color canvas;
  final Color surface;
  final Color surfaceSubtle;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color adaptiveAccent;
  final Color onAccent;
  final Color accentSoft;
  final Color good;
  final Color goodSoft;
  final Color info;
  final Color infoSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;

  (Color fg, Color bg) toneColors(MetricTone tone) {
    return switch (tone) {
      MetricTone.good => (good, goodSoft),
      MetricTone.info => (info, infoSoft),
      MetricTone.warning => (warning, warningSoft),
      MetricTone.danger => (danger, dangerSoft),
      MetricTone.neutral => (textMuted, surfaceSubtle),
    };
  }

  factory AppPalette.fromSeed(Color seed, {required bool isDark}) {
    final adaptive = resolveAdaptivePrimary(seed, isDark: isDark);
    final buttonBg = isDark ? adaptive : seed;
    final onButton = resolveOnColor(buttonBg);

    if (isDark) {
      final canvas = Color.lerp(const Color(0xFF0A0B0E), seed, 0.04)!;
      return AppPalette(
        isDark: true,
        canvas: canvas,
        surface: const Color(0xFF15171C),
        surfaceSubtle: const Color(0xFF21242B),
        border: Colors.white.withValues(alpha: 0.09),
        textPrimary: const Color(0xFFF4F4F6),
        textSecondary: const Color(0xFFD0D4DC),
        textMuted: const Color(0xFF9EA5B2),
        accent: buttonBg,
        adaptiveAccent: adaptive,
        onAccent: onButton,
        accentSoft: adaptive.withValues(alpha: 0.16),
        good: const Color(0xFF4ADE80),
        goodSoft: const Color(0xFF22C55E).withValues(alpha: 0.16),
        info: const Color(0xFF60A5FA),
        infoSoft: const Color(0xFF3B82F6).withValues(alpha: 0.16),
        warning: const Color(0xFFFBBF24),
        warningSoft: const Color(0xFFF59E0B).withValues(alpha: 0.18),
        danger: const Color(0xFFF87171),
        dangerSoft: const Color(0xFFEF4444).withValues(alpha: 0.18),
      );
    }

    final canvas = Color.lerp(const Color(0xFFF4F5F7), seed, 0.03)!;
    return AppPalette(
      isDark: false,
      canvas: canvas,
      surface: const Color(0xFFFFFFFF),
      surfaceSubtle: const Color(0xFFF0F2F6),
      border: Colors.black.withValues(alpha: 0.075),
      textPrimary: const Color(0xFF18181B),
      textSecondary: const Color(0xFF3F4450),
      textMuted: const Color(0xFF5E6472),
      accent: buttonBg,
      adaptiveAccent: adaptive,
      onAccent: onButton,
      accentSoft: seed.withValues(alpha: 0.12),
      good: const Color(0xFF15803D),
      goodSoft: const Color(0xFFDCFCE7),
      info: const Color(0xFF1D4ED8),
      infoSoft: const Color(0xFFDBEAFE),
      warning: const Color(0xFFB45309),
      warningSoft: const Color(0xFFFEF3C7),
      danger: const Color(0xFFB91C1C),
      dangerSoft: const Color(0xFFFEE2E2),
    );
  }

  @override
  AppPalette copyWith({
    bool? isDark,
    Color? canvas,
    Color? surface,
    Color? surfaceSubtle,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? adaptiveAccent,
    Color? onAccent,
    Color? accentSoft,
    Color? good,
    Color? goodSoft,
    Color? info,
    Color? infoSoft,
    Color? warning,
    Color? warningSoft,
    Color? danger,
    Color? dangerSoft,
  }) {
    return AppPalette(
      isDark: isDark ?? this.isDark,
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      adaptiveAccent: adaptiveAccent ?? this.adaptiveAccent,
      onAccent: onAccent ?? this.onAccent,
      accentSoft: accentSoft ?? this.accentSoft,
      good: good ?? this.good,
      goodSoft: goodSoft ?? this.goodSoft,
      info: info ?? this.info,
      infoSoft: infoSoft ?? this.infoSoft,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      isDark: t < 0.5 ? isDark : other.isDark,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      adaptiveAccent: Color.lerp(adaptiveAccent, other.adaptiveAccent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      good: Color.lerp(good, other.good, t)!,
      goodSoft: Color.lerp(goodSoft, other.goodSoft, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
    );
  }
}

extension AppThemeX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}

class AppTheme {
  const AppTheme._();

  static const List<FontFeature> tabularFeatures = [
    FontFeature.tabularFigures(),
  ];

  static const String monoFamily = 'monospace';
  static const List<String> monoFallback = [
    'Roboto Mono',
    'SF Mono',
    'Menlo',
    'sans-serif',
  ];

  /// Strict monospace numeric style (`monospace` + `tabularFigures`)
  /// so dynamic digits stay pixel-locked across all Android ROMs.
  static TextStyle monoNumeric({
    required double fontSize,
    required Color color,
    FontWeight fontWeight = FontWeight.w700,
    double? height,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: monoFamily,
      fontFamilyFallback: monoFallback,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontFeatures: tabularFeatures,
    );
  }

  static ThemeData build(AppAccentPreset preset, {required bool isDark}) {
    final p = AppPalette.fromSeed(preset.seedColor, isDark: isDark);
    final overlay = isDark
        ? SystemUiOverlayStyle.light.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: p.surface,
            systemNavigationBarIconBrightness: Brightness.light,
          )
        : SystemUiOverlayStyle.dark.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: p.surface,
            systemNavigationBarIconBrightness: Brightness.dark,
          );

    final colorScheme = ColorScheme(
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.adaptiveAccent,
      onSecondary: p.onAccent,
      error: p.danger,
      onError: Colors.white,
      surface: p.surface,
      onSurface: p.textPrimary,
      outline: p.border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: p.canvas,
      splashFactory: NoSplash.splashFactory,
      extensions: [p],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: overlay,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: p.textPrimary,
        ),
        iconTheme: IconThemeData(color: p.textPrimary, size: 22),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: p.border, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceSubtle,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.adaptiveAccent, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: isDark ? 4 : 8,
        backgroundColor: isDark ? const Color(0xFF23262F) : p.surface,
        contentTextStyle: TextStyle(
          color: p.textPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: p.adaptiveAccent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.black.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        elevation: 0,
        height: 68,
        indicatorColor: p.accentSoft,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? p.adaptiveAccent : p.textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? p.adaptiveAccent : p.textMuted,
          );
        }),
      ),
    );
  }
}
