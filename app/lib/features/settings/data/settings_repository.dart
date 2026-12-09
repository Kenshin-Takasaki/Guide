import '../../../core/theme/app_theme_mode.dart';
import '../../../data/local/app_database.dart';
import '../domain/guide_settings.dart';

/// 設定の永続化を担うリポジトリ（画面からDBを直接操作しないための層）。
class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  Future<GuideSettings> load() async {
    final row = await _db.getOrCreateDefaultSetting();
    return _mapRow(row);
  }

  Stream<GuideSettings> watch() {
    return _db.watchDefaultSetting().map(
          (row) => row == null ? const GuideSettings() : _mapRow(row),
        );
  }

  Future<void> updateThemeMode(GuideThemeMode mode) {
    return _db.upsertDefaultSetting(themeMode: mode.storageKey);
  }

  Future<void> updateNotificationEnabled(bool enabled) {
    return _db.upsertDefaultSetting(notificationEnabled: enabled);
  }

  Future<void> updateAnimationEnabled(bool enabled) {
    return _db.upsertDefaultSetting(animationEnabled: enabled);
  }

  GuideSettings _mapRow(AppSetting row) {
    return GuideSettings(
      themeMode: GuideThemeMode.fromStorageKey(row.themeMode),
      notificationEnabled: row.notificationEnabled,
      animationEnabled: row.animationEnabled,
    );
  }
}
