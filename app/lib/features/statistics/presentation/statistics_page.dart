import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_theme.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_page_scaffold.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../shifts/domain/work_shift.dart';
import '../../tasks/presentation/task_providers.dart';

/// 統計画面（設計書 §4.1, §12 Phase 7）。
///
/// - タスク達成率リングゲージ（数値併記・軽減設定対応アニメーション）
/// - 直近6か月のアルバイト勤務時間・給与概算 棒グラフ
/// - カテゴリー別内訳の水平バーチャート
class StatisticsPage extends ConsumerWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final events = ref.watch(eventsStreamProvider).value ?? const [];
    final tasks = ref.watch(tasksStreamProvider).value ?? const [];
    final shifts = ref.watch(shiftsStreamProvider).value ?? const [];
    final taskProgress = ref.watch(monthlyTaskProgressProvider);
    final reduceMotion =
        ref.watch(settingsProvider).value?.reduceMotion ?? false;

    // 今月の予定・シフト集計
    final monthEventsCount = events
        .where(
          (e) => e.startAt.year == now.year && e.startAt.month == now.month,
        )
        .length;
    final monthShifts = shifts
        .where(
          (s) => s.workDate.year == now.year && s.workDate.month == now.month,
        )
        .toList(growable: false);
    final monthShiftSummary = ShiftMonthSummary.fromShifts(monthShifts);

    // 直近6か月のシフト給与推移
    final monthlyBars = <({String label, int pay, int minutes})>[];
    for (var i = 5; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i, 1);
      final target = shifts
          .where((s) => s.workDate.year == m.year && s.workDate.month == m.month)
          .toList(growable: false);
      final summary = ShiftMonthSummary.fromShifts(target);
      monthlyBars.add((
        label: '${m.month}月',
        pay: summary.totalEstimatedPay,
        minutes: summary.totalWorkingMinutes,
      ));
    }

    // カテゴリー別件数（予定＋タスク）
    final categoryCounts = <GuideCategory, int>{
      for (final c in GuideCategory.values) c: 0,
    };
    for (final e in events) {
      categoryCounts[e.category] = (categoryCounts[e.category] ?? 0) + 1;
    }
    for (final t in tasks) {
      categoryCounts[t.category] = (categoryCounts[t.category] ?? 0) + 1;
    }
    categoryCounts[GuideCategory.shift] =
        (categoryCounts[GuideCategory.shift] ?? 0) + shifts.length;

    final animDur = GuideMotion.resolve(
      context,
      const Duration(milliseconds: 550),
      reduceMotion: reduceMotion,
    );

    return GuidePageScaffold(
      title: '統計',
      subtitle: '${now.year}年${now.month}月の活動サマリーと直近6か月の推移',
      child: ListView(
        children: [
          // 1. KPI サマリー行
          LayoutBuilder(
            builder: (context, constraints) {
              final tiles = [
                _KpiTile(
                  icon: Icons.check_circle_outline,
                  label: '今月のタスク達成率',
                  value: JpFormat.percent(taskProgress.ratio),
                  sub: '${taskProgress.completed} / ${taskProgress.total}件完了',
                ),
                _KpiTile(
                  icon: Icons.calendar_month_outlined,
                  label: '今月の登録予定',
                  value: '$monthEventsCount件',
                  sub: '単発予定の合計',
                ),
                _KpiTile(
                  icon: Icons.schedule_outlined,
                  label: '今月の勤務時間',
                  value: JpFormat.durationMinutes(
                    monthShiftSummary.totalWorkingMinutes,
                  ),
                  sub: '勤務 ${monthShiftSummary.shiftCount}回',
                ),
                _KpiTile(
                  icon: Icons.payments_outlined,
                  label: '今月の給与概算',
                  value: JpFormat.yen(monthShiftSummary.totalEstimatedPay),
                  sub: '休憩控除後',
                  highlight: true,
                ),
              ];

              if (constraints.maxWidth >= 800) {
                return Row(
                  children: [
                    for (var i = 0; i < tiles.length; i++) ...[
                      Expanded(child: tiles[i]),
                      if (i < tiles.length - 1)
                        const SizedBox(width: GuideSpacing.md),
                    ],
                  ],
                );
              }
              return Wrap(
                spacing: GuideSpacing.md,
                runSpacing: GuideSpacing.md,
                children: [
                  for (final t in tiles) SizedBox(width: 260, child: t),
                ],
              );
            },
          ),
          const SizedBox(height: GuideSpacing.md),

          // 2. リングゲージ ＋ 直近6か月の給与棒グラフ
          LayoutBuilder(
            builder: (context, constraints) {
              final gaugeCard = _TaskCompletionGaugeCard(
                progress: taskProgress,
                duration: animDur,
              );
              final barCard = _ShiftTrendChartCard(
                bars: monthlyBars,
                duration: animDur,
              );

              if (constraints.maxWidth >= 820) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 320, child: gaugeCard),
                    const SizedBox(width: GuideSpacing.md),
                    Expanded(child: barCard),
                  ],
                );
              }
              return Column(
                children: [
                  gaugeCard,
                  const SizedBox(height: GuideSpacing.md),
                  barCard,
                ],
              );
            },
          ),
          const SizedBox(height: GuideSpacing.md),

          // 3. カテゴリー別内訳
          _CategoryBreakdownCard(
            counts: categoryCounts,
            duration: animDur,
          ),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final bool highlight;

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
                Icon(icon, size: 18, color: colors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: textTheme.labelMedium?.copyWith(
                      color: colors.mutedForeground,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: GuideSpacing.xs),
            Text(
              value,
              style: GuideTheme.numericStyle(
                context,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: highlight ? colors.primary : colors.foreground,
              ),
            ),
            const SizedBox(height: 2),
            Text(sub, style: textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _TaskCompletionGaugeCard extends StatelessWidget {
  const _TaskCompletionGaugeCard({
    required this.progress,
    required this.duration,
  });

  final MonthlyTaskProgress progress;
  final Duration duration;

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
            Text('今月のタスク達成率', style: textTheme.titleMedium),
            const SizedBox(height: GuideSpacing.md),
            Center(
              child: SizedBox(
                width: 164,
                height: 164,
                child: RepaintBoundary(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress.ratio),
                    duration: duration,
                    curve: GuideMotion.enterCurve,
                    builder: (context, value, _) {
                      return CustomPaint(
                        painter: _RingGaugePainter(
                          ratio: value,
                          trackColor: colors.surfaceVariant,
                          fillColor: colors.primary,
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                JpFormat.percent(value),
                                style: GuideTheme.numericStyle(
                                  context,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${progress.completed} / ${progress.total}件',
                                style: GuideTheme.numericStyle(
                                  context,
                                  fontSize: 12,
                                  color: colors.mutedForeground,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: GuideSpacing.sm),
            Center(
              child: Text(
                progress.total == 0
                    ? '今月のタスクを追加すると進捗が表示されます。'
                    : '残り ${progress.total - progress.completed}件のタスクがあります。',
                style: textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingGaugePainter extends CustomPainter {
  _RingGaugePainter({
    required this.ratio,
    required this.trackColor,
    required this.fillColor,
  });

  final double ratio;
  final Color trackColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 18) / 2;
    const stroke = 14.0;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    if (ratio > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * ratio.clamp(0.0, 1.0),
        false,
        fillPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingGaugePainter old) =>
      old.ratio != ratio ||
      old.trackColor != trackColor ||
      old.fillColor != fillColor;
}

class _ShiftTrendChartCard extends StatelessWidget {
  const _ShiftTrendChartCard({
    required this.bars,
    required this.duration,
  });

  final List<({String label, int pay, int minutes})> bars;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;
    final maxPay = bars.fold<int>(0, (m, b) => b.pay > m ? b.pay : m);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('直近6か月のアルバイト給与推移', style: textTheme.titleMedium),
            const SizedBox(height: GuideSpacing.md),
            SizedBox(
              height: 196,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final bar in bars)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              bar.pay > 0 ? JpFormat.yen(bar.pay) : '0円',
                              style: GuideTheme.numericStyle(
                                context,
                                fontSize: 11,
                                color: colors.mutedForeground,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(
                                    begin: 0,
                                    end: maxPay == 0
                                        ? 0.04
                                        : (bar.pay / maxPay).clamp(0.04, 1.0),
                                  ),
                                  duration: duration,
                                  curve: GuideMotion.enterCurve,
                                  builder: (context, factor, _) {
                                    return FractionallySizedBox(
                                      heightFactor: factor,
                                      widthFactor: 0.58,
                                      child: Tooltip(
                                        message:
                                            '${bar.label}：${JpFormat.yen(bar.pay)}（${JpFormat.durationMinutes(bar.minutes)}）',
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: bar.pay > 0
                                                ? colors.primary
                                                : colors.surfaceVariant,
                                            borderRadius:
                                                const BorderRadius.vertical(
                                              top: Radius.circular(6),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(bar.label, style: textTheme.labelSmall),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryBreakdownCard extends StatelessWidget {
  const _CategoryBreakdownCard({
    required this.counts,
    required this.duration,
  });

  final Map<GuideCategory, int> counts;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final total = counts.values.fold<int>(0, (a, b) => a + b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('カテゴリー別の登録内訳', style: textTheme.titleMedium),
                ),
                Text(
                  '合計 $total件',
                  style: GuideTheme.numericStyle(
                    context,
                    fontSize: 13,
                    color: colors.mutedForeground,
                  ),
                ),
              ],
            ),
            const SizedBox(height: GuideSpacing.md),
            for (final cat in GuideCategory.values) ...[
              Builder(
                builder: (context) {
                  final count = counts[cat] ?? 0;
                  final ratio = total == 0 ? 0.0 : count / total;
                  final accent = cat.colorFor(brightness);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: GuideSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(cat.icon, size: 16, color: accent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(cat.label, style: textTheme.bodyMedium),
                            ),
                            Text(
                              '$count件（${JpFormat.percent(ratio)}）',
                              style: GuideTheme.numericStyle(
                                context,
                                fontSize: 13,
                                color: colors.mutedForeground,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: GuideRadius.fullAll,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: ratio),
                            duration: duration,
                            curve: GuideMotion.enterCurve,
                            builder: (context, val, _) =>
                                LinearProgressIndicator(
                              value: val,
                              minHeight: 8,
                              backgroundColor: colors.surfaceVariant,
                              valueColor: AlwaysStoppedAnimation(accent),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
