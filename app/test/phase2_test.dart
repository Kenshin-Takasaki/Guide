import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:guide/app/guide_app.dart';
import 'package:guide/data/local/app_database.dart';
import 'package:guide/features/calendar/data/event_repository.dart';
import 'package:guide/features/recurrences/data/recurrence_repository.dart';
import 'package:guide/features/recurrences/domain/recurrence_expander.dart';
import 'package:guide/features/recurrences/domain/recurrence_rule.dart';
import 'package:guide/features/settings/presentation/settings_controller.dart';
import 'package:guide/features/shifts/data/shift_repository.dart';
import 'package:guide/features/shifts/domain/work_shift.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('RecurrenceExpander', () {
    test('曜日指定・第n曜日・特定日休み/変更・一時停止を正しく展開する', () {
      final weekdaysRule = RecurrenceRule(
        id: 'r1',
        title: '燃えるゴミ',
        type: RecurrenceType.weekdays,
        weekdays: const [1, 4], // 月・木
        startTimeMinutes: 480,
        endTimeMinutes: 510,
        startDate: DateTime(2026, 12, 1),
      );
      final nthRule = RecurrenceRule(
        id: 'r2',
        title: '第2水曜ミーティング',
        type: RecurrenceType.monthlyNthWeekday,
        nthWeek: 2,
        nthWeekday: 3, // 水
        startTimeMinutes: 600,
        endTimeMinutes: 660,
        startDate: DateTime(2026, 12, 1),
      );
      final pausedRule = RecurrenceRule(
        id: 'r3',
        title: '停止中タスク',
        type: RecurrenceType.daily,
        startDate: DateTime(2026, 12, 1),
        enabled: false,
      );

      final exceptions = [
        // 2026-12-03（木）を休みにする
        const RecurrenceExceptionItem(
          id: 'ex1',
          recurrenceId: 'r1',
          originalDateKey: '2026-12-03',
          type: RecurrenceExceptionType.skip,
        ),
        // 2026-12-07（月）を変更する
        const RecurrenceExceptionItem(
          id: 'ex2',
          recurrenceId: 'r1',
          originalDateKey: '2026-12-07',
          type: RecurrenceExceptionType.override,
          overrideTitle: '粗大ゴミ',
          overrideStartTimeMinutes: 540,
          overrideEndTimeMinutes: 600,
        ),
      ];

      final entries = RecurrenceExpander.expand(
        rules: [weekdaysRule, nthRule, pausedRule],
        exceptions: exceptions,
        rangeStart: DateTime(2026, 12, 1),
        rangeEnd: DateTime(2026, 12, 14),
      );

      // 2026-12-01(火)〜14(月)の月・木は 12/3(木・休み), 12/7(月・変更), 12/10(木), 12/14(月) -> 3件
      final r1Entries = entries.where((e) => e.sourceId == 'r1').toList();
      expect(r1Entries.length, 3);
      expect(
        r1Entries.any((e) => e.occurrenceDateKey == '2026-12-03'),
        isFalse,
      );
      final overridden = r1Entries.firstWhere(
        (e) => e.occurrenceDateKey == '2026-12-07',
      );
      expect(overridden.title, '粗大ゴミ');
      expect(overridden.isOverridden, isTrue);

      // 2026年12月の第2水曜日は 12/9
      final r2Entries = entries.where((e) => e.sourceId == 'r2').toList();
      expect(r2Entries.length, 1);
      expect(r2Entries.first.occurrenceDateKey, '2026-12-09');

      // 一時停止中は0件
      expect(entries.where((e) => e.sourceId == 'r3'), isEmpty);
    });
  });

  group('WorkShift & ShiftMonthSummary', () {
    test('通常勤務と日またぎ勤務の実働時間・給与概算を正確に計算する', () {
      final s1 = WorkShift(
        id: 's1',
        workplace: 'カフェ',
        workDate: DateTime(2026, 12, 5),
        startAt: DateTime(2026, 12, 5, 17, 0),
        endAt: DateTime(2026, 12, 5, 22, 0),
        breakMinutes: 30,
        hourlyWage: 1200,
      );
      // 5時間 - 30分 = 4時間30分 (270分) -> 5,400円
      expect(s1.workingMinutes, 270);
      expect(s1.estimatedPay, 5400);

      final s2 = WorkShift(
        id: 's2',
        workplace: '深夜バイト',
        workDate: DateTime(2026, 12, 6),
        startAt: DateTime(2026, 12, 6, 22, 0),
        endAt: DateTime(2026, 12, 7, 2, 0),
        breakMinutes: 0,
        hourlyWage: 1500,
      );
      // 4時間 (240分) -> 6,000円
      expect(s2.workingMinutes, 240);
      expect(s2.estimatedPay, 6000);

      final summary = ShiftMonthSummary.fromShifts([s1, s2]);
      expect(summary.shiftCount, 2);
      expect(summary.totalWorkingMinutes, 510);
      expect(summary.totalEstimatedPay, 11400);
    });
  });

  group('Phase 2 Repositories (SQLite)', () {
    late AppDatabase db;
    late EventRepository eventRepo;
    late RecurrenceRepository recRepo;
    late ShiftRepository shiftRepo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      eventRepo = EventRepository(db);
      recRepo = RecurrenceRepository(db);
      shiftRepo = ShiftRepository(db);
    });

    tearDown(() async => db.close());

    test('予定の登録・更新・論理削除が動作する', () async {
      final id = await eventRepo.create(
        title: '歯医者',
        startAt: DateTime(2026, 12, 10, 14, 0),
        endAt: DateTime(2026, 12, 10, 15, 0),
      );
      var list = await eventRepo.watchAll().first;
      expect(list.length, 1);
      expect(list.first.title, '歯医者');

      await eventRepo.update(list.first.copyWith(title: '歯医者（検診）'));
      list = await eventRepo.watchAll().first;
      expect(list.first.title, '歯医者（検診）');

      await eventRepo.delete(id);
      list = await eventRepo.watchAll().first;
      expect(list, isEmpty);
    });

    test('固定日程の「今後まとめて変更」で元ルールが前日終了し新ルールが作成される', () async {
      await recRepo.create(
        title: '1限 英語',
        type: RecurrenceType.weekly,
        weekdays: const [1],
        startDate: DateTime(2026, 10, 1),
      );
      final original = (await recRepo.watchAll().first).first;

      await recRepo.splitFromDate(
        original: original,
        fromDate: DateTime(2026, 12, 7),
        newTitle: '1限 英語（教室変更）',
        newStartTimeMinutes: 540,
        newEndTimeMinutes: 630,
        newLocation: '301教室',
        newMemo: '',
      );

      final all = await recRepo.watchAll().first;
      expect(all.length, 2);
      final oldRule = all.firstWhere((r) => r.id == original.id);
      final newRule = all.firstWhere((r) => r.id != original.id);
      expect(oldRule.endDate, DateTime(2026, 12, 6));
      expect(newRule.startDate, DateTime(2026, 12, 7));
      expect(newRule.title, '1限 英語（教室変更）');
    });

    test('シフト登録と前回シフトの取得ができる', () async {
      await shiftRepo.create(
        workplace: 'カフェA',
        workDate: DateTime(2026, 12, 8),
        startAt: DateTime(2026, 12, 8, 17, 0),
        endAt: DateTime(2026, 12, 8, 21, 0),
        hourlyWage: 1200,
      );
      final latest = await shiftRepo.getLatest();
      expect(latest, isNotNull);
      expect(latest!.workplace, 'カフェA');
      expect(latest.estimatedPay, 4800);
    });
  });

  group('CalendarPage Widget Test', () {
    testWidgets('カレンダーの月・週・日表示を切り替えられる', (tester) async {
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

      // カレンダーへ遷移
      await tester.tap(find.text('カレンダー'));
      await settleDb();
      expect(find.text('予定を追加する'), findsWidgets);

      // 週表示へ切り替え
      await tester.tap(find.text('週'));
      await settleDb();

      // 日表示へ切り替え
      await tester.tap(find.text('日'));
      await settleDb();

      // シフト画面へ遷移
      await tester.tap(find.text('シフト'));
      await settleDb();
      expect(find.text('給与概算'), findsOneWidget);

      // 固定日程画面へ遷移
      await tester.tap(find.text('固定日程'));
      await settleDb();
      expect(find.text('固定日程を追加する'), findsWidgets);

      // ストリーム購読と保留タイマーを消化してからDBを閉じる
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(db.close);
    });
  });
}
