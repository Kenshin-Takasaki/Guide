import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_theme.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_page_scaffold.dart';
import '../../../core/widgets/guide_state_views.dart';
import 'muse_controller.dart';

/// Muse AI 連携管理画面（設計書 §5.7）。
///
/// - 読み取り／書き込み権限の管理（安全設計：デフォルトは読み取りのみ）
/// - 全12ツールの一覧とローカル動作確認テスト
/// - 書き込み操作時の確認ダイアログと操作履歴ログ
class MusePage extends ConsumerWidget {
  const MusePage({super.key});

  Future<void> _testCreateTask(BuildContext context, WidgetRef ref) async {
    final museState = ref.read(museControllerProvider);
    if (!museState.writeEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('書き込み権限をオンにしてから実行してください。')),
      );
      return;
    }

    final confirmed = await showGuideConfirmDialog(
      context,
      title: 'Muse 書き込み操作の確認',
      message: 'ツール「create_task」でテスト用タスクを1件作成します。実行してよろしいですか？',
      confirmLabel: '作成する',
    );
    if (!confirmed || !context.mounted) return;

    await ref
        .read(museControllerProvider.notifier)
        .runCreateTaskDemo('Muse テストタスク');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('タスクを作成し、操作履歴へ記録しました。')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muse = ref.watch(museControllerProvider);
    final notifier = ref.read(museControllerProvider.notifier);
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    final readTools =
        MuseToolSpec.all.where((t) => !t.isWrite).toList(growable: false);
    final writeTools =
        MuseToolSpec.all.where((t) => t.isWrite).toList(growable: false);

    return GuidePageScaffold(
      title: 'Muse',
      subtitle: 'Meta Muse（muse.ai）から Guide の予定やタスクを安全に参照・操作するための連携管理',
      child: ListView(
        children: [
          // 1. 連携アーキテクチャ＆権限設定
          Card(
            child: Padding(
              padding: const EdgeInsets.all(GuideSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('安全設計と権限管理', style: textTheme.titleLarge),
                  const SizedBox(height: GuideSpacing.xs),
                  Text(
                    'Muse AI → リモート MCP アダプター（mcp/server.ts）→ Guide Backend API（/functions/v1/muse-api）→ Supabase の構成で接続します。DB への直接アクセスは禁止し、書き込み操作には明示的な確認を必須にしています。',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: GuideSpacing.sm),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: muse.readEnabled,
                    onChanged: notifier.setReadEnabled,
                    title: const Text('読み取りツールを許可する（予定・タスク・空き時間の参照）'),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: muse.writeEnabled,
                    onChanged: notifier.setWriteEnabled,
                    title: const Text('書き込みツールを許可する（ユーザー確認後に実行）'),
                    subtitle: const Text('安全のため初期状態はオフです。'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: GuideSpacing.md),

          // 2. プレビュー出力結果
          if (muse.lastOutput != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(GuideSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('直近のツール実行結果', style: textTheme.titleMedium),
                    const SizedBox(height: GuideSpacing.xs),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(GuideSpacing.sm),
                      decoration: BoxDecoration(
                        color: colors.surfaceVariant,
                        borderRadius: GuideRadius.smAll,
                      ),
                      child: SelectableText(
                        muse.lastOutput!,
                        style: textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: GuideSpacing.md),
          ],

          // 3. 読み取り系ツール（7種）
          Text('読み取り系ツール（7種）', style: textTheme.titleLarge),
          const SizedBox(height: GuideSpacing.xs),
          Wrap(
            spacing: GuideSpacing.sm,
            runSpacing: GuideSpacing.sm,
            children: [
              for (final tool in readTools)
                SizedBox(
                  width: 340,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(GuideSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  tool.label,
                                  style: textTheme.titleMedium,
                                ),
                              ),
                              OutlinedButton(
                                onPressed: muse.readEnabled
                                    ? () => notifier.runReadTool(tool.name)
                                    : null,
                                child: const Text('試す'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tool.name,
                            style: GuideTheme.numericStyle(
                              context,
                              fontSize: 12,
                              color: colors.primary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(tool.description, style: textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: GuideSpacing.lg),

          // 4. 書き込み系ツール（5種）
          Row(
            children: [
              Expanded(
                child: Text('書き込み系ツール（5種・確認必須）', style: textTheme.titleLarge),
              ),
              OutlinedButton.icon(
                onPressed: muse.writeEnabled
                    ? () => _testCreateTask(context, ref)
                    : null,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: const Text('書き込み確認フローを試す'),
              ),
            ],
          ),
          const SizedBox(height: GuideSpacing.xs),
          Wrap(
            spacing: GuideSpacing.sm,
            runSpacing: GuideSpacing.sm,
            children: [
              for (final tool in writeTools)
                SizedBox(
                  width: 340,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(GuideSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tool.label, style: textTheme.titleMedium),
                          const SizedBox(height: 2),
                          Text(
                            tool.name,
                            style: GuideTheme.numericStyle(
                              context,
                              fontSize: 12,
                              color: colors.accent,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(tool.description, style: textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: GuideSpacing.lg),

          // 5. 操作履歴ログ
          Text('操作履歴', style: textTheme.titleLarge),
          const SizedBox(height: GuideSpacing.xs),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(GuideSpacing.md),
              child: muse.auditLog.isEmpty
                  ? Text(
                      'まだ実行履歴はありません。上の「試す」ボタンで各ツールの動作を確認できます。',
                      style: textTheme.bodySmall,
                    )
                  : Column(
                      children: [
                        for (final log in muse.auditLog)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              log.isWrite
                                  ? Icons.edit_note_outlined
                                  : Icons.visibility_outlined,
                              size: 18,
                              color:
                                  log.isWrite ? colors.accent : colors.primary,
                            ),
                            title: Text('${log.toolName}：${log.summary}'),
                            trailing: Text(
                              JpFormat.time(log.timestamp),
                              style: GuideTheme.numericStyle(
                                context,
                                fontSize: 12,
                                color: colors.mutedForeground,
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
