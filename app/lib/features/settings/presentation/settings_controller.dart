import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme_mode.dart';
import '../../../data/local/app_database.dart';
import '../data/settings_repository.dart';
import '../domain/guide_settings.dart';

/// AppDatabase のシングルトンプロバイダー。
/// テスト時は `overrideWithValue` でメモリ内DBに差し替える。
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(appDatabaseProvider));
});

/// 設定状態を管理する Notifier（Riverpod 3.x）。
class SettingsNotifier extends AsyncNotifier<GuideSettings> {
  @override
  Future<GuideSettings> build() async {
    final repo = ref.watch(settingsRepositoryProvider);
    return repo.load();
  }

  Future<void> setThemeMode(GuideThemeMode mode) async {
    final current = state.value ?? const GuideSettings();
    state = AsyncData(current.copyWith(themeMode: mode));
    await ref.read(settingsRepositoryProvider).updateThemeMode(mode);
  }

  Future<void> setNotificationEnabled(bool enabled) async {
    final current = state.value ?? const GuideSettings();
    state = AsyncData(current.copyWith(notificationEnabled: enabled));
    await ref.read(settingsRepositoryProvider).updateNotificationEnabled(enabled);
  }

  Future<void> setAnimationEnabled(bool enabled) async {
    final current = state.value ?? const GuideSettings();
    state = AsyncData(current.copyWith(animationEnabled: enabled));
    await ref.read(settingsRepositoryProvider).updateAnimationEnabled(enabled);
  }
}

final settingsProvider =
    AsyncNotifierProvider<SettingsNotifier, GuideSettings>(
  SettingsNotifier.new,
);
