import 'package:flutter/foundation.dart';

/// サーバーへ送信する単一の同期操作。
@immutable
class SyncPushOperation {
  const SyncPushOperation({
    required this.operationId,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.baseVersion,
    required this.payload,
  });

  final String operationId;
  final String entityType;
  final String entityId;
  final String operation; // 'upsert' | 'delete'
  final int baseVersion;
  final Map<String, dynamic> payload;

  Map<String, dynamic> toJson() => {
        'operation_id': operationId,
        'entity_type': entityType,
        'entity_id': entityId,
        'operation': operation,
        'base_version': baseVersion,
        'payload': payload,
      };
}

/// サーバーから返却された競合情報。
@immutable
class SyncRemoteConflict {
  const SyncRemoteConflict({
    required this.operationId,
    required this.entityType,
    required this.entityId,
    required this.localVersion,
    required this.remoteVersion,
    required this.localPayload,
    required this.remotePayload,
  });

  final String operationId;
  final String entityType;
  final String entityId;
  final int localVersion;
  final int remoteVersion;
  final Map<String, dynamic> localPayload;
  final Map<String, dynamic> remotePayload;

  factory SyncRemoteConflict.fromJson(Map<String, dynamic> json) {
    return SyncRemoteConflict(
      operationId: json['operation_id'] as String,
      entityType: json['entity_type'] as String,
      entityId: json['entity_id'] as String,
      localVersion: (json['local_version'] as num).toInt(),
      remoteVersion: (json['remote_version'] as num).toInt(),
      localPayload: Map<String, dynamic>.from(
        (json['local_payload'] as Map?) ?? const {},
      ),
      remotePayload: Map<String, dynamic>.from(
        (json['remote_payload'] as Map?) ?? const {},
      ),
    );
  }
}

/// Backend API `/sync` のレスポンス。
@immutable
class SyncBatchResponse {
  const SyncBatchResponse({
    required this.serverTime,
    required this.appliedOperationIds,
    required this.conflicts,
    required this.changes,
  });

  final DateTime serverTime;
  final List<String> appliedOperationIds;
  final List<SyncRemoteConflict> conflicts;
  final Map<String, List<Map<String, dynamic>>> changes;

  factory SyncBatchResponse.fromJson(Map<String, dynamic> json) {
    final rawChanges = (json['changes'] as Map<String, dynamic>?) ?? const {};
    final parsedChanges = <String, List<Map<String, dynamic>>>{};
    for (final entry in rawChanges.entries) {
      final list = (entry.value as List<dynamic>? ?? const [])
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList(growable: false);
      parsedChanges[entry.key] = list;
    }

    return SyncBatchResponse(
      serverTime: DateTime.parse(json['server_time'] as String).toUtc(),
      appliedOperationIds: (json['applied_operation_ids'] as List<dynamic>? ??
              const [])
          .map((e) => e.toString())
          .toList(growable: false),
      conflicts: (json['conflicts'] as List<dynamic>? ?? const [])
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => SyncRemoteConflict.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false),
      changes: parsedChanges,
    );
  }
}

/// 同期実行結果のサマリー。
@immutable
class SyncRunResult {
  const SyncRunResult({
    required this.pushedCount,
    required this.pulledCount,
    required this.conflictCount,
    required this.syncedAt,
  });

  final int pushedCount;
  final int pulledCount;
  final int conflictCount;
  final DateTime syncedAt;
}
