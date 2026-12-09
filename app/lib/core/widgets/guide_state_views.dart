import 'package:material_ui/material_ui.dart';

import '../theme/guide_tokens.dart';

/// 空状態（MASTER.md §6, §10）：状況の説明と次の行動ボタンを提示する。
class GuideEmptyState extends StatelessWidget {
  const GuideEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? description;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(GuideSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.surfaceVariant,
                  borderRadius: GuideRadius.mdAll,
                ),
                child: Icon(icon, size: 28, color: colors.mutedForeground),
              ),
              const SizedBox(height: GuideSpacing.md),
              Text(
                title,
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (description != null) ...[
                const SizedBox(height: GuideSpacing.xs),
                Text(
                  description!,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.mutedForeground,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: GuideSpacing.lg),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// エラー状態（MASTER.md §10）：原因と対処法、再試行ボタンを表示する。
class GuideErrorView extends StatelessWidget {
  const GuideErrorView({
    super.key,
    required this.message,
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(GuideSpacing.md),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: GuideRadius.mdAll,
          border: Border.all(color: colors.destructive),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: colors.destructive),
            const SizedBox(width: GuideSpacing.sm),
            Expanded(
              child: Text(message, style: textTheme.bodyMedium),
            ),
            if (onRetry != null) ...[
              const SizedBox(width: GuideSpacing.sm),
              OutlinedButton(
                onPressed: onRetry,
                child: const Text('再試行する'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 破壊的操作などの確認ダイアログ（jp-ui-ux：操作＋対象＋取り消せるか）。
Future<bool> showGuideConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool isDestructive = false,
}) async {
  final colors = context.guideColors;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          style: isDestructive
              ? FilledButton.styleFrom(backgroundColor: colors.destructive)
              : null,
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}
