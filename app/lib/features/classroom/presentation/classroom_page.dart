import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/format/jp_format.dart';
import '../../../core/theme/guide_theme.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_page_scaffold.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../../tasks/domain/task_item.dart';
import '../../tasks/presentation/task_form_dialog.dart';
import '../../tasks/presentation/task_providers.dart';
import '../domain/classroom_assignment.dart';
import 'classroom_providers.dart';

enum _ClassroomFilter { unsubmitted, all, submitted, needsCheck }

/// Google Classroom 連携画面（設計書 §5.6）。
///
/// - Windows 向けループバック OAuth 2.0（読み取り専用最小権限）で接続
/// - 課題一覧の表示・授業別フィルタ・Classroom 提出状態と Guide 完了状態の分離管理
/// - 削除・非公開になった課題の「要確認」表示
class ClassroomPage extends ConsumerStatefulWidget {
  const ClassroomPage({super.key});

  @override
  ConsumerState<ClassroomPage> createState() => _ClassroomPageState();
}

class _ClassroomPageState extends ConsumerState<ClassroomPage> {
  _ClassroomFilter _filter = _ClassroomFilter.unsubmitted;
  String? _selectedCourse;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(classroomSyncControllerProvider.notifier).syncIfStale();
      }
    });
  }

  Future<void> _showClientConfigDialog() async {
    final oauth = ref.read(googleOAuthServiceProvider);
    final current = await oauth.getClientConfig();
    if (!mounted) return;

    final idCtrl = TextEditingController(text: current.clientId);
    final secretCtrl = TextEditingController(text: current.clientSecret);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Google OAuth 接続設定'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Google Cloud Console で作成した「デスクトップアプリ」用 OAuth クライアント情報を入力してください。入力値は Windows の安全な保護領域に保存されます。',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: GuideSpacing.md),
                TextField(
                  controller: idCtrl,
                  decoration: const InputDecoration(
                    labelText: 'クライアント ID（必須）',
                    hintText: 'xxxx.apps.googleusercontent.com',
                  ),
                ),
                const SizedBox(height: GuideSpacing.md),
                TextField(
                  controller: secretCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'クライアント シークレット（必要な場合）',
                  ),
                ),
                const SizedBox(height: GuideSpacing.sm),
                Text(
                  '※ 読み取り専用の最小権限（授業一覧・自分の課題のみ）で接続します。学校の管理者により外部アプリが制限されている場合は接続できません。',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('保存する'),
          ),
        ],
      ),
    );

    if (saved == true) {
      await oauth.saveClientConfig(
        clientId: idCtrl.text,
        clientSecret: secretCtrl.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('接続設定を保存しました。')),
        );
      }
    }
    idCtrl.dispose();
    secretCtrl.dispose();
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final syncState = ref.watch(classroomSyncControllerProvider);
    final itemsAsync = ref.watch(classroomItemsStreamProvider);
    final allTasks = ref.watch(tasksStreamProvider).value ?? const [];
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    // classroomItemId -> Guide Task のマップ
    final taskByClassroomId = <String, TaskItem>{};
    for (final t in allTasks) {
      if (t.classroomItemId != null) {
        taskByClassroomId[t.classroomItemId!] = t;
      }
    }

    final subtitle = syncState.lastSyncedAt != null
        ? '最終取得：${JpFormat.shortDate(syncState.lastSyncedAt!)} ${JpFormat.time(syncState.lastSyncedAt!)}'
        : (syncState.isConnected ? 'Google アカウント接続済み' : 'Google Classroom と未接続');

    return GuidePageScaffold(
      title: 'Classroom',
      subtitle: subtitle,
      actions: [
        OutlinedButton.icon(
          onPressed: syncState.isSyncing ? null : _showClientConfigDialog,
          icon: const Icon(Icons.tune, size: 18),
          label: const Text('接続設定'),
        ),
        if (!syncState.isConnected)
          FilledButton.icon(
            onPressed: syncState.isSyncing
                ? null
                : () => ref
                    .read(classroomSyncControllerProvider.notifier)
                    .connectAndSync(),
            icon: const Icon(Icons.login, size: 18),
            label: const Text('Google アカウントで接続する'),
          )
        else ...[
          FilledButton.icon(
            onPressed: syncState.isSyncing
                ? null
                : () => ref
                    .read(classroomSyncControllerProvider.notifier)
                    .syncNow(),
            icon: syncState.isSyncing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh, size: 18),
            label: Text(syncState.isSyncing ? '更新中…' : '今すぐ更新する'),
          ),
          OutlinedButton(
            onPressed: syncState.isSyncing
                ? null
                : () async {
                    final ok = await showGuideConfirmDialog(
                      context,
                      title: 'Classroom 連携の解除',
                      message:
                          'Google アカウントとの連携を解除します。すでに取得済みの課題データは残ります。',
                      confirmLabel: '解除する',
                    );
                    if (ok) {
                      await ref
                          .read(classroomSyncControllerProvider.notifier)
                          .disconnect();
                    }
                  },
            child: const Text('連携を解除する'),
          ),
        ],
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (syncState.errorMessage != null) ...[
            GuideErrorView(
              message: syncState.errorMessage!,
              onRetry: syncState.isConnected
                  ? () => ref
                      .read(classroomSyncControllerProvider.notifier)
                      .syncNow()
                  : null,
            ),
            const SizedBox(height: GuideSpacing.md),
          ] else if (syncState.lastSummaryMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(GuideSpacing.sm),
              decoration: BoxDecoration(
                color: colors.surfaceVariant,
                borderRadius: GuideRadius.smAll,
              ),
              child: Text(
                syncState.lastSummaryMessage!,
                style: textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: GuideSpacing.md),
          ],

          Expanded(
            child: itemsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => GuideErrorView(
                message: '課題データを読み込めませんでした。もう一度お試しください。',
                onRetry: () => ref.invalidate(classroomItemsStreamProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return Card(
                    child: GuideEmptyState(
                      icon: Icons.school_outlined,
                      title: syncState.isConnected
                          ? '取得済みの課題はまだありません'
                          : 'Google Classroom と接続して課題を取得します',
                      description: syncState.isConnected
                          ? '「今すぐ更新する」を押すと、参加中の授業から課題を取得します。'
                          : '「接続設定」で OAuth クライアント ID を登録し、「Google アカウントで接続する」から学校アカウントでの接続テストを行えます。',
                      actionLabel: syncState.isConnected
                          ? '今すぐ更新する'
                          : '接続設定を開く',
                      onAction: syncState.isConnected
                          ? () => ref
                              .read(classroomSyncControllerProvider.notifier)
                              .syncNow()
                          : _showClientConfigDialog,
                    ),
                  );
                }

                final courseNames = items.map((e) => e.courseName).toSet().toList()
                  ..sort();
                final filtered = items.where((item) {
                  if (_selectedCourse != null &&
                      item.courseName != _selectedCourse) {
                    return false;
                  }
                  return switch (_filter) {
                    _ClassroomFilter.all => true,
                    _ClassroomFilter.unsubmitted =>
                      !item.submissionStatus.isSubmitted && !item.needsCheck,
                    _ClassroomFilter.submitted =>
                      item.submissionStatus.isSubmitted,
                    _ClassroomFilter.needsCheck => item.needsCheck,
                  };
                }).toList(growable: false);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // フィルタバー
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(GuideSpacing.sm),
                        child: Wrap(
                          spacing: GuideSpacing.sm,
                          runSpacing: GuideSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final (f, label) in const [
                              (_ClassroomFilter.unsubmitted, '未提出'),
                              (_ClassroomFilter.all, 'すべて'),
                              (_ClassroomFilter.submitted, '提出済み'),
                              (_ClassroomFilter.needsCheck, '要確認'),
                            ])
                              ChoiceChip(
                                label: Text(label),
                                selected: _filter == f,
                                onSelected: (_) => setState(() => _filter = f),
                              ),
                            DropdownButton<String?>(
                              value: _selectedCourse,
                              underline: const SizedBox.shrink(),
                              items: [
                                const DropdownMenuItem(
                                  value: null,
                                  child: Text('授業：すべて'),
                                ),
                                for (final c in courseNames)
                                  DropdownMenuItem(value: c, child: Text(c)),
                              ],
                              onChanged: (v) =>
                                  setState(() => _selectedCourse = v),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: GuideSpacing.md),

                    Expanded(
                      child: filtered.isEmpty
                          ? const Card(
                              child: GuideEmptyState(
                                icon: Icons.school_outlined,
                                title: '条件に一致する課題はありません',
                                description: 'フィルタ条件を変更してお試しください。',
                              ),
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: GuideSpacing.xs),
                              itemBuilder: (context, index) {
                                final item = filtered[index];
                                final linkedTask = taskByClassroomId[item.id];
                                return _ClassroomCard(
                                  key: ValueKey(item.id),
                                  item: item,
                                  linkedTask: linkedTask,
                                  onOpenUrl: item.url.isNotEmpty
                                      ? () => _openUrl(item.url)
                                      : null,
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ClassroomCard extends ConsumerWidget {
  const _ClassroomCard({
    super.key,
    required this.item,
    required this.linkedTask,
    this.onOpenUrl,
  });

  final ClassroomAssignment item;
  final TaskItem? linkedTask;
  final VoidCallback? onOpenUrl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;
    final now = DateTime.now();
    final overdue = item.dueDate != null &&
        !item.submissionStatus.isSubmitted &&
        item.dueDate!.isBefore(now);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(GuideSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Guide 側の完了状態（Classroom 提出状態とは別管理）
            if (linkedTask != null)
              Tooltip(
                message: 'Guide 側の完了状態（Classroom の提出状態には影響しません）',
                child: Checkbox(
                  value: linkedTask!.isDone,
                  onChanged: (_) =>
                      ref.read(taskRepositoryProvider).toggleDone(linkedTask!),
                ),
              ),
            const SizedBox(width: GuideSpacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: GuideSpacing.xs,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _StatusChip(
                        label: item.courseName,
                        color: colors.primary,
                        bg: colors.primary.withValues(alpha: 0.12),
                      ),
                      _StatusChip(
                        label: 'Classroom：${item.submissionStatus.label}',
                        color: item.submissionStatus.isSubmitted
                            ? colors.success
                            : colors.accent,
                        bg: (item.submissionStatus.isSubmitted
                                ? colors.success
                                : colors.accent)
                            .withValues(alpha: 0.14),
                      ),
                      if (item.needsCheck)
                        _StatusChip(
                          label: '要確認（削除・非公開の可能性）',
                          color: colors.destructive,
                          bg: colors.destructive.withValues(alpha: 0.14),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.title,
                    style: textTheme.titleMedium?.copyWith(
                      decoration: (linkedTask?.isDone ?? false)
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (item.dueDate != null)
                    Text(
                      '${overdue ? '期限切れ：' : '提出期限：'}${JpFormat.fullDate(item.dueDate!)} ${JpFormat.time(item.dueDate!)}',
                      style: GuideTheme.numericStyle(
                        context,
                        fontSize: 12,
                        color: overdue
                            ? colors.destructive
                            : colors.mutedForeground,
                      ),
                    ),
                  if (item.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.description,
                      style: textTheme.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: GuideSpacing.xs),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (linkedTask != null)
                  IconButton(
                    tooltip: '優先度・メモを編集する',
                    onPressed: () => showTaskFormDialog(
                      context,
                      ref,
                      existing: linkedTask,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                if (onOpenUrl != null)
                  IconButton(
                    tooltip: 'Classroom で開く',
                    onPressed: onOpenUrl,
                    icon: const Icon(Icons.open_in_new, size: 18),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.color,
    required this.bg,
  });

  final String label;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: GuideRadius.fullAll,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}
