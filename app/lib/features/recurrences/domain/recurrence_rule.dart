import 'package:flutter/foundation.dart';

import '../../../core/theme/guide_tokens.dart';

/// 繰り返しの種類（設計書 §5.1）。
enum RecurrenceType {
  daily('daily', '毎日'),
  weekly('weekly', '毎週'),
  weekdays('weekdays', '曜日指定'),
  monthlyDay('monthly_day', '毎月指定日'),
  monthlyNthWeekday('monthly_nth_weekday', '毎月第n曜日'),
  yearly('yearly', '毎年');

  const RecurrenceType(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static RecurrenceType fromStorageKey(String key) {
    return RecurrenceType.values.firstWhere(
      (e) => e.storageKey == key,
      orElse: () => RecurrenceType.weekly,
    );
  }
}

/// 固定日程ルールエンティティ。
@immutable
class RecurrenceRule {
  const RecurrenceRule({
    required this.id,
    required this.title,
    this.category = GuideCategory.recurring,
    required this.type,
    this.weekdays = const [],
    this.dayOfMonth,
    this.nthWeek,
    this.nthWeekday,
    this.monthOfYear,
    this.startTimeMinutes = 540,
    this.endTimeMinutes = 600,
    this.allDay = false,
    this.location = '',
    this.memo = '',
    required this.startDate,
    this.endDate,
    this.enabled = true,
    this.version = 1,
  });

  final String id;
  final String title;
  final GuideCategory category;
  final RecurrenceType type;

  /// 1=月 .. 7=日
  final List<int> weekdays;
  final int? dayOfMonth;

  /// 1..5 または -1（最終）
  final int? nthWeek;

  /// 1=月 .. 7=日
  final int? nthWeekday;

  /// 1..12
  final int? monthOfYear;
  final int startTimeMinutes;
  final int endTimeMinutes;
  final bool allDay;
  final String location;
  final String memo;
  final DateTime startDate;
  final DateTime? endDate;
  final bool enabled;
  final int version;

  /// 人間が読みやすい繰り返し説明文（日本語）。
  String describeRule() {
    const names = ['月', '火', '水', '木', '金', '土', '日'];
    switch (type) {
      case RecurrenceType.daily:
        return '毎日';
      case RecurrenceType.weekly:
        final wd = weekdays.isNotEmpty ? weekdays.first : startDate.weekday;
        return '毎週${names[wd - 1]}曜日';
      case RecurrenceType.weekdays:
        final sorted = [...weekdays]..sort();
        if (sorted.isEmpty) return '曜日指定';
        final label = sorted.map((d) => names[d - 1]).join('・');
        return '毎週 $label';
      case RecurrenceType.monthlyDay:
        final d = dayOfMonth ?? startDate.day;
        return '毎月$d日';
      case RecurrenceType.monthlyNthWeekday:
        final n = nthWeek ?? 1;
        final wd = nthWeekday ?? startDate.weekday;
        final nLabel = n == -1 ? '最終' : '第$n';
        return '毎月$nLabel${names[wd - 1]}曜日';
      case RecurrenceType.yearly:
        final m = monthOfYear ?? startDate.month;
        final d = dayOfMonth ?? startDate.day;
        return '毎年$m月$d日';
    }
  }

  /// 時刻表示（例：`09:00〜10:30` / `終日`）。
  String describeTime() {
    if (allDay) return '終日';
    String fmt(int mins) {
      final h = (mins ~/ 60).toString().padLeft(2, '0');
      final m = (mins % 60).toString().padLeft(2, '0');
      return '$h:$m';
    }

    return '${fmt(startTimeMinutes)}〜${fmt(endTimeMinutes)}';
  }
}

enum RecurrenceExceptionType {
  skip('skip', '休み'),
  override('override', '変更');

  const RecurrenceExceptionType(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static RecurrenceExceptionType fromStorageKey(String key) {
    return RecurrenceExceptionType.values.firstWhere(
      (e) => e.storageKey == key,
      orElse: () => RecurrenceExceptionType.skip,
    );
  }
}

/// 固定日程の例外エンティティ（特定日休み・特定日変更）。
@immutable
class RecurrenceExceptionItem {
  const RecurrenceExceptionItem({
    required this.id,
    required this.recurrenceId,
    required this.originalDateKey,
    required this.type,
    this.overrideTitle,
    this.overrideStartTimeMinutes,
    this.overrideEndTimeMinutes,
    this.overrideLocation,
    this.overrideMemo,
    this.version = 1,
  });

  final String id;
  final String recurrenceId;
  final String originalDateKey;
  final RecurrenceExceptionType type;
  final String? overrideTitle;
  final int? overrideStartTimeMinutes;
  final int? overrideEndTimeMinutes;
  final String? overrideLocation;
  final String? overrideMemo;
  final int version;
}
