import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../integrations/classroom/classroom_api_client.dart';
import '../../../integrations/classroom/google_oauth_service.dart';
import '../../settings/presentation/settings_controller.dart';
import '../data/classroom_repository.dart';
import '../domain/classroom_assignment.dart';

final googleOAuthServiceProvider = Provider<GoogleOAuthService>((ref) {
  return GoogleOAuthService();
});

final classroomApiClientProvider = Provider<ClassroomApiClient>((ref) {
  return HttpClassroomApiClient();
});

final classroomRepositoryProvider = Provider<ClassroomRepository>((ref) {
  return ClassroomRepository(ref.watch(appDatabaseProvider));
});

final classroomItemsStreamProvider =
    StreamProvider<List<ClassroomAssignment>>((ref) {
  return ref.watch(classroomRepositoryProvider).watchAll();
});

@immutable
class ClassroomSyncState {
  const ClassroomSyncState({
    this.isConnected = false,
    this.isSyncing = false,
    this.errorMessage,
    this.lastSummaryMessage,
    this.lastSyncedAt,
  });

  final bool isConnected;
  final bool isSyncing;
  final String? errorMessage;
  final String? lastSummaryMessage;
  final DateTime? lastSyncedAt;

  ClassroomSyncState copyWith({
    bool? isConnected,
    bool? isSyncing,
    String? errorMessage,
    bool clearError = false,
    String? lastSummaryMessage,
    DateTime? lastSyncedAt,
  }) {
    return ClassroomSyncState(
      isConnected: isConnected ?? this.isConnected,
      isSyncing: isSyncing ?? this.isSyncing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastSummaryMessage: lastSummaryMessage ?? this.lastSummaryMessage,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }
}

class ClassroomSyncController extends Notifier<ClassroomSyncState> {
  @override
  ClassroomSyncState build() {
    _checkConnection();
    return const ClassroomSyncState();
  }

  Future<void> _checkConnection() async {
    try {
      final connected = await ref.read(googleOAuthServiceProvider).isConnected();
      state = state.copyWith(isConnected: connected);
    } catch (_) {
      // テスト環境等で SecureStorage が使えない場合は未接続のまま安全に扱う
    }
  }

  Future<bool> connectAndSync() async {
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      await ref.read(googleOAuthServiceProvider).signIn();
      state = state.copyWith(isConnected: true);
      return await syncNow();
    } on GoogleAuthException catch (e) {
      state = state.copyWith(isSyncing: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isSyncing: false,
        errorMessage: 'Google アカウントとの接続に失敗しました。時間をおいて再度お試しください。',
      );
      return false;
    }
  }

  Future<bool> syncNow() async {
    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      final token =
          await ref.read(googleOAuthServiceProvider).getValidAccessToken();
      final payloads =
          await ref.read(classroomApiClientProvider).fetchAllAssignments(token);
      final summary =
          await ref.read(classroomRepositoryProvider).syncFromPayloads(payloads);

      final msg =
          '課題を更新しました（新規 ${summary.added}件 / 更新 ${summary.updated}件${summary.markedNeedsCheck > 0 ? ' / 要確認 ${summary.markedNeedsCheck}件' : ''}）。';
      state = state.copyWith(
        isConnected: true,
        isSyncing: false,
        lastSummaryMessage: msg,
        lastSyncedAt: DateTime.now(),
      );
      return true;
    } on GoogleAuthException catch (e) {
      state = state.copyWith(isSyncing: false, errorMessage: e.message);
      return false;
    } on ClassroomApiException catch (e) {
      state = state.copyWith(isSyncing: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isSyncing: false,
        errorMessage: '課題の取得中にエラーが発生しました。保存済みの課題データはそのまま保持されています。',
      );
      return false;
    }
  }

  /// 自動取得（接続済みかつ前回取得から30分以上経過している場合のみ）。
  Future<void> syncIfStale() async {
    if (!state.isConnected || state.isSyncing) return;
    final last = state.lastSyncedAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 30)) {
      return;
    }
    await syncNow();
  }

  Future<void> disconnect() async {
    await ref.read(googleOAuthServiceProvider).signOut();
    state = const ClassroomSyncState(
      isConnected: false,
      lastSummaryMessage: 'Google Classroom の連携を解除しました。保存済みの課題は残っています。',
    );
  }
}

final classroomSyncControllerProvider =
    NotifierProvider<ClassroomSyncController, ClassroomSyncState>(
  ClassroomSyncController.new,
);
