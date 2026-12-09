import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:guide/app/guide_app.dart';
import 'package:guide/data/local/app_database.dart';
import 'package:guide/features/classroom/data/classroom_repository.dart';
import 'package:guide/features/classroom/domain/classroom_assignment.dart';
import 'package:guide/features/settings/presentation/settings_controller.dart';
import 'package:guide/features/tasks/data/task_repository.dart';
import 'package:guide/features/tasks/domain/task_item.dart';
import 'package:guide/integrations/classroom/classroom_api_client.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('ClassroomRepository Sync Rules', () {
    late AppDatabase db;
    late ClassroomRepository classroomRepo;
    late TaskRepository taskRepo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      classroomRepo = ClassroomRepository(db);
      taskRepo = TaskRepository(db);
    });

    tearDown(() async => db.close());

    test('重複登録を防ぎ、Guide独自の優先度・メモ・完了状態を保護し、消えた課題を要確認にする', () async {
      // 1. 初回同期（2件取得）
      final first = await classroomRepo.syncFromPayloads([
        ClassroomRemotePayload(
          courseId: 'c1',
          courseName: 'データベース論',
          workId: 'w1',
          title: 'ER図課題',
          dueDate: DateTime(2026, 12, 20, 23, 59),
          submissionStatus: ClassroomSubmissionStatus.created,
        ),
        ClassroomRemotePayload(
          courseId: 'c1',
          courseName: 'データベース論',
          workId: 'w2',
          title: 'SQL演習',
          submissionStatus: ClassroomSubmissionStatus.newItem,
        ),
      ]);
      expect(first.added, 2);
      expect(first.updated, 0);

      // Guide 側タスクの優先度・メモ・完了状態を変更
      final tasks1 = await taskRepo.watchAll().first;
      expect(tasks1.length, 2);
      final targetTask = tasks1.firstWhere((t) => t.title.contains('ER図課題'));
      await taskRepo.update(
        targetTask.copyWith(
          priority: TaskPriority.high,
          memo: '図をPDFで提出する',
          status: TaskStatus.done,
        ),
      );

      // 2. 再同期：w1 はタイトル・提出状態が更新、w2 は Classroom から消えた
      final second = await classroomRepo.syncFromPayloads([
        ClassroomRemotePayload(
          courseId: 'c1',
          courseName: 'データベース論',
          workId: 'w1',
          title: 'ER図課題（修正版）',
          dueDate: DateTime(2026, 12, 21, 23, 59),
          submissionStatus: ClassroomSubmissionStatus.turnedIn,
        ),
      ]);
      expect(second.added, 0);
      expect(second.updated, 1);
      expect(second.markedNeedsCheck, 1);

      // 重複せず2件のまま、w2 は削除されず needsCheck
      final items = await classroomRepo.watchAll().first;
      expect(items.length, 2);
      final w1 = items.firstWhere((i) => i.workId == 'w1');
      final w2 = items.firstWhere((i) => i.workId == 'w2');
      expect(w1.title, 'ER図課題（修正版）');
      expect(w1.submissionStatus, ClassroomSubmissionStatus.turnedIn);
      expect(w2.needsCheck, isTrue);

      // Guide 側タスクはタイトル更新されつつ、優先度・メモ・完了状態は保護されている！
      final tasks2 = await taskRepo.watchAll().first;
      final updatedTask = tasks2.firstWhere((t) => t.id == targetTask.id);
      expect(updatedTask.title, 'データベース論：ER図課題（修正版）');
      expect(updatedTask.priority, TaskPriority.high);
      expect(updatedTask.memo, '図をPDFで提出する');
      expect(updatedTask.isDone, isTrue);
    });

    test('Google API の dueDate / dueTime を正しくパースする', () {
      final parsed = HttpClassroomApiClient.parseGoogleDueDate(
        {'year': 2026, 'month': 12, 'day': 15},
        {'hours': 14, 'minutes': 59},
      );
      expect(parsed, isNotNull);
      expect(parsed!.toUtc(), DateTime.utc(2026, 12, 15, 14, 59));

      final dateOnly = HttpClassroomApiClient.parseGoogleDueDate(
        {'year': 2026, 'month': 12, 'day': 15},
        null,
      );
      expect(dateOnly, DateTime(2026, 12, 15, 23, 59));
    });
  });

  group('ClassroomPage Widget Test', () {
    testWidgets('Classroom 画面に遷移し接続UIが表示される', (tester) async {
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

      await tester.tap(find.text('Classroom'));
      await settleDb();
      expect(find.text('接続設定'), findsOneWidget);
      expect(find.text('Google アカウントで接続する'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(db.close);
    });
  });
}
