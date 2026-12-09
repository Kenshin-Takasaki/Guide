import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme_mode.dart';
import '../../core/theme/guide_tokens.dart';
import '../../features/calendar/presentation/event_form_dialog.dart';
import '../../features/recurrences/presentation/recurrence_form_dialog.dart';
import '../../features/settings/presentation/backup_section.dart';
import '../../features/settings/presentation/settings_controller.dart';
import '../../features/shifts/presentation/shift_form_dialog.dart';
import '../../features/tasks/presentation/task_form_dialog.dart';
import '../router/guide_destinations.dart';

/// クイックコマンドパレット（Ctrl+K — ui-ux-design-workflow の cmdk 原則を Flutter で実現）。
///
/// 画面移動・新規作成・テーマ切替・バックアップをキーボードから瞬時に実行できる。
Future<void> showGuideCommandPalette(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _CommandPaletteDialog(parentContext: context),
  );
}

class _PaletteAction {
  const _PaletteAction({
    required this.label,
    required this.category,
    required this.keywords,
    required this.icon,
    required this.onRun,
  });

  final String label;
  final String category;
  final String keywords;
  final IconData icon;
  final VoidCallback onRun;
}

class _CommandPaletteDialog extends ConsumerStatefulWidget {
  const _CommandPaletteDialog({required this.parentContext});

  final BuildContext parentContext;

  @override
  ConsumerState<_CommandPaletteDialog> createState() =>
      _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends ConsumerState<_CommandPaletteDialog> {
  final _queryCtrl = TextEditingController();
  int _activeIndex = 0;

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  List<_PaletteAction> _buildActions() {
    final parent = widget.parentContext;
    return [
      // 新規作成
      _PaletteAction(
        label: '予定を追加する',
        category: '作成',
        keywords: 'event schedule calendar よてい ついか',
        icon: Icons.event_available_outlined,
        onRun: () => showEventFormDialog(parent, ref),
      ),
      _PaletteAction(
        label: 'タスクを追加する',
        category: '作成',
        keywords: 'task todo たすく ついか',
        icon: Icons.add_task,
        onRun: () => showTaskFormDialog(parent, ref),
      ),
      _PaletteAction(
        label: 'シフトを追加する',
        category: '作成',
        keywords: 'shift baito しふと ばいと',
        icon: Icons.work_outline,
        onRun: () => showShiftFormDialog(parent, ref),
      ),
      _PaletteAction(
        label: '固定日程を追加する',
        category: '作成',
        keywords: 'recurrence timetable こてい じかんわり',
        icon: Icons.repeat,
        onRun: () => showRecurrenceFormDialog(parent, ref),
      ),

      // 画面移動（全9画面）
      for (final dest in GuideDestination.values)
        _PaletteAction(
          label: '${dest.label} を開く',
          category: '移動',
          keywords: '${dest.name} ${dest.path} ${dest.label}',
          icon: dest.icon,
          onRun: () => parent.go(dest.path),
        ),

      // テーマ切り替え
      for (final mode in [
        GuideThemeMode.white,
        GuideThemeMode.dark,
        GuideThemeMode.blueBlack,
      ])
        _PaletteAction(
          label: 'テーマを ${mode.label} に切り替える',
          category: 'テーマ',
          keywords: 'theme ${mode.label} ${mode.storageKey} てーま',
          icon: Icons.palette_outlined,
          onRun: () => ref.read(settingsProvider.notifier).setThemeMode(mode),
        ),

      // バックアップ
      _PaletteAction(
        label: 'データのバックアップを作成する',
        category: 'データ',
        keywords: 'backup export json ばっくあっぷ',
        icon: Icons.save_alt,
        onRun: () async {
          final file = await ref.read(backupServiceProvider).saveBackupFile();
          if (parent.mounted) {
            ScaffoldMessenger.of(parent).showSnackBar(
              SnackBar(content: Text('バックアップを保存しました：${file.path}')),
            );
          }
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;
    final query = _queryCtrl.text.trim().toLowerCase();
    final all = _buildActions();
    final filtered = query.isEmpty
        ? all
        : all
            .where(
              (a) =>
                  a.label.toLowerCase().contains(query) ||
                  a.category.toLowerCase().contains(query) ||
                  a.keywords.toLowerCase().contains(query),
            )
            .toList(growable: false);

    if (_activeIndex >= filtered.length) {
      _activeIndex = filtered.isEmpty ? 0 : filtered.length - 1;
    }

    void execute(_PaletteAction action) {
      Navigator.of(context).pop();
      action.onRun();
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(GuideSpacing.sm),
              child: TextField(
                controller: _queryCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'コマンドや画面を検索（例：予定、タスク、Blue Black）',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (_) => setState(() => _activeIndex = 0),
                onSubmitted: (_) {
                  if (filtered.isNotEmpty) execute(filtered[_activeIndex]);
                },
              ),
            ),
            Divider(height: 1, color: colors.border),
            Flexible(
              child: filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(GuideSpacing.lg),
                      child: Text(
                        '一致するコマンドがありません。',
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.mutedForeground,
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(GuideSpacing.xs),
                      itemCount: filtered.length,
                      itemBuilder: (context, idx) {
                        final action = filtered[idx];
                        final selected = idx == _activeIndex;
                        return ListTile(
                          selected: selected,
                          selectedTileColor:
                              colors.primary.withValues(alpha: 0.12),
                          shape: RoundedRectangleBorder(
                            borderRadius: GuideRadius.smAll,
                          ),
                          leading: Icon(
                            action.icon,
                            size: 20,
                            color: selected
                                ? colors.primary
                                : colors.mutedForeground,
                          ),
                          title: Text(action.label),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceVariant,
                              borderRadius: GuideRadius.fullAll,
                            ),
                            child: Text(
                              action.category,
                              style: textTheme.labelSmall,
                            ),
                          ),
                          onTap: () => execute(action),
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
