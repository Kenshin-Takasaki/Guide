import 'package:material_ui/material_ui.dart';

/// 余白トークン（4/8dp リズム — design-system/guide/MASTER.md §7）
abstract final class GuideSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
}

/// 角丸トークン（MASTER.md §7）
abstract final class GuideRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double full = 999;

  static final BorderRadius smAll = BorderRadius.circular(sm);
  static final BorderRadius mdAll = BorderRadius.circular(md);
  static final BorderRadius lgAll = BorderRadius.circular(lg);
  static final BorderRadius fullAll = BorderRadius.circular(full);
}

/// アニメーション時間・カーブトークン（MASTER.md §9）
abstract final class GuideMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration emphasized = Duration(milliseconds: 350);

  static const Curve enterCurve = Curves.easeOutCubic;
  static const Curve exitCurve = Curves.easeInCubic;

  /// アニメーション軽減設定・OS設定の両方を考慮した実効時間を返す。
  static Duration resolve(
    BuildContext context,
    Duration base, {
    bool reduceMotion = false,
  }) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion || disableAnimations) {
      return Duration.zero;
    }
    return base;
  }
}

/// 予定・タスクのカテゴリー種別（MASTER.md §3.1）
///
/// 色だけでなく必ずアイコン・ラベルと併用する。
enum GuideCategory {
  school('学校・時間割', Icons.school_outlined),
  classroom('課題', Icons.menu_book_outlined),
  shift('アルバイト', Icons.work_outline),
  privateEvent('プライベート', Icons.favorite_border),
  recurring('固定日程', Icons.repeat),
  task('タスク', Icons.check_box_outlined);

  const GuideCategory(this.label, this.icon);

  final String label;
  final IconData icon;

  Color colorFor(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return switch (this) {
      GuideCategory.school =>
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
      GuideCategory.classroom =>
        isDark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED),
      GuideCategory.shift =>
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
      GuideCategory.privateEvent =>
        isDark ? const Color(0xFFF472B6) : const Color(0xFFBE185D),
      GuideCategory.recurring =>
        isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
      GuideCategory.task =>
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
    };
  }
}

/// 3テーマ共通のセマンティックカラートークン（MASTER.md §3）
@immutable
class GuideColors extends ThemeExtension<GuideColors> {
  const GuideColors({
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.foreground,
    required this.mutedForeground,
    required this.border,
    required this.primary,
    required this.onPrimary,
    required this.accent,
    required this.destructive,
    required this.success,
    required this.focusRing,
  });

  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color foreground;
  final Color mutedForeground;
  final Color border;
  final Color primary;
  final Color onPrimary;
  final Color accent;
  final Color destructive;
  final Color success;
  final Color focusRing;

  static const GuideColors white = GuideColors(
    background: Color(0xFFF7F8FA),
    surface: Color(0xFFFFFFFF),
    surfaceVariant: Color(0xFFEEF1F4),
    foreground: Color(0xFF14181F),
    mutedForeground: Color(0xFF4B5563),
    border: Color(0xFFD5DAE1),
    primary: Color(0xFF0F766E),
    onPrimary: Color(0xFFFFFFFF),
    accent: Color(0xFFC2410C),
    destructive: Color(0xFFB91C1C),
    success: Color(0xFF15803D),
    focusRing: Color(0xFF0F766E),
  );

  static const GuideColors dark = GuideColors(
    background: Color(0xFF0E0F11),
    surface: Color(0xFF17191C),
    surfaceVariant: Color(0xFF202328),
    foreground: Color(0xFFECEEF1),
    mutedForeground: Color(0xFFA3A9B3),
    border: Color(0xFF2E3238),
    primary: Color(0xFF2DD4BF),
    onPrimary: Color(0xFF042F2E),
    accent: Color(0xFFFB923C),
    destructive: Color(0xFFF87171),
    success: Color(0xFF4ADE80),
    focusRing: Color(0xFF5EEAD4),
  );

  static const GuideColors blueBlack = GuideColors(
    background: Color(0xFF070D1A),
    surface: Color(0xFF0D1628),
    surfaceVariant: Color(0xFF142036),
    foreground: Color(0xFFE6EDF7),
    mutedForeground: Color(0xFF9AA8BD),
    border: Color(0xFF1F2D47),
    primary: Color(0xFF22D3EE),
    onPrimary: Color(0xFF052530),
    accent: Color(0xFFFBBF24),
    destructive: Color(0xFFF87171),
    success: Color(0xFF4ADE80),
    focusRing: Color(0xFF67E8F9),
  );

  @override
  GuideColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceVariant,
    Color? foreground,
    Color? mutedForeground,
    Color? border,
    Color? primary,
    Color? onPrimary,
    Color? accent,
    Color? destructive,
    Color? success,
    Color? focusRing,
  }) {
    return GuideColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      foreground: foreground ?? this.foreground,
      mutedForeground: mutedForeground ?? this.mutedForeground,
      border: border ?? this.border,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      accent: accent ?? this.accent,
      destructive: destructive ?? this.destructive,
      success: success ?? this.success,
      focusRing: focusRing ?? this.focusRing,
    );
  }

  @override
  GuideColors lerp(ThemeExtension<GuideColors>? other, double t) {
    if (other is! GuideColors) return this;
    return GuideColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      foreground: Color.lerp(foreground, other.foreground, t)!,
      mutedForeground: Color.lerp(mutedForeground, other.mutedForeground, t)!,
      border: Color.lerp(border, other.border, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      destructive: Color.lerp(destructive, other.destructive, t)!,
      success: Color.lerp(success, other.success, t)!,
      focusRing: Color.lerp(focusRing, other.focusRing, t)!,
    );
  }
}

/// `context.guideColors` で安全にトークンを取得する拡張。
extension GuideThemeContext on BuildContext {
  GuideColors get guideColors =>
      Theme.of(this).extension<GuideColors>() ?? GuideColors.white;
}
