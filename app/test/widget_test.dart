import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:guide/app/guide_app.dart';
import 'package:guide/core/format/jp_format.dart';
import 'package:guide/core/theme/app_theme_mode.dart';
import 'package:guide/data/local/app_database.dart';
import 'package:guide/features/settings/data/settings_repository.dart';
import 'package:guide/features/settings/presentation/settings_controller.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('JpFormat', () {
    test('日付・時刻・金額・割合を jp-ui-ux 準拠の書式で整形する', () {
      final dt = DateTime(2026, 12, 9, 18, 0);
      final end = DateTime(2026, 12, 9, 22, 0);

      expect(JpFormat.fullDate(dt), '2026年12月9日（水）');
      expect(JpFormat.shortDate(dt), '12月9日（水）');
      expect(JpFormat.timeRange(dt, end), '18:00〜22:00');
      expect(JpFormat.yen(12480), '12,480円');
      expect(JpFormat.percent(0.75), '75%');
      expect(JpFormat.durationMinutes(210), '3時間30分');
    });
  });

  group('SettingsRepository (SQLite)', () {
    late AppDatabase db;
    late SettingsRepository repo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = SettingsRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('テーマとアニメーション設定を保存し再読み込みできる', () async {
      final initial = await repo.load();
      expect(initial.themeMode, GuideThemeMode.blueBlack);
      expect(initial.animationEnabled, isTrue);

      await repo.updateThemeMode(GuideThemeMode.white);
      await repo.updateAnimationEnabled(false);

      final updated = await repo.load();
      expect(updated.themeMode, GuideThemeMode.white);
      expect(updated.animationEnabled, isFalse);
      expect(updated.reduceMotion, isTrue);
    });
  });

  group('GuideApp', () {
    testWidgets('ホームから設定画面へ遷移してテーマを切り替えられる', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const GuideApp(),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // 初期画面はホーム
      expect(find.text('ホーム'), findsWidgets);
      expect(find.text('ローカル保存中'), findsOneWidget);

      // サイドバーから設定画面へ移動
      await tester.tap(find.text('設定'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('外観・テーマ'), findsOneWidget);

      // White テーマへ切り替え
      await tester.tap(find.byKey(const ValueKey('theme_white')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final saved = await tester.runAsync(
        () => SettingsRepository(db).load(),
      );
      expect(saved!.themeMode, GuideThemeMode.white);

      // ストリーム購読と保留タイマーを消化してからDBを閉じる
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(db.close);
    });
  });
}
