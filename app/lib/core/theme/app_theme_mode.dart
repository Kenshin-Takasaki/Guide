/// アプリ全体で選択できるテーマ種別。
///
/// 設計書 §8.1 の3テーマ（White / Dark / Blue Black）に加え、
/// OS設定に追従する `system` を用意する。
enum GuideThemeMode {
  white('white', 'White', '白と明るいグレーを基調にした見やすい配色'),
  dark('dark', 'Dark', '暗いグレーと黒を基調にした落ち着いた配色'),
  blueBlack('blue_black', 'Blue Black', '深い青とシアン系アクセントの配色'),
  system('system', 'OSの設定に合わせる', 'Windowsのライト・ダーク設定に自動で切り替えます');

  const GuideThemeMode(this.storageKey, this.label, this.description);

  final String storageKey;
  final String label;
  final String description;

  static GuideThemeMode fromStorageKey(String? key) {
    return GuideThemeMode.values.firstWhere(
      (mode) => mode.storageKey == key,
      orElse: () => GuideThemeMode.blueBlack,
    );
  }
}
