import '../../calendar/domain/calendar_event.dart';
import 'recurrence_rule.dart';

/// 固定日程ルールを任意の日付範囲に展開する純粋関数エンジン。
///
/// データベースには展開後のインスタンスを保存せず、表示時にルール＋例外から生成する。
abstract final class RecurrenceExpander {
  /// 日付キー（`'YYYY-MM-DD'`）を作成する。
  static String dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// [rangeStart] 〜 [rangeEnd]（両端を含む日付）の範囲に展開する。
  static List<CalendarEntry> expand({
    required List<RecurrenceRule> rules,
    required List<RecurrenceExceptionItem> exceptions,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) {
    final startDay = DateTime(rangeStart.year, rangeStart.month, rangeStart.day);
    final endDay = DateTime(rangeEnd.year, rangeEnd.month, rangeEnd.day);
    if (endDay.isBefore(startDay)) return const [];

    // recurrenceId + dateKey -> exception の高速ルックアップ
    final exceptionMap = <String, RecurrenceExceptionItem>{};
    for (final ex in exceptions) {
      exceptionMap['${ex.recurrenceId}_${ex.originalDateKey}'] = ex;
    }

    final result = <CalendarEntry>[];
    for (final rule in rules) {
      if (!rule.enabled) continue;

      final ruleStart = DateTime(
        rule.startDate.year,
        rule.startDate.month,
        rule.startDate.day,
      );
      final ruleEnd = rule.endDate == null
          ? null
          : DateTime(
              rule.endDate!.year,
              rule.endDate!.month,
              rule.endDate!.day,
            );

      final effectiveStart =
          startDay.isAfter(ruleStart) ? startDay : ruleStart;
      final effectiveEnd = (ruleEnd != null && ruleEnd.isBefore(endDay))
          ? ruleEnd
          : endDay;

      if (effectiveEnd.isBefore(effectiveStart)) continue;

      for (var day = effectiveStart;
          !day.isAfter(effectiveEnd);
          day = day.add(const Duration(days: 1))) {
        if (!_matchesRule(rule, day)) continue;

        final key = dateKey(day);
        final ex = exceptionMap['${rule.id}_$key'];

        if (ex?.type == RecurrenceExceptionType.skip) {
          continue;
        }

        final isOverridden = ex?.type == RecurrenceExceptionType.override;
        final title = (isOverridden && ex?.overrideTitle != null)
            ? ex!.overrideTitle!
            : rule.title;
        final startMin = (isOverridden && ex?.overrideStartTimeMinutes != null)
            ? ex!.overrideStartTimeMinutes!
            : rule.startTimeMinutes;
        final endMin = (isOverridden && ex?.overrideEndTimeMinutes != null)
            ? ex!.overrideEndTimeMinutes!
            : rule.endTimeMinutes;
        final location = (isOverridden && ex?.overrideLocation != null)
            ? ex!.overrideLocation!
            : rule.location;
        final memo = (isOverridden && ex?.overrideMemo != null)
            ? ex!.overrideMemo!
            : rule.memo;

        final startAt = rule.allDay
            ? DateTime(day.year, day.month, day.day)
            : DateTime(
                day.year,
                day.month,
                day.day,
                startMin ~/ 60,
                startMin % 60,
              );
        var endAt = rule.allDay
            ? DateTime(day.year, day.month, day.day, 23, 59)
            : DateTime(
                day.year,
                day.month,
                day.day,
                endMin ~/ 60,
                endMin % 60,
              );
        if (!rule.allDay && !endAt.isAfter(startAt)) {
          endAt = endAt.add(const Duration(days: 1));
        }

        result.add(
          CalendarEntry(
            id: 'rec_${rule.id}_$key',
            sourceId: rule.id,
            source: CalendarEntrySource.recurrence,
            title: title,
            startAt: startAt,
            endAt: endAt,
            category: rule.category,
            allDay: rule.allDay,
            location: location,
            memo: memo,
            occurrenceDateKey: key,
            isOverridden: isOverridden,
          ),
        );
      }
    }

    return result;
  }

  static bool _matchesRule(RecurrenceRule rule, DateTime day) {
    switch (rule.type) {
      case RecurrenceType.daily:
        return true;

      case RecurrenceType.weekly:
        final wd = rule.weekdays.isNotEmpty
            ? rule.weekdays.first
            : rule.startDate.weekday;
        return day.weekday == wd;

      case RecurrenceType.weekdays:
        return rule.weekdays.contains(day.weekday);

      case RecurrenceType.monthlyDay:
        final target = rule.dayOfMonth ?? rule.startDate.day;
        final lastDayOfMonth = DateTime(day.year, day.month + 1, 0).day;
        // 31日指定で30日しかない月は月末に合わせる
        final effectiveDay = target > lastDayOfMonth ? lastDayOfMonth : target;
        return day.day == effectiveDay;

      case RecurrenceType.monthlyNthWeekday:
        final wd = rule.nthWeekday ?? rule.startDate.weekday;
        final nth = rule.nthWeek ?? 1;
        if (day.weekday != wd) return false;
        if (nth == -1) {
          // 最終曜日：7日後が翌月なら最終
          return day.add(const Duration(days: 7)).month != day.month;
        }
        final weekIndex = ((day.day - 1) ~/ 7) + 1;
        return weekIndex == nth;

      case RecurrenceType.yearly:
        final targetMonth = rule.monthOfYear ?? rule.startDate.month;
        final targetDay = rule.dayOfMonth ?? rule.startDate.day;
        if (day.month != targetMonth) return false;
        final lastDay = DateTime(day.year, day.month + 1, 0).day;
        final effectiveDay = targetDay > lastDay ? lastDay : targetDay;
        return day.day == effectiveDay;
    }
  }
}
