import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide/data/local/app_database.dart';
import 'package:guide/features/calendar/data/event_repository.dart';
import 'package:guide/features/tasks/data/task_repository.dart';
import 'package:guide/sync/sync_api_client.dart';
import 'package:guide/sync/sync_engine.dart';
import 'package:guide/sync/sync_models.dart';

class _FakeSyncApiClient implements SyncApiClient {
  _FakeSyncApiClient(this.handler);

  final Future<SyncBatchResponse> Function(
    String deviceId,
    DateTime? since,
    List<SyncPushOperation> ops,
  ) handler;

  @override
  Future<bool> isConfigured() async => true;

  @override
  Future<SyncBatchResponse> syncBatch({
    required String deviceId,
    required DateTime? since,
    required List<SyncPushOperation> operations,
  }) {
    return handler(deviceId, since, operations);
  }
}

void main() {
  group('SyncEngine (Offline-first / Conflict / Retry)', () {
    late AppDatabase db;
    late EventRepository eventRepo;
    late TaskRepository taskRepo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      eventRepo = EventRepository(db);
      taskRepo = TaskRepository(db);
    });

    tearDown(() async => db.close());

    test('オフライン保存でOutboxに積まれ、接続復帰後にPush/Pullされ削除も同期する', () async {
      // オフライン中に予定を作成
      await eventRepo.create(
        title: 'ローカル作成の予定',
        startAt: DateTime(2026, 12, 12, 10, 0),
        endAt: DateTime(2026, 12, 12, 11, 0),
      );
      final pendingBefore = await db.getPendingOutbox();
      expect(pendingBefore.length, 1);
      expect(pendingBefore.first.entityType, 'events');

      // 接続復帰：Push 成功 ＋ リモートから新規タスクを1件 Pull
      final engine = SyncEngine(
        db: db,
        apiClient: _FakeSyncApiClient((deviceId, since, ops) async {
          expect(ops.length, 1);
          return SyncBatchResponse(
            serverTime: DateTime.utc(2026, 12, 12, 1, 0),
            appliedOperationIds: [ops.first.operationId],
            conflicts: const [],
            changes: {
              'tasks': [
                {
                  'id': 'remote-task-1',
                  'title': '別端末で作成したタスク',
                  'description': '',
                  'priority': 'high',
                  'status': 'todo',
                  'category': 'task',
                  'memo': '',
                  'source_type': 'manual',
                  'version': 1,
                  'created_at': '2026-12-12T00:30:00Z',
                  'updated_at': '2026-12-12T00:30:00Z',
                  'deleted_at': null,
                },
              ],
            },
          );
        }),
      );

      final result = await engine.syncNow();
      expect(result.pushedCount, 1);
      expect(result.pulledCount, 1);
      expect(result.conflictCount, 0);

      // Outbox は空になり、Pull したタスクがローカルに反映されている
      expect(await db.getPendingOutbox(), isEmpty);
      final tasks = await taskRepo.watchAll().first;
      expect(tasks.length, 1);
      expect(tasks.first.title, '別端末で作成したタスク');
    });

    test('同時編集の競合を検出し無条件上書きせず、ローカル採用/クラウド採用で解決できる', () async {
      final taskId = await taskRepo.create(title: 'ローカル版のタイトル');

      final engine = SyncEngine(
        db: db,
        apiClient: _FakeSyncApiClient((deviceId, since, ops) async {
          return SyncBatchResponse(
            serverTime: DateTime.utc(2026, 12, 12, 2, 0),
            appliedOperationIds: const [],
            conflicts: [
              SyncRemoteConflict(
                operationId: ops.first.operationId,
                entityType: 'tasks',
                entityId: taskId,
                localVersion: 0,
                remoteVersion: 3,
                localPayload: ops.first.payload,
                remotePayload: {
                  'id': taskId,
                  'title': 'クラウド版のタイトル',
                  'priority': 'high',
                  'status': 'in_progress',
                  'version': 3,
                  'created_at': '2026-12-12T00:00:00Z',
                  'updated_at': '2026-12-12T01:50:00Z',
                },
              ),
            ],
            changes: const {},
          );
        }),
      );

      final res = await engine.syncNow();
      expect(res.conflictCount, 1);

      // 無条件上書きされずローカルは維持され、競合テーブルに記録される
      final tasksAfterConflict = await taskRepo.watchAll().first;
      expect(tasksAfterConflict.first.title, 'ローカル版のタイトル');
      final conflicts = await db.getUnresolvedConflicts();
      expect(conflicts.length, 1);

      // クラウドを採用して解決
      await engine.resolveConflictUseRemote(conflicts.first);
      expect(await db.getUnresolvedConflicts(), isEmpty);
      final tasksResolved = await taskRepo.watchAll().first;
      expect(tasksResolved.first.title, 'クラウド版のタイトル');
    });

    test('オフライン失敗時はOutboxを保持しリトライ回数を記録し、既存データを削除しない', () async {
      await eventRepo.create(
        title: '消えてはいけない予定',
        startAt: DateTime(2026, 12, 13, 9, 0),
        endAt: DateTime(2026, 12, 13, 10, 0),
      );

      final engine = SyncEngine(
        db: db,
        apiClient: _FakeSyncApiClient((_, _, _) async {
          throw const SyncApiException('オフラインです', isOffline: true);
        }),
      );

      await expectLater(engine.syncNow(), throwsA(isA<SyncApiException>()));

      final pending = await db.getPendingOutbox();
      expect(pending.length, 1);
      expect(pending.first.retryCount, 1);
      final events = await eventRepo.watchAll().first;
      expect(events.length, 1);
      expect(events.first.title, '消えてはいけない予定');
    });

    test('HTTP（非HTTPS）URL はセキュリティ設計に従い拒否する', () async {
      final client = SupabaseSyncApiClient();
      await expectLater(
        client.saveServerConfig(
          url: 'http://insecure.example.com',
          anonKey: 'dummy',
        ),
        throwsA(isA<SyncApiException>()),
      );
    });
  });
}
