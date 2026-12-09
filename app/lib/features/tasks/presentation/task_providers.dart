import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../integrations/notifications/notification_service.dart';
import '../../settings/presentation/settings_controller.dart';
import '../data/task_repository.dart';
import '../domain/task_item.dart';

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  return TaskRepository(ref.watch(appDatabaseProvider));
});

final tasksStreamProvider = StreamProvider<List<TaskItem>>((ref) {
  return ref.watch(taskRepositoryProvider).watchAll();
});

final monthlyTemplatesStreamProvider =
    StreamProvider<List<MonthlyTaskTemplate>>((ref) {
  return ref.watch(taskRepositoryProvider).watchTemplates();
});

/// 今月のタスク進捗（完了数 / 今月が期限または今月作成のタスク総数）。
typedef MonthlyTaskProgress = ({int completed, int total, double ratio});

final monthlyTaskProgressProvider = Provider<MonthlyTaskProgress>((ref) {
  final tasks = ref.watch(tasksStreamProvider).value ?? const [];
  final now = DateTime.now();

  final targetTasks = tasks.where((t) {
    final due = t.dueDate;
    if (due != null) {
      return due.year == now.year && due.month == now.month;
    }
    return t.createdAt.year == now.year && t.createdAt.month == now.month;
  }).toList(growable: false);

  final total = targetTasks.length;
  final completed = targetTasks.where((t) => t.isDone).length;
  final ratio = total == 0 ? 0.0 : completed / total;
  return (completed: completed, total: total, ratio: ratio);
});
