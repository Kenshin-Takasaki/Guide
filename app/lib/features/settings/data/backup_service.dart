import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../data/local/app_database.dart';

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;

  @override
  String toString() => message;
}

class RestoreSummary {
  const RestoreSummary({
    required this.events,
    required this.recurrences,
    required this.shifts,
    required this.tasks,
    required this.templates,
  });

  final int events;
  final int recurrences;
  final int shifts;
  final int tasks;
  final int templates;

  int get total => events + recurrences + shifts + tasks + templates;
}

/// ローカル SQLite 全データの JSON バックアップ＆復元サービス（設計書 §9, §12, §13）。
class BackupService {
  BackupService(this._db);

  final AppDatabase _db;
  static const int formatVersion = 1;

  /// 全データを JSON 文字列へシリアライズする。
  Future<String> exportToJson() async {
    final events = await _db.select(_db.events).get();
    final recurrences = await _db.select(_db.recurrences).get();
    final exceptions = await _db.select(_db.recurrenceExceptions).get();
    final shifts = await _db.select(_db.shifts).get();
    final tasks = await _db.select(_db.tasks).get();
    final templates = await _db.select(_db.monthlyTemplates).get();
    final classroom = await _db.select(_db.classroomItems).get();
    final settings = await _db.select(_db.appSettings).get();

    final payload = {
      'app': 'Guide',
      'format_version': formatVersion,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'data': {
        'events': events.map((e) => e.toJson()).toList(),
        'recurrences': recurrences.map((e) => e.toJson()).toList(),
        'recurrence_exceptions': exceptions.map((e) => e.toJson()).toList(),
        'shifts': shifts.map((e) => e.toJson()).toList(),
        'tasks': tasks.map((e) => e.toJson()).toList(),
        'monthly_templates': templates.map((e) => e.toJson()).toList(),
        'classroom_items': classroom.map((e) => e.toJson()).toList(),
        'app_settings': settings.map((e) => e.toJson()).toList(),
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// バックアップファイルを Documents/Guide_Backups/ へ保存してパスを返す。
  Future<File> saveBackupFile() async {
    final dir = await getBackupDirectory();
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    final file = File(p.join(dir.path, 'guide_backup_$stamp.json'));
    final json = await exportToJson();
    return file.writeAsString(json, flush: true);
  }

  Future<Directory> getBackupDirectory() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'Guide_Backups'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 保存済みバックアップファイル一覧（新しい順）を返す。
  Future<List<File>> listBackupFiles() async {
    final dir = await getBackupDirectory();
    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.json'))
        .cast<File>()
        .toList();
    files.sort(
      (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
    );
    return files;
  }

  /// JSON 文字列からデータを安全に復元する（形式不正時は既存データを壊さない）。
  Future<RestoreSummary> restoreFromJson(String rawJson) async {
    Map<String, dynamic> root;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) {
        throw const BackupException('バックアップファイルの形式が正しくありません。');
      }
      root = decoded;
    } catch (_) {
      throw const BackupException('JSON の読み込みに失敗しました。ファイルが破損している可能性があります。');
    }

    if (root['app'] != 'Guide' || root['data'] is! Map<String, dynamic>) {
      throw const BackupException('Guide のバックアップファイルではありません。');
    }

    final data = root['data'] as Map<String, dynamic>;
    var eventCount = 0;
    var recCount = 0;
    var shiftCount = 0;
    var taskCount = 0;
    var tplCount = 0;

    await _db.transaction(() async {
      for (final m in _asMapList(data['events'])) {
        await _db.into(_db.events).insertOnConflictUpdate(
              Event.fromJson(m).toCompanion(true),
            );
        eventCount++;
      }
      for (final m in _asMapList(data['recurrences'])) {
        await _db.into(_db.recurrences).insertOnConflictUpdate(
              Recurrence.fromJson(m).toCompanion(true),
            );
        recCount++;
      }
      for (final m in _asMapList(data['recurrence_exceptions'])) {
        await _db.into(_db.recurrenceExceptions).insertOnConflictUpdate(
              RecurrenceException.fromJson(m).toCompanion(true),
            );
      }
      for (final m in _asMapList(data['shifts'])) {
        await _db.into(_db.shifts).insertOnConflictUpdate(
              Shift.fromJson(m).toCompanion(true),
            );
        shiftCount++;
      }
      for (final m in _asMapList(data['tasks'])) {
        await _db.into(_db.tasks).insertOnConflictUpdate(
              Task.fromJson(m).toCompanion(true),
            );
        taskCount++;
      }
      for (final m in _asMapList(data['monthly_templates'])) {
        await _db.into(_db.monthlyTemplates).insertOnConflictUpdate(
              MonthlyTemplate.fromJson(m).toCompanion(true),
            );
        tplCount++;
      }
      for (final m in _asMapList(data['classroom_items'])) {
        await _db.into(_db.classroomItems).insertOnConflictUpdate(
              ClassroomItem.fromJson(m).toCompanion(true),
            );
      }
      for (final m in _asMapList(data['app_settings'])) {
        await _db.into(_db.appSettings).insertOnConflictUpdate(
              AppSetting.fromJson(m).toCompanion(true),
            );
      }
    });

    return RestoreSummary(
      events: eventCount,
      recurrences: recCount,
      shifts: shiftCount,
      tasks: taskCount,
      templates: tplCount,
    );
  }

  List<Map<String, dynamic>> _asMapList(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList(growable: false);
  }
}
