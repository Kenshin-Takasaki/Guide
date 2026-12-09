import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme_mode.dart';
import '../core/theme/guide_theme.dart';
import '../core/theme/guide_tokens.dart';
import '../features/settings/domain/guide_settings.dart';
import '../features/settings/presentation/settings_controller.dart';
import 'router/guide_router.dart';

/// Guide アプリケーションのルートウィジェット。
class GuideApp extends ConsumerWidget {
  const GuideApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(guideRouterProvider);
    final settings = ref.watch(settingsProvider).value ?? const GuideSettings();

    final lightTheme = settings.themeMode == GuideThemeMode.system
        ? GuideTheme.build(
            GuideThemeMode.white,
            platformBrightness: Brightness.light,
          )
        : GuideTheme.build(settings.themeMode);

    final darkTheme = settings.themeMode == GuideThemeMode.system
        ? GuideTheme.build(
            GuideThemeMode.dark,
            platformBrightness: Brightness.dark,
          )
        : GuideTheme.build(settings.themeMode);

    return MaterialApp.router(
      title: 'Guide',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ja', 'JP'),
      supportedLocales: const [Locale('ja', 'JP')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: settings.themeMode == GuideThemeMode.system
          ? ThemeMode.system
          : ThemeMode.light,
      themeAnimationDuration: settings.reduceMotion
          ? Duration.zero
          : GuideMotion.normal,
      routerConfig: router,
    );
  }
}
