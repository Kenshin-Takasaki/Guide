import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_theme.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_page_scaffold.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../domain/recurrence_rule.dart';
import 'recurrence_form_dialog.dart';

/// 固定日程管理画面（設計書 §5.1）。
///
/// 時間割・ゴミ捨て・給料日などの繰り返し予定を一覧管理し、
/// 一時停止・再開、編集・削除、登録済み例外（特定日休み・変更）の確認と解除を行う。
class RecurrencesPage extends ConsumerWidget {
  const RecurrencesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rulesAsync = ref.watch(recurrencesStreamProvider);
    final exceptions =
        ref.watch(recurrenceExceptionsStreamProvider).value ?? const [];

    return GuidePageScaffold(
      title: '固定日程',
      subtitle: '時間割・ゴミ捨て・給料日など、繰り返し発生する予定を管理します。',
      actions: [
        FilledButton.icon(
          onPressed: () => showRecurrenceFormDialog(context, ref),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('固定日程を追加する'),
        ),
      ],
      child: rulesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => GuideErrorView(
          message: '固定日程を読み込めませんでした。もう一度お試しください。',
          onRetry: () => ref.invalidate(recurrencesStreamProvider),
        ),
        data: (rules) {
          if (rules.isEmpty) {
            return Card(
              child: GuideEmptyState(
                icon: Icons.repeat_outlined,
                title: '固定日程はまだ登録されていません',
                description:
                    '時間割やゴミ捨てなどの周期を登録すると、カレンダーへ自動で反映されます。',
                actionLabel: '固定日程を追加する',
                onAction: () => showRecurrenceFormDialog(context, ref),
              ),
            );
          }

          return ListView.separated(
            itemCount: rules.length,
            separatorBuilder: (_, _) => const SizedBox(height: GuideSpacing.sm),
            itemBuilder: (context, index) {
              final rule = rules[index];
              final ruleExceptions = exceptions
                  .where((e) => e.recurrenceId == rule.id)
                  .toList(growable: false);
              return _RecurrenceCard(
                key: ValueKey(rule.id),
                rule: rule,
                exceptions: ruleExceptions,
              );
            },
          );
        },
      ),
    );
  }
}

class _RecurrenceCard extends ConsumerWidget {
  const _RecurrenceCard({
    super.key,
    required this.rule,
    required this.exceptions,
  });

  final RecurrenceRule rule;
  final List<RecurrenceExceptionItem> exceptions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;
    final brightness = Theme.of(context).brightness;
    final accent = rule.category.colorFor(brightness);
    final repo = ref.read(recurrenceRepositoryProvider);

    final periodLabel = rule.endDate == null
        ? '${JpFormat.shortDate(rule.startDate)}〜'
        : '${JpFormat.shortDate(rule.startDate)}〜${JpFormat.shortDate(rule.endDate!)}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: GuideRadius.smAll,
                  ),
                  child: Icon(rule.category.icon, size: 20, color: accent),
                ),
                const SizedBox(width: GuideSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              rule.title,
                              style: textTheme.titleMedium?.copyWith(
                                color: rule.enabled
                                    ? colors.foreground
                                    : colors.mutedForeground,
                              ),
                            ),
                          ),
                          if (!rule.enabled)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceVariant,
                                borderRadius: GuideRadius.fullAll,
                              ),
                              child: Text('一時停止中', style: textTheme.labelSmall),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: GuideSpacing.md,
                        runSpacing: 4,
                        children: [
                          Text(
                            rule.describeRule(),
                            style: textTheme.bodySmall?.copyWith(color: accent),
                          ),
                          Text(
                            rule.describeTime(),
                            style: GuideTheme.numericStyle(
                              context,
                              fontSize: 12,
                              color: colors.mutedForeground,
                            ),
                          ),
                          Text(
                            '期間：$periodLabel',
                            style: textTheme.bodySmall,
                          ),
                          if (rule.location.isNotEmpty)
                            Text(rule.location, style: textTheme.bodySmall),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: GuideSpacing.sm),
                Tooltip(
                  message: rule.enabled ? '一時停止する' : '再開する',
                  child: Switch(
                    value: rule.enabled,
                    onChanged: (v) => repo.setEnabled(rule, v),
                  ),
                ),
                IconButton(
                  tooltip: '編集する',
                  onPressed: () =>
                      showRecurrenceFormDialog(context, ref, existing: rule),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
              ],
            ),
            if (exceptions.isNotEmpty) ...[
              const SizedBox(height: GuideSpacing.sm),
              Divider(height: 1, color: colors.border),
              const SizedBox(height: GuideSpacing.xs),
              Wrap(
                spacing: GuideSpacing.xs,
                runSpacing: GuideSpacing.xs,
                children: [
                  for (final ex in exceptions)
                    InputChip(
                      label: Text(
                        '${ex.originalDateKey} ${ex.type.label}',
                        style: textTheme.labelSmall,
                      ),
                      deleteButtonTooltipMessage: '例外を取り消す',
                      onDeleted: () => repo.deleteException(ex.id),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
