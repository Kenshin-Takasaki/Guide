import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:guide/app/guide_app.dart';
import 'package:guide/data/local/app_database.dart';
import 'package:guide/features/calendar/data/event_repository.dart';
import 'package:guide/features/settings/data/backup_service.dart';
import 'package:guide/features/settings/presentation/settings_controller.dart';
import 'package:guide/features/shifts/data/shift_repository.dart';
import 'package:guide/features/tasks/data/task_repository.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('BackupService (Export / Restore)', () {
    test('全データをJSONにエクスポートし、別DBへ正確に復元できる', () async {
      final db1 = AppDatabase.forTesting(NativeDatabase.memory());
      final db2 = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db1.close);
      addTearDown(db2.close);

      await EventRepository(db1).create(
        title: 'バックアップ対象予定',
        startAt: DateTime(2026, 12, 20, 10, 0),
        endAt: DateTime(2026, 12, 20, 11, 0),
      );
      await TaskRepository(db1).create(title: 'バックアップ対象タスク');
      await ShiftRepository(db1).create(
        workplace: 'テストカフェ',
        workDate: DateTime(2026, 12, 21),
        startAt: DateTime(2026, 12, 21, 17, 0),
        endAt: DateTime(2026, 12, 21, 21, 0),
        hourlyWage: 1200,
      );

      final exported = await BackupService(db1).exportToJson();
      final summary = await BackupService(db2).restoreFromJson(exported);

      expect(summary.events, 1);
      expect(summary.tasks, 1);
      expect(summary.shifts, 1);

      final restoredTasks = await TaskRepository(db2).watchAll().first;
      expect(restoredTasks.first.title, 'バックアップ対象タスク');
    });

    test('不正なJSONの復元は例外を返し、既存データを破壊しない', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await TaskRepository(db).create(title: '既存タスク');
      await expectLater(
        BackupService(db).restoreFromJson('{"app":"Other"}'),
        throwsA(isA<BackupException>()),
      );

      final tasks = await TaskRepository(db).watchAll().first;
      expect(tasks.length, 1);
      expect(tasks.first.title, '既存タスク');
    });
  });

  group('Phase 6 & 7 Screens + Command Palette Widget Test', () {
    testWidgets('Muse画面・統計画面・コマンドパレットが表示・操作できる', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> settleDb() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const GuideApp(),
        ),
      );
      await settleDb();

      // Muse 画面へ遷移して読み取りツールを試す
      await tester.tap(find.text('Muse'));
      await settleDb();
      expect(find.text('安全設計と権限管理'), findsOneWidget);
      await tester.tap(find.text('試す').first);
      await settleDb();
      expect(find.text('直近のツール実行結果'), findsOneWidget);

      // 統計画面へ遷移
      await tester.tap(find.text('統計'));
      await settleDb();
      expect(find.text('直近6か月のアルバイト給与推移'), findsOneWidget);
      expect(find.text('カテゴリー別の登録内訳'), findsOneWidget);

      // クイック検索（コマンドパレット）を開く
      await tester.tap(find.text('クイック検索'));
      await settleDb();
      expect(find.text('予定を追加する'), findsWidgets);

      // パレットを閉じて終了
      await tester.tapAt(const Offset(10, 10));
      await settleDb();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(db.close);
    });
  });
}
