import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../data/backup_service.dart';
import 'settings_controller.dart';

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(appDatabaseProvider));
});

/// 設定画面内の「データのバックアップと復元」セクション（設計書 §9, §12, §13）。
class BackupSection extends ConsumerStatefulWidget {
  const BackupSection({super.key});

  @override
  ConsumerState<BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends ConsumerState<BackupSection> {
  bool _busy = false;
  String? _statusMessage;

  Future<void> _exportBackup() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final file = await ref.read(backupServiceProvider).saveBackupFile();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage = 'バックアップを保存しました：${file.path}';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('バックアップを作成しました（${p.basename(file.path)}）。'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage = 'バックアップの作成に失敗しました。保存先フォルダの権限をご確認ください。';
      });
    }
  }

  Future<void> _pickAndRestore() async {
    setState(() => _busy = true);
    try {
      final service = ref.read(backupServiceProvider);
      final files = await service.listBackupFiles();
      if (!mounted) return;
      setState(() => _busy = false);

      if (files.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('復元できるバックアップファイルが見つかりません。先にバックアップを作成してください。'),
          ),
        );
        return;
      }

      final selected = await showDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('復元するバックアップを選択'),
          content: SizedBox(
            width: 460,
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: files.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (ctx, idx) {
                final f = files[idx];
                return ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(p.basename(f.path)),
                  subtitle: Text(
                    f.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.of(ctx).pop(idx),
                );
              },
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('キャンセル'),
            ),
          ],
        ),
      );

      if (selected == null || !mounted) return;
      final file = files[selected];
      final confirmed = await showGuideConfirmDialog(
        context,
        title: 'バックアップからの復元',
        message:
            '「${p.basename(file.path)}」の内容をローカルデータベースへ復元します。同じIDのデータはバックアップの内容で上書きされます。よろしいですか？',
        confirmLabel: '復元する',
      );
      if (!confirmed || !mounted) return;

      setState(() => _busy = true);
      final raw = await file.readAsString();
      final summary = await service.restoreFromJson(raw);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage =
            '復元が完了しました（予定 ${summary.events}件 / 固定日程 ${summary.recurrences}件 / シフト ${summary.shifts}件 / タスク ${summary.tasks}件）。';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('バックアップから ${summary.total}件のデータを復元しました。')),
      );
    } on BackupException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage = '復元に失敗しました。ファイル形式をご確認ください。';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('JSON バックアップと復元', style: textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        '予定・固定日程・シフト・タスク・設定を Documents\\Guide_Backups フォルダに保存し、いつでも復元できます。',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: GuideSpacing.sm),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pickAndRestore,
                  icon: const Icon(Icons.restore, size: 18),
                  label: const Text('復元する'),
                ),
                const SizedBox(width: GuideSpacing.xs),
                FilledButton.icon(
                  onPressed: _busy ? null : _exportBackup,
                  icon: const Icon(Icons.save_alt, size: 18),
                  label: const Text('バックアップを作成する'),
                ),
              ],
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: GuideSpacing.sm),
              Text(
                _statusMessage!,
                style: textTheme.bodySmall?.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
