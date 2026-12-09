import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/guide_tokens.dart';
import '../../../data/local/app_database.dart';
import '../../tasks/domain/task_item.dart';
import '../domain/classroom_assignment.dart';

/// 同期結果のサマリー。
class ClassroomSyncSummary {
  const ClassroomSyncSummary({
    required this.added,
    required this.updated,
    required this.markedNeedsCheck,
  });

  final int added;
  final int updated;
  final int markedNeedsCheck;
}

/// Google Classroom 課題の保存・同期リポジトリ（設計書 §5.6）。
///
/// - `classroomWorkId` で重複登録を防止する
/// - Classroom 情報と Guide 独自のタスク情報（優先度・メモ・完了状態）を分離し、同期で上書きしない
/// - 取得失敗時に既存データを削除しない
/// - 削除・非公開になった課題は物理/論理削除せず「要確認（needs_check）」にする
class ClassroomRepository {
  ClassroomRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  Stream<List<ClassroomAssignment>> watchAll() {
    return _db.watchActiveClassroomItems().map(
          (rows) => rows.map(_mapRow).toList(growable: false),
        );
  }

  /// Classroom API から取得した課題一覧をローカルDBへ安全に反映する。
  Future<ClassroomSyncSummary> syncFromPayloads(
    List<ClassroomRemotePayload> payloads,
  ) async {
    final now = DateTime.now().toUtc();
    final fetchedWorkIds = <String>{};
    var added = 0;
    var updated = 0;

    for (final p in payloads) {
      fetchedWorkIds.add(p.workId);
      final existing = await _db.findClassroomItemByWorkId(p.workId);

      if (existing == null) {
        final itemId = _uuid.v7();
        await _db.insertClassroomItem(
          ClassroomItemsCompanion.insert(
            id: itemId,
            classroomCourseId: p.courseId,
            courseName: p.courseName,
            classroomWorkId: p.workId,
            title: p.title,
            description: Value(p.description),
            dueDate: Value(p.dueDate?.toUtc()),
            url: Value(p.url),
            submissionStatus: Value(p.submissionStatus.apiValue),
            remoteState: Value(ClassroomRemoteState.active.storageKey),
            lastFetchedAt: Value(now),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );

        // 対応する Guide タスクを作成（初期完了状態は未着手、Classroom 提出状態とは独立管理）
        await _db.insertTask(
          TasksCompanion.insert(
            id: _uuid.v7(),
            title: '${p.courseName}：${p.title}',
            description: Value(p.description),
            dueDate: Value(p.dueDate?.toUtc()),
            priority: Value(TaskPriority.medium.storageKey),
            status: Value(TaskStatus.todo.storageKey),
            category: Value(GuideCategory.classroom.name),
            sourceType: Value(TaskSourceType.classroom.storageKey),
            classroomItemId: Value(itemId),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        added++;
      } else {
        await _db.updateClassroomItem(
          existing.id,
          ClassroomItemsCompanion(
            courseName: Value(p.courseName),
            title: Value(p.title),
            description: Value(p.description),
            dueDate: Value(p.dueDate?.toUtc()),
            url: Value(p.url),
            submissionStatus: Value(p.submissionStatus.apiValue),
            remoteState: Value(ClassroomRemoteState.active.storageKey),
            lastFetchedAt: Value(now),
            version: Value(existing.version + 1),
            updatedAt: Value(now),
          ),
        );

        // Guide 側タスクはタイトル・説明・期限のみ同期し、
        // 優先度・メモ・Guide の完了状態は絶対に上書きしない！
        final linkedTask = await _db.findTaskByClassroomItemId(existing.id);
        if (linkedTask != null) {
          await _db.updateTask(
            linkedTask.id,
            TasksCompanion(
              title: Value('${p.courseName}：${p.title}'),
              description: Value(p.description),
              dueDate: Value(p.dueDate?.toUtc()),
              version: Value(linkedTask.version + 1),
              updatedAt: Value(now),
            ),
          );
        }
        updated++;
      }
    }

    // 今回取得されなかった既存 active 課題は削除せず「要確認」にする
    var markedNeedsCheck = 0;
    final allExisting = await _db.getActiveClassroomItems();
    for (final row in allExisting) {
      if (!fetchedWorkIds.contains(row.classroomWorkId) &&
          row.remoteState != ClassroomRemoteState.needsCheck.storageKey) {
        await _db.updateClassroomItem(
          row.id,
          ClassroomItemsCompanion(
            remoteState: Value(ClassroomRemoteState.needsCheck.storageKey),
            version: Value(row.version + 1),
            updatedAt: Value(now),
          ),
        );
        markedNeedsCheck++;
      }
    }

    return ClassroomSyncSummary(
      added: added,
      updated: updated,
      markedNeedsCheck: markedNeedsCheck,
    );
  }

  ClassroomAssignment _mapRow(ClassroomItem row) {
    return ClassroomAssignment(
      id: row.id,
      courseId: row.classroomCourseId,
      courseName: row.courseName,
      workId: row.classroomWorkId,
      title: row.title,
      description: row.description,
      dueDate: row.dueDate?.toLocal(),
      url: row.url,
      submissionStatus: ClassroomSubmissionStatus.fromApi(row.submissionStatus),
      remoteState: ClassroomRemoteState.fromStorageKey(row.remoteState),
      lastFetchedAt: row.lastFetchedAt.toLocal(),
      version: row.version,
    );
  }
}
