import 'package:intl/intl.dart';

/// jp-ui-ux 準拠の日本語表記フォーマッタ（MASTER.md §5）
abstract final class JpFormat {
  static const List<String> _weekdays = ['月', '火', '水', '木', '金', '土', '日'];
  static final NumberFormat _yenFormat = NumberFormat('#,##0', 'ja_JP');

  /// 標準日付：`2026年12月9日（水）`
  static String fullDate(DateTime date) {
    final w = _weekdays[date.weekday - 1];
    return '${date.year}年${date.month}月${date.day}日（$w）';
  }

  /// 狭い場所向け：`12月9日（水）`
  static String shortDate(DateTime date) {
    final w = _weekdays[date.weekday - 1];
    return '${date.month}月${date.day}日（$w）';
  }

  /// 時刻：`18:00`
  static String time(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// 時刻範囲：`18:00〜22:00`（波ダッシュで統一）
  static String timeRange(DateTime start, DateTime end) =>
      '${time(start)}〜${time(end)}';

  /// 金額：`12,480円`
  static String yen(int amount) => '${_yenFormat.format(amount)}円';

  /// 割合：`75%`
  static String percent(num ratio) => '${(ratio * 100).round()}%';

  /// 時間長さ：`3時間30分`
  static String durationMinutes(int totalMinutes) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h == 0) return '$m分';
    if (m == 0) return '$h時間';
    return '$h時間$m分';
  }
}
