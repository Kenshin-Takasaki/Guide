import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_theme.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_page_scaffold.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../domain/work_shift.dart';
import 'shift_form_dialog.dart';

/// アルバイトシフト管理画面（設計書 §5.2）。
///
/// シフトの追加・編集・削除、前回シフトの複製、月間勤務時間と給与概算の計算を行う。
class ShiftsPage extends ConsumerStatefulWidget {
  const ShiftsPage({super.key});

  @override
  ConsumerState<ShiftsPage> createState() => _ShiftsPageState();
}

class _ShiftsPageState extends ConsumerState<ShiftsPage> {
  late DateTime _targetMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _targetMonth = DateTime(now.year, now.month, 1);
  }

  void _stepMonth(int delta) {
    setState(() {
      _targetMonth = DateTime(_targetMonth.year, _targetMonth.month + delta, 1);
    });
  }

  Future<void> _duplicateLatest() async {
    final latest = await ref.read(shiftRepositoryProvider).getLatest();
    if (!mounted) return;
    if (latest == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('複製できる前回のシフトがありません。')),
      );
      return;
    }
    await showShiftFormDialog(
      context,
      ref,
      initialDate: DateTime.now(),
      duplicateFrom: latest,
    );
  }

  @override
  Widget build(BuildContext context) {
    final shiftsAsync = ref.watch(shiftsStreamProvider);
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    return GuidePageScaffold(
      title: 'シフト',
      subtitle: '${_targetMonth.year}年${_targetMonth.month}月の勤務予定と給与概算',
      actions: [
        IconButton(
          tooltip: '前月',
          onPressed: () => _stepMonth(-1),
          icon: const Icon(Icons.chevron_left),
        ),
        OutlinedButton(
          onPressed: () {
            final now = DateTime.now();
            setState(() => _targetMonth = DateTime(now.year, now.month, 1));
          },
          child: const Text('今月'),
        ),
        IconButton(
          tooltip: '翌月',
          onPressed: () => _stepMonth(1),
          icon: const Icon(Icons.chevron_right),
        ),
        OutlinedButton.icon(
          onPressed: _duplicateLatest,
          icon: const Icon(Icons.copy_outlined, size: 18),
          label: const Text('前回を複製する'),
        ),
        FilledButton.icon(
          onPressed: () => showShiftFormDialog(context, ref),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('シフトを追加する'),
        ),
      ],
      child: shiftsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => GuideErrorView(
          message: 'シフトを読み込めませんでした。もう一度お試しください。',
          onRetry: () => ref.invalidate(shiftsStreamProvider),
        ),
        data: (allShifts) {
          final monthShifts = allShifts
              .where(
                (s) =>
                    s.workDate.year == _targetMonth.year &&
                    s.workDate.month == _targetMonth.month,
              )
              .toList(growable: false);
          final summary = ShiftMonthSummary.fromShifts(monthShifts);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 月間サマリーバー
              _MonthSummaryBar(summary: summary),
              const SizedBox(height: GuideSpacing.md),

              // シフト一覧
              Expanded(
                child: monthShifts.isEmpty
                    ? Card(
                        child: GuideEmptyState(
                          icon: Icons.work_outline,
                          title:
                              '${_targetMonth.year}年${_targetMonth.month}月のシフトはありません',
                          description:
                              'シフトを登録すると、勤務時間・給与概算が自動集計されカレンダーにも反映されます。',
                          actionLabel: 'シフトを追加する',
                          onAction: () => showShiftFormDialog(
                            context,
                            ref,
                            initialDate: _targetMonth,
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: monthShifts.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: GuideSpacing.xs),
                        itemBuilder: (context, index) {
                          final shift = monthShifts[index];
                          final accent = GuideCategory.shift.colorFor(
                            Theme.of(context).brightness,
                          );
                          return Card(
                            key: ValueKey(shift.id),
                            child: InkWell(
                              onTap: () => showShiftFormDialog(
                                context,
                                ref,
                                existing: shift,
                              ),
                              borderRadius: GuideRadius.mdAll,
                              child: Padding(
                                padding: const EdgeInsets.all(GuideSpacing.md),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 4,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: accent,
                                        borderRadius: GuideRadius.fullAll,
                                      ),
                                    ),
                                    const SizedBox(width: GuideSpacing.md),
                                    SizedBox(
                                      width: 112,
                                      child: Text(
                                        JpFormat.shortDate(shift.workDate),
                                        style: GuideTheme.numericStyle(
                                          context,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            shift.workplace,
                                            style: textTheme.titleMedium,
                                          ),
                                          Text(
                                            '${JpFormat.timeRange(shift.startAt, shift.endAt)}（休憩 ${shift.breakMinutes}分 / 実働 ${JpFormat.durationMinutes(shift.workingMinutes)}）',
                                            style: GuideTheme.numericStyle(
                                              context,
                                              fontSize: 13,
                                              color: colors.mutedForeground,
                                            ),
                                          ),
                                          if (shift.memo.isNotEmpty)
                                            Text(
                                              shift.memo,
                                              style: textTheme.bodySmall,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: GuideSpacing.md),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          JpFormat.yen(shift.estimatedPay),
                                          style: GuideTheme.numericStyle(
                                            context,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: colors.primary,
                                          ),
                                        ),
                                        Text(
                                          '時給 ${JpFormat.yen(shift.hourlyWage)}',
                                          style: GuideTheme.numericStyle(
                                            context,
                                            fontSize: 12,
                                            color: colors.mutedForeground,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MonthSummaryBar extends StatelessWidget {
  const _MonthSummaryBar({required this.summary});

  final ShiftMonthSummary summary;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    Widget statTile(String label, String value, {Color? valueColor}) {
      return Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(GuideSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: textTheme.labelMedium?.copyWith(
                    color: colors.mutedForeground,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: GuideTheme.numericStyle(
                    context,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: valueColor ?? colors.foreground,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        statTile('勤務回数', '${summary.shiftCount}回'),
        const SizedBox(width: GuideSpacing.md),
        statTile(
          '月間勤務時間',
          JpFormat.durationMinutes(summary.totalWorkingMinutes),
        ),
        const SizedBox(width: GuideSpacing.md),
        statTile(
          '給与概算',
          JpFormat.yen(summary.totalEstimatedPay),
          valueColor: colors.primary,
        ),
      ],
    );
  }
}
