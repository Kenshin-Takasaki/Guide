import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/guide_tokens.dart';
import '../../../data/local/app_database.dart';
import '../domain/calendar_event.dart';

class EventRepository {
  EventRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  Stream<List<CalendarEvent>> watchAll() {
    return _db.watchActiveEvents().map(
          (rows) => rows.map(_mapRow).toList(growable: false),
        );
  }

  Future<String> create({
    required String title,
    String description = '',
    required DateTime startAt,
    required DateTime endAt,
    bool allDay = false,
    String location = '',
    GuideCategory category = GuideCategory.privateEvent,
    String memo = '',
    int? notificationMinutesBefore,
  }) async {
    final id = _uuid.v7();
    final now = DateTime.now().toUtc();
    await _db.insertEvent(
      EventsCompanion.insert(
        id: id,
        title: title.trim(),
        description: Value(description.trim()),
        startAt: startAt.toUtc(),
        endAt: endAt.toUtc(),
        allDay: Value(allDay),
        location: Value(location.trim()),
        category: Value(category.name),
        memo: Value(memo.trim()),
        notificationMinutesBefore: Value(notificationMinutesBefore),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await _db.enqueueOutbox(
      SyncOutboxCompanion.insert(
        operationId: _uuid.v7(),
        entityType: 'events',
        entityId: id,
        operation: 'upsert',
        baseVersion: const Value(0),
        payloadJson: jsonEncode({
          'id': id,
          'title': title.trim(),
          'description': description.trim(),
          'start_at': startAt.toUtc().toIso8601String(),
          'end_at': endAt.toUtc().toIso8601String(),
          'all_day': allDay,
          'location': location.trim(),
          'category': category.name,
          'memo': memo.trim(),
          'notification_minutes_before': notificationMinutesBefore,
        }),
        createdAt: Value(now),
      ),
    );
    return id;
  }

  Future<void> update(CalendarEvent event) async {
    final now = DateTime.now().toUtc();
    await _db.updateEvent(
      event.id,
      EventsCompanion(
        title: Value(event.title.trim()),
        description: Value(event.description.trim()),
        startAt: Value(event.startAt.toUtc()),
        endAt: Value(event.endAt.toUtc()),
        allDay: Value(event.allDay),
        location: Value(event.location.trim()),
        category: Value(event.category.name),
        memo: Value(event.memo.trim()),
        notificationMinutesBefore: Value(event.notificationMinutesBefore),
        version: Value(event.version + 1),
        updatedAt: Value(now),
      ),
    );
    await _db.enqueueOutbox(
      SyncOutboxCompanion.insert(
        operationId: _uuid.v7(),
        entityType: 'events',
        entityId: event.id,
        operation: 'upsert',
        baseVersion: Value(event.version),
        payloadJson: jsonEncode({
          'id': event.id,
          'title': event.title.trim(),
          'description': event.description.trim(),
          'start_at': event.startAt.toUtc().toIso8601String(),
          'end_at': event.endAt.toUtc().toIso8601String(),
          'all_day': event.allDay,
          'location': event.location.trim(),
          'category': event.category.name,
          'memo': event.memo.trim(),
          'notification_minutes_before': event.notificationMinutesBefore,
        }),
        createdAt: Value(now),
      ),
    );
  }

  Future<void> delete(String id) async {
    final now = DateTime.now().toUtc();
    await _db.softDeleteEvent(id);
    await _db.enqueueOutbox(
      SyncOutboxCompanion.insert(
        operationId: _uuid.v7(),
        entityType: 'events',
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

  CalendarEvent _mapRow(Event row) {
    final category = GuideCategory.values.firstWhere(
      (c) => c.name == row.category,
      orElse: () => GuideCategory.privateEvent,
    );
    return CalendarEvent(
      id: row.id,
      title: row.title,
      description: row.description,
      startAt: row.startAt.toLocal(),
      endAt: row.endAt.toLocal(),
      allDay: row.allDay,
      location: row.location,
      category: category,
      memo: row.memo,
      notificationMinutesBefore: row.notificationMinutesBefore,
      version: row.version,
    );
  }
}
