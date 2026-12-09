import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/guide_destinations.dart';
import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_theme.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_page_scaffold.dart';
import '../../../sync/sync_providers.dart';
import '../../calendar/domain/calendar_event.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../classroom/domain/classroom_assignment.dart';
import '../../classroom/presentation/classroom_providers.dart';
import '../../shifts/domain/work_shift.dart';
import '../../tasks/domain/task_item.dart';
import '../../tasks/presentation/task_providers.dart';

/// ホーム画面（設計書 §4.2）。
///
/// Phase 2 時点では、今日の予定・次の予定までの時間・直近のアルバイト（＋今月給与概算）を
/// すべてローカル SQLite の実データと連動して表示する。
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayEntries = ref.watch(
      calendarEntriesProvider((start: today, end: today)),
    );
    final allShifts = ref.watch(shiftsStreamProvider).value ?? const [];
    final allTasks = ref.watch(tasksStreamProvider).value ?? const [];
    final taskProgress = ref.watch(monthlyTaskProgressProvider);
    final classroomItems =
        ref.watch(classroomItemsStreamProvider).value ?? const [];

    // 期限が近い未提出課題（最大3件）
    final upcomingAssignments = classroomItems
        .where((c) => !c.submissionStatus.isSubmitted && !c.needsCheck)
        .take(3)
        .toList(growable: false);

    // 今日が期限のタスク
    final todayTasks = allTasks
        .where((t) => t.isDueOnDate(today))
        .toList(growable: false);

    // 次の予定までの時間
    final upcomingToday = todayEntries
        .where((e) => !e.allDay && e.startAt.isAfter(now))
        .toList();
    final nextEntry = upcomingToday.firstOrNull;

    // 直近のアルバイト（今日以降、最大3件）
    final upcomingShifts = allShifts
        .where((s) => !s.endAt.isBefore(today))
        .take(3)
        .toList(growable: false);

    // 今月のシフト概算
    final thisMonthShifts = allShifts
        .where(
          (s) => s.workDate.year == now.year && s.workDate.month == now.month,
        )
        .toList(growable: false);
    final monthShiftSummary = ShiftMonthSummary.fromShifts(thisMonthShifts);

    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    return GuidePageScaffold(
      title: 'ホーム',
      subtitle: JpFormat.fullDate(now),
      actions: [
        _SyncStatusBadge(colors: colors, textTheme: textTheme),
      ],
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 760;

          final cards = [
            _TodayScheduleCard(entries: todayEntries),
            _TodayTasksCard(tasks: todayTasks),
            _UpcomingClassroomCard(assignments: upcomingAssignments),
            _UpcomingShiftsCard(
              shifts: upcomingShifts,
              monthSummary: monthShiftSummary,
            ),
          ];

          return ListView(
            children: [
              _TopMetricsRow(
                isWide: isWide,
                now: now,
                nextEntry: nextEntry,
                taskProgress: taskProgress,
              ),
              const SizedBox(height: GuideSpacing.md),
              if (isWide)
                GridView.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: GuideSpacing.md,
                  crossAxisSpacing: GuideSpacing.md,
                  childAspectRatio: 1.85,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: cards,
                )
              else
                Column(
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      cards[i],
                      if (i < cards.length - 1)
                        const SizedBox(height: GuideSpacing.md),
                    ],
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SyncStatusBadge extends ConsumerWidget {
  const _SyncStatusBadge({
    required this.colors,
    required this.textTheme,
  });

  final GuideColors colors;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncUi = ref.watch(syncControllerProvider);
    final pendingCount =
        ref.watch(pendingOutboxProvider).value?.length ?? 0;
    final conflictCount =
        ref.watch(unresolvedConflictsProvider).value?.length ?? 0;

    final (icon, iconColor, label) = switch ((
      syncUi.isSyncing,
      conflictCount > 0,
      syncUi.isConfigured,
    )) {
      (true, _, _) => (Icons.sync, colors.primary, '同期中…'),
      (_, true, _) => (
        Icons.warning_amber_outlined,
        colors.destructive,
        '同期競合 $conflictCount件',
      ),
      (_, _, true) => (
        Icons.cloud_done_outlined,
        colors.success,
        pendingCount > 0 ? '未送信 $pendingCount件' : '同期済み',
      ),
      _ => (
        Icons.storage_outlined,
        colors.success,
        pendingCount > 0 ? 'ローカル保存中（未送信 $pendingCount件）' : 'ローカル保存中',
      ),
    };

    return InkWell(
      onTap: () {
        if (syncUi.isConfigured && !syncUi.isSyncing) {
          ref.read(syncControllerProvider.notifier).syncNow();
        } else {
          context.go(GuideDestination.settings.path);
        }
      },
      borderRadius: GuideRadius.fullAll,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: GuideSpacing.sm,
          vertical: GuideSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: GuideRadius.fullAll,
          border: Border.all(
            color: conflictCount > 0 ? colors.destructive : colors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: GuideSpacing.xs),
            Text(
              label,
              style: textTheme.labelMedium?.copyWith(color: colors.foreground),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopMetricsRow extends StatelessWidget {
  const _TopMetricsRow({
    required this.isWide,
    required this.now,
    required this.nextEntry,
    required this.taskProgress,
  });

  final bool isWide;
  final DateTime now;
  final CalendarEntry? nextEntry;
  final MonthlyTaskProgress taskProgress;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    String nextLabel = '予定なし';
    String? nextDetail;
    if (nextEntry != null) {
      final diffMin = nextEntry!.startAt.difference(now).inMinutes;
      nextLabel = diffMin <= 0
          ? 'まもなく開始'
          : 'あと${JpFormat.durationMinutes(diffMin)}';
      nextDetail = '${JpFormat.time(nextEntry!.startAt)} ${nextEntry!.title}';
    }

    final nextEventCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.surfaceVariant,
                borderRadius: GuideRadius.smAll,
              ),
              child: Icon(
                Icons.schedule_outlined,
                size: 20,
                color: colors.primary,
              ),
            ),
            const SizedBox(width: GuideSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('次の予定まで', style: textTheme.labelMedium),
                  const SizedBox(height: 2),
                  Text(
                    nextLabel,
                    style: GuideTheme.numericStyle(
                      context,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (nextDetail != null)
                    Text(
                      nextDetail,
                      style: textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final progressCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('今月のタスク進捗', style: textTheme.labelMedium),
                Text(
                  '${JpFormat.percent(taskProgress.ratio)}（${taskProgress.completed} / ${taskProgress.total}件）',
                  style: GuideTheme.numericStyle(
                    context,
                    fontSize: 14,
                    color: colors.mutedForeground,
                  ),
                ),
              ],
            ),
            const SizedBox(height: GuideSpacing.sm),
            ClipRRect(
              borderRadius: GuideRadius.fullAll,
              child: LinearProgressIndicator(
                value: taskProgress.ratio,
                minHeight: 8,
                backgroundColor: colors.surfaceVariant,
                valueColor: AlwaysStoppedAnimation(colors.primary),
              ),
            ),
          ],
        ),
      ),
    );

    if (isWide) {
      return Row(
        children: [
          Expanded(child: nextEventCard),
          const SizedBox(width: GuideSpacing.md),
          Expanded(child: progressCard),
        ],
      );
    }
    return Column(
      children: [
        nextEventCard,
        const SizedBox(height: GuideSpacing.md),
        progressCard,
      ],
    );
  }
}

class _TodayScheduleCard extends StatelessWidget {
  const _TodayScheduleCard({required this.entries});

  final List<CalendarEntry> entries;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.calendar_month_outlined,
                  size: 20,
                  color: colors.primary,
                ),
                const SizedBox(width: GuideSpacing.xs),
                Expanded(child: Text('今日の予定', style: textTheme.titleMedium)),
                _CountChip(label: '${entries.length}件'),
              ],
            ),
            const SizedBox(height: GuideSpacing.sm),
            if (entries.isEmpty)
              Text(
                '今日の予定はありません。',
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.mutedForeground,
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: entries.length.clamp(0, 3),
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, idx) {
                    final item = entries[idx];
                    final accent = item.category.colorFor(brightness);
                    return Row(
                      children: [
                        Icon(item.category.icon, size: 16, color: accent),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 88,
                          child: Text(
                            item.allDay
                                ? '終日'
                                : JpFormat.timeRange(item.startAt, item.endAt),
                            style: GuideTheme.numericStyle(
                              context,
                              fontSize: 12,
                              color: colors.mutedForeground,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            item.title,
                            style: textTheme.bodyMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            if (entries.isEmpty) const Spacer(),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => context.go(GuideDestination.calendar.path),
                child: const Text('カレンダーを開く'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TodayTasksCard extends ConsumerWidget {
  const _TodayTasksCard({required this.tasks});

  final List<TaskItem> tasks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.check_box_outlined, size: 20, color: colors.primary),
                const SizedBox(width: GuideSpacing.xs),
                Expanded(
                  child: Text('今日が期限のタスク', style: textTheme.titleMedium),
                ),
                _CountChip(label: '${tasks.length}件'),
              ],
            ),
            const SizedBox(height: GuideSpacing.sm),
            if (tasks.isEmpty)
              Text(
                '今日が期限のタスクはありません。',
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.mutedForeground,
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: tasks.length.clamp(0, 3),
                  separatorBuilder: (_, _) => const SizedBox(height: 2),
                  itemBuilder: (context, idx) {
                    final t = tasks[idx];
                    return Row(
                      children: [
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: Checkbox(
                            value: t.isDone,
                            onChanged: (_) =>
                                ref.read(taskRepositoryProvider).toggleDone(t),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            t.title,
                            style: textTheme.bodyMedium?.copyWith(
                              decoration: t.isDone
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: t.isDone
                                  ? colors.mutedForeground
                                  : colors.foreground,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            if (tasks.isEmpty) const Spacer(),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => context.go(GuideDestination.tasks.path),
                child: const Text('タスクを見る'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpcomingShiftsCard extends StatelessWidget {
  const _UpcomingShiftsCard({
    required this.shifts,
    required this.monthSummary,
  });

  final List<WorkShift> shifts;
  final ShiftMonthSummary monthSummary;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.work_outline, size: 20, color: colors.primary),
                const SizedBox(width: GuideSpacing.xs),
                Expanded(
                  child: Text('直近のアルバイト', style: textTheme.titleMedium),
                ),
                _CountChip(label: '今月 ${JpFormat.yen(monthSummary.totalEstimatedPay)}'),
              ],
            ),
            const SizedBox(height: GuideSpacing.sm),
            if (shifts.isEmpty)
              Text(
                '登録されているシフトはありません。',
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.mutedForeground,
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: shifts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, idx) {
                    final s = shifts[idx];
                    return Row(
                      children: [
                        SizedBox(
                          width: 92,
                          child: Text(
                            JpFormat.shortDate(s.workDate),
                            style: GuideTheme.numericStyle(
                              context,
                              fontSize: 12,
                              color: colors.mutedForeground,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '${s.workplace}（${JpFormat.timeRange(s.startAt, s.endAt)}）',
                            style: textTheme.bodyMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            if (shifts.isEmpty) const Spacer(),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => context.go(GuideDestination.shifts.path),
                child: const Text('シフトを開く'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpcomingClassroomCard extends StatelessWidget {
  const _UpcomingClassroomCard({required this.assignments});

  final List<ClassroomAssignment> assignments;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.school_outlined, size: 20, color: colors.primary),
                const SizedBox(width: GuideSpacing.xs),
                Expanded(child: Text('期限が近い課題', style: textTheme.titleMedium)),
                _CountChip(label: '${assignments.length}件'),
              ],
            ),
            const SizedBox(height: GuideSpacing.sm),
            if (assignments.isEmpty)
              Text(
                '未提出の課題はありません。',
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.mutedForeground,
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: assignments.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, idx) {
                    final a = assignments[idx];
                    return Row(
                      children: [
                        SizedBox(
                          width: 92,
                          child: Text(
                            a.dueDate != null
                                ? JpFormat.shortDate(a.dueDate!)
                                : '期限なし',
                            style: GuideTheme.numericStyle(
                              context,
                              fontSize: 12,
                              color: colors.mutedForeground,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '${a.courseName}：${a.title}',
                            style: textTheme.bodyMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            if (assignments.isEmpty) const Spacer(),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => context.go(GuideDestination.classroom.path),
                child: const Text('Classroom を開く'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: GuideSpacing.xs,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        borderRadius: GuideRadius.fullAll,
      ),
      child: Text(
        label,
        style: GuideTheme.numericStyle(
          context,
          fontSize: 12,
          color: colors.mutedForeground,
        ),
      ),
    );
  }
}
