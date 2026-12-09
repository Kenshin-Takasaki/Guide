import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../../settings/presentation/settings_controller.dart';
import '../domain/task_item.dart';
import 'task_providers.dart';

/// タスクの追加・編集・詳細ダイアログ（設計書 §5.4）。
Future<void> showTaskFormDialog(
  BuildContext context,
  WidgetRef ref, {
  TaskItem? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _TaskFormDialog(existing: existing),
  );
}

class _TaskFormDialog extends ConsumerStatefulWidget {
  const _TaskFormDialog({this.existing});

  final TaskItem? existing;

  @override
  ConsumerState<_TaskFormDialog> createState() => _TaskFormDialogState();
}

class _TaskFormDialogState extends ConsumerState<_TaskFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _memoCtrl;

  DateTime? _dueDate;
  TimeOfDay _dueTime = const TimeOfDay(hour: 23, minute: 59);
  late TaskPriority _priority;
  late TaskStatus _status;
  late GuideCategory _category;
  int? _notifyMinutes;
  bool _saving = false;

  static const _categories = [
    GuideCategory.task,
    GuideCategory.school,
    GuideCategory.privateEvent,
    GuideCategory.shift,
  ];

  static const _notifyOptions = <(int?, String)>[
    (null, '通知なし'),
    (0, '期限時刻'),
    (30, '30分前'),
    (60, '1時間前'),
    (180, '3時間前'),
    (1440, '1日前'),
  ];

  @override
  void initState() {
    super.initState();
    final t = widget.existing;
    _titleCtrl = TextEditingController(text: t?.title ?? '');
    _descCtrl = TextEditingController(text: t?.description ?? '');
    _memoCtrl = TextEditingController(text: t?.memo ?? '');
    if (t?.dueDate != null) {
      final d = t!.dueDate!;
      _dueDate = DateTime(d.year, d.month, d.day);
      _dueTime = TimeOfDay(hour: d.hour, minute: d.minute);
    }
    _priority = t?.priority ?? TaskPriority.medium;
    _status = t?.status ?? TaskStatus.todo;
    _category = t?.category ?? GuideCategory.task;
    _notifyMinutes = t?.notificationMinutesBefore;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('ja', 'JP'),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _pickDueTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _dueTime,
    );
    if (picked != null) setState(() => _dueTime = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final dueDateTime = _dueDate == null
        ? null
        : DateTime(
            _dueDate!.year,
            _dueDate!.month,
            _dueDate!.day,
            _dueTime.hour,
            _dueTime.minute,
          );

    final repo = ref.read(taskRepositoryProvider);
    final notifications = ref.read(notificationServiceProvider);
    final notifEnabled =
        ref.read(settingsProvider).value?.notificationEnabled ?? true;

    final isEdit = widget.existing != null;
    late String savedId;

    if (isEdit) {
      savedId = widget.existing!.id;
      await repo.update(
        widget.existing!.copyWith(
          title: _titleCtrl.text,
          description: _descCtrl.text,
          dueDate: dueDateTime,
          clearDueDate: dueDateTime == null,
          priority: _priority,
          status: _status,
          category: _category,
          memo: _memoCtrl.text,
          notificationMinutesBefore: _notifyMinutes,
          clearNotification: _notifyMinutes == null,
        ),
      );
    } else {
      savedId = await repo.create(
        title: _titleCtrl.text,
        description: _descCtrl.text,
        dueDate: dueDateTime,
        priority: _priority,
        status: _status,
        category: _category,
        memo: _memoCtrl.text,
        notificationMinutesBefore: _notifyMinutes,
      );
    }

    // 通知の予約／キャンセル
    if (_status == TaskStatus.done ||
        dueDateTime == null ||
        _notifyMinutes == null) {
      await notifications.cancelReminder('task_$savedId');
    } else {
      final notifyAt = dueDateTime.subtract(Duration(minutes: _notifyMinutes!));
      await notifications.scheduleReminder(
        itemId: 'task_$savedId',
        title: 'タスク期限：${_titleCtrl.text.trim()}',
        body: '期限 ${JpFormat.shortDate(dueDateTime)} ${JpFormat.time(dueDateTime)}',
        notifyAt: notifyAt,
        enabled: notifEnabled,
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isEdit ? 'タスクを更新しました。' : 'タスクを追加しました。'),
      ),
    );
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final confirmed = await showGuideConfirmDialog(
      context,
      title: 'タスクの削除',
      message: '「${existing.title}」を削除します。この操作は取り消せません。',
      confirmLabel: '削除する',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref.read(taskRepositoryProvider).delete(existing.id);
    await ref
        .read(notificationServiceProvider)
        .cancelReminder('task_${existing.id}');
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('タスクを削除しました。')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final brightness = Theme.of(context).brightness;
    final isEdit = widget.existing != null;

    return AlertDialog(
      title: Text(isEdit ? 'タスクを編集' : 'タスクを追加'),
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
                    labelText: 'タスク名（必須）',
                    hintText: '例：レポート提出、家賃の振り込み',
                  ),
                  autofocus: !isEdit,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'タスク名が未入力です。入力してください。';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: GuideSpacing.md),

                TextFormField(
                  controller: _descCtrl,
                  decoration: const InputDecoration(
                    labelText: '説明',
                    hintText: 'タスクの詳しい内容',
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: GuideSpacing.md),

                // 優先度・状態
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<TaskPriority>(
                        initialValue: _priority,
                        decoration: const InputDecoration(labelText: '優先度'),
                        items: [
                          for (final p in TaskPriority.values)
                            DropdownMenuItem(value: p, child: Text(p.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _priority = v);
                        },
                      ),
                    ),
                    const SizedBox(width: GuideSpacing.sm),
                    Expanded(
                      child: DropdownButtonFormField<TaskStatus>(
                        initialValue: _status,
                        decoration: const InputDecoration(labelText: '状態'),
                        items: [
                          for (final s in TaskStatus.values)
                            DropdownMenuItem(value: s, child: Text(s.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _status = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: GuideSpacing.md),

                // カテゴリー
                Text('カテゴリー', style: Theme.of(context).textTheme.labelMedium),
                const SizedBox(height: GuideSpacing.xs),
                Wrap(
                  spacing: GuideSpacing.xs,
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

                // 期限設定
                Text('期限', style: Theme.of(context).textTheme.labelMedium),
                const SizedBox(height: GuideSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDueDate,
                        icon: const Icon(Icons.calendar_today, size: 18),
                        label: Text(
                          _dueDate == null
                              ? '期限を設定する'
                              : JpFormat.fullDate(_dueDate!),
                        ),
                      ),
                    ),
                    if (_dueDate != null) ...[
                      const SizedBox(width: GuideSpacing.xs),
                      OutlinedButton.icon(
                        onPressed: _pickDueTime,
                        icon: const Icon(Icons.schedule, size: 18),
                        label: Text(
                          '${_dueTime.hour.toString().padLeft(2, '0')}:${_dueTime.minute.toString().padLeft(2, '0')}',
                        ),
                      ),
                      IconButton(
                        tooltip: '期限をクリア',
                        onPressed: () => setState(() {
                          _dueDate = null;
                          _notifyMinutes = null;
                        }),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ],
                ),

                if (_dueDate != null) ...[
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
                ],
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
          child: Text(isEdit ? '更新する' : '追加する'),
        ),
      ],
    );
  }
}
