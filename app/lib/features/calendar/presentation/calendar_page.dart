import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_theme.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_page_scaffold.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../../recurrences/presentation/recurrence_exception_dialog.dart';
import '../../shifts/presentation/shift_form_dialog.dart';
import '../../tasks/presentation/task_form_dialog.dart';
import '../../tasks/presentation/task_providers.dart';
import '../domain/calendar_event.dart';
import 'calendar_providers.dart';
import 'event_form_dialog.dart';

enum CalendarViewMode { month, week, day }

/// カレンダー画面（設計書 §4.3：月・週・日表示、色分け、追加・編集・削除）。
class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  CalendarViewMode _viewMode = CalendarViewMode.month;
  late DateTime _focusedDate;
  late DateTime _selectedDate;

  static const _weekdayHeaders = ['月', '火', '水', '木', '金', '土', '日'];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedDate = DateTime(now.year, now.month, now.day);
    _selectedDate = _focusedDate;
  }

  /// 週の始まり（月曜日）を返す。
  DateTime _startOfWeek(DateTime d) {
    final normalized = DateTime(d.year, d.month, d.day);
    return normalized.subtract(Duration(days: normalized.weekday - 1));
  }

  /// 現在のビューで取得すべき日付範囲を返す。
  DateRangeKey _visibleRange() {
    switch (_viewMode) {
      case CalendarViewMode.month:
        final firstOfMonth = DateTime(_focusedDate.year, _focusedDate.month, 1);
        final gridStart = _startOfWeek(firstOfMonth);
        final gridEnd = gridStart.add(const Duration(days: 41));
        return (start: gridStart, end: gridEnd);
      case CalendarViewMode.week:
        final start = _startOfWeek(_selectedDate);
        return (start: start, end: start.add(const Duration(days: 6)));
      case CalendarViewMode.day:
        return (start: _selectedDate, end: _selectedDate);
    }
  }

  String _headerTitle() {
    switch (_viewMode) {
      case CalendarViewMode.month:
        return '${_focusedDate.year}年${_focusedDate.month}月';
      case CalendarViewMode.week:
        final start = _startOfWeek(_selectedDate);
        final end = start.add(const Duration(days: 6));
        return '${JpFormat.shortDate(start)}〜${JpFormat.shortDate(end)}';
      case CalendarViewMode.day:
        return JpFormat.fullDate(_selectedDate);
    }
  }

  void _step(int delta) {
    setState(() {
      switch (_viewMode) {
        case CalendarViewMode.month:
          _focusedDate = DateTime(
            _focusedDate.year,
            _focusedDate.month + delta,
            1,
          );
          _selectedDate = _focusedDate;
        case CalendarViewMode.week:
          _selectedDate = _selectedDate.add(Duration(days: 7 * delta));
          _focusedDate = _selectedDate;
        case CalendarViewMode.day:
          _selectedDate = _selectedDate.add(Duration(days: delta));
          _focusedDate = _selectedDate;
      }
    });
  }

  void _goToday() {
    final now = DateTime.now();
    setState(() {
      _focusedDate = DateTime(now.year, now.month, now.day);
      _selectedDate = _focusedDate;
    });
  }

  Future<void> _onEntryTap(CalendarEntry entry) async {
    switch (entry.source) {
      case CalendarEntrySource.event:
        final events = ref.read(eventsStreamProvider).value ?? const [];
        final target =
            events.where((e) => e.id == entry.sourceId).firstOrNull;
        if (target != null && mounted) {
          await showEventFormDialog(context, ref, existing: target);
        }
      case CalendarEntrySource.recurrence:
        final rules = ref.read(recurrencesStreamProvider).value ?? const [];
        final rule = rules.where((r) => r.id == entry.sourceId).firstOrNull;
        if (rule != null && mounted) {
          await showRecurrenceOccurrenceDialog(
            context,
            ref,
            entry: entry,
            rule: rule,
          );
        }
      case CalendarEntrySource.shift:
        final shifts = ref.read(shiftsStreamProvider).value ?? const [];
        final shift = shifts.where((s) => s.id == entry.sourceId).firstOrNull;
        if (shift != null && mounted) {
          await showShiftFormDialog(context, ref, existing: shift);
        }
      case CalendarEntrySource.task:
        final tasks = ref.read(tasksStreamProvider).value ?? const [];
        final task = tasks.where((t) => t.id == entry.sourceId).firstOrNull;
        if (task != null && mounted) {
          await showTaskFormDialog(context, ref, existing: task);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final range = _visibleRange();
    final entries = ref.watch(calendarEntriesProvider(range));
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    return GuidePageScaffold(
      title: 'カレンダー',
      subtitle: _headerTitle(),
      actions: [
        OutlinedButton(
          onPressed: _goToday,
          child: const Text('今日'),
        ),
        IconButton(
          tooltip: '前へ',
          onPressed: () => _step(-1),
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          tooltip: '次へ',
          onPressed: () => _step(1),
          icon: const Icon(Icons.chevron_right),
        ),
        SegmentedButton<CalendarViewMode>(
          segments: const [
            ButtonSegment(value: CalendarViewMode.month, label: Text('月')),
            ButtonSegment(value: CalendarViewMode.week, label: Text('週')),
            ButtonSegment(value: CalendarViewMode.day, label: Text('日')),
          ],
          selected: {_viewMode},
          onSelectionChanged: (s) => setState(() => _viewMode = s.first),
        ),
        FilledButton.icon(
          onPressed: () =>
              showEventFormDialog(context, ref, initialDate: _selectedDate),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('予定を追加する'),
        ),
      ],
      child: switch (_viewMode) {
        CalendarViewMode.month => _buildMonthView(
            context,
            range.start,
            entries,
            colors,
            textTheme,
          ),
        CalendarViewMode.week => _buildWeekView(
            context,
            range.start,
            entries,
            colors,
            textTheme,
          ),
        CalendarViewMode.day => _buildDayView(
            context,
            entries,
            colors,
            textTheme,
          ),
      },
    );
  }

  // ==================== 月表示 ====================

  Widget _buildMonthView(
    BuildContext context,
    DateTime gridStart,
    List<CalendarEntry> entries,
    GuideColors colors,
    TextTheme textTheme,
  ) {
    final today = DateTime.now();
    final brightness = Theme.of(context).brightness;
    final selectedDayEntries =
        entries.where((e) => e.occursOnDate(_selectedDate)).toList();

    final monthGrid = Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.sm),
        child: Column(
          children: [
            // 曜日ヘッダー
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        _weekdayHeaders[i],
                        textAlign: TextAlign.center,
                        style: textTheme.labelMedium?.copyWith(
                          color: i == 5
                              ? colors.primary
                              : (i == 6
                                  ? colors.destructive
                                  : colors.mutedForeground),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Divider(height: 1, color: colors.border),
            const SizedBox(height: GuideSpacing.xxs),
            // 6週 × 7日
            Expanded(
              child: Column(
                children: [
                  for (var week = 0; week < 6; week++)
                    Expanded(
                      child: Row(
                        children: [
                          for (var col = 0; col < 7; col++)
                            Expanded(
                              child: _MonthDayCell(
                                date: gridStart
                                    .add(Duration(days: week * 7 + col)),
                                isCurrentMonth: gridStart
                                        .add(Duration(days: week * 7 + col))
                                        .month ==
                                    _focusedDate.month,
                                isToday: _isSameDay(
                                  gridStart
                                      .add(Duration(days: week * 7 + col)),
                                  today,
                                ),
                                isSelected: _isSameDay(
                                  gridStart
                                      .add(Duration(days: week * 7 + col)),
                                  _selectedDate,
                                ),
                                entries: entries
                                    .where(
                                      (e) => e.occursOnDate(
                                        gridStart.add(
                                          Duration(days: week * 7 + col),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                brightness: brightness,
                                onTap: () {
                                  final tapped = gridStart
                                      .add(Duration(days: week * 7 + col));
                                  setState(() {
                                    _selectedDate = tapped;
                                    if (tapped.month != _focusedDate.month) {
                                      _focusedDate = DateTime(
                                        tapped.year,
                                        tapped.month,
                                        1,
                                      );
                                    }
                                  });
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final sideDetail = _DayDetailPane(
      date: _selectedDate,
      entries: selectedDayEntries,
      onAdd: () =>
          showEventFormDialog(context, ref, initialDate: _selectedDate),
      onTapEntry: _onEntryTap,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 820) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 7, child: monthGrid),
              const SizedBox(width: GuideSpacing.md),
              SizedBox(width: 310, child: sideDetail),
            ],
          );
        }
        return Column(
          children: [
            Expanded(flex: 6, child: monthGrid),
            const SizedBox(height: GuideSpacing.md),
            Expanded(flex: 4, child: sideDetail),
          ],
        );
      },
    );
  }

  // ==================== 週表示 ====================

  Widget _buildWeekView(
    BuildContext context,
    DateTime weekStart,
    List<CalendarEntry> entries,
    GuideColors colors,
    TextTheme textTheme,
  ) {
    final today = DateTime.now();
    final brightness = Theme.of(context).brightness;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < 7; i++) ...[
              Expanded(
                child: Builder(
                  builder: (context) {
                    final day = weekStart.add(Duration(days: i));
                    final dayEntries =
                        entries.where((e) => e.occursOnDate(day)).toList();
                    final isToday = _isSameDay(day, today);
                    final isSelected = _isSameDay(day, _selectedDate);

                    return InkWell(
                      onTap: () => setState(() => _selectedDate = day),
                      borderRadius: GuideRadius.smAll,
                      child: Container(
                        padding: const EdgeInsets.all(GuideSpacing.xs),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? colors.primary.withValues(alpha: 0.06)
                              : Colors.transparent,
                          borderRadius: GuideRadius.smAll,
                          border: Border.all(
                            color: isSelected ? colors.primary : colors.border,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 日付ヘッダー
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${day.day}（${_weekdayHeaders[i]}）',
                                  style: GuideTheme.numericStyle(
                                    context,
                                    fontSize: 13,
                                    fontWeight: isToday
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isToday
                                        ? colors.primary
                                        : colors.foreground,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: GuideSpacing.xs),
                            Divider(height: 1, color: colors.border),
                            const SizedBox(height: GuideSpacing.xs),
                            Expanded(
                              child: dayEntries.isEmpty
                                  ? Center(
                                      child: Text(
                                        '予定なし',
                                        style: textTheme.bodySmall,
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: dayEntries.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 6),
                                      itemBuilder: (context, idx) {
                                        final item = dayEntries[idx];
                                        final accent =
                                            item.category.colorFor(brightness);
                                        return InkWell(
                                          onTap: () => _onEntryTap(item),
                                          borderRadius: GuideRadius.smAll,
                                          child: Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: accent.withValues(
                                                alpha: 0.14,
                                              ),
                                              borderRadius: GuideRadius.smAll,
                                              border: Border(
                                                left: BorderSide(
                                                  color: accent,
                                                  width: 3,
                                                ),
                                              ),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.allDay
                                                      ? '終日'
                                                      : JpFormat.time(
                                                          item.startAt,
                                                        ),
                                                  style:
                                                      GuideTheme.numericStyle(
                                                    context,
                                                    fontSize: 12,
                                                    color:
                                                        colors.mutedForeground,
                                                  ),
                                                ),
                                                Text(
                                                  item.title,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: textTheme.labelMedium,
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (i < 6) const SizedBox(width: 6),
            ],
          ],
        ),
      ),
    );
  }

  // ==================== 日表示 ====================

  Widget _buildDayView(
    BuildContext context,
    List<CalendarEntry> entries,
    GuideColors colors,
    TextTheme textTheme,
  ) {
    final dayEntries =
        entries.where((e) => e.occursOnDate(_selectedDate)).toList();

    if (dayEntries.isEmpty) {
      return Card(
        child: GuideEmptyState(
          icon: Icons.calendar_month_outlined,
          title: '${JpFormat.fullDate(_selectedDate)} の予定はありません',
          description: '予定を追加すると、月・週・日カレンダーとホーム画面に自動で反映されます。',
          actionLabel: '予定を追加する',
          onAction: () =>
              showEventFormDialog(context, ref, initialDate: _selectedDate),
        ),
      );
    }

    final brightness = Theme.of(context).brightness;
    return Card(
      child: ListView.separated(
        padding: const EdgeInsets.all(GuideSpacing.md),
        itemCount: dayEntries.length,
        separatorBuilder: (_, _) => const SizedBox(height: GuideSpacing.sm),
        itemBuilder: (context, index) {
          final item = dayEntries[index];
          final accent = item.category.colorFor(brightness);
          return InkWell(
            key: ValueKey(item.id),
            onTap: () => _onEntryTap(item),
            borderRadius: GuideRadius.mdAll,
            child: Container(
              padding: const EdgeInsets.all(GuideSpacing.md),
              decoration: BoxDecoration(
                color: colors.surfaceVariant.withValues(alpha: 0.45),
                borderRadius: GuideRadius.mdAll,
                border: Border(left: BorderSide(color: accent, width: 4)),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 112,
                    child: Text(
                      item.allDay
                          ? '終日'
                          : JpFormat.timeRange(item.startAt, item.endAt),
                      style: GuideTheme.numericStyle(context, fontSize: 14),
                    ),
                  ),
                  Icon(item.category.icon, size: 20, color: accent),
                  const SizedBox(width: GuideSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: textTheme.titleMedium,
                              ),
                            ),
                            if (item.isOverridden)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.accent.withValues(alpha: 0.16),
                                  borderRadius: GuideRadius.fullAll,
                                ),
                                child: Text(
                                  'この日だけ変更',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: colors.accent,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (item.location.isNotEmpty ||
                            item.memo.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (item.location.isNotEmpty) item.location,
                              if (item.memo.isNotEmpty) item.memo,
                            ].join(' / '),
                            style: textTheme.bodySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: GuideSpacing.xs),
                  Text(
                    item.category.label,
                    style: textTheme.labelSmall?.copyWith(color: accent),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _MonthDayCell extends StatelessWidget {
  const _MonthDayCell({
    required this.date,
    required this.isCurrentMonth,
    required this.isToday,
    required this.isSelected,
    required this.entries,
    required this.brightness,
    required this.onTap,
  });

  final DateTime date;
  final bool isCurrentMonth;
  final bool isToday;
  final bool isSelected;
  final List<CalendarEntry> entries;
  final Brightness brightness;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final visible = entries.take(2).toList();
    final overflow = entries.length - visible.length;

    return Padding(
      padding: const EdgeInsets.all(2),
      child: InkWell(
        onTap: onTap,
        borderRadius: GuideRadius.smAll,
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isSelected
                ? colors.primary.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: GuideRadius.smAll,
            border: Border.all(
              color: isSelected
                  ? colors.primary
                  : colors.border.withValues(alpha: 0.55),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: isToday
                        ? BoxDecoration(
                            color: colors.primary,
                            borderRadius: GuideRadius.fullAll,
                          )
                        : null,
                    child: Text(
                      '${date.day}',
                      style: GuideTheme.numericStyle(
                        context,
                        fontSize: 12,
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                        color: isToday
                            ? colors.onPrimary
                            : (isCurrentMonth
                                ? colors.foreground
                                : colors.mutedForeground
                                    .withValues(alpha: 0.5)),
                      ),
                    ),
                  ),
                  if (overflow > 0)
                    Text(
                      '+$overflow',
                      style: GuideTheme.numericStyle(
                        context,
                        fontSize: 11,
                        color: colors.mutedForeground,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              for (final item in visible)
                Container(
                  margin: const EdgeInsets.only(top: 2),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: item.category
                        .colorFor(brightness)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.foreground,
                          height: 1.3,
                        ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayDetailPane extends StatelessWidget {
  const _DayDetailPane({
    required this.date,
    required this.entries,
    required this.onAdd,
    required this.onTapEntry,
  });

  final DateTime date;
  final List<CalendarEntry> entries;
  final VoidCallback onAdd;
  final ValueChanged<CalendarEntry> onTapEntry;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    JpFormat.shortDate(date),
                    style: textTheme.titleMedium,
                  ),
                ),
                Text(
                  '${entries.length}件',
                  style: GuideTheme.numericStyle(
                    context,
                    fontSize: 13,
                    color: colors.mutedForeground,
                  ),
                ),
              ],
            ),
            const SizedBox(height: GuideSpacing.sm),
            Divider(height: 1, color: colors.border),
            const SizedBox(height: GuideSpacing.sm),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'この日の予定はありません。',
                            style: textTheme.bodyMedium?.copyWith(
                              color: colors.mutedForeground,
                            ),
                          ),
                          const SizedBox(height: GuideSpacing.sm),
                          OutlinedButton.icon(
                            onPressed: onAdd,
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('予定を追加する'),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      itemCount: entries.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: GuideSpacing.xs),
                      itemBuilder: (context, index) {
                        final item = entries[index];
                        final accent = item.category.colorFor(brightness);
                        return InkWell(
                          key: ValueKey('pane_${item.id}'),
                          onTap: () => onTapEntry(item),
                          borderRadius: GuideRadius.smAll,
                          child: Container(
                            padding: const EdgeInsets.all(GuideSpacing.sm),
                            decoration: BoxDecoration(
                              color: colors.surfaceVariant
                                  .withValues(alpha: 0.45),
                              borderRadius: GuideRadius.smAll,
                              border: Border(
                                left: BorderSide(color: accent, width: 3),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      item.category.icon,
                                      size: 15,
                                      color: accent,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      item.allDay
                                          ? '終日'
                                          : JpFormat.timeRange(
                                              item.startAt,
                                              item.endAt,
                                            ),
                                      style: GuideTheme.numericStyle(
                                        context,
                                        fontSize: 12,
                                        color: colors.mutedForeground,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.title,
                                  style: textTheme.labelLarge,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (item.location.isNotEmpty)
                                  Text(
                                    item.location,
                                    style: textTheme.bodySmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
