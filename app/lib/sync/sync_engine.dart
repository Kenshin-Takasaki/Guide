import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../data/local/app_database.dart';
import 'sync_api_client.dart';
import 'sync_models.dart';

/// Offline-first 同期エンジン（設計書 §7）。
///
/// 1. ローカル SQLite の変更を Outbox キューへ登録
/// 2. 接続時に Backend API へ Push + Pull を一括実行
/// 3. 競合検出時は無条件上書きせず `SyncConflicts` に記録してユーザー判断に委ねる
/// 4. 失敗時は Outbox を保持しリトライ回数を記録、ローカルデータは絶対に削除しない
class SyncEngine {
  SyncEngine({
    required this.db,
    required SyncApiClient apiClient,
  }) : _api = apiClient;

  final AppDatabase db;
  final SyncApiClient _api;
  static const _uuid = Uuid();

  /// ローカル変更を Outbox へ登録する（オフラインでも常に成功する）。
  Future<void> enqueue({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
    required int baseVersion,
  }) {
    return db.enqueueOutbox(
      SyncOutboxCompanion.insert(
        operationId: _uuid.v7(),
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        payloadJson: jsonEncode(payload),
        baseVersion: Value(baseVersion),
        createdAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// 同期処理を実行する。
  Future<SyncRunResult> syncNow() async {
    final meta = await db.getOrCreateSyncMetadata(_uuid.v4());
    await db.updateSyncMetadata(syncStatus: 'syncing', clearError: true);

    final pendingRows = await db.getPendingOutbox();
    final operations = pendingRows
        .map(
          (row) => SyncPushOperation(
            operationId: row.operationId,
            entityType: row.entityType,
            entityId: row.entityId,
            operation: row.operation,
            baseVersion: row.baseVersion,
            payload: Map<String, dynamic>.from(
              jsonDecode(row.payloadJson) as Map,
            ),
          ),
        )
        .toList(growable: false);

    try {
      final response = await _api.syncBatch(
        deviceId: meta.deviceId,
        since: meta.lastSyncAt,
        operations: operations,
      );

      // 1. 適用済み Outbox を削除
      await db.removeOutboxOperations(response.appliedOperationIds);

      // 2. 検出された競合を記録し、該当 Outbox を一旦取り除く（競合解決時に再投入する）
      final conflictOpIds = <String>[];
      for (final c in response.conflicts) {
        conflictOpIds.add(c.operationId);
        await db.insertConflict(
          SyncConflictsCompanion.insert(
            id: _uuid.v7(),
            entityType: c.entityType,
            entityId: c.entityId,
            localPayloadJson: jsonEncode(c.localPayload),
            remotePayloadJson: jsonEncode(c.remotePayload),
            localVersion: c.localVersion,
            remoteVersion: c.remoteVersion,
            detectedAt: Value(DateTime.now().toUtc()),
          ),
        );
      }
      await db.removeOutboxOperations(conflictOpIds);

      // 3. Pull したリモート変更をローカル SQLite へ反映
      //    （未解決競合や未送信ローカル変更があるレコードは上書きしない）
      final remainingOutbox = await db.getPendingOutbox();
      final unresolvedConflicts = await db.getUnresolvedConflicts();
      final protectedKeys = <String>{
        for (final o in remainingOutbox) '${o.entityType}:${o.entityId}',
        for (final c in unresolvedConflicts) '${c.entityType}:${c.entityId}',
      };

      var pulledCount = 0;
      for (final entry in response.changes.entries) {
        for (final record in entry.value) {
          final id = record['id'] as String?;
          if (id == null) continue;
          if (protectedKeys.contains('${entry.key}:$id')) continue;
          final applied = await _applyRemoteRecord(entry.key, record);
          if (applied) pulledCount++;
        }
      }

      final hasConflicts = unresolvedConflicts.isNotEmpty;
      await db.updateSyncMetadata(
        lastSyncAt: response.serverTime,
        syncStatus: hasConflicts ? 'conflict' : 'idle',
        clearError: true,
      );

      return SyncRunResult(
        pushedCount: response.appliedOperationIds.length,
        pulledCount: pulledCount,
        conflictCount: response.conflicts.length,
        syncedAt: response.serverTime.toLocal(),
      );
    } on SyncApiException catch (e) {
      for (final row in pendingRows) {
        await db.markOutboxRetryFailed(row.operationId, e.message);
      }
      await db.updateSyncMetadata(
        syncStatus: e.isOffline ? 'offline' : 'error',
        lastError: e.message,
      );
      rethrow;
    } catch (e) {
      const msg = '同期処理中に予期しないエラーが発生しました。ローカルデータは安全に保持されています。';
      for (final row in pendingRows) {
        await db.markOutboxRetryFailed(row.operationId, msg);
      }
      await db.updateSyncMetadata(syncStatus: 'error', lastError: msg);
      throw const SyncApiException(msg);
    }
  }

  /// 競合解決：この端末（ローカル）の内容を採用し、サーバー最新バージョン基準で再送信キューへ積む。
  Future<void> resolveConflictKeepLocal(SyncConflict conflict) async {
    final localPayload = Map<String, dynamic>.from(
      jsonDecode(conflict.localPayloadJson) as Map,
    );
    await enqueue(
      entityType: conflict.entityType,
      entityId: conflict.entityId,
      operation: localPayload['deleted_at'] != null ? 'delete' : 'upsert',
      payload: localPayload,
      baseVersion: conflict.remoteVersion,
    );
    await db.markConflictResolved(conflict.id);
    await _refreshConflictStatus();
  }

  /// 競合解決：クラウド（リモート）の内容を採用してローカル SQLite を更新する。
  Future<void> resolveConflictUseRemote(SyncConflict conflict) async {
    final remotePayload = Map<String, dynamic>.from(
      jsonDecode(conflict.remotePayloadJson) as Map,
    );
    await _applyRemoteRecord(conflict.entityType, remotePayload);
    await db.markConflictResolved(conflict.id);
    await _refreshConflictStatus();
  }

  Future<void> _refreshConflictStatus() async {
    final remaining = await db.getUnresolvedConflicts();
    await db.updateSyncMetadata(
      syncStatus: remaining.isEmpty ? 'idle' : 'conflict',
    );
  }

  /// サーバーから受け取った1レコードをローカルテーブルへ適用する。
  Future<bool> _applyRemoteRecord(
    String entityType,
    Map<String, dynamic> r,
  ) async {
    final id = r['id'] as String?;
    if (id == null) return false;

    DateTime? parseDt(Object? v) =>
        v is String ? DateTime.tryParse(v)?.toUtc() : null;
    final now = DateTime.now().toUtc();
    final version = (r['version'] as num?)?.toInt() ?? 1;
    final createdAt = parseDt(r['created_at']) ?? now;
    final updatedAt = parseDt(r['updated_at']) ?? now;
    final deletedAt = parseDt(r['deleted_at']);

    switch (entityType) {
      case 'events':
        await db.into(db.events).insertOnConflictUpdate(
              EventsCompanion(
                id: Value(id),
                title: Value((r['title'] as String?) ?? ''),
                description: Value((r['description'] as String?) ?? ''),
                startAt: Value(parseDt(r['start_at']) ?? now),
                endAt: Value(parseDt(r['end_at']) ?? now),
                allDay: Value((r['all_day'] as bool?) ?? false),
                location: Value((r['location'] as String?) ?? ''),
                category: Value((r['category'] as String?) ?? 'privateEvent'),
                memo: Value((r['memo'] as String?) ?? ''),
                notificationMinutesBefore: Value(
                  (r['notification_minutes_before'] as num?)?.toInt(),
                ),
                version: Value(version),
                createdAt: Value(createdAt),
                updatedAt: Value(updatedAt),
                deletedAt: Value(deletedAt),
              ),
            );
        return true;

      case 'tasks':
        await db.into(db.tasks).insertOnConflictUpdate(
              TasksCompanion(
                id: Value(id),
                title: Value((r['title'] as String?) ?? ''),
                description: Value((r['description'] as String?) ?? ''),
                dueDate: Value(parseDt(r['due_date'])),
                priority: Value((r['priority'] as String?) ?? 'medium'),
                status: Value((r['status'] as String?) ?? 'todo'),
                category: Value((r['category'] as String?) ?? 'task'),
                memo: Value((r['memo'] as String?) ?? ''),
                sourceType: Value((r['source_type'] as String?) ?? 'manual'),
                templateId: Value(r['template_id'] as String?),
                targetMonth: Value(r['target_month'] as String?),
                classroomItemId: Value(r['classroom_item_id'] as String?),
                notificationMinutesBefore: Value(
                  (r['notification_minutes_before'] as num?)?.toInt(),
                ),
                completedAt: Value(parseDt(r['completed_at'])),
                version: Value(version),
                createdAt: Value(createdAt),
                updatedAt: Value(updatedAt),
                deletedAt: Value(deletedAt),
              ),
            );
        return true;

      case 'shifts':
        await db.into(db.shifts).insertOnConflictUpdate(
              ShiftsCompanion(
                id: Value(id),
                workplace: Value((r['workplace'] as String?) ?? ''),
                workDate: Value(parseDt(r['work_date']) ?? now),
                startAt: Value(parseDt(r['start_at']) ?? now),
                endAt: Value(parseDt(r['end_at']) ?? now),
                breakMinutes: Value((r['break_minutes'] as num?)?.toInt() ?? 0),
                hourlyWage: Value((r['hourly_wage'] as num?)?.toInt() ?? 1100),
                memo: Value((r['memo'] as String?) ?? ''),
                version: Value(version),
                createdAt: Value(createdAt),
                updatedAt: Value(updatedAt),
                deletedAt: Value(deletedAt),
              ),
            );
        return true;

      case 'recurrences':
        await db.into(db.recurrences).insertOnConflictUpdate(
              RecurrencesCompanion(
                id: Value(id),
                title: Value((r['title'] as String?) ?? ''),
                category: Value((r['category'] as String?) ?? 'recurring'),
                recurrenceType:
                    Value((r['recurrence_type'] as String?) ?? 'weekly'),
                weekdaysCsv: Value((r['weekdays_csv'] as String?) ?? ''),
                dayOfMonth: Value((r['day_of_month'] as num?)?.toInt()),
                nthWeek: Value((r['nth_week'] as num?)?.toInt()),
                nthWeekday: Value((r['nth_weekday'] as num?)?.toInt()),
                monthOfYear: Value((r['month_of_year'] as num?)?.toInt()),
                startTimeMinutes:
                    Value((r['start_time_minutes'] as num?)?.toInt() ?? 540),
                endTimeMinutes:
                    Value((r['end_time_minutes'] as num?)?.toInt() ?? 600),
                allDay: Value((r['all_day'] as bool?) ?? false),
                location: Value((r['location'] as String?) ?? ''),
                memo: Value((r['memo'] as String?) ?? ''),
                startDate: Value(parseDt(r['start_date']) ?? now),
                endDate: Value(parseDt(r['end_date'])),
                enabled: Value((r['enabled'] as bool?) ?? true),
                version: Value(version),
                createdAt: Value(createdAt),
                updatedAt: Value(updatedAt),
                deletedAt: Value(deletedAt),
              ),
            );
        return true;

      default:
        return false;
    }
  }
}
