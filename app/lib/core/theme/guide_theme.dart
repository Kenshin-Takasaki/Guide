import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme_mode.dart';
import 'guide_tokens.dart';

/// Guide の3テーマ（White / Dark / Blue Black）を構築するファクトリ。
///
/// - Flat Design（影を抑え、面と境界線で階層を表現）
/// - jp-ui-ux 準拠の日本語文字組み（本文行間 1.7、見出し字間 +0.04〜0.05em、最小 12px）
abstract final class GuideTheme {
  static const List<String> _jpFallback = [
    'Yu Gothic UI',
    'Yu Gothic',
    'Meiryo',
    'sans-serif',
  ];

  static ThemeData build(
    GuideThemeMode mode, {
    Brightness platformBrightness = Brightness.light,
  }) {
    final resolvedMode = switch (mode) {
      GuideThemeMode.system =>
        platformBrightness == Brightness.dark
            ? GuideThemeMode.dark
            : GuideThemeMode.white,
      _ => mode,
    };

    final (colors, brightness) = switch (resolvedMode) {
      GuideThemeMode.white => (GuideColors.white, Brightness.light),
      GuideThemeMode.dark => (GuideColors.dark, Brightness.dark),
      GuideThemeMode.blueBlack => (GuideColors.blueBlack, Brightness.dark),
      GuideThemeMode.system => (GuideColors.white, Brightness.light),
    };

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.primary,
      onPrimary: colors.onPrimary,
      secondary: colors.accent,
      onSecondary: brightness == Brightness.dark
          ? const Color(0xFF0E0F11)
          : Colors.white,
      error: colors.destructive,
      onError: brightness == Brightness.dark
          ? const Color(0xFF0E0F11)
          : Colors.white,
      surface: colors.surface,
      onSurface: colors.foreground,
      surfaceContainerHighest: colors.surfaceVariant,
      onSurfaceVariant: colors.mutedForeground,
      outline: colors.border,
      outlineVariant: colors.border,
    );

    final textTheme = _buildTextTheme(colors);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.background,
      canvasColor: colors.surface,
      dividerColor: colors.border,
      textTheme: textTheme,
      extensions: [colors],
      appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        foregroundColor: colors.foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: GuideRadius.mdAll,
          side: BorderSide(color: colors.border),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.border,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          minimumSize: const Size(88, 44),
          padding: const EdgeInsets.symmetric(
            horizontal: GuideSpacing.md,
            vertical: GuideSpacing.sm,
          ),
          shape: RoundedRectangleBorder(borderRadius: GuideRadius.smAll),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.foreground,
          minimumSize: const Size(88, 44),
          padding: const EdgeInsets.symmetric(
            horizontal: GuideSpacing.md,
            vertical: GuideSpacing.sm,
          ),
          side: BorderSide(color: colors.border),
          shape: RoundedRectangleBorder(borderRadius: GuideRadius.smAll),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.primary,
          minimumSize: const Size(64, 40),
          shape: RoundedRectangleBorder(borderRadius: GuideRadius.smAll),
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: GuideSpacing.md,
          vertical: GuideSpacing.sm,
        ),
        border: OutlineInputBorder(
          borderRadius: GuideRadius.smAll,
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: GuideRadius.smAll,
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: GuideRadius.smAll,
          borderSide: BorderSide(color: colors.focusRing, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: GuideRadius.smAll,
          borderSide: BorderSide(color: colors.destructive),
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: colors.mutedForeground,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: colors.mutedForeground.withValues(alpha: 0.75),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return colors.onPrimary;
          return colors.mutedForeground;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return colors.primary;
          return colors.surfaceVariant;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return colors.border;
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: GuideRadius.lgAll,
          side: BorderSide(color: colors.border),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.foreground,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: colors.background,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: GuideRadius.smAll),
      ),
    );
  }

  static TextTheme _buildTextTheme(GuideColors colors) {
    TextStyle jp({
      required double size,
      required double height,
      FontWeight weight = FontWeight.w400,
      double letterSpacing = 0,
      Color? color,
    }) {
      if (!GoogleFonts.config.allowRuntimeFetching) {
        return TextStyle(
          fontSize: size,
          height: height,
          fontWeight: weight,
          letterSpacing: letterSpacing,
          color: color ?? colors.foreground,
          fontFamilyFallback: _jpFallback,
        );
      }
      return GoogleFonts.notoSansJp(
        fontSize: size,
        height: height,
        fontWeight: weight,
        letterSpacing: letterSpacing,
        color: color ?? colors.foreground,
      ).copyWith(fontFamilyFallback: _jpFallback);
    }

    return TextTheme(
      // display: 28px / 行間 1.4 / 字間 +0.05em (1.4px) / 700
      headlineLarge: jp(
        size: 28,
        height: 1.4,
        weight: FontWeight.w700,
        letterSpacing: 1.4,
      ),
      // title: 22px / 行間 1.4 / 字間 +0.04em (0.88px) / 700
      headlineSmall: jp(
        size: 22,
        height: 1.4,
        weight: FontWeight.w700,
        letterSpacing: 0.88,
      ),
      // heading: 18px / 行間 1.45 / 字間 +0.04em (0.72px) / 700
      titleLarge: jp(
        size: 18,
        height: 1.45,
        weight: FontWeight.w700,
        letterSpacing: 0.72,
      ),
      titleMedium: jp(
        size: 16,
        height: 1.5,
        weight: FontWeight.w700,
        letterSpacing: 0.4,
      ),
      // body: 15px / 行間 1.7 / 字間 0 / 400
      bodyLarge: jp(size: 15, height: 1.7, weight: FontWeight.w400),
      bodyMedium: jp(size: 14, height: 1.7, weight: FontWeight.w400),
      // caption: 12px（最小サイズ）
      bodySmall: jp(
        size: 12,
        height: 1.6,
        weight: FontWeight.w400,
        color: colors.mutedForeground,
      ),
      labelLarge: jp(size: 14, height: 1.4, weight: FontWeight.w500),
      labelMedium: jp(size: 13, height: 1.5, weight: FontWeight.w500),
      labelSmall: jp(
        size: 12,
        height: 1.5,
        weight: FontWeight.w500,
        color: colors.mutedForeground,
      ),
    );
  }

  /// 時刻・金額・件数など桁揃えが必要な数値用スタイル（Inter + tabularFigures）。
  static TextStyle numericStyle(
    BuildContext context, {
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
  }) {
    final c = color ?? context.guideColors.foreground;
    if (!GoogleFonts.config.allowRuntimeFetching) {
      return TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: c,
        fontFeatures: const [FontFeature.tabularFigures()],
        fontFamilyFallback: _jpFallback,
      );
    }
    return GoogleFonts.inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: c,
      fontFeatures: const [FontFeature.tabularFigures()],
    ).copyWith(fontFamilyFallback: _jpFallback);
  }
}
