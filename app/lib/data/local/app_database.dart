import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// アプリ設定テーブル（Phase 1）。
class AppSettings extends Table {
  TextColumn get id => text()();
  TextColumn get themeMode =>
      text().withDefault(const Constant('blue_black'))();
  BoolColumn get notificationEnabled =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get animationEnabled =>
      boolean().withDefault(const Constant(true))();
  TextColumn get otherSettings => text().withDefault(const Constant('{}'))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 予定テーブル（設計書 §5.3, §6.2 events）。
class Events extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  DateTimeColumn get startAt => dateTime()();
  DateTimeColumn get endAt => dateTime()();
  BoolColumn get allDay => boolean().withDefault(const Constant(false))();
  TextColumn get location => text().withDefault(const Constant(''))();
  TextColumn get category =>
      text().withDefault(const Constant('privateEvent'))();
  TextColumn get memo => text().withDefault(const Constant(''))();
  IntColumn get notificationMinutesBefore => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 固定日程・繰り返し予定テーブル（設計書 §5.1, §6.2 recurrences）。
class Recurrences extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get category => text().withDefault(const Constant('recurring'))();
  // daily / weekly / weekdays / monthlyDay / monthlyNthWeekday / yearly
  TextColumn get recurrenceType => text()();
  // 曜日指定 CSV（1=月 .. 7=日、例: "1,3,5"）
  TextColumn get weekdaysCsv => text().withDefault(const Constant(''))();
  IntColumn get dayOfMonth => integer().nullable()();
  // 第n曜日（1..5、-1=最終）
  IntColumn get nthWeek => integer().nullable()();
  // 1=月 .. 7=日
  IntColumn get nthWeekday => integer().nullable()();
  // 1..12（毎年用）
  IntColumn get monthOfYear => integer().nullable()();
  // 開始・終了時刻（0..1439分）
  IntColumn get startTimeMinutes => integer().withDefault(const Constant(540))();
  IntColumn get endTimeMinutes => integer().withDefault(const Constant(600))();
  BoolColumn get allDay => boolean().withDefault(const Constant(false))();
  TextColumn get location => text().withDefault(const Constant(''))();
  TextColumn get memo => text().withDefault(const Constant(''))();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 固定日程の例外テーブル（特定日休み・特定日変更）。
class RecurrenceExceptions extends Table {
  TextColumn get id => text()();
  TextColumn get recurrenceId => text()();
  // 'YYYY-MM-DD'
  TextColumn get originalDateKey => text()();
  // skip / override
  TextColumn get exceptionType => text()();
  TextColumn get overrideTitle => text().nullable()();
  IntColumn get overrideStartTimeMinutes => integer().nullable()();
  IntColumn get overrideEndTimeMinutes => integer().nullable()();
  TextColumn get overrideLocation => text().nullable()();
  TextColumn get overrideMemo => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// アルバイトシフトテーブル（設計書 §5.2, §6.2 shifts）。
class Shifts extends Table {
  TextColumn get id => text()();
  TextColumn get workplace => text()();
  DateTimeColumn get workDate => dateTime()();
  DateTimeColumn get startAt => dateTime()();
  DateTimeColumn get endAt => dateTime()();
  IntColumn get breakMinutes => integer().withDefault(const Constant(0))();
  IntColumn get hourlyWage => integer().withDefault(const Constant(1100))();
  TextColumn get memo => text().withDefault(const Constant(''))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// タスクテーブル（設計書 §5.4, §6.2 tasks + 月間生成・Classroom連携カラム）。
class Tasks extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  DateTimeColumn get dueDate => dateTime().nullable()();
  // high / medium / low
  TextColumn get priority => text().withDefault(const Constant('medium'))();
  // todo / in_progress / done
  TextColumn get status => text().withDefault(const Constant('todo'))();
  TextColumn get category => text().withDefault(const Constant('task'))();
  TextColumn get memo => text().withDefault(const Constant(''))();
  // manual / monthly_template / classroom
  TextColumn get sourceType => text().withDefault(const Constant('manual'))();
  TextColumn get templateId => text().nullable()();
  // 'YYYY-MM'（月間タスクの重複生成防止用）
  TextColumn get targetMonth => text().nullable()();
  TextColumn get classroomItemId => text().nullable()();
  IntColumn get notificationMinutesBefore => integer().nullable()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 月間タスクテンプレートテーブル（設計書 §5.5, §6.2 monthly_templates）。
class MonthlyTemplates extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  // 毎月の期限日（1..31、月末超過時はその月の末日に丸める）
  IntColumn get dayOfMonth => integer().withDefault(const Constant(25))();
  TextColumn get priority => text().withDefault(const Constant('medium'))();
  TextColumn get category => text().withDefault(const Constant('task'))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Google Classroom 課題テーブル（設計書 §5.6, §6.2 classroom_items）。
///
/// Classroom 側の課題情報（読み取り専用）を保持し、
/// Guide 独自の優先度・メモ・完了状態は `Tasks` テーブル側で分離管理する。
class ClassroomItems extends Table {
  TextColumn get id => text()();
  TextColumn get classroomCourseId => text()();
  TextColumn get courseName => text()();
  TextColumn get classroomWorkId => text()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  DateTimeColumn get dueDate => dateTime().nullable()();
  TextColumn get url => text().withDefault(const Constant(''))();
  // NEW / CREATED / TURNED_IN / RETURNED / RECLAIMED_BY_STUDENT / UNKNOWN
  TextColumn get submissionStatus =>
      text().withDefault(const Constant('UNKNOWN'))();
  // active / needs_check（削除・非公開になった課題は削除せず確認状態にする）
  TextColumn get remoteState => text().withDefault(const Constant('active'))();
  DateTimeColumn get lastFetchedAt =>
      dateTime().withDefault(currentDateAndTime)();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 同期キュー（Outbox — 設計書 §7.2, §7.3）。
/// オフライン中の変更を操作単位で保存し、接続復旧後にまとめて送信する。
class SyncOutbox extends Table {
  TextColumn get operationId => text()();
  // events / recurrences / recurrence_exceptions / shifts / tasks / monthly_templates / classroom_items / app_settings
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  // upsert / delete
  TextColumn get operation => text()();
  TextColumn get payloadJson => text()();
  IntColumn get baseVersion => integer().withDefault(const Constant(0))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {operationId};
}

/// 同期競合テーブル（設計書 §7.3：同時編集時に無条件上書きせず保持する）。
class SyncConflicts extends Table {
  TextColumn get id => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get localPayloadJson => text()();
  TextColumn get remotePayloadJson => text()();
  IntColumn get localVersion => integer()();
  IntColumn get remoteVersion => integer()();
  DateTimeColumn get detectedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get resolvedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 同期メタデータテーブル（設計書 §6.2 sync_metadata）。
class SyncMetadatas extends Table {
  TextColumn get id => text()();
  TextColumn get deviceId => text()();
  DateTimeColumn get lastSyncAt => dateTime().nullable()();
  // idle / syncing / offline / error / conflict
  TextColumn get syncStatus => text().withDefault(const Constant('idle'))();
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    AppSettings,
    Events,
    Recurrences,
    RecurrenceExceptions,
    Shifts,
    Tasks,
    MonthlyTemplates,
    ClassroomItems,
    SyncOutbox,
    SyncConflicts,
    SyncMetadatas,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// テスト用（メモリ内DBを差し込む）。
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(events);
            await m.createTable(recurrences);
            await m.createTable(recurrenceExceptions);
            await m.createTable(shifts);
          }
          if (from < 3) {
            await m.createTable(tasks);
            await m.createTable(monthlyTemplates);
          }
          if (from < 4) {
            await m.createTable(classroomItems);
          }
          if (from < 5) {
            await m.createTable(syncOutbox);
            await m.createTable(syncConflicts);
            await m.createTable(syncMetadatas);
          }
        },
      );

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'guide_db');
  }

  // ==================== Settings ====================

  Stream<AppSetting?> watchDefaultSetting() {
    return (select(appSettings)..where((t) => t.id.equals('local_default')))
        .watchSingleOrNull();
  }

  Future<AppSetting> getOrCreateDefaultSetting() async {
    final existing = await (select(appSettings)
          ..where((t) => t.id.equals('local_default')))
        .getSingleOrNull();
    if (existing != null) return existing;

    final now = DateTime.now().toUtc();
    await into(appSettings).insert(
      AppSettingsCompanion.insert(
        id: 'local_default',
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    return (select(appSettings)..where((t) => t.id.equals('local_default')))
        .getSingle();
  }

  Future<void> upsertDefaultSetting({
    String? themeMode,
    bool? notificationEnabled,
    bool? animationEnabled,
  }) async {
    final current = await getOrCreateDefaultSetting();
    final now = DateTime.now().toUtc();
    await (update(appSettings)..where((t) => t.id.equals('local_default')))
        .write(
      AppSettingsCompanion(
        themeMode: themeMode != null ? Value(themeMode) : const Value.absent(),
        notificationEnabled: notificationEnabled != null
            ? Value(notificationEnabled)
            : const Value.absent(),
        animationEnabled: animationEnabled != null
            ? Value(animationEnabled)
            : const Value.absent(),
        version: Value(current.version + 1),
        updatedAt: Value(now),
      ),
    );
  }

  // ==================== Events ====================

  Stream<List<Event>> watchActiveEvents() {
    return (select(events)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.startAt)]))
        .watch();
  }

  Future<void> insertEvent(EventsCompanion entry) {
    return into(events).insert(entry);
  }

  Future<void> updateEvent(String id, EventsCompanion entry) {
    return (update(events)..where((t) => t.id.equals(id))).write(entry);
  }

  Future<void> softDeleteEvent(String id) async {
    final existing = await (select(events)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing == null) return;
    final now = DateTime.now().toUtc();
    await (update(events)..where((t) => t.id.equals(id))).write(
      EventsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
      ),
    );
  }

  // ==================== Recurrences ====================

  Stream<List<Recurrence>> watchActiveRecurrences() {
    return (select(recurrences)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.startTimeMinutes)]))
        .watch();
  }

  Stream<List<RecurrenceException>> watchActiveRecurrenceExceptions() {
    return (select(recurrenceExceptions)..where((t) => t.deletedAt.isNull()))
        .watch();
  }

  Future<void> insertRecurrence(RecurrencesCompanion entry) {
    return into(recurrences).insert(entry);
  }

  Future<void> updateRecurrence(String id, RecurrencesCompanion entry) {
    return (update(recurrences)..where((t) => t.id.equals(id))).write(entry);
  }

  Future<void> softDeleteRecurrence(String id) async {
    final existing = await (select(recurrences)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing == null) return;
    final now = DateTime.now().toUtc();
    await (update(recurrences)..where((t) => t.id.equals(id))).write(
      RecurrencesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
      ),
    );
  }

  Future<void> upsertRecurrenceException(
    RecurrenceExceptionsCompanion entry,
  ) async {
    final existing = await (select(recurrenceExceptions)
          ..where(
            (t) =>
                t.recurrenceId.equals(entry.recurrenceId.value) &
                t.originalDateKey.equals(entry.originalDateKey.value) &
                t.deletedAt.isNull(),
          ))
        .getSingleOrNull();

    final now = DateTime.now().toUtc();
    if (existing == null) {
      await into(recurrenceExceptions).insert(entry);
    } else {
      await (update(recurrenceExceptions)
            ..where((t) => t.id.equals(existing.id)))
          .write(
        entry.copyWith(
          id: const Value.absent(),
          version: Value(existing.version + 1),
          updatedAt: Value(now),
        ),
      );
    }
  }

  Future<void> softDeleteRecurrenceException(String id) async {
    final existing = await (select(recurrenceExceptions)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing == null) return;
    final now = DateTime.now().toUtc();
    await (update(recurrenceExceptions)..where((t) => t.id.equals(id))).write(
      RecurrenceExceptionsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
      ),
    );
  }

  // ==================== Shifts ====================

  Stream<List<Shift>> watchActiveShifts() {
    return (select(shifts)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.startAt)]))
        .watch();
  }

  Future<Shift?> getLatestShift() {
    return (select(shifts)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.startAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<void> insertShift(ShiftsCompanion entry) {
    return into(shifts).insert(entry);
  }

  Future<void> updateShift(String id, ShiftsCompanion entry) {
    return (update(shifts)..where((t) => t.id.equals(id))).write(entry);
  }

  Future<void> softDeleteShift(String id) async {
    final existing = await (select(shifts)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing == null) return;
    final now = DateTime.now().toUtc();
    await (update(shifts)..where((t) => t.id.equals(id))).write(
      ShiftsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
      ),
    );
  }

  // ==================== Tasks ====================

  Stream<List<Task>> watchActiveTasks() {
    return (select(tasks)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.dueDate),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .watch();
  }

  Future<bool> hasGeneratedMonthlyTask({
    required String templateId,
    required String targetMonth,
  }) async {
    final row = await (select(tasks)
          ..where(
            (t) =>
                t.templateId.equals(templateId) &
                t.targetMonth.equals(targetMonth),
          )
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  Future<void> insertTask(TasksCompanion entry) {
    return into(tasks).insert(entry);
  }

  Future<void> updateTask(String id, TasksCompanion entry) {
    return (update(tasks)..where((t) => t.id.equals(id))).write(entry);
  }

  Future<void> softDeleteTask(String id) async {
    final existing = await (select(tasks)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing == null) return;
    final now = DateTime.now().toUtc();
    await (update(tasks)..where((t) => t.id.equals(id))).write(
      TasksCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
      ),
    );
  }

  // ==================== MonthlyTemplates ====================

  Stream<List<MonthlyTemplate>> watchActiveMonthlyTemplates() {
    return (select(monthlyTemplates)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.dayOfMonth)]))
        .watch();
  }

  Future<List<MonthlyTemplate>> getEnabledMonthlyTemplates() {
    return (select(monthlyTemplates)
          ..where((t) => t.deletedAt.isNull() & t.enabled.equals(true))
          ..orderBy([(t) => OrderingTerm.asc(t.dayOfMonth)]))
        .get();
  }

  Future<void> insertMonthlyTemplate(MonthlyTemplatesCompanion entry) {
    return into(monthlyTemplates).insert(entry);
  }

  Future<void> updateMonthlyTemplate(
    String id,
    MonthlyTemplatesCompanion entry,
  ) {
    return (update(monthlyTemplates)..where((t) => t.id.equals(id)))
        .write(entry);
  }

  Future<void> softDeleteMonthlyTemplate(String id) async {
    final existing = await (select(monthlyTemplates)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing == null) return;
    final now = DateTime.now().toUtc();
    await (update(monthlyTemplates)..where((t) => t.id.equals(id))).write(
      MonthlyTemplatesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        version: Value(existing.version + 1),
      ),
    );
  }

  // ==================== ClassroomItems ====================

  Stream<List<ClassroomItem>> watchActiveClassroomItems() {
    return (select(classroomItems)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.dueDate),
            (t) => OrderingTerm.desc(t.lastFetchedAt),
          ]))
        .watch();
  }

  Future<List<ClassroomItem>> getActiveClassroomItems() {
    return (select(classroomItems)..where((t) => t.deletedAt.isNull())).get();
  }

  Future<ClassroomItem?> findClassroomItemByWorkId(String workId) {
    return (select(classroomItems)
          ..where(
            (t) => t.classroomWorkId.equals(workId) & t.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  Future<Task?> findTaskByClassroomItemId(String classroomItemId) {
    return (select(tasks)
          ..where(
            (t) =>
                t.classroomItemId.equals(classroomItemId) &
                t.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  Future<void> insertClassroomItem(ClassroomItemsCompanion entry) {
    return into(classroomItems).insert(entry);
  }

  Future<void> updateClassroomItem(String id, ClassroomItemsCompanion entry) {
    return (update(classroomItems)..where((t) => t.id.equals(id))).write(entry);
  }

  // ==================== Sync Outbox / Conflicts / Metadata ====================

  Stream<List<SyncOutboxData>> watchPendingOutbox() {
    return (select(syncOutbox)
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  Future<List<SyncOutboxData>> getPendingOutbox() {
    return (select(syncOutbox)
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<void> enqueueOutbox(SyncOutboxCompanion entry) {
    return into(syncOutbox).insert(entry);
  }

  Future<void> removeOutboxOperations(List<String> operationIds) async {
    if (operationIds.isEmpty) return;
    await (delete(syncOutbox)
          ..where((t) => t.operationId.isIn(operationIds)))
        .go();
  }

  Future<void> markOutboxRetryFailed(String operationId, String error) async {
    final row = await (select(syncOutbox)
          ..where((t) => t.operationId.equals(operationId)))
        .getSingleOrNull();
    if (row == null) return;
    await (update(syncOutbox)..where((t) => t.operationId.equals(operationId)))
        .write(
      SyncOutboxCompanion(
        retryCount: Value(row.retryCount + 1),
        lastError: Value(error),
      ),
    );
  }

  Stream<List<SyncConflict>> watchUnresolvedConflicts() {
    return (select(syncConflicts)
          ..where((t) => t.resolvedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.detectedAt)]))
        .watch();
  }

  Future<List<SyncConflict>> getUnresolvedConflicts() {
    return (select(syncConflicts)..where((t) => t.resolvedAt.isNull())).get();
  }

  Future<void> insertConflict(SyncConflictsCompanion entry) {
    return into(syncConflicts).insert(entry);
  }

  Future<void> markConflictResolved(String conflictId) {
    return (update(syncConflicts)..where((t) => t.id.equals(conflictId))).write(
      SyncConflictsCompanion(resolvedAt: Value(DateTime.now().toUtc())),
    );
  }

  Stream<SyncMetadata?> watchSyncMetadata() {
    return (select(syncMetadatas)..where((t) => t.id.equals('local_default')))
        .watchSingleOrNull();
  }

  Future<SyncMetadata> getOrCreateSyncMetadata(String defaultDeviceId) async {
    final existing = await (select(syncMetadatas)
          ..where((t) => t.id.equals('local_default')))
        .getSingleOrNull();
    if (existing != null) return existing;

    await into(syncMetadatas).insert(
      SyncMetadatasCompanion.insert(
        id: 'local_default',
        deviceId: defaultDeviceId,
      ),
    );
    return (select(syncMetadatas)..where((t) => t.id.equals('local_default')))
        .getSingle();
  }

  Future<void> updateSyncMetadata({
    DateTime? lastSyncAt,
    String? syncStatus,
    String? lastError,
    bool clearError = false,
  }) {
    return (update(syncMetadatas)..where((t) => t.id.equals('local_default')))
        .write(
      SyncMetadatasCompanion(
        lastSyncAt:
            lastSyncAt != null ? Value(lastSyncAt.toUtc()) : const Value.absent(),
        syncStatus:
            syncStatus != null ? Value(syncStatus) : const Value.absent(),
        lastError: clearError
            ? const Value(null)
            : (lastError != null ? Value(lastError) : const Value.absent()),
      ),
    );
  }
}
