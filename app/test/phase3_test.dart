import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:guide/app/guide_app.dart';
import 'package:guide/data/local/app_database.dart';
import 'package:guide/features/settings/presentation/settings_controller.dart';
import 'package:guide/features/tasks/data/task_repository.dart';
import 'package:guide/features/tasks/domain/task_item.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('TaskRepository & Monthly Auto Generation', () {
    late AppDatabase db;
    late TaskRepository repo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = TaskRepository(db);
    });

    tearDown(() async => db.close());

    test('タスクの作成・完了切り替え・更新・論理削除が動作する', () async {
      final id = await repo.create(
        title: 'レポート提出',
        priority: TaskPriority.high,
        dueDate: DateTime(2026, 12, 15, 23, 59),
      );

      var list = await repo.watchAll().first;
      expect(list.length, 1);
      expect(list.first.priority, TaskPriority.high);
      expect(list.first.isDone, isFalse);

      await repo.toggleDone(list.first);
      list = await repo.watchAll().first;
      expect(list.first.isDone, isTrue);
      expect(list.first.completedAt, isNotNull);

      await repo.delete(id);
      list = await repo.watchAll().first;
      expect(list, isEmpty);
    });

    test('月間タスクが重複なく生成され、テンプレート編集後も過去履歴が維持される', () async {
      await repo.createTemplate(
        title: '家賃の振り込み',
        dayOfMonth: 31,
        priority: TaskPriority.high,
      );

      // 2026年12月：初回は1件生成
      final count1 = await repo.generateMonthlyTasks(2026, 12);
      expect(count1, 1);

      // 同じ月に再実行しても重複生成されない
      final countDup = await repo.generateMonthlyTasks(2026, 12);
      expect(countDup, 0);

      // テンプレートを編集しても過去の生成済みタスクは変わらない
      final tpl = (await repo.watchTemplates().first).first;
      await repo.updateTemplate(tpl.copyWith(title: '家賃と管理費の振り込み'));

      // 2027年2月（28日まで）に生成すると新タイトル＆2月28日期限で生成される
      final countFeb = await repo.generateMonthlyTasks(2027, 2);
      expect(countFeb, 1);

      final allTasks = await repo.watchAll().first;
      expect(allTasks.length, 2);

      final decTask = allTasks.firstWhere((t) => t.targetMonth == '2026-12');
      final febTask = allTasks.firstWhere((t) => t.targetMonth == '2027-02');
      expect(decTask.title, '家賃の振り込み'); // 過去履歴を維持
      expect(decTask.dueDate!.day, 31);
      expect(febTask.title, '家賃と管理費の振り込み');
      expect(febTask.dueDate!.day, 28); // 月末丸め
    });
  });

  group('TasksPage Widget Test', () {
    testWidgets('タスク一覧と月間テンプレートのタブを切り替えられる', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> settleDb() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 250));
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const GuideApp(),
        ),
      );
      await settleDb();

      await tester.tap(find.text('タスク'));
      await settleDb();
      expect(find.text('タスクを追加する'), findsWidgets);

      await tester.tap(find.text('月間テンプレート'));
      await settleDb();
      expect(find.text('今月分を生成する'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(db.close);
    });
  });
}
