import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/guide_theme.dart';
import '../../core/theme/guide_tokens.dart';
import '../../features/settings/presentation/settings_controller.dart';
import '../router/guide_destinations.dart';
import 'command_palette_dialog.dart';

/// Windows デスクトップ向けレスポンシブシェル（MASTER.md §8 + ui-ux-design-workflow）。
///
/// - 1200px以上：幅 240 のサイドバー
/// - 840〜1199px：幅 200 のサイドバー
/// - 600〜839px：アイコンのみの細いレール（ツールチップ付き）
/// - 600px未満：上部バー ＋ Drawer
/// - キーボードショートカット：Ctrl+K（コマンドパレット）、Ctrl+1〜9（9画面切替）
class GuideShell extends ConsumerWidget {
  const GuideShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  void _onSelect(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final colors = context.guideColors;
    final settings = ref.watch(settingsProvider).value;
    final reduceMotion = settings?.reduceMotion ?? false;
    final currentDest = GuideDestination.values[navigationShell.currentIndex];

    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
          showGuideCommandPalette(context, ref),
      const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
          _onSelect(0),
      const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
          _onSelect(1),
      const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
          _onSelect(2),
      const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
          _onSelect(3),
      const SingleActivator(LogicalKeyboardKey.digit5, control: true): () =>
          _onSelect(4),
      const SingleActivator(LogicalKeyboardKey.digit6, control: true): () =>
          _onSelect(5),
      const SingleActivator(LogicalKeyboardKey.digit7, control: true): () =>
          _onSelect(6),
      const SingleActivator(LogicalKeyboardKey.digit8, control: true): () =>
          _onSelect(7),
      const SingleActivator(LogicalKeyboardKey.digit9, control: true): () =>
          _onSelect(8),
    };

    // ページ切り替えの穏やかなフェード演出（単一ツリーで GlobalKey 重複を回避・軽減設定対応）
    final pageBody = TweenAnimationBuilder<double>(
      key: ValueKey(navigationShell.currentIndex),
      tween: Tween(begin: reduceMotion ? 1.0 : 0.85, end: 1.0),
      duration: GuideMotion.resolve(
        context,
        GuideMotion.fast,
        reduceMotion: reduceMotion,
      ),
      curve: GuideMotion.enterCurve,
      builder: (context, opacity, child) => Opacity(
        opacity: opacity,
        child: child,
      ),
      child: navigationShell,
    );

    Widget content;
    if (width < 600) {
      content = Scaffold(
        appBar: AppBar(
          title: Text(currentDest.label),
          actions: [
            IconButton(
              tooltip: 'クイック検索（Ctrl+K）',
              onPressed: () => showGuideCommandPalette(context, ref),
              icon: const Icon(Icons.search),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, color: colors.border),
          ),
        ),
        drawer: Drawer(
          backgroundColor: colors.surface,
          child: SafeArea(
            child: _SidebarContent(
              selectedIndex: navigationShell.currentIndex,
              compact: false,
              reduceMotion: reduceMotion,
              onOpenPalette: () {
                Navigator.of(context).pop();
                showGuideCommandPalette(context, ref);
              },
              onSelect: (index) {
                Navigator.of(context).pop();
                _onSelect(index);
              },
            ),
          ),
        ),
        body: pageBody,
      );
    } else {
      final isRail = width < 840;
      final sidebarWidth = isRail ? 72.0 : (width >= 1200 ? 240.0 : 200.0);

      content = Scaffold(
        body: Row(
          children: [
            AnimatedContainer(
              duration: GuideMotion.resolve(
                context,
                GuideMotion.normal,
                reduceMotion: reduceMotion,
              ),
              curve: GuideMotion.enterCurve,
              width: sidebarWidth,
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(right: BorderSide(color: colors.border)),
              ),
              child: _SidebarContent(
                selectedIndex: navigationShell.currentIndex,
                compact: isRail,
                reduceMotion: reduceMotion,
                onOpenPalette: () => showGuideCommandPalette(context, ref),
                onSelect: _onSelect,
              ),
            ),
            Expanded(child: pageBody),
          ],
        ),
      );
    }

    return CallbackShortcuts(
      bindings: shortcuts,
      child: Focus(autofocus: true, child: content),
    );
  }
}

class _SidebarContent extends StatelessWidget {
  const _SidebarContent({
    required this.selectedIndex,
    required this.compact,
    required this.reduceMotion,
    required this.onOpenPalette,
    required this.onSelect,
  });

  final int selectedIndex;
  final bool compact;
  final bool reduceMotion;
  final VoidCallback onOpenPalette;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ブランドヘッダー
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? GuideSpacing.sm : GuideSpacing.md,
            vertical: GuideSpacing.md,
          ),
          child: Row(
            mainAxisAlignment:
                compact ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: GuideRadius.smAll,
                ),
                child: Icon(
                  Icons.explore,
                  size: 18,
                  color: colors.onPrimary,
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: GuideSpacing.sm),
                Text(
                  'Guide',
                  style: textTheme.titleLarge?.copyWith(letterSpacing: 0.6),
                ),
              ],
            ],
          ),
        ),

        // クイック検索ボタン（Ctrl+K）
        Padding(
          padding: const EdgeInsets.fromLTRB(
            GuideSpacing.xs,
            0,
            GuideSpacing.xs,
            GuideSpacing.xs,
          ),
          child: Tooltip(
            message: 'コマンドパレットを開く（Ctrl+K）',
            child: InkWell(
              onTap: onOpenPalette,
              borderRadius: GuideRadius.smAll,
              child: Container(
                height: 38,
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 0 : GuideSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceVariant.withValues(alpha: 0.7),
                  borderRadius: GuideRadius.smAll,
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  mainAxisAlignment: compact
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.search,
                      size: 16,
                      color: colors.mutedForeground,
                    ),
                    if (!compact) ...[
                      const SizedBox(width: GuideSpacing.xs),
                      Expanded(
                        child: Text(
                          'クイック検索',
                          style: textTheme.bodySmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        'Ctrl+K',
                        style: GuideTheme.numericStyle(
                          context,
                          fontSize: 11,
                          color: colors.mutedForeground,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),

        Divider(height: 1, color: colors.border),
        const SizedBox(height: GuideSpacing.xs),

        // メイン8項目
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: GuideSpacing.xs),
            children: [
              for (final dest in GuideDestination.primaryItems)
                _NavTile(
                  key: ValueKey(dest.path),
                  destination: dest,
                  selected: dest.index == selectedIndex,
                  compact: compact,
                  reduceMotion: reduceMotion,
                  onTap: () => onSelect(dest.index),
                ),
            ],
          ),
        ),

        // 下部に「設定」を分離して配置（MASTER.md §8）
        Divider(height: 1, color: colors.border),
        Padding(
          padding: const EdgeInsets.all(GuideSpacing.xs),
          child: _NavTile(
            key: ValueKey(GuideDestination.settings.path),
            destination: GuideDestination.settings,
            selected: GuideDestination.settings.index == selectedIndex,
            compact: compact,
            reduceMotion: reduceMotion,
            onTap: () => onSelect(GuideDestination.settings.index),
          ),
        ),
      ],
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    super.key,
    required this.destination,
    required this.selected,
    required this.compact,
    required this.reduceMotion,
    required this.onTap,
  });

  final GuideDestination destination;
  final bool selected;
  final bool compact;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.guideColors;
    final textTheme = Theme.of(context).textTheme;

    final fg = selected ? colors.primary : colors.mutedForeground;
    final bg = selected
        ? colors.primary.withValues(alpha: 0.12)
        : Colors.transparent;

    final tile = Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Material(
          color: Colors.transparent,
          borderRadius: GuideRadius.smAll,
          child: InkWell(
            onTap: onTap,
            borderRadius: GuideRadius.smAll,
            hoverColor: colors.surfaceVariant,
            focusColor: colors.surfaceVariant,
            child: AnimatedContainer(
              duration: GuideMotion.resolve(
                context,
                GuideMotion.fast,
                reduceMotion: reduceMotion,
              ),
              height: 44,
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 0 : GuideSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: GuideRadius.smAll,
              ),
              child: Row(
                mainAxisAlignment: compact
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  // 選択中インジケーターバー（アニメーション付き）
                  if (!compact)
                    AnimatedContainer(
                      duration: GuideMotion.resolve(
                        context,
                        GuideMotion.fast,
                        reduceMotion: reduceMotion,
                      ),
                      width: 3,
                      height: selected ? 20 : 0,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: GuideRadius.fullAll,
                      ),
                    ),
                  Icon(
                    selected ? destination.selectedIcon : destination.icon,
                    size: 20,
                    color: fg,
                  ),
                  if (!compact) ...[
                    const SizedBox(width: GuideSpacing.sm),
                    Expanded(
                      child: Text(
                        destination.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelLarge?.copyWith(
                          color: selected ? colors.foreground : fg,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (compact) {
      return Tooltip(
        message: destination.label,
        waitDuration: const Duration(milliseconds: 300),
        child: tile,
      );
    }
    return tile;
  }
}
