import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme_mode.dart';
import '../../../core/theme/guide_tokens.dart';
import '../../../core/widgets/guide_page_scaffold.dart';
import '../../../core/widgets/guide_state_views.dart';
import '../../tasks/presentation/task_providers.dart';
import 'backup_section.dart';
import 'cloud_sync_section.dart';
import 'settings_controller.dart';

/// 設定画面（設計書 §4.1, §8.1, §8.2）。
///
/// テーマ切り替え（White / Dark / Blue Black / OS連動）、
/// アニメーション軽減設定、通知設定を SQLite（Drift）へ保存し、
/// アプリ再起動後も維持する。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;
    final osDisableAnimations = MediaQuery.disableAnimationsOf(context);

    return GuidePageScaffold(
      title: '設定',
      subtitle: 'テーマや表示・動作をカスタマイズします。変更は自動で保存されます。',
      child: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => GuideErrorView(
          message: '設定を読み込めませんでした。アプリを再起動するか、もう一度お試しください。',
          onRetry: () => ref.invalidate(settingsProvider),
        ),
        data: (settings) {
          final notifier = ref.read(settingsProvider.notifier);

          return ListView(
            children: [
              // 1. テーマ設定
              _SectionTitle(title: '外観・テーマ', textTheme: textTheme),
              const SizedBox(height: GuideSpacing.sm),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(GuideSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'アプリ全体の配色を選択します。',
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.mutedForeground,
                        ),
                      ),
                      const SizedBox(height: GuideSpacing.md),
                      Wrap(
                        spacing: GuideSpacing.sm,
                        runSpacing: GuideSpacing.sm,
                        children: [
                          for (final mode in GuideThemeMode.values)
                            _ThemeOptionCard(
                              key: ValueKey('theme_${mode.storageKey}'),
                              mode: mode,
                              selected: settings.themeMode == mode,
                              onTap: () => notifier.setThemeMode(mode),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: GuideSpacing.lg),

              // 2. アニメーション設定
              _SectionTitle(title: 'アニメーション・動作', textTheme: textTheme),
              const SizedBox(height: GuideSpacing.sm),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      value: settings.animationEnabled,
                      onChanged: notifier.setAnimationEnabled,
                      title: const Text('アニメーションを有効にする'),
                      subtitle: Text(
                        osDisableAnimations
                            ? 'Windows の「アニメーション効果」がオフのため、現在は自動で軽減されています。'
                            : 'オフにすると画面遷移や演出を軽減します。',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: GuideSpacing.lg),

              // 3. 通知設定
              _SectionTitle(title: '通知', textTheme: textTheme),
              const SizedBox(height: GuideSpacing.sm),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      value: settings.notificationEnabled,
                      onChanged: notifier.setNotificationEnabled,
                      title: const Text('デスクトップ通知を受け取る'),
                      subtitle: const Text('予定やタスクの期限リマインダーを Windows 通知で表示します。'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      title: const Text('通知の動作テスト'),
                      subtitle: const Text('Windows のデスクトップ通知が正しく届くか確認します。'),
                      trailing: OutlinedButton(
                        onPressed: settings.notificationEnabled
                            ? () async {
                                final ok = await ref
                                    .read(notificationServiceProvider)
                                    .showTestNotification();
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? 'テスト通知を送信しました。'
                                          : '通知の送信に失敗しました。Windows の通知設定をご確認ください。',
                                    ),
                                  ),
                                );
                              }
                            : null,
                        child: const Text('テスト通知を送る'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: GuideSpacing.lg),

              // 4. データのバックアップと復元
              _SectionTitle(title: 'データのバックアップと復元', textTheme: textTheme),
              const SizedBox(height: GuideSpacing.sm),
              const BackupSection(),
              const SizedBox(height: GuideSpacing.lg),

              // 5. クラウド同期（任意）
              _SectionTitle(title: 'クラウド同期（任意）', textTheme: textTheme),
              const SizedBox(height: GuideSpacing.sm),
              const CloudSyncSection(),
              const SizedBox(height: GuideSpacing.lg),

              // 6. アプリ情報
              _SectionTitle(title: 'アプリ情報', textTheme: textTheme),
              const SizedBox(height: GuideSpacing.sm),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(GuideSpacing.md),
                  child: Column(
                    children: [
                      _InfoRow(label: 'アプリケーション名', value: 'Guide'),
                      const Divider(height: GuideSpacing.lg),
                      _InfoRow(label: 'バージョン', value: '1.0.0'),
                      const Divider(height: GuideSpacing.lg),
                      _InfoRow(
                        label: 'データ保存先',
                        value: 'ローカル SQLite（Drift）＋ JSON バックアップ対応',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.textTheme});

  final String title;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Text(title, style: textTheme.titleLarge);
  }
}

class _ThemeOptionCard extends StatelessWidget {
  const _ThemeOptionCard({
    super.key,
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final GuideThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    final (previewBg, previewPrimary, previewText) = switch (mode) {
      GuideThemeMode.white => (
        GuideColors.white.background,
        GuideColors.white.primary,
        GuideColors.white.foreground,
      ),
      GuideThemeMode.dark => (
        GuideColors.dark.background,
        GuideColors.dark.primary,
        GuideColors.dark.foreground,
      ),
      GuideThemeMode.blueBlack => (
        GuideColors.blueBlack.background,
        GuideColors.blueBlack.primary,
        GuideColors.blueBlack.foreground,
      ),
      GuideThemeMode.system => (
        colors.surfaceVariant,
        colors.primary,
        colors.foreground,
      ),
    };

    return Semantics(
      button: true,
      selected: selected,
      label: '${mode.label} テーマ',
      child: InkWell(
        onTap: onTap,
        borderRadius: GuideRadius.mdAll,
        child: Container(
          width: 220,
          padding: const EdgeInsets.all(GuideSpacing.sm),
          decoration: BoxDecoration(
            color: selected
                ? colors.primary.withValues(alpha: 0.08)
                : colors.surface,
            borderRadius: GuideRadius.mdAll,
            border: Border.all(
              color: selected ? colors.primary : colors.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // プレビューチップ
              Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: GuideSpacing.sm),
                decoration: BoxDecoration(
                  color: previewBg,
                  borderRadius: GuideRadius.smAll,
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: previewPrimary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: GuideSpacing.xs),
                    Text(
                      'Aa',
                      style: TextStyle(
                        color: previewText,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const Spacer(),
                    if (selected)
                      Icon(
                        Icons.check_circle,
                        size: 18,
                        color: previewPrimary,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: GuideSpacing.sm),
              Text(mode.label, style: textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                mode.description,
                style: textTheme.bodySmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: textTheme.bodyMedium?.copyWith(
              color: colors.mutedForeground,
            ),
          ),
        ),
        Text(value, style: textTheme.bodyMedium),
      ],
    );
  }
}
