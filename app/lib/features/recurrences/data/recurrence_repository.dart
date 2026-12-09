import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/guide_tokens.dart';
import '../../../data/local/app_database.dart';
import '../domain/recurrence_rule.dart';

class RecurrenceRepository {
  RecurrenceRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  Stream<List<RecurrenceRule>> watchAll() {
    return _db.watchActiveRecurrences().map(
          (rows) => rows.map(_mapRule).toList(growable: false),
        );
  }

  Stream<List<RecurrenceExceptionItem>> watchExceptions() {
    return _db.watchActiveRecurrenceExceptions().map(
          (rows) => rows.map(_mapException).toList(growable: false),
        );
  }

  Future<String> create({
    required String title,
    GuideCategory category = GuideCategory.recurring,
    required RecurrenceType type,
    List<int> weekdays = const [],
    int? dayOfMonth,
    int? nthWeek,
    int? nthWeekday,
    int? monthOfYear,
    int startTimeMinutes = 540,
    int endTimeMinutes = 600,
    bool allDay = false,
    String location = '',
    String memo = '',
    required DateTime startDate,
    DateTime? endDate,
    bool enabled = true,
  }) async {
    final id = _uuid.v7();
    final now = DateTime.now().toUtc();
    await _db.insertRecurrence(
      RecurrencesCompanion.insert(
        id: id,
        title: title.trim(),
        category: Value(category.name),
        recurrenceType: type.storageKey,
        weekdaysCsv: Value(weekdays.join(',')),
        dayOfMonth: Value(dayOfMonth),
        nthWeek: Value(nthWeek),
        nthWeekday: Value(nthWeekday),
        monthOfYear: Value(monthOfYear),
        startTimeMinutes: Value(startTimeMinutes),
        endTimeMinutes: Value(endTimeMinutes),
        allDay: Value(allDay),
        location: Value(location.trim()),
        memo: Value(memo.trim()),
        startDate: DateTime(startDate.year, startDate.month, startDate.day),
        endDate: Value(
          endDate == null
              ? null
              : DateTime(endDate.year, endDate.month, endDate.day),
        ),
        enabled: Value(enabled),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    return id;
  }

  Future<void> update(RecurrenceRule rule) {
    final now = DateTime.now().toUtc();
    return _db.updateRecurrence(
      rule.id,
      RecurrencesCompanion(
        title: Value(rule.title.trim()),
        category: Value(rule.category.name),
        recurrenceType: Value(rule.type.storageKey),
        weekdaysCsv: Value(rule.weekdays.join(',')),
        dayOfMonth: Value(rule.dayOfMonth),
        nthWeek: Value(rule.nthWeek),
        nthWeekday: Value(rule.nthWeekday),
        monthOfYear: Value(rule.monthOfYear),
        startTimeMinutes: Value(rule.startTimeMinutes),
        endTimeMinutes: Value(rule.endTimeMinutes),
        allDay: Value(rule.allDay),
        location: Value(rule.location.trim()),
        memo: Value(rule.memo.trim()),
        startDate: Value(
          DateTime(rule.startDate.year, rule.startDate.month, rule.startDate.day),
        ),
        endDate: Value(
          rule.endDate == null
              ? null
              : DateTime(
                  rule.endDate!.year,
                  rule.endDate!.month,
                  rule.endDate!.day,
                ),
        ),
        enabled: Value(rule.enabled),
        version: Value(rule.version + 1),
        updatedAt: Value(now),
      ),
    );
  }

  /// 一時停止／再開を切り替える（設計書 §5.1）。
  Future<void> setEnabled(RecurrenceRule rule, bool enabled) {
    final now = DateTime.now().toUtc();
    return _db.updateRecurrence(
      rule.id,
      RecurrencesCompanion(
        enabled: Value(enabled),
        version: Value(rule.version + 1),
        updatedAt: Value(now),
      ),
    );
  }

  /// 「今後の予定をまとめて変更」：元ルールの終了日を前日で区切り、新ルールを作成する。
  Future<String> splitFromDate({
    required RecurrenceRule original,
    required DateTime fromDate,
    required String newTitle,
    required int newStartTimeMinutes,
    required int newEndTimeMinutes,
    required String newLocation,
    required String newMemo,
  }) async {
    final prevDay = DateTime(fromDate.year, fromDate.month, fromDate.day)
        .subtract(const Duration(days: 1));
    final startOnly = DateTime(
      original.startDate.year,
      original.startDate.month,
      original.startDate.day,
    );

    if (prevDay.isBefore(startOnly)) {
      // 開始日以前から変更する場合は元ルールをそのまま更新
      await update(
        RecurrenceRule(
          id: original.id,
          title: newTitle,
          category: original.category,
          type: original.type,
          weekdays: original.weekdays,
          dayOfMonth: original.dayOfMonth,
          nthWeek: original.nthWeek,
          nthWeekday: original.nthWeekday,
          monthOfYear: original.monthOfYear,
          startTimeMinutes: newStartTimeMinutes,
          endTimeMinutes: newEndTimeMinutes,
          allDay: original.allDay,
          location: newLocation,
          memo: newMemo,
          startDate: original.startDate,
          endDate: original.endDate,
          enabled: original.enabled,
          version: original.version,
        ),
      );
      return original.id;
    }

    // 元ルールを前日で終了させる
    await _db.updateRecurrence(
      original.id,
      RecurrencesCompanion(
        endDate: Value(prevDay),
        version: Value(original.version + 1),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );

    // fromDate 以降の新ルールを作成
    return create(
      title: newTitle,
      category: original.category,
      type: original.type,
      weekdays: original.weekdays,
      dayOfMonth: original.dayOfMonth,
      nthWeek: original.nthWeek,
      nthWeekday: original.nthWeekday,
      monthOfYear: original.monthOfYear,
      startTimeMinutes: newStartTimeMinutes,
      endTimeMinutes: newEndTimeMinutes,
      allDay: original.allDay,
      location: newLocation,
      memo: newMemo,
      startDate: fromDate,
      endDate: original.endDate,
      enabled: original.enabled,
    );
  }

  Future<void> delete(String id) => _db.softDeleteRecurrence(id);

  /// 特定日だけ休みにする（設計書 §5.1）。
  Future<void> skipOccurrence({
    required String recurrenceId,
    required String dateKey,
  }) {
    final now = DateTime.now().toUtc();
    return _db.upsertRecurrenceException(
      RecurrenceExceptionsCompanion.insert(
        id: _uuid.v7(),
        recurrenceId: recurrenceId,
        originalDateKey: dateKey,
        exceptionType: RecurrenceExceptionType.skip.storageKey,
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  /// 特定日だけ内容を変更する（設計書 §5.1）。
  Future<void> overrideOccurrence({
    required String recurrenceId,
    required String dateKey,
    required String title,
    required int startTimeMinutes,
    required int endTimeMinutes,
    String location = '',
    String memo = '',
  }) {
    final now = DateTime.now().toUtc();
    return _db.upsertRecurrenceException(
      RecurrenceExceptionsCompanion.insert(
        id: _uuid.v7(),
        recurrenceId: recurrenceId,
        originalDateKey: dateKey,
        exceptionType: RecurrenceExceptionType.override.storageKey,
        overrideTitle: Value(title.trim()),
        overrideStartTimeMinutes: Value(startTimeMinutes),
        overrideEndTimeMinutes: Value(endTimeMinutes),
        overrideLocation: Value(location.trim()),
        overrideMemo: Value(memo.trim()),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> deleteException(String id) =>
      _db.softDeleteRecurrenceException(id);

  RecurrenceRule _mapRule(Recurrence row) {
    final category = GuideCategory.values.firstWhere(
      (c) => c.name == row.category,
      orElse: () => GuideCategory.recurring,
    );
    final weekdays = row.weekdaysCsv.isEmpty
        ? const <int>[]
        : row.weekdaysCsv
            .split(',')
            .map(int.tryParse)
            .whereType<int>()
            .toList(growable: false);

    return RecurrenceRule(
      id: row.id,
      title: row.title,
      category: category,
      type: RecurrenceType.fromStorageKey(row.recurrenceType),
      weekdays: weekdays,
      dayOfMonth: row.dayOfMonth,
      nthWeek: row.nthWeek,
      nthWeekday: row.nthWeekday,
      monthOfYear: row.monthOfYear,
      startTimeMinutes: row.startTimeMinutes,
      endTimeMinutes: row.endTimeMinutes,
      allDay: row.allDay,
      location: row.location,
      memo: row.memo,
      startDate: row.startDate,
      endDate: row.endDate,
      enabled: row.enabled,
      version: row.version,
    );
  }

  RecurrenceExceptionItem _mapException(RecurrenceException row) {
    return RecurrenceExceptionItem(
      id: row.id,
      recurrenceId: row.recurrenceId,
      originalDateKey: row.originalDateKey,
      type: RecurrenceExceptionType.fromStorageKey(row.exceptionType),
      overrideTitle: row.overrideTitle,
      overrideStartTimeMinutes: row.overrideStartTimeMinutes,
      overrideEndTimeMinutes: row.overrideEndTimeMinutes,
      overrideLocation: row.overrideLocation,
      overrideMemo: row.overrideMemo,
      version: row.version,
    );
  }
}
