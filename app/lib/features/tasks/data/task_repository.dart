import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/guide_tokens.dart';
import '../../../data/local/app_database.dart';
import '../domain/task_item.dart';

class TaskRepository {
  TaskRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  // ==================== Tasks ====================

  Stream<List<TaskItem>> watchAll() {
    return _db.watchActiveTasks().map(
          (rows) => rows.map(_mapTask).toList(growable: false),
        );
  }

  Future<String> create({
    required String title,
    String description = '',
    DateTime? dueDate,
    TaskPriority priority = TaskPriority.medium,
    TaskStatus status = TaskStatus.todo,
    GuideCategory category = GuideCategory.task,
    String memo = '',
    TaskSourceType sourceType = TaskSourceType.manual,
    String? templateId,
    String? targetMonth,
    int? notificationMinutesBefore,
  }) async {
    final id = _uuid.v7();
    final now = DateTime.now().toUtc();
    await _db.insertTask(
      TasksCompanion.insert(
        id: id,
        title: title.trim(),
        description: Value(description.trim()),
        dueDate: Value(dueDate?.toUtc()),
        priority: Value(priority.storageKey),
        status: Value(status.storageKey),
        category: Value(category.name),
        memo: Value(memo.trim()),
        sourceType: Value(sourceType.storageKey),
        templateId: Value(templateId),
        targetMonth: Value(targetMonth),
        notificationMinutesBefore: Value(notificationMinutesBefore),
        completedAt: Value(status == TaskStatus.done ? now : null),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await _db.enqueueOutbox(
      SyncOutboxCompanion.insert(
        operationId: _uuid.v7(),
        entityType: 'tasks',
        entityId: id,
        operation: 'upsert',
        baseVersion: const Value(0),
        payloadJson: jsonEncode({
          'id': id,
          'title': title.trim(),
          'description': description.trim(),
          'due_date': dueDate?.toUtc().toIso8601String(),
          'priority': priority.storageKey,
          'status': status.storageKey,
          'category': category.name,
          'memo': memo.trim(),
          'source_type': sourceType.storageKey,
          'template_id': templateId,
          'target_month': targetMonth,
          'notification_minutes_before': notificationMinutesBefore,
        }),
        createdAt: Value(now),
      ),
    );
    return id;
  }

  Future<void> update(TaskItem item) async {
    final now = DateTime.now().toUtc();
    final completedAt = item.status == TaskStatus.done
        ? (item.completedAt?.toUtc() ?? now)
        : null;
    await _db.updateTask(
      item.id,
      TasksCompanion(
        title: Value(item.title.trim()),
        description: Value(item.description.trim()),
        dueDate: Value(item.dueDate?.toUtc()),
        priority: Value(item.priority.storageKey),
        status: Value(item.status.storageKey),
        category: Value(item.category.name),
        memo: Value(item.memo.trim()),
        notificationMinutesBefore: Value(item.notificationMinutesBefore),
        completedAt: Value(completedAt),
        version: Value(item.version + 1),
        updatedAt: Value(now),
      ),
    );
    await _db.enqueueOutbox(
      SyncOutboxCompanion.insert(
        operationId: _uuid.v7(),
        entityType: 'tasks',
        entityId: item.id,
        operation: 'upsert',
        baseVersion: Value(item.version),
        payloadJson: jsonEncode({
          'id': item.id,
          'title': item.title.trim(),
          'description': item.description.trim(),
          'due_date': item.dueDate?.toUtc().toIso8601String(),
          'priority': item.priority.storageKey,
          'status': item.status.storageKey,
          'category': item.category.name,
          'memo': item.memo.trim(),
          'completed_at': completedAt?.toIso8601String(),
        }),
        createdAt: Value(now),
      ),
    );
  }

  Future<void> setStatus(TaskItem item, TaskStatus nextStatus) async {
    final now = DateTime.now().toUtc();
    final completedAt = nextStatus == TaskStatus.done ? now : null;
    await _db.updateTask(
      item.id,
      TasksCompanion(
        status: Value(nextStatus.storageKey),
        completedAt: Value(completedAt),
        version: Value(item.version + 1),
        updatedAt: Value(now),
      ),
    );
    await _db.enqueueOutbox(
      SyncOutboxCompanion.insert(
        operationId: _uuid.v7(),
        entityType: 'tasks',
        entityId: item.id,
        operation: 'upsert',
        baseVersion: Value(item.version),
        payloadJson: jsonEncode({
          'id': item.id,
          'title': item.title,
          'status': nextStatus.storageKey,
          'completed_at': completedAt?.toIso8601String(),
        }),
        createdAt: Value(now),
      ),
    );
  }

  Future<void> toggleDone(TaskItem item) {
    return setStatus(
      item,
      item.isDone ? TaskStatus.todo : TaskStatus.done,
    );
  }

  Future<void> delete(String id) async {
    final now = DateTime.now().toUtc();
    await _db.softDeleteTask(id);
    await _db.enqueueOutbox(
      SyncOutboxCompanion.insert(
        operationId: _uuid.v7(),
        entityType: 'tasks',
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

  // ==================== Monthly Templates ====================

  Stream<List<MonthlyTaskTemplate>> watchTemplates() {
    return _db.watchActiveMonthlyTemplates().map(
          (rows) => rows.map(_mapTemplate).toList(growable: false),
        );
  }

  Future<String> createTemplate({
    required String title,
    String description = '',
    int dayOfMonth = 25,
    TaskPriority priority = TaskPriority.medium,
    GuideCategory category = GuideCategory.task,
    bool enabled = true,
  }) async {
    final id = _uuid.v7();
    final now = DateTime.now().toUtc();
    await _db.insertMonthlyTemplate(
      MonthlyTemplatesCompanion.insert(
        id: id,
        title: title.trim(),
        description: Value(description.trim()),
        dayOfMonth: Value(dayOfMonth.clamp(1, 31)),
        priority: Value(priority.storageKey),
        category: Value(category.name),
        enabled: Value(enabled),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    return id;
  }

  /// テンプレートを更新する。過去に生成されたタスクの履歴には影響しない（設計書 §5.5）。
  Future<void> updateTemplate(MonthlyTaskTemplate template) {
    final now = DateTime.now().toUtc();
    return _db.updateMonthlyTemplate(
      template.id,
      MonthlyTemplatesCompanion(
        title: Value(template.title.trim()),
        description: Value(template.description.trim()),
        dayOfMonth: Value(template.dayOfMonth.clamp(1, 31)),
        priority: Value(template.priority.storageKey),
        category: Value(template.category.name),
        enabled: Value(template.enabled),
        version: Value(template.version + 1),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> setTemplateEnabled(MonthlyTaskTemplate template, bool enabled) {
    return updateTemplate(template.copyWith(enabled: enabled));
  }

  Future<void> deleteTemplate(String id) => _db.softDeleteMonthlyTemplate(id);

  /// 対象月の月間タスクを自動生成する（同じ月・同じテンプレートの重複生成を防止）。
  ///
  /// 戻り値は新しく生成したタスク件数。
  Future<int> generateMonthlyTasks(int year, int month) async {
    final monthKey = MonthlyTaskTemplate.monthKey(year, month);
    final enabledRows = await _db.getEnabledMonthlyTemplates();
    var generatedCount = 0;

    for (final row in enabledRows) {
      final exists = await _db.hasGeneratedMonthlyTask(
        templateId: row.id,
        targetMonth: monthKey,
      );
      if (exists) continue;

      final tpl = _mapTemplate(row);
      await create(
        title: tpl.title,
        description: tpl.description,
        dueDate: tpl.dueDateForMonth(year, month),
        priority: tpl.priority,
        category: tpl.category,
        sourceType: TaskSourceType.monthlyTemplate,
        templateId: tpl.id,
        targetMonth: monthKey,
      );
      generatedCount++;
    }

    return generatedCount;
  }

  TaskItem _mapTask(Task row) {
    final category = GuideCategory.values.firstWhere(
      (c) => c.name == row.category,
      orElse: () => GuideCategory.task,
    );
    return TaskItem(
      id: row.id,
      title: row.title,
      description: row.description,
      dueDate: row.dueDate?.toLocal(),
      priority: TaskPriority.fromStorageKey(row.priority),
      status: TaskStatus.fromStorageKey(row.status),
      category: category,
      memo: row.memo,
      sourceType: TaskSourceType.fromStorageKey(row.sourceType),
      templateId: row.templateId,
      targetMonth: row.targetMonth,
      classroomItemId: row.classroomItemId,
      notificationMinutesBefore: row.notificationMinutesBefore,
      completedAt: row.completedAt?.toLocal(),
      createdAt: row.createdAt.toLocal(),
      updatedAt: row.updatedAt.toLocal(),
      version: row.version,
    );
  }

  MonthlyTaskTemplate _mapTemplate(MonthlyTemplate row) {
    final category = GuideCategory.values.firstWhere(
      (c) => c.name == row.category,
      orElse: () => GuideCategory.task,
    );
    return MonthlyTaskTemplate(
      id: row.id,
      title: row.title,
      description: row.description,
      dayOfMonth: row.dayOfMonth,
      priority: TaskPriority.fromStorageKey(row.priority),
      category: category,
      enabled: row.enabled,
      version: row.version,
    );
  }
}
