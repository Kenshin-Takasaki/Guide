import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_theme.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../../../data/local/app_database.dart';
import '../../../sync/sync_api_client.dart';
import '../../../sync/sync_providers.dart';

/// 設定画面内の「クラウド同期（Supabase）」セクション（設計書 §7, §9）。
class CloudSyncSection extends ConsumerWidget {
  const CloudSyncSection({super.key});

  Future<void> _showSupabaseConfigDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final client = ref.read(supabaseSyncApiClientProvider);
    final current = await client.getConfig();
    if (!context.mounted) return;

    final urlCtrl = TextEditingController(text: current.url);
    final keyCtrl = TextEditingController(text: current.anonKey);
    final emailCtrl = TextEditingController(text: current.email);
    final passCtrl = TextEditingController();
    String? errText;
    String? infoText;
    var submitting = false;
    var isSignUp = false;
    var obscurePass = true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('クラウド同期設定（Supabase）'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('ログイン')),
                      ButtonSegment(value: true, label: Text('新規登録（初回）')),
                    ],
                    selected: {isSignUp},
                    onSelectionChanged: (s) => setLocal(() {
                      isSignUp = s.first;
                      errText = null;
                      infoText = null;
                    }),
                  ),
                  const SizedBox(height: GuideSpacing.sm),
                  Text(
                    isSignUp
                        ? 'Supabase プロジェクト内にアプリ用の初回ユーザーを作成します（Supabase 管理画面のアカウントとは別です）。'
                        : '登録済みのアプリ用アカウントでサインインします。初回は「新規登録（初回）」を選択してください。',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: GuideSpacing.md),
                  TextField(
                    controller: urlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Supabase URL（必須・HTTPS）',
                      hintText: 'https://xxxx.supabase.co',
                    ),
                  ),
                  const SizedBox(height: GuideSpacing.sm),
                  TextField(
                    controller: keyCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Anon Key / Publishable Key（必須）',
                    ),
                  ),
                  const SizedBox(height: GuideSpacing.sm),
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'メールアドレス',
                      hintText: '例：taro@example.com',
                    ),
                  ),
                  const SizedBox(height: GuideSpacing.sm),
                  TextField(
                    controller: passCtrl,
                    obscureText: obscurePass,
                    decoration: InputDecoration(
                      labelText: 'パスワード（6文字以上）',
                      suffixIcon: IconButton(
                        tooltip: obscurePass ? 'パスワードを表示' : 'パスワードを隠す',
                        onPressed: () =>
                            setLocal(() => obscurePass = !obscurePass),
                        icon: Icon(
                          obscurePass
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                  if (errText != null) ...[
                    const SizedBox(height: GuideSpacing.sm),
                    Text(
                      errText!,
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: ctx.guideColors.destructive,
                          ),
                    ),
                  ],
                  if (infoText != null) ...[
                    const SizedBox(height: GuideSpacing.sm),
                    Text(
                      infoText!,
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: ctx.guideColors.success,
                          ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      setLocal(() {
                        submitting = true;
                        errText = null;
                        infoText = null;
                      });
                      try {
                        await client.saveServerConfig(
                          url: urlCtrl.text,
                          anonKey: keyCtrl.text,
                        );
                        if (emailCtrl.text.trim().isNotEmpty &&
                            passCtrl.text.isNotEmpty) {
                          if (isSignUp) {
                            final res = await client.signUpWithPassword(
                              email: emailCtrl.text,
                              password: passCtrl.text,
                            );
                            if (res.needsEmailConfirmation) {
                              setLocal(() {
                                submitting = false;
                                infoText =
                                    '確認メールを送信しました。メール内のリンクを開いてから「ログイン」してください。';
                                isSignUp = false;
                              });
                              return;
                            }
                          } else {
                            await client.signInWithPassword(
                              email: emailCtrl.text,
                              password: passCtrl.text,
                            );
                          }
                        }
                        await ref
                            .read(syncControllerProvider.notifier)
                            .refreshConfigState();
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isSignUp
                                    ? 'アカウントを登録し、クラウド同期へ接続しました。'
                                    : 'クラウド同期へサインインしました。',
                              ),
                            ),
                          );
                        }
                      } on SyncApiException catch (e) {
                        setLocal(() {
                          submitting = false;
                          errText = e.message;
                        });
                      } catch (_) {
                        setLocal(() {
                          submitting = false;
                          errText = '設定の保存に失敗しました。入力内容をご確認ください。';
                        });
                      }
                    },
              child: Text(
                submitting
                    ? '接続中…'
                    : (isSignUp ? '新規登録して接続する' : 'ログインして接続する'),
              ),
            ),
          ],
        ),
      ),
    );

    urlCtrl.dispose();
    keyCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncUi = ref.watch(syncControllerProvider);
    final pending = ref.watch(pendingOutboxProvider).value ?? const [];
    final conflicts = ref.watch(unresolvedConflictsProvider).value ?? const [];
    final meta = ref.watch(syncMetadataProvider).value;
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    final lastSyncText = meta?.lastSyncAt != null
        ? '${JpFormat.fullDate(meta!.lastSyncAt!.toLocal())} ${JpFormat.time(meta.lastSyncAt!.toLocal())}'
        : '未同期';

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
                      Text(
                        syncUi.isConfigured
                            ? 'Supabase クラウド同期：接続済み'
                            : 'Supabase クラウド同期：未設定（ローカル保存モード）',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '最終同期：$lastSyncText ／ 未送信の変更：${pending.length}件${conflicts.isNotEmpty ? ' ／ 競合：${conflicts.length}件' : ''}',
                        style: GuideTheme.numericStyle(
                          context,
                          fontSize: 13,
                          color: colors.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: GuideSpacing.sm),
                if (syncUi.isConfigured) ...[
                  OutlinedButton(
                    onPressed: syncUi.isSyncing
                        ? null
                        : () async {
                            await ref
                                .read(supabaseSyncApiClientProvider)
                                .signOut();
                            await ref
                                .read(syncControllerProvider.notifier)
                                .refreshConfigState();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('サインアウトし、ローカル保存モードへ戻しました。'),
                                ),
                              );
                            }
                          },
                    child: const Text('サインアウト'),
                  ),
                  const SizedBox(width: GuideSpacing.xs),
                ],
                OutlinedButton(
                  onPressed: syncUi.isSyncing
                      ? null
                      : () => _showSupabaseConfigDialog(context, ref),
                  child: const Text('接続設定'),
                ),
                const SizedBox(width: GuideSpacing.xs),
                FilledButton.icon(
                  onPressed: (!syncUi.isConfigured || syncUi.isSyncing)
                      ? null
                      : () =>
                          ref.read(syncControllerProvider.notifier).syncNow(),
                  icon: syncUi.isSyncing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync, size: 18),
                  label: Text(syncUi.isSyncing ? '同期中…' : '今すぐ同期する'),
                ),
              ],
            ),

            if (syncUi.errorMessage != null) ...[
              const SizedBox(height: GuideSpacing.sm),
              GuideErrorView(
                message: syncUi.errorMessage!,
                onRetry: syncUi.isConfigured
                    ? () => ref.read(syncControllerProvider.notifier).syncNow()
                    : null,
              ),
            ] else if (syncUi.lastMessage != null) ...[
              const SizedBox(height: GuideSpacing.sm),
              Text(
                syncUi.lastMessage!,
                style: textTheme.bodySmall?.copyWith(color: colors.success),
              ),
            ],

            // 未解決の競合一覧（無条件上書きせずユーザーが選択）
            if (conflicts.isNotEmpty) ...[
              const SizedBox(height: GuideSpacing.md),
              Divider(height: 1, color: colors.border),
              const SizedBox(height: GuideSpacing.sm),
              Text(
                '確認が必要な同期競合（${conflicts.length}件）',
                style: textTheme.titleMedium?.copyWith(
                  color: colors.destructive,
                ),
              ),
              const SizedBox(height: GuideSpacing.xs),
              for (final conflict in conflicts)
                _ConflictCard(
                  key: ValueKey(conflict.id),
                  conflict: conflict,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConflictCard extends ConsumerWidget {
  const _ConflictCard({super.key, required this.conflict});

  final SyncConflict conflict;

  String _extractTitle(String jsonStr) {
    try {
      final map = jsonDecode(jsonStr) as Map;
      return (map['title'] ?? map['workplace'] ?? conflict.entityId).toString();
    } catch (_) {
      return conflict.entityId;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;
    final engine = ref.read(syncEngineProvider);

    return Container(
      margin: const EdgeInsets.only(top: GuideSpacing.xs),
      padding: const EdgeInsets.all(GuideSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        borderRadius: GuideRadius.smAll,
        border: Border.all(color: colors.destructive.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${conflict.entityType}：${_extractTitle(conflict.localPayloadJson)}',
                  style: textTheme.labelLarge,
                ),
                Text(
                  'この端末（v${conflict.localVersion}）とクラウド（v${conflict.remoteVersion}）で同時に変更されました。',
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: GuideSpacing.sm),
          OutlinedButton(
            onPressed: () => engine.resolveConflictKeepLocal(conflict),
            child: const Text('この端末を採用'),
          ),
          const SizedBox(width: GuideSpacing.xs),
          FilledButton(
            onPressed: () => engine.resolveConflictUseRemote(conflict),
            child: const Text('クラウドを採用'),
          ),
        ],
      ),
    );
  }
}
