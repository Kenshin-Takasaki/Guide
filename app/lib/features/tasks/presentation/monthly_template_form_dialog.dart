import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../domain/task_item.dart';
import 'task_providers.dart';

/// 月間タスクテンプレートの追加・編集ダイアログ（設計書 §5.5）。
Future<void> showMonthlyTemplateFormDialog(
  BuildContext context,
  WidgetRef ref, {
  MonthlyTaskTemplate? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _MonthlyTemplateFormDialog(existing: existing),
  );
}

class _MonthlyTemplateFormDialog extends ConsumerStatefulWidget {
  const _MonthlyTemplateFormDialog({this.existing});

  final MonthlyTaskTemplate? existing;

  @override
  ConsumerState<_MonthlyTemplateFormDialog> createState() =>
      _MonthlyTemplateFormDialogState();
}

class _MonthlyTemplateFormDialogState
    extends ConsumerState<_MonthlyTemplateFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late int _dayOfMonth;
  late TaskPriority _priority;
  late GuideCategory _category;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final t = widget.existing;
    _titleCtrl = TextEditingController(text: t?.title ?? '');
    _descCtrl = TextEditingController(text: t?.description ?? '');
    _dayOfMonth = t?.dayOfMonth ?? 25;
    _priority = t?.priority ?? TaskPriority.medium;
    _category = t?.category ?? GuideCategory.task;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final repo = ref.read(taskRepositoryProvider);
    final isEdit = widget.existing != null;

    if (isEdit) {
      await repo.updateTemplate(
        widget.existing!.copyWith(
          title: _titleCtrl.text,
          description: _descCtrl.text,
          dayOfMonth: _dayOfMonth,
          priority: _priority,
          category: _category,
        ),
      );
    } else {
      await repo.createTemplate(
        title: _titleCtrl.text,
        description: _descCtrl.text,
        dayOfMonth: _dayOfMonth,
        priority: _priority,
        category: _category,
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isEdit
              ? 'テンプレートを更新しました。過去の生成済みタスクには影響しません。'
              : '月間テンプレートを登録しました。',
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final confirmed = await showGuideConfirmDialog(
      context,
      title: 'テンプレートの削除',
      message: '「${existing.title}」を削除します。過去に生成されたタスクは残ります。',
      confirmLabel: '削除する',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref.read(taskRepositoryProvider).deleteTemplate(existing.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('テンプレートを削除しました。')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final isEdit = widget.existing != null;

    return AlertDialog(
      title: Text(isEdit ? '月間テンプレートを編集' : '月間テンプレートを追加'),
      content: SizedBox(
        width: 460,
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
                    hintText: '例：クレジットカード明細の確認、家賃支払い',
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
                  decoration: const InputDecoration(labelText: '説明'),
                  maxLines: 2,
                ),
                const SizedBox(height: GuideSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _dayOfMonth,
                        decoration: const InputDecoration(labelText: '毎月の期限日'),
                        items: [
                          for (var d = 1; d <= 31; d++)
                            DropdownMenuItem(value: d, child: Text('毎月$d日')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _dayOfMonth = v);
                        },
                      ),
                    ),
                    const SizedBox(width: GuideSpacing.sm),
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
                  ],
                ),
                const SizedBox(height: GuideSpacing.sm),
                Text(
                  '※ 2月など日数が少ない月に31日を指定した場合は、自動でその月の末日が期限になります。',
                  style: Theme.of(context).textTheme.bodySmall,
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
