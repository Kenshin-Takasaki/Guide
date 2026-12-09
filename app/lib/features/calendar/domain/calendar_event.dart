import 'package:flutter/foundation.dart';

import '../../../core/theme/guide_tokens.dart';

/// 単発の予定エンティティ（プライベート・学校など — 設計書 §5.3）。
@immutable
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    this.description = '',
    required this.startAt,
    required this.endAt,
    this.allDay = false,
    this.location = '',
    this.category = GuideCategory.privateEvent,
    this.memo = '',
    this.notificationMinutesBefore,
    this.version = 1,
  });

  final String id;
  final String title;
  final String description;
  final DateTime startAt;
  final DateTime endAt;
  final bool allDay;
  final String location;
  final GuideCategory category;
  final String memo;
  final int? notificationMinutesBefore;
  final int version;

  CalendarEvent copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? startAt,
    DateTime? endAt,
    bool? allDay,
    String? location,
    GuideCategory? category,
    String? memo,
    int? notificationMinutesBefore,
    bool clearNotification = false,
    int? version,
  }) {
    return CalendarEvent(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      startAt: startAt ?? this.startAt,
      endAt: endAt ?? this.endAt,
      allDay: allDay ?? this.allDay,
      location: location ?? this.location,
      category: category ?? this.category,
      memo: memo ?? this.memo,
      notificationMinutesBefore: clearNotification
          ? null
          : (notificationMinutesBefore ?? this.notificationMinutesBefore),
      version: version ?? this.version,
    );
  }
}

/// カレンダー表示元（単発予定・固定日程・シフト・期限付きタスクを統合表示する）。
enum CalendarEntrySource { event, recurrence, shift, task }

/// カレンダー（月・週・日）およびホーム画面に表示する統合アイテム。
@immutable
class CalendarEntry {
  const CalendarEntry({
    required this.id,
    required this.sourceId,
    required this.source,
    required this.title,
    required this.startAt,
    required this.endAt,
    required this.category,
    this.allDay = false,
    this.location = '',
    this.memo = '',
    this.occurrenceDateKey,
    this.isOverridden = false,
  });

  final String id;
  final String sourceId;
  final CalendarEntrySource source;
  final String title;
  final DateTime startAt;
  final DateTime endAt;
  final GuideCategory category;
  final bool allDay;
  final String location;
  final String memo;

  /// 固定日程の展開インスタンスにおける元の日付キー（'YYYY-MM-DD'）。
  final String? occurrenceDateKey;
  final bool isOverridden;

  /// 指定されたローカル日付と重なるか判定する。
  bool occursOnDate(DateTime date) {
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    if (allDay) {
      final s = DateTime(startAt.year, startAt.month, startAt.day);
      final e = DateTime(endAt.year, endAt.month, endAt.day);
      return !dayStart.isBefore(s) && !dayStart.isAfter(e);
    }
    return startAt.isBefore(dayEnd) && endAt.isAfter(dayStart);
  }
}
