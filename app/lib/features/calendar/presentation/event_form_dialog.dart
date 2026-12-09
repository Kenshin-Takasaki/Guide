import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../domain/calendar_event.dart';
import 'calendar_providers.dart';

/// 予定の追加・編集ダイアログ（設計書 §5.3）。
///
/// jp-ui-ux 準拠：ラベル常時表示、必須表示、動詞ボタン、削除時の確認ダイアログ。
Future<void> showEventFormDialog(
  BuildContext context,
  WidgetRef ref, {
  DateTime? initialDate,
  CalendarEvent? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _EventFormDialog(
      initialDate: initialDate ?? DateTime.now(),
      existing: existing,
    ),
  );
}

class _EventFormDialog extends ConsumerStatefulWidget {
  const _EventFormDialog({
    required this.initialDate,
    this.existing,
  });

  final DateTime initialDate;
  final CalendarEvent? existing;

  @override
  ConsumerState<_EventFormDialog> createState() => _EventFormDialogState();
}

class _EventFormDialogState extends ConsumerState<_EventFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _memoCtrl;

  late DateTime _date;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  late bool _allDay;
  late GuideCategory _category;
  int? _notifyMinutes;
  bool _saving = false;

  static const _categories = [
    GuideCategory.privateEvent,
    GuideCategory.school,
    GuideCategory.recurring,
    GuideCategory.task,
  ];

  static const _notifyOptions = <(int?, String)>[
    (null, '通知なし'),
    (0, '開始時刻'),
    (10, '10分前'),
    (30, '30分前'),
    (60, '1時間前'),
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _locationCtrl = TextEditingController(text: e?.location ?? '');
    _memoCtrl = TextEditingController(text: e?.memo ?? '');
    _date = e != null
        ? DateTime(e.startAt.year, e.startAt.month, e.startAt.day)
        : DateTime(
            widget.initialDate.year,
            widget.initialDate.month,
            widget.initialDate.day,
          );
    _startTime = e != null
        ? TimeOfDay.fromDateTime(e.startAt)
        : const TimeOfDay(hour: 10, minute: 0);
    _endTime = e != null
        ? TimeOfDay.fromDateTime(e.endAt)
        : const TimeOfDay(hour: 11, minute: 0);
    _allDay = e?.allDay ?? false;
    _category = e?.category ?? GuideCategory.privateEvent;
    _notifyMinutes = e?.notificationMinutesBefore;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('ja', 'JP'),
    );
    if (picked != null) setState(() => _date = picked);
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
        final startMin = picked.hour * 60 + picked.minute;
        final endMin = _endTime.hour * 60 + _endTime.minute;
        if (endMin <= startMin) {
          final next = (startMin + 60).clamp(0, 23 * 60 + 59);
          _endTime = TimeOfDay(hour: next ~/ 60, minute: next % 60);
        }
      } else {
        _endTime = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final startAt = _allDay
        ? DateTime(_date.year, _date.month, _date.day)
        : DateTime(
            _date.year,
            _date.month,
            _date.day,
            _startTime.hour,
            _startTime.minute,
          );
    var endAt = _allDay
        ? DateTime(_date.year, _date.month, _date.day, 23, 59)
        : DateTime(
            _date.year,
            _date.month,
            _date.day,
            _endTime.hour,
            _endTime.minute,
          );
    if (!_allDay && !endAt.isAfter(startAt)) {
      endAt = startAt.add(const Duration(hours: 1));
    }

    final repo = ref.read(eventRepositoryProvider);
    final isEdit = widget.existing != null;
    if (isEdit) {
      await repo.update(
        widget.existing!.copyWith(
          title: _titleCtrl.text,
          startAt: startAt,
          endAt: endAt,
          allDay: _allDay,
          location: _locationCtrl.text,
          category: _category,
          memo: _memoCtrl.text,
          notificationMinutesBefore: _notifyMinutes,
          clearNotification: _notifyMinutes == null,
        ),
      );
    } else {
      await repo.create(
        title: _titleCtrl.text,
        startAt: startAt,
        endAt: endAt,
        allDay: _allDay,
        location: _locationCtrl.text,
        category: _category,
        memo: _memoCtrl.text,
        notificationMinutesBefore: _notifyMinutes,
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isEdit ? '予定を更新しました。' : '予定を追加しました。カレンダーで確認できます。',
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final confirmed = await showGuideConfirmDialog(
      context,
      title: '予定の削除',
      message: '「${existing.title}」を削除します。この操作は取り消せません。',
      confirmLabel: '削除する',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref.read(eventRepositoryProvider).delete(existing.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('予定を削除しました。')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final brightness = Theme.of(context).brightness;
    final isEdit = widget.existing != null;

    return AlertDialog(
      title: Text(isEdit ? '予定を編集' : '予定を追加'),
      content: SizedBox(
        width: 480,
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
                    hintText: '例：歯医者、友達と食事',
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

                // カテゴリー選択（アイコン＋ラベル併用）
                Text('カテゴリー', style: Theme.of(context).textTheme.labelMedium),
                const SizedBox(height: GuideSpacing.xs),
                Wrap(
                  spacing: GuideSpacing.xs,
                  runSpacing: GuideSpacing.xs,
                  children: [
                    for (final cat in _categories)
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

                // 日付と終日トグル
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.calendar_today, size: 18),
                        label: Text(JpFormat.fullDate(_date)),
                      ),
                    ),
                    const SizedBox(width: GuideSpacing.sm),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: _allDay,
                          onChanged: (v) =>
                              setState(() => _allDay = v ?? false),
                        ),
                        const Text('終日'),
                      ],
                    ),
                  ],
                ),

                if (!_allDay) ...[
                  const SizedBox(height: GuideSpacing.sm),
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

                TextFormField(
                  controller: _locationCtrl,
                  decoration: const InputDecoration(
                    labelText: '場所',
                    hintText: '例：渋谷駅、3号館201教室',
                  ),
                ),
                const SizedBox(height: GuideSpacing.md),

                DropdownButtonFormField<int?>(
                  initialValue: _notifyMinutes,
                  decoration: const InputDecoration(labelText: '通知設定'),
                  items: [
                    for (final (val, label) in _notifyOptions)
                      DropdownMenuItem(value: val, child: Text(label)),
                  ],
                  onChanged: (v) => setState(() => _notifyMinutes = v),
                ),
                const SizedBox(height: GuideSpacing.md),

                TextFormField(
                  controller: _memoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'メモ',
                    hintText: '持ち物や補足事項など',
                  ),
                  maxLines: 3,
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
          child: Text(isEdit ? '更新する' : '追加する'),
        ),
      ],
    );
  }
}
