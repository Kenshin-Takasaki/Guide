import 'package:material_ui/material_ui.dart';

import '../theme/guide_tokens.dart';

/// 全画面共通のページレイアウト。
///
/// タイトル・サブタイトル・右上のアクションを統一し、
/// 広いウィンドウでも読みやすい最大幅（1120px）に収める。
class GuidePageScaffold extends StatelessWidget {
  const GuidePageScaffold({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.child,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colors = context.guideColors;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: GuideSpacing.lg,
            vertical: GuideSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: textTheme.headlineLarge),
                        if (subtitle != null) ...[
                          const SizedBox(height: GuideSpacing.xxs),
                          Text(
                            subtitle!,
                            style: textTheme.bodyMedium?.copyWith(
                              color: colors.mutedForeground,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(width: GuideSpacing.md),
                    Wrap(
                      spacing: GuideSpacing.xs,
                      runSpacing: GuideSpacing.xs,
                      children: actions,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: GuideSpacing.lg),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
