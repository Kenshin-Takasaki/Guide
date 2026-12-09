import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/jp_format.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../tasks/domain/task_item.dart';
import '../../tasks/presentation/task_providers.dart';

/// Muse 連携ツールの定義（設計書 §5.7 の全12ツール）。
@immutable
class MuseToolSpec {
  const MuseToolSpec({
    required this.name,
    required this.label,
    required this.description,
    required this.isWrite,
  });

  final String name;
  final String label;
  final String description;
  final bool isWrite;

  static const List<MuseToolSpec> all = [
    MuseToolSpec(
      name: 'get_today_schedule',
      label: '今日の予定を取得',
      description: '本日の予定・固定日程・シフトをまとめて参照します。',
      isWrite: false,
    ),
    MuseToolSpec(
      name: 'get_week_schedule',
      label: '今週の予定を取得',
      description: '今日から7日間の予定一覧を参照します。',
      isWrite: false,
    ),
    MuseToolSpec(
      name: 'get_month_schedule',
      label: '今月の予定を取得',
      description: '当月31日間の予定一覧を参照します。',
      isWrite: false,
    ),
    MuseToolSpec(
      name: 'get_tasks',
      label: 'タスク一覧を取得',
      description: '未完了・完了済みのタスクを参照します。',
      isWrite: false,
    ),
    MuseToolSpec(
      name: 'get_deadlines',
      label: '期限が近いタスクを取得',
      description: '7日以内に期限が迫っている未完了タスクを参照します。',
      isWrite: false,
    ),
    MuseToolSpec(
      name: 'get_shifts',
      label: 'シフト一覧を取得',
      description: '登録済みのアルバイトシフトと勤務時間を参照します。',
      isWrite: false,
    ),
    MuseToolSpec(
      name: 'get_free_time',
      label: '今日の空き時間を計算',
      description: '本日の 09:00〜22:00 のうち予定が入っていない空き時間を算出します。',
      isWrite: false,
    ),
    MuseToolSpec(
      name: 'create_task',
      label: 'タスクを作成',
      description: '新しいタスクを追加します（実行前に確認必須）。',
      isWrite: true,
    ),
    MuseToolSpec(
      name: 'update_task',
      label: 'タスクを更新',
      description: '既存タスクのタイトルや期限を変更します（確認必須）。',
      isWrite: true,
    ),
    MuseToolSpec(
      name: 'complete_task',
      label: 'タスクを完了にする',
      description: '指定タスクを完了状態にします（確認必須）。',
      isWrite: true,
    ),
    MuseToolSpec(
      name: 'create_event',
      label: '予定を作成',
      description: '新しい予定をカレンダーに追加します（確認必須）。',
      isWrite: true,
    ),
    MuseToolSpec(
      name: 'update_event',
      label: '予定を更新',
      description: '既存予定の時刻や場所を変更します（確認必須）。',
      isWrite: true,
    ),
  ];
}

@immutable
class MuseAuditEntry {
  const MuseAuditEntry({
    required this.timestamp,
    required this.toolName,
    required this.isWrite,
    required this.summary,
  });

  final DateTime timestamp;
  final String toolName;
  final bool isWrite;
  final String summary;
}

@immutable
class MuseLocalState {
  const MuseLocalState({
    this.readEnabled = true,
    this.writeEnabled = false,
    this.lastOutput,
    this.auditLog = const [],
  });

  final bool readEnabled;
  final bool writeEnabled;
  final String? lastOutput;
  final List<MuseAuditEntry> auditLog;

  MuseLocalState copyWith({
    bool? readEnabled,
    bool? writeEnabled,
    String? lastOutput,
    List<MuseAuditEntry>? auditLog,
  }) {
    return MuseLocalState(
      readEnabled: readEnabled ?? this.readEnabled,
      writeEnabled: writeEnabled ?? this.writeEnabled,
      lastOutput: lastOutput ?? this.lastOutput,
      auditLog: auditLog ?? this.auditLog,
    );
  }
}

/// アプリ内で Muse 連携の権限管理・読み取りツールテスト・操作履歴を扱うコントローラー。
class MuseController extends Notifier<MuseLocalState> {
  @override
  MuseLocalState build() => const MuseLocalState();

  void setReadEnabled(bool enabled) {
    state = state.copyWith(readEnabled: enabled);
  }

  void setWriteEnabled(bool enabled) {
    state = state.copyWith(writeEnabled: enabled);
  }

  /// ローカル SQLite に対して読み取り系ツールの動作をプレビュー実行する。
  String runReadTool(String toolName) {
    if (!state.readEnabled) {
      return '読み取り権限がオフになっています。権限をオンにしてお試しください。';
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    late String output;

    switch (toolName) {
      case 'get_today_schedule':
        final entries = ref.read(
          calendarEntriesProvider((start: today, end: today)),
        );
        output = entries.isEmpty
            ? '今日の予定はありません。'
            : entries
                .map(
                  (e) =>
                      '・${e.allDay ? '終日' : JpFormat.timeRange(e.startAt, e.endAt)} ${e.title}',
                )
                .join('\n');

      case 'get_week_schedule':
        final entries = ref.read(
          calendarEntriesProvider(
            (start: today, end: today.add(const Duration(days: 6))),
          ),
        );
        output = entries.isEmpty
            ? '今週の予定はありません。'
            : entries
                .map(
                  (e) =>
                      '・${JpFormat.shortDate(e.startAt)} ${e.allDay ? '終日' : JpFormat.time(e.startAt)} ${e.title}',
                )
                .join('\n');

      case 'get_month_schedule':
        final entries = ref.read(
          calendarEntriesProvider(
            (start: today, end: today.add(const Duration(days: 30))),
          ),
        );
        output = '今後31日間の予定：${entries.length}件';

      case 'get_tasks':
        final tasks = ref.read(tasksStreamProvider).value ?? const [];
        final active = tasks.where((t) => !t.isDone).toList();
        output = active.isEmpty
            ? '未完了のタスクはありません。'
            : active
                .map((t) => '・[${t.priority.label}] ${t.title}')
                .join('\n');

      case 'get_deadlines':
        final tasks = ref.read(tasksStreamProvider).value ?? const [];
        final until = now.add(const Duration(days: 7));
        final near = tasks
            .where(
              (t) =>
                  !t.isDone && t.dueDate != null && !t.dueDate!.isAfter(until),
            )
            .toList();
        output = near.isEmpty
            ? '7日以内が期限の未完了タスクはありません。'
            : near
                .map(
                  (t) =>
                      '・${JpFormat.shortDate(t.dueDate!)} ${t.title}',
                )
                .join('\n');

      case 'get_shifts':
        final shifts = ref.read(shiftsStreamProvider).value ?? const [];
        output = shifts.isEmpty
            ? '登録されているシフトはありません。'
            : shifts
                .take(5)
                .map(
                  (s) =>
                      '・${JpFormat.shortDate(s.workDate)} ${s.workplace}（${JpFormat.timeRange(s.startAt, s.endAt)}）',
                )
                .join('\n');

      case 'get_free_time':
        final entries = ref
            .read(calendarEntriesProvider((start: today, end: today)))
            .where((e) => !e.allDay)
            .toList()
          ..sort((a, b) => a.startAt.compareTo(b.startAt));
        var cursor = DateTime(today.year, today.month, today.day, 9, 0);
        final dayEnd = DateTime(today.year, today.month, today.day, 22, 0);
        final slots = <String>[];
        for (final e in entries) {
          if (e.startAt.isAfter(cursor) && e.startAt.isBefore(dayEnd)) {
            slots.add(JpFormat.timeRange(cursor, e.startAt));
          }
          if (e.endAt.isAfter(cursor)) cursor = e.endAt;
        }
        if (cursor.isBefore(dayEnd)) {
          slots.add(JpFormat.timeRange(cursor, dayEnd));
        }
        output = slots.isEmpty
            ? '本日の空き時間枠（09:00〜22:00）はありません。'
            : '本日の空き時間：\n${slots.map((s) => '・$s').join('\n')}';

      default:
        output = '未対応のツールです。';
    }

    final entry = MuseAuditEntry(
      timestamp: now,
      toolName: toolName,
      isWrite: false,
      summary: output.split('\n').first,
    );
    state = state.copyWith(
      lastOutput: output,
      auditLog: [entry, ...state.auditLog].take(20).toList(growable: false),
    );
    return output;
  }

  /// 確認後にテスト用のタスク作成を実行し、操作履歴を記録する。
  Future<void> runCreateTaskDemo(String title) async {
    await ref.read(taskRepositoryProvider).create(
          title: title,
          priority: TaskPriority.medium,
          memo: 'Muse 連携テストから作成',
        );
    final entry = MuseAuditEntry(
      timestamp: DateTime.now(),
      toolName: 'create_task',
      isWrite: true,
      summary: 'タスク「$title」を作成しました。',
    );
    state = state.copyWith(
      lastOutput: entry.summary,
      auditLog: [entry, ...state.auditLog].take(20).toList(growable: false),
    );
  }
}

final museControllerProvider = NotifierProvider<MuseController, MuseLocalState>(
  MuseController.new,
);
