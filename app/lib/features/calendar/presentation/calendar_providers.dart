import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/guide_tokens.dart';
import '../../recurrences/data/recurrence_repository.dart';
import '../../recurrences/domain/recurrence_expander.dart';
import '../../recurrences/domain/recurrence_rule.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../shifts/data/shift_repository.dart';
import '../../shifts/domain/work_shift.dart';
import '../../tasks/presentation/task_providers.dart';
import '../data/event_repository.dart';
import '../domain/calendar_event.dart';

// ==================== Repositories ====================

final eventRepositoryProvider = Provider<EventRepository>((ref) {
  return EventRepository(ref.watch(appDatabaseProvider));
});

final recurrenceRepositoryProvider = Provider<RecurrenceRepository>((ref) {
  return RecurrenceRepository(ref.watch(appDatabaseProvider));
});

final shiftRepositoryProvider = Provider<ShiftRepository>((ref) {
  return ShiftRepository(ref.watch(appDatabaseProvider));
});

// ==================== Streams ====================

final eventsStreamProvider = StreamProvider<List<CalendarEvent>>((ref) {
  return ref.watch(eventRepositoryProvider).watchAll();
});

final recurrencesStreamProvider = StreamProvider<List<RecurrenceRule>>((ref) {
  return ref.watch(recurrenceRepositoryProvider).watchAll();
});

final recurrenceExceptionsStreamProvider =
    StreamProvider<List<RecurrenceExceptionItem>>((ref) {
  return ref.watch(recurrenceRepositoryProvider).watchExceptions();
});

final shiftsStreamProvider = StreamProvider<List<WorkShift>>((ref) {
  return ref.watch(shiftRepositoryProvider).watchAll();
});

// ==================== Unified Calendar Entries ====================

/// 日付範囲（ローカル日付）のキー。
typedef DateRangeKey = ({DateTime start, DateTime end});

/// 指定された日付範囲に含まれる全予定（単発予定・固定日程展開・シフト）を統合して返す。
final calendarEntriesProvider =
    Provider.family<List<CalendarEntry>, DateRangeKey>((ref, range) {
  final events = ref.watch(eventsStreamProvider).value ?? const [];
  final rules = ref.watch(recurrencesStreamProvider).value ?? const [];
  final exceptions =
      ref.watch(recurrenceExceptionsStreamProvider).value ?? const [];
  final shifts = ref.watch(shiftsStreamProvider).value ?? const [];
  final tasks = ref.watch(tasksStreamProvider).value ?? const [];

  final rangeStart = DateTime(
    range.start.year,
    range.start.month,
    range.start.day,
  );
  final rangeEndExclusive = DateTime(
    range.end.year,
    range.end.month,
    range.end.day,
  ).add(const Duration(days: 1));

  final entries = <CalendarEntry>[];

  // 1. 単発予定
  for (final e in events) {
    if (e.startAt.isBefore(rangeEndExclusive) &&
        e.endAt.isAfter(rangeStart.subtract(const Duration(seconds: 1)))) {
      entries.add(
        CalendarEntry(
          id: 'evt_${e.id}',
          sourceId: e.id,
          source: CalendarEntrySource.event,
          title: e.title,
          startAt: e.startAt,
          endAt: e.endAt,
          category: e.category,
          allDay: e.allDay,
          location: e.location,
          memo: e.memo,
        ),
      );
    }
  }

  // 2. 固定日程の展開
  entries.addAll(
    RecurrenceExpander.expand(
      rules: rules,
      exceptions: exceptions,
      rangeStart: range.start,
      rangeEnd: range.end,
    ),
  );

  // 3. シフト
  for (final s in shifts) {
    if (s.startAt.isBefore(rangeEndExclusive) && s.endAt.isAfter(rangeStart)) {
      entries.add(
        CalendarEntry(
          id: 'shift_${s.id}',
          sourceId: s.id,
          source: CalendarEntrySource.shift,
          title: 'シフト：${s.workplace}',
          startAt: s.startAt,
          endAt: s.endAt,
          category: GuideCategory.shift,
          location: s.workplace,
          memo: s.memo,
        ),
      );
    }
  }

  // 4. 期限付きタスク
  for (final t in tasks) {
    final due = t.dueDate;
    if (due == null) continue;
    if (!due.isBefore(rangeStart) && due.isBefore(rangeEndExclusive)) {
      entries.add(
        CalendarEntry(
          id: 'task_${t.id}',
          sourceId: t.id,
          source: CalendarEntrySource.task,
          title: t.isDone ? '✓ ${t.title}' : '期限：${t.title}',
          startAt: due,
          endAt: due,
          category: t.category,
          allDay: true,
          memo: t.description,
        ),
      );
    }
  }

  entries.sort((a, b) {
    if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
    return a.startAt.compareTo(b.startAt);
  });

  return entries;
});
