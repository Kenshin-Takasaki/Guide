import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../domain/recurrence_rule.dart';

/// 固定日程（繰り返し予定）の追加・編集ダイアログ（設計書 §5.1）。
Future<void> showRecurrenceFormDialog(
  BuildContext context,
  WidgetRef ref, {
  RecurrenceRule? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _RecurrenceFormDialog(existing: existing),
  );
}

class _RecurrenceFormDialog extends ConsumerStatefulWidget {
  const _RecurrenceFormDialog({this.existing});

  final RecurrenceRule? existing;

  @override
  ConsumerState<_RecurrenceFormDialog> createState() =>
      _RecurrenceFormDialogState();
}

class _RecurrenceFormDialogState extends ConsumerState<_RecurrenceFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _memoCtrl;

  late GuideCategory _category;
  late RecurrenceType _type;
  late Set<int> _weekdays;
  late int _dayOfMonth;
  late int _nthWeek;
  late int _nthWeekday;
  late int _monthOfYear;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  late bool _allDay;
  late DateTime _startDate;
  DateTime? _endDate;
  bool _saving = false;

  static const _weekdayLabels = ['月', '火', '水', '木', '金', '土', '日'];

  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    final today = DateTime.now();
    _titleCtrl = TextEditingController(text: r?.title ?? '');
    _locationCtrl = TextEditingController(text: r?.location ?? '');
    _memoCtrl = TextEditingController(text: r?.memo ?? '');
    _category = r?.category ?? GuideCategory.recurring;
    _type = r?.type ?? RecurrenceType.weekly;
    _weekdays = r != null && r.weekdays.isNotEmpty
        ? r.weekdays.toSet()
        : {today.weekday};
    _dayOfMonth = r?.dayOfMonth ?? today.day;
    _nthWeek = r?.nthWeek ?? 1;
    _nthWeekday = r?.nthWeekday ?? today.weekday;
    _monthOfYear = r?.monthOfYear ?? today.month;
    _startTime = r != null
        ? TimeOfDay(
            hour: r.startTimeMinutes ~/ 60,
            minute: r.startTimeMinutes % 60,
          )
        : const TimeOfDay(hour: 9, minute: 0);
    _endTime = r != null
        ? TimeOfDay(
            hour: r.endTimeMinutes ~/ 60,
            minute: r.endTimeMinutes % 60,
          )
        : const TimeOfDay(hour: 10, minute: 30);
    _allDay = r?.allDay ?? false;
    _startDate = r?.startDate ?? DateTime(today.year, today.month, today.day);
    _endDate = r?.endDate;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : (_endDate ?? _startDate),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('ja', 'JP'),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate != null && _endDate!.isBefore(_startDate)) {
          _endDate = _startDate;
        }
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if ((_type == RecurrenceType.weekly || _type == RecurrenceType.weekdays) &&
        _weekdays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('曜日を1つ以上選択してください。')),
      );
      return;
    }

    setState(() => _saving = true);
    final startMin = _startTime.hour * 60 + _startTime.minute;
    var endMin = _endTime.hour * 60 + _endTime.minute;
    if (!_allDay && endMin <= startMin) {
      endMin = (startMin + 60).clamp(0, 23 * 60 + 59);
    }

    final repo = ref.read(recurrenceRepositoryProvider);
    final sortedDays = _weekdays.toList()..sort();
    final isEdit = widget.existing != null;

    if (isEdit) {
      final ex = widget.existing!;
      await repo.update(
        RecurrenceRule(
          id: ex.id,
          title: _titleCtrl.text,
          category: _category,
          type: _type,
          weekdays: sortedDays,
          dayOfMonth: _dayOfMonth,
          nthWeek: _nthWeek,
          nthWeekday: _nthWeekday,
          monthOfYear: _monthOfYear,
          startTimeMinutes: startMin,
          endTimeMinutes: endMin,
          allDay: _allDay,
          location: _locationCtrl.text,
          memo: _memoCtrl.text,
          startDate: _startDate,
          endDate: _endDate,
          enabled: ex.enabled,
          version: ex.version,
        ),
      );
    } else {
      await repo.create(
        title: _titleCtrl.text,
        category: _category,
        type: _type,
        weekdays: sortedDays,
        dayOfMonth: _dayOfMonth,
        nthWeek: _nthWeek,
        nthWeekday: _nthWeekday,
        monthOfYear: _monthOfYear,
        startTimeMinutes: startMin,
        endTimeMinutes: endMin,
        allDay: _allDay,
        location: _locationCtrl.text,
        memo: _memoCtrl.text,
        startDate: _startDate,
        endDate: _endDate,
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isEdit ? '固定日程を更新しました。' : '固定日程を登録しました。カレンダーに自動で反映されます。',
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final confirmed = await showGuideConfirmDialog(
      context,
      title: '固定日程の削除',
      message: '「${existing.title}」を削除します。この操作は取り消せません。',
      confirmLabel: '削除する',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref.read(recurrenceRepositoryProvider).delete(existing.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('固定日程を削除しました。')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final brightness = Theme.of(context).brightness;
    final isEdit = widget.existing != null;

    return AlertDialog(
      title: Text(isEdit ? '固定日程を編集' : '固定日程を追加'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: '予定名（必須）',
                    hintText: '例：1限 線形代数、燃えるゴミ、給料日',
                  ),
                  autofocus: !isEdit,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return '予定名が未入力です。入力してください。';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: GuideSpacing.md),

                // カテゴリー
                Wrap(
                  spacing: GuideSpacing.xs,
                  children: [
                    for (final cat in [
                      GuideCategory.recurring,
                      GuideCategory.school,
                      GuideCategory.privateEvent,
                    ])
                      ChoiceChip(
                        avatar: Icon(
                          cat.icon,
                          size: 16,
                          color: cat.colorFor(brightness),
                        ),
                        label: Text(cat.label),
                        selected: _category == cat,
                        onSelected: (_) => setState(() => _category = cat),
                      ),
                  ],
                ),
                const SizedBox(height: GuideSpacing.md),

                // 繰り返し種別
                DropdownButtonFormField<RecurrenceType>(
                  initialValue: _type,
                  decoration: const InputDecoration(labelText: '繰り返しパターン'),
                  items: [
                    for (final t in RecurrenceType.values)
                      DropdownMenuItem(value: t, child: Text(t.label)),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      _type = v;
                      if (v == RecurrenceType.weekly && _weekdays.length > 1) {
                        _weekdays = {_weekdays.first};
                      }
                    });
                  },
                ),
                const SizedBox(height: GuideSpacing.sm),

                // パターンごとの詳細入力
                if (_type == RecurrenceType.weekly ||
                    _type == RecurrenceType.weekdays) ...[
                  Wrap(
                    spacing: 6,
                    children: [
                      for (var i = 1; i <= 7; i++)
                        FilterChip(
                          label: Text(_weekdayLabels[i - 1]),
                          selected: _weekdays.contains(i),
                          onSelected: (sel) {
                            setState(() {
                              if (_type == RecurrenceType.weekly) {
                                _weekdays = {i};
                              } else {
                                if (sel) {
                                  _weekdays.add(i);
                                } else {
                                  _weekdays.remove(i);
                                }
                              }
                            });
                          },
                        ),
                    ],
                  ),
                ],

                if (_type == RecurrenceType.monthlyDay) ...[
                  DropdownButtonFormField<int>(
                    initialValue: _dayOfMonth,
                    decoration: const InputDecoration(labelText: '毎月の日付'),
                    items: [
                      for (var d = 1; d <= 31; d++)
                        DropdownMenuItem(value: d, child: Text('$d日')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _dayOfMonth = v);
                    },
                  ),
                ],

                if (_type == RecurrenceType.monthlyNthWeekday) ...[
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _nthWeek,
                          decoration: const InputDecoration(labelText: '第何週'),
                          items: const [
                            DropdownMenuItem(value: 1, child: Text('第1')),
                            DropdownMenuItem(value: 2, child: Text('第2')),
                            DropdownMenuItem(value: 3, child: Text('第3')),
                            DropdownMenuItem(value: 4, child: Text('第4')),
                            DropdownMenuItem(value: -1, child: Text('最終')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _nthWeek = v);
                          },
                        ),
                      ),
                      const SizedBox(width: GuideSpacing.sm),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _nthWeekday,
                          decoration: const InputDecoration(labelText: '曜日'),
                          items: [
                            for (var i = 1; i <= 7; i++)
                              DropdownMenuItem(
                                value: i,
                                child: Text('${_weekdayLabels[i - 1]}曜日'),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _nthWeekday = v);
                          },
                        ),
                      ),
                    ],
                  ),
                ],

                if (_type == RecurrenceType.yearly) ...[
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _monthOfYear,
                          decoration: const InputDecoration(labelText: '月'),
                          items: [
                            for (var m = 1; m <= 12; m++)
                              DropdownMenuItem(value: m, child: Text('$m月')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _monthOfYear = v);
                          },
                        ),
                      ),
                      const SizedBox(width: GuideSpacing.sm),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _dayOfMonth,
                          decoration: const InputDecoration(labelText: '日'),
                          items: [
                            for (var d = 1; d <= 31; d++)
                              DropdownMenuItem(value: d, child: Text('$d日')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _dayOfMonth = v);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: GuideSpacing.md),

                // 時刻・終日
                Row(
                  children: [
                    Checkbox(
                      value: _allDay,
                      onChanged: (v) => setState(() => _allDay = v ?? false),
                    ),
                    const Text('終日'),
                  ],
                ),
                if (!_allDay) ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickTime(isStart: true),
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
                          onPressed: () => _pickTime(isStart: false),
                          icon: const Icon(Icons.schedule, size: 18),
                          label: Text(
                            '終了 ${_endTime.hour.toString().padLeft(2, '0')}:${_endTime.minute.toString().padLeft(2, '0')}',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: GuideSpacing.md),

                // 期間指定
                Text('適用期間', style: Theme.of(context).textTheme.labelMedium),
                const SizedBox(height: GuideSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickDate(isStart: true),
                        child: Text('開始：${JpFormat.shortDate(_startDate)}'),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text('〜'),
                    ),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickDate(isStart: false),
                        child: Text(
                          _endDate == null
                              ? '終了：指定なし'
                              : '終了：${JpFormat.shortDate(_endDate!)}',
                        ),
                      ),
                    ),
                    if (_endDate != null)
                      IconButton(
                        tooltip: '終了日をクリア',
                        onPressed: () => setState(() => _endDate = null),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                  ],
                ),
                const SizedBox(height: GuideSpacing.md),

                TextFormField(
                  controller: _locationCtrl,
                  decoration: const InputDecoration(
                    labelText: '場所',
                    hintText: '例：2号館302教室',
                  ),
                ),
                const SizedBox(height: GuideSpacing.md),
                TextFormField(
                  controller: _memoCtrl,
                  decoration: const InputDecoration(labelText: 'メモ'),
                  maxLines: 2,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (isEdit)
          TextButton.icon(
            onPressed: _saving ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: colors.destructive),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('削除する'),
          ),
        OutlinedButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(isEdit ? '更新する' : '登録する'),
        ),
      ],
    );
  }
}
