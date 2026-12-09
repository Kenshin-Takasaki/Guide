import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../calendar/domain/calendar_event.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../domain/recurrence_rule.dart';

/// カレンダー上で固定日程のインスタンスを押したときの例外処理ダイアログ（設計書 §5.1）。
///
/// - この日だけ休みにする
/// - この日だけ変更する
/// - 今後（この日以降）をまとめて変更する
Future<void> showRecurrenceOccurrenceDialog(
  BuildContext context,
  WidgetRef ref, {
  required CalendarEntry entry,
  required RecurrenceRule rule,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _RecurrenceOccurrenceDialog(entry: entry, rule: rule),
  );
}

enum _EditScope { thisDayOnly, thisAndFuture }

class _RecurrenceOccurrenceDialog extends ConsumerStatefulWidget {
  const _RecurrenceOccurrenceDialog({
    required this.entry,
    required this.rule,
  });

  final CalendarEntry entry;
  final RecurrenceRule rule;

  @override
  ConsumerState<_RecurrenceOccurrenceDialog> createState() =>
      _RecurrenceOccurrenceDialogState();
}

class _RecurrenceOccurrenceDialogState
    extends ConsumerState<_RecurrenceOccurrenceDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _memoCtrl;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  _EditScope _scope = _EditScope.thisDayOnly;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.entry.title);
    _locationCtrl = TextEditingController(text: widget.entry.location);
    _memoCtrl = TextEditingController(text: widget.entry.memo);
    _startTime = TimeOfDay.fromDateTime(widget.entry.startAt);
    _endTime = TimeOfDay.fromDateTime(widget.entry.endAt);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  Future<void> _skipThisDay() async {
    final key = widget.entry.occurrenceDateKey;
    if (key == null) return;
    setState(() => _saving = true);
    await ref.read(recurrenceRepositoryProvider).skipOccurrence(
          recurrenceId: widget.rule.id,
          dateKey: key,
        );
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${JpFormat.shortDate(widget.entry.startAt)} の「${widget.entry.title}」を休みにしました。',
        ),
      ),
    );
  }

  Future<void> _applyChange() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;

    setState(() => _saving = true);
    final startMin = _startTime.hour * 60 + _startTime.minute;
    var endMin = _endTime.hour * 60 + _endTime.minute;
    if (endMin <= startMin) {
      endMin = (startMin + 60).clamp(0, 23 * 60 + 59);
    }

    final repo = ref.read(recurrenceRepositoryProvider);
    if (_scope == _EditScope.thisDayOnly) {
      final key = widget.entry.occurrenceDateKey;
      if (key != null) {
        await repo.overrideOccurrence(
          recurrenceId: widget.rule.id,
          dateKey: key,
          title: title,
          startTimeMinutes: startMin,
          endTimeMinutes: endMin,
          location: _locationCtrl.text,
          memo: _memoCtrl.text,
        );
      }
    } else {
      await repo.splitFromDate(
        original: widget.rule,
        fromDate: widget.entry.startAt,
        newTitle: title,
        newStartTimeMinutes: startMin,
        newEndTimeMinutes: endMin,
        newLocation: _locationCtrl.text,
        newMemo: _memoCtrl.text,
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _scope == _EditScope.thisDayOnly
              ? 'この日だけの予定を変更しました。'
              : 'この日以降の固定日程をまとめて変更しました。',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;

    return AlertDialog(
      title: Text('固定日程の調整（${JpFormat.shortDate(widget.entry.startAt)}）'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 適用範囲の選択
              SegmentedButton<_EditScope>(
                segments: const [
                  ButtonSegment(
                    value: _EditScope.thisDayOnly,
                    label: Text('この日だけ変更'),
                  ),
                  ButtonSegment(
                    value: _EditScope.thisAndFuture,
                    label: Text('今後まとめて変更'),
                  ),
                ],
                selected: {_scope},
                onSelectionChanged: (s) => setState(() => _scope = s.first),
              ),
              const SizedBox(height: GuideSpacing.md),

              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: '予定名'),
              ),
              const SizedBox(height: GuideSpacing.sm),

              if (!widget.rule.allDay) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime: _startTime,
                          );
                          if (t != null) setState(() => _startTime = t);
                        },
                        icon: const Icon(Icons.schedule, size: 18),
                        label: Text(
                          '開始 ${_startTime.hour.toString().padLeft(2, '0')}:${_startTime.minute.toString().padLeft(2, '0')}',
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text('〜'),
                    ),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime: _endTime,
                          );
                          if (t != null) setState(() => _endTime = t);
                        },
                        icon: const Icon(Icons.schedule, size: 18),
                        label: Text(
                          '終了 ${_endTime.hour.toString().padLeft(2, '0')}:${_endTime.minute.toString().padLeft(2, '0')}',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: GuideSpacing.sm),
              ],

              TextField(
                controller: _locationCtrl,
                decoration: const InputDecoration(labelText: '場所'),
              ),
              const SizedBox(height: GuideSpacing.sm),
              TextField(
                controller: _memoCtrl,
                decoration: const InputDecoration(labelText: 'メモ'),
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _saving ? null : _skipThisDay,
          style: TextButton.styleFrom(foregroundColor: colors.destructive),
          icon: const Icon(Icons.event_busy_outlined, size: 18),
          label: const Text('この日だけ休みにする'),
        ),
        OutlinedButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: _saving ? null : _applyChange,
          child: const Text('変更を保存する'),
        ),
      ],
    );
  }
}
