import 'package:flutter/foundation.dart';

import '../../../core/theme/guide_tokens.dart';

/// タスク優先度（設計書 §5.4：高・中・低）。
enum TaskPriority {
  high('high', '高', 3),
  medium('medium', '中', 2),
  low('low', '低', 1);

  const TaskPriority(this.storageKey, this.label, this.weight);

  final String storageKey;
  final String label;
  final int weight;

  static TaskPriority fromStorageKey(String key) {
    return TaskPriority.values.firstWhere(
      (e) => e.storageKey == key,
      orElse: () => TaskPriority.medium,
    );
  }
}

/// タスク状態（設計書 §5.4：未着手・進行中・完了）。
enum TaskStatus {
  todo('todo', '未着手'),
  inProgress('in_progress', '進行中'),
  done('done', '完了');

  const TaskStatus(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static TaskStatus fromStorageKey(String key) {
    return TaskStatus.values.firstWhere(
      (e) => e.storageKey == key,
      orElse: () => TaskStatus.todo,
    );
  }
}

/// タスクの作成元。
enum TaskSourceType {
  manual('manual', '手動'),
  monthlyTemplate('monthly_template', '月間自動生成'),
  classroom('classroom', 'Classroom');

  const TaskSourceType(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static TaskSourceType fromStorageKey(String key) {
    return TaskSourceType.values.firstWhere(
      (e) => e.storageKey == key,
      orElse: () => TaskSourceType.manual,
    );
  }
}

/// タスクエンティティ（設計書 §5.4）。
@immutable
class TaskItem {
  const TaskItem({
    required this.id,
    required this.title,
    this.description = '',
    this.dueDate,
    this.priority = TaskPriority.medium,
    this.status = TaskStatus.todo,
    this.category = GuideCategory.task,
    this.memo = '',
    this.sourceType = TaskSourceType.manual,
    this.templateId,
    this.targetMonth,
    this.classroomItemId,
    this.notificationMinutesBefore,
    this.completedAt,
    required this.createdAt,
    required this.updatedAt,
    this.version = 1,
  });

  final String id;
  final String title;
  final String description;
  final DateTime? dueDate;
  final TaskPriority priority;
  final TaskStatus status;
  final GuideCategory category;
  final String memo;
  final TaskSourceType sourceType;
  final String? templateId;
  final String? targetMonth;
  final String? classroomItemId;
  final int? notificationMinutesBefore;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;

  bool get isDone => status == TaskStatus.done;

  /// 指定日が期限日か（年月日一致）。
  bool isDueOnDate(DateTime date) {
    final d = dueDate;
    if (d == null) return false;
    return d.year == date.year && d.month == date.month && d.day == date.day;
  }

  /// 期限切れか（未完了かつ現在時刻より前）。
  bool isOverdueAt(DateTime now) {
    final d = dueDate;
    if (d == null || isDone) return false;
    return d.isBefore(now);
  }

  TaskItem copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? dueDate,
    bool clearDueDate = false,
    TaskPriority? priority,
    TaskStatus? status,
    GuideCategory? category,
    String? memo,
    TaskSourceType? sourceType,
    String? templateId,
    String? targetMonth,
    String? classroomItemId,
    int? notificationMinutesBefore,
    bool clearNotification = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? version,
  }) {
    return TaskItem(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      priority: priority ?? this.priority,
      status: status ?? this.status,
      category: category ?? this.category,
      memo: memo ?? this.memo,
      sourceType: sourceType ?? this.sourceType,
      templateId: templateId ?? this.templateId,
      targetMonth: targetMonth ?? this.targetMonth,
      classroomItemId: classroomItemId ?? this.classroomItemId,
      notificationMinutesBefore: clearNotification
          ? null
          : (notificationMinutesBefore ?? this.notificationMinutesBefore),
      completedAt:
          clearCompletedAt ? null : (completedAt ?? this.completedAt),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
    );
  }
}

/// 月間タスクテンプレートエンティティ（設計書 §5.5）。
@immutable
class MonthlyTaskTemplate {
  const MonthlyTaskTemplate({
    required this.id,
    required this.title,
    this.description = '',
    this.dayOfMonth = 25,
    this.priority = TaskPriority.medium,
    this.category = GuideCategory.task,
    this.enabled = true,
    this.version = 1,
  });

  final String id;
  final String title;
  final String description;
  final int dayOfMonth;
  final TaskPriority priority;
  final GuideCategory category;
  final bool enabled;
  final int version;

  /// 指定された年月における実際の期限日（23:59）を算出する（月末丸め対応）。
  DateTime dueDateForMonth(int year, int month) {
    final lastDay = DateTime(year, month + 1, 0).day;
    final day = dayOfMonth > lastDay ? lastDay : dayOfMonth;
    return DateTime(year, month, day, 23, 59);
  }

  /// 対象月キー（`'YYYY-MM'`）。
  static String monthKey(int year, int month) =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

  MonthlyTaskTemplate copyWith({
    String? id,
    String? title,
    String? description,
    int? dayOfMonth,
    TaskPriority? priority,
    GuideCategory? category,
    bool? enabled,
    int? version,
  }) {
    return MonthlyTaskTemplate(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      dayOfMonth: dayOfMonth ?? this.dayOfMonth,
      priority: priority ?? this.priority,
      category: category ?? this.category,
      enabled: enabled ?? this.enabled,
      version: version ?? this.version,
    );
  }
}
