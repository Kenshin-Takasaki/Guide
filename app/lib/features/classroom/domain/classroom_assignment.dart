import 'package:flutter/foundation.dart';

/// Google Classroom 上の提出状態（設計書 §5.6）。
enum ClassroomSubmissionStatus {
  newItem('NEW', '未提出'),
  created('CREATED', '未提出'),
  turnedIn('TURNED_IN', '提出済み'),
  returned('RETURNED', '返却済み'),
  reclaimedByStudent('RECLAIMED_BY_STUDENT', '提出取り消し'),
  unknown('UNKNOWN', '不明');

  const ClassroomSubmissionStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  bool get isSubmitted =>
      this == ClassroomSubmissionStatus.turnedIn ||
      this == ClassroomSubmissionStatus.returned;

  static ClassroomSubmissionStatus fromApi(String? value) {
    return ClassroomSubmissionStatus.values.firstWhere(
      (e) => e.apiValue == value,
      orElse: () => ClassroomSubmissionStatus.unknown,
    );
  }
}

/// Classroom 側の公開状態。
/// 削除・非公開になった課題は自動削除せず `needsCheck`（要確認）にする。
enum ClassroomRemoteState {
  active('active', '有効'),
  needsCheck('needs_check', '要確認');

  const ClassroomRemoteState(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static ClassroomRemoteState fromStorageKey(String key) {
    return ClassroomRemoteState.values.firstWhere(
      (e) => e.storageKey == key,
      orElse: () => ClassroomRemoteState.active,
    );
  }
}

/// ローカルDBに保持する Classroom 課題エンティティ。
@immutable
class ClassroomAssignment {
  const ClassroomAssignment({
    required this.id,
    required this.courseId,
    required this.courseName,
    required this.workId,
    required this.title,
    this.description = '',
    this.dueDate,
    this.url = '',
    this.submissionStatus = ClassroomSubmissionStatus.unknown,
    this.remoteState = ClassroomRemoteState.active,
    required this.lastFetchedAt,
    this.version = 1,
  });

  final String id;
  final String courseId;
  final String courseName;
  final String workId;
  final String title;
  final String description;
  final DateTime? dueDate;
  final String url;
  final ClassroomSubmissionStatus submissionStatus;
  final ClassroomRemoteState remoteState;
  final DateTime lastFetchedAt;
  final int version;

  bool get needsCheck => remoteState == ClassroomRemoteState.needsCheck;
}

/// Google Classroom API から取得した生データ（同期処理の入力）。
@immutable
class ClassroomRemotePayload {
  const ClassroomRemotePayload({
    required this.courseId,
    required this.courseName,
    required this.workId,
    required this.title,
    this.description = '',
    this.dueDate,
    this.url = '',
    this.submissionStatus = ClassroomSubmissionStatus.unknown,
  });

  final String courseId;
  final String courseName;
  final String workId;
  final String title;
  final String description;
  final DateTime? dueDate;
  final String url;
  final ClassroomSubmissionStatus submissionStatus;
}
