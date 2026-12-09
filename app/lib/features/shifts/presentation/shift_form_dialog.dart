import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_theme.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../domain/work_shift.dart';

/// アルバイトシフトの追加・編集ダイアログ（設計書 §5.2）。
Future<void> showShiftFormDialog(
  BuildContext context,
  WidgetRef ref, {
  DateTime? initialDate,
  WorkShift? existing,
  WorkShift? duplicateFrom,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _ShiftFormDialog(
      initialDate: initialDate ?? DateTime.now(),
      existing: existing,
      duplicateFrom: duplicateFrom,
    ),
  );
}

class _ShiftFormDialog extends ConsumerStatefulWidget {
  const _ShiftFormDialog({
    required this.initialDate,
    this.existing,
    this.duplicateFrom,
  });

  final DateTime initialDate;
  final WorkShift? existing;
  final WorkShift? duplicateFrom;

  @override
  ConsumerState<_ShiftFormDialog> createState() => _ShiftFormDialogState();
}

class _ShiftFormDialogState extends ConsumerState<_ShiftFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _workplaceCtrl;
  late final TextEditingController _breakCtrl;
  late final TextEditingController _wageCtrl;
  late final TextEditingController _memoCtrl;

  late DateTime _workDate;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final base = widget.existing ?? widget.duplicateFrom;
    _workplaceCtrl = TextEditingController(text: base?.workplace ?? '');
    _breakCtrl = TextEditingController(text: '${base?.breakMinutes ?? 0}');
    _wageCtrl = TextEditingController(text: '${base?.hourlyWage ?? 1100}');
    _memoCtrl = TextEditingController(text: base?.memo ?? '');

    if (widget.existing != null) {
      final e = widget.existing!;
      _workDate = DateTime(e.workDate.year, e.workDate.month, e.workDate.day);
      _startTime = TimeOfDay.fromDateTime(e.startAt);
      _endTime = TimeOfDay.fromDateTime(e.endAt);
    } else if (widget.duplicateFrom != null) {
      final d = widget.duplicateFrom!;
      _workDate = DateTime(
        widget.initialDate.year,
        widget.initialDate.month,
        widget.initialDate.day,
      );
      _startTime = TimeOfDay.fromDateTime(d.startAt);
      _endTime = TimeOfDay.fromDateTime(d.endAt);
    } else {
      _workDate = DateTime(
        widget.initialDate.year,
        widget.initialDate.month,
        widget.initialDate.day,
      );
      _startTime = const TimeOfDay(hour: 17, minute: 0);
      _endTime = const TimeOfDay(hour: 22, minute: 0);
    }
  }

  @override
  void dispose() {
    _workplaceCtrl.dispose();
    _breakCtrl.dispose();
    _wageCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  (DateTime, DateTime) _computeRange() {
    final startAt = DateTime(
      _workDate.year,
      _workDate.month,
      _workDate.day,
      _startTime.hour,
      _startTime.minute,
    );
    var endAt = DateTime(
      _workDate.year,
      _workDate.month,
      _workDate.day,
      _endTime.hour,
      _endTime.minute,
    );
    // 終了が開始以下なら日またぎ（翌日の終了時刻）として扱う
    if (!endAt.isAfter(startAt)) {
      endAt = endAt.add(const Duration(days: 1));
    }
    return (startAt, endAt);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final (startAt, endAt) = _computeRange();
    final breakMin = int.tryParse(_breakCtrl.text.trim()) ?? 0;
    final wage = int.tryParse(_wageCtrl.text.trim()) ?? 0;
    final repo = ref.read(shiftRepositoryProvider);
    final isEdit = widget.existing != null;

    if (isEdit) {
      await repo.update(
        widget.existing!.copyWith(
          workplace: _workplaceCtrl.text,
          workDate: _workDate,
          startAt: startAt,
          endAt: endAt,
          breakMinutes: breakMin,
          hourlyWage: wage,
          memo: _memoCtrl.text,
        ),
      );
    } else {
      await repo.create(
        workplace: _workplaceCtrl.text,
        workDate: _workDate,
        startAt: startAt,
        endAt: endAt,
        breakMinutes: breakMin,
        hourlyWage: wage,
        memo: _memoCtrl.text,
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isEdit ? 'シフトを更新しました。' : 'シフトを登録しました。カレンダーにも反映されます。',
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final confirmed = await showGuideConfirmDialog(
      context,
      title: 'シフトの削除',
      message:
          '${JpFormat.shortDate(existing.workDate)} の「${existing.workplace}」を削除します。この操作は取り消せません。',
      confirmLabel: '削除する',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref.read(shiftRepositoryProvider).delete(existing.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('シフトを削除しました。')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final isEdit = widget.existing != null;
    final (startAt, endAt) = _computeRange();
    final previewShift = WorkShift(
      id: 'preview',
      workplace: _workplaceCtrl.text,
      workDate: _workDate,
      startAt: startAt,
      endAt: endAt,
      breakMinutes: int.tryParse(_breakCtrl.text.trim()) ?? 0,
      hourlyWage: int.tryParse(_wageCtrl.text.trim()) ?? 0,
    );

    return AlertDialog(
      title: Text(
        isEdit
            ? 'シフトを編集'
            : (widget.duplicateFrom != null ? '前回シフトを複製して追加' : 'シフトを追加'),
      ),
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
                  controller: _workplaceCtrl,
                  decoration: const InputDecoration(
                    labelText: '勤務先（必須）',
                    hintText: '例：カフェ〇〇、塾講師',
                  ),
                  autofocus: !isEdit && widget.duplicateFrom == null,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return '勤務先が未入力です。入力してください。';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: GuideSpacing.md),

                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _workDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                      locale: const Locale('ja', 'JP'),
                    );
                    if (d != null) setState(() => _workDate = d);
                  },
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text('勤務日：${JpFormat.fullDate(_workDate)}'),
                ),
                const SizedBox(height: GuideSpacing.sm),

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
                const SizedBox(height: GuideSpacing.md),

                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _breakCtrl,
                        decoration: const InputDecoration(
                          labelText: '休憩時間（分）',
                          hintText: '例：45',
                        ),
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        validator: (v) {
                          final n = int.tryParse(v?.trim() ?? '');
                          if (n == null || n < 0) return '0以上の半角数字を入力してください。';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: GuideSpacing.sm),
                    Expanded(
                      child: TextFormField(
                        controller: _wageCtrl,
                        decoration: const InputDecoration(
                          labelText: '時給（円）',
                          hintText: '例：1200',
                        ),
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        validator: (v) {
                          final n = int.tryParse(v?.trim() ?? '');
                          if (n == null || n < 0) return '0以上の半角数字を入力してください。';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: GuideSpacing.md),

                // リアルタイム概算プレビュー
                Container(
                  padding: const EdgeInsets.all(GuideSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.surfaceVariant,
                    borderRadius: GuideRadius.smAll,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '実働 ${JpFormat.durationMinutes(previewShift.workingMinutes)}',
                        style: GuideTheme.numericStyle(context, fontSize: 14),
                      ),
                      Text(
                        '概算 ${JpFormat.yen(previewShift.estimatedPay)}',
                        style: GuideTheme.numericStyle(
                          context,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                        ),
                      ),
                    ],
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
