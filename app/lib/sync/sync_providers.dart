import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/app_database.dart';
import '../features/settings/presentation/settings_controller.dart';
import 'sync_api_client.dart';
import 'sync_engine.dart';

final supabaseSyncApiClientProvider = Provider<SupabaseSyncApiClient>((ref) {
  return SupabaseSyncApiClient();
});

final syncApiClientProvider = Provider<SyncApiClient>((ref) {
  return ref.watch(supabaseSyncApiClientProvider);
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  return SyncEngine(
    db: ref.watch(appDatabaseProvider),
    apiClient: ref.watch(syncApiClientProvider),
  );
});

final pendingOutboxProvider = StreamProvider<List<SyncOutboxData>>((ref) {
  return ref.watch(appDatabaseProvider).watchPendingOutbox();
});

final unresolvedConflictsProvider = StreamProvider<List<SyncConflict>>((ref) {
  return ref.watch(appDatabaseProvider).watchUnresolvedConflicts();
});

final syncMetadataProvider = StreamProvider<SyncMetadata?>((ref) {
  return ref.watch(appDatabaseProvider).watchSyncMetadata();
});

@immutable
class SyncUiState {
  const SyncUiState({
    this.isConfigured = false,
    this.isSyncing = false,
    this.lastMessage,
    this.errorMessage,
  });

  final bool isConfigured;
  final bool isSyncing;
  final String? lastMessage;
  final String? errorMessage;

  SyncUiState copyWith({
    bool? isConfigured,
    bool? isSyncing,
    String? lastMessage,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SyncUiState(
      isConfigured: isConfigured ?? this.isConfigured,
      isSyncing: isSyncing ?? this.isSyncing,
      lastMessage: lastMessage ?? this.lastMessage,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class SyncController extends Notifier<SyncUiState> {
  @override
  SyncUiState build() {
    _checkConfig();
    return const SyncUiState();
  }

  Future<void> _checkConfig() async {
    final ok = await ref.read(syncApiClientProvider).isConfigured();
    state = state.copyWith(isConfigured: ok);
  }

  Future<void> refreshConfigState() => _checkConfig();

  Future<bool> syncNow() async {
    if (state.isSyncing) return false;
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      final result = await ref.read(syncEngineProvider).syncNow();
      state = state.copyWith(
        isConfigured: true,
        isSyncing: false,
        lastMessage:
            '同期が完了しました（送信 ${result.pushedCount}件 / 受信 ${result.pulledCount}件${result.conflictCount > 0 ? ' / 競合 ${result.conflictCount}件' : ''}）。',
      );
      return true;
    } on SyncApiException catch (e) {
      state = state.copyWith(isSyncing: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isSyncing: false,
        errorMessage: '同期に失敗しました。時間をおいて再度お試しください。',
      );
      return false;
    }
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncUiState>(
  SyncController.new,
);
