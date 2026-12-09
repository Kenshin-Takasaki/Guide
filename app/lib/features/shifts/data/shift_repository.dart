import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../data/local/app_database.dart';
import '../domain/work_shift.dart';

class ShiftRepository {
  ShiftRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  Stream<List<WorkShift>> watchAll() {
    return _db.watchActiveShifts().map(
          (rows) => rows.map(_mapRow).toList(growable: false),
        );
  }

  Future<WorkShift?> getLatest() async {
    final row = await _db.getLatestShift();
    return row == null ? null : _mapRow(row);
  }

  Future<String> create({
    required String workplace,
    required DateTime workDate,
    required DateTime startAt,
    required DateTime endAt,
    int breakMinutes = 0,
    required int hourlyWage,
    String memo = '',
  }) async {
    final id = _uuid.v7();
    final now = DateTime.now().toUtc();
    await _db.insertShift(
      ShiftsCompanion.insert(
        id: id,
        workplace: workplace.trim(),
        workDate: DateTime(workDate.year, workDate.month, workDate.day),
        startAt: startAt.toUtc(),
        endAt: endAt.toUtc(),
        breakMinutes: Value(breakMinutes),
        hourlyWage: Value(hourlyWage),
        memo: Value(memo.trim()),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await _db.enqueueOutbox(
      SyncOutboxCompanion.insert(
        operationId: _uuid.v7(),
        entityType: 'shifts',
        entityId: id,
        operation: 'upsert',
        baseVersion: const Value(0),
        payloadJson: jsonEncode({
          'id': id,
          'workplace': workplace.trim(),
          'work_date': DateTime(workDate.year, workDate.month, workDate.day)
              .toIso8601String(),
          'start_at': startAt.toUtc().toIso8601String(),
          'end_at': endAt.toUtc().toIso8601String(),
          'break_minutes': breakMinutes,
          'hourly_wage': hourlyWage,
          'memo': memo.trim(),
        }),
        createdAt: Value(now),
      ),
    );
    return id;
  }

  Future<void> update(WorkShift shift) async {
    final now = DateTime.now().toUtc();
    await _db.updateShift(
      shift.id,
      ShiftsCompanion(
        workplace: Value(shift.workplace.trim()),
        workDate: Value(
          DateTime(shift.workDate.year, shift.workDate.month, shift.workDate.day),
        ),
        startAt: Value(shift.startAt.toUtc()),
        endAt: Value(shift.endAt.toUtc()),
        breakMinutes: Value(shift.breakMinutes),
        hourlyWage: Value(shift.hourlyWage),
        memo: Value(shift.memo.trim()),
        version: Value(shift.version + 1),
        updatedAt: Value(now),
      ),
    );
    await _db.enqueueOutbox(
      SyncOutboxCompanion.insert(
        operationId: _uuid.v7(),
        entityType: 'shifts',
        entityId: shift.id,
        operation: 'upsert',
        baseVersion: Value(shift.version),
        payloadJson: jsonEncode({
          'id': shift.id,
          'workplace': shift.workplace.trim(),
          'work_date':
              DateTime(shift.workDate.year, shift.workDate.month, shift.workDate.day)
                  .toIso8601String(),
          'start_at': shift.startAt.toUtc().toIso8601String(),
          'end_at': shift.endAt.toUtc().toIso8601String(),
          'break_minutes': shift.breakMinutes,
          'hourly_wage': shift.hourlyWage,
          'memo': shift.memo.trim(),
        }),
        createdAt: Value(now),
      ),
    );
  }

  Future<void> delete(String id) async {
    final now = DateTime.now().toUtc();
    await _db.softDeleteShift(id);
    await _db.enqueueOutbox(
      SyncOutboxCompanion.insert(
        operationId: _uuid.v7(),
        entityType: 'shifts',
        entityId: id,
        operation: 'delete',
        baseVersion: const Value(1),
        payloadJson: jsonEncode({
          'id': id,
          'deleted_at': now.toIso8601String(),
        }),
        createdAt: Value(now),
      ),
    );
  }

  WorkShift _mapRow(Shift row) {
    return WorkShift(
      id: row.id,
      workplace: row.workplace,
      workDate: row.workDate,
      startAt: row.startAt.toLocal(),
      endAt: row.endAt.toLocal(),
      breakMinutes: row.breakMinutes,
      hourlyWage: row.hourlyWage,
      memo: row.memo,
      version: row.version,
    );
  }
}
