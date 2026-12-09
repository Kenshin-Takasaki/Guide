import 'package:flutter/foundation.dart';

import '../../../core/theme/app_theme_mode.dart';

/// ドメイン層で扱うアプリ設定モデル。
@immutable
class GuideSettings {
  const GuideSettings({
    this.themeMode = GuideThemeMode.blueBlack,
    this.notificationEnabled = true,
    this.animationEnabled = true,
  });

  final GuideThemeMode themeMode;
  final bool notificationEnabled;
  final bool animationEnabled;

  bool get reduceMotion => !animationEnabled;

  GuideSettings copyWith({
    GuideThemeMode? themeMode,
    bool? notificationEnabled,
    bool? animationEnabled,
  }) {
    return GuideSettings(
      themeMode: themeMode ?? this.themeMode,
      notificationEnabled: notificationEnabled ?? this.notificationEnabled,
      animationEnabled: animationEnabled ?? this.animationEnabled,
    );
  }
}
