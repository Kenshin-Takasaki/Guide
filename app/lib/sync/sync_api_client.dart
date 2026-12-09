import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'sync_models.dart';

/// クラウド同期エラー。
class SyncApiException implements Exception {
  const SyncApiException(this.message, {this.isOffline = false});
  final String message;
  final bool isOffline;

  @override
  String toString() => message;
}

/// Backend API 同期クライアントの抽象インターフェース（テスト差し替え用）。
abstract interface class SyncApiClient {
  Future<bool> isConfigured();

  Future<SyncBatchResponse> syncBatch({
    required String deviceId,
    required DateTime? since,
    required List<SyncPushOperation> operations,
  });
}

/// Supabase Edge Function `/functions/v1/sync` を呼び出す実装。
///
/// - 設計書 §9 に従い HTTPS を必須とする（http:// は拒否）
/// - 接続先 URL・Anon Key・JWT は `flutter_secure_storage` に安全保存する
class SupabaseSyncApiClient implements SyncApiClient {
  SupabaseSyncApiClient({
    FlutterSecureStorage? storage,
    http.Client? httpClient,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _http = httpClient ?? http.Client();

  final FlutterSecureStorage _storage;
  final http.Client _http;

  static const _envUrl = String.fromEnvironment('SUPABASE_URL');
  static const _envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static const _kUrl = 'guide_supabase_url';
  static const _kAnonKey = 'guide_supabase_anon_key';
  static const _kAccessToken = 'guide_supabase_access_token';
  static const _kRefreshToken = 'guide_supabase_refresh_token';
  static const _kUserEmail = 'guide_supabase_user_email';

  Future<({String url, String anonKey, String email})> getConfig() async {
    final u = await _storage.read(key: _kUrl);
    final k = await _storage.read(key: _kAnonKey);
    final e = await _storage.read(key: _kUserEmail);
    return (
      url: (u != null && u.isNotEmpty) ? u : _envUrl,
      anonKey: (k != null && k.isNotEmpty) ? k : _envAnonKey,
      email: e ?? '',
    );
  }

  Future<void> saveServerConfig({
    required String url,
    required String anonKey,
  }) async {
    final trimmed = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isNotEmpty && !trimmed.startsWith('https://')) {
      throw const SyncApiException(
        'セキュリティ保護のため、接続先 URL は https:// で始まるアドレスを指定してください。',
      );
    }
    await _storage.write(key: _kUrl, value: trimmed);
    await _storage.write(key: _kAnonKey, value: anonKey.trim());
  }

  /// Supabase Auth（メール＋パスワード）で新規登録（サインアップ）を行う。
  ///
  /// メール確認が必要な設定の場合は `needsEmailConfirmation: true` を返す。
  Future<({bool needsEmailConfirmation})> signUpWithPassword({
    required String email,
    required String password,
  }) async {
    final cfg = await getConfig();
    _ensureHttpsConfig(cfg.url, cfg.anonKey);

    final uri = Uri.parse('${cfg.url}/auth/v1/signup');
    try {
      final res = await _http.post(
        uri,
        headers: {
          'apikey': cfg.anonKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
        }),
      );
      final bodyMap = _tryDecodeJson(res.body);
      if (res.statusCode != 200 && res.statusCode != 201) {
        throw SyncApiException(_formatAuthError(res.statusCode, bodyMap));
      }

      final access = bodyMap['access_token'] as String?;
      final refresh = bodyMap['refresh_token'] as String?;
      await _storage.write(key: _kUserEmail, value: email.trim());
      if (access != null && access.isNotEmpty) {
        await _storage.write(key: _kAccessToken, value: access);
        if (refresh != null && refresh.isNotEmpty) {
          await _storage.write(key: _kRefreshToken, value: refresh);
        }
        return (needsEmailConfirmation: false);
      }
      return (needsEmailConfirmation: true);
    } on SocketException {
      throw const SyncApiException(
        'インターネットに接続できませんでした。接続状態を確認してください。',
        isOffline: true,
      );
    }
  }

  /// Supabase Auth（メール＋パスワード）でサインインし JWT を安全保存する。
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final cfg = await getConfig();
    _ensureHttpsConfig(cfg.url, cfg.anonKey);

    final uri = Uri.parse('${cfg.url}/auth/v1/token?grant_type=password');
    try {
      final res = await _http.post(
        uri,
        headers: {
          'apikey': cfg.anonKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
        }),
      );
      final json = _tryDecodeJson(res.body);
      if (res.statusCode != 200) {
        throw SyncApiException(_formatAuthError(res.statusCode, json));
      }
      final access = json['access_token'] as String?;
      final refresh = json['refresh_token'] as String?;
      if (access == null || access.isEmpty) {
        throw const SyncApiException('認証トークンを取得できませんでした。');
      }
      await _storage.write(key: _kAccessToken, value: access);
      if (refresh != null && refresh.isNotEmpty) {
        await _storage.write(key: _kRefreshToken, value: refresh);
      }
      await _storage.write(key: _kUserEmail, value: email.trim());
    } on SocketException {
      throw const SyncApiException(
        'インターネットに接続できませんでした。接続状態を確認してください。',
        isOffline: true,
      );
    }
  }

  Map<String, dynamic> _tryDecodeJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } catch (_) {
      return const {};
    }
  }

  String _formatAuthError(int statusCode, Map<String, dynamic> body) {
    final code = (body['error_code'] ?? body['error'] ?? '').toString();
    final msg = (body['msg'] ?? body['error_description'] ?? body['message'] ?? '')
        .toString();
    final lower = '$code $msg'.toLowerCase();

    if (lower.contains('invalid api key') || statusCode == 401) {
      return 'Anon Key（Publishable Key）が正しくありません。Supabase の API Keys をご確認ください。';
    }
    if (lower.contains('email_not_confirmed') ||
        lower.contains('email not confirmed')) {
      return 'メールアドレスの確認が完了していません。届いた確認メールのリンクを開くか、Supabase の Authentication → Providers → Email で「Confirm email」をオフにしてください。';
    }
    if (lower.contains('invalid_credentials') ||
        lower.contains('invalid login credentials')) {
      return 'メールアドレスまたはパスワードが一致しません。初回は上の「新規登録」に切り替えてユーザーを作成してください。';
    }
    if (lower.contains('user_already_exists') ||
        lower.contains('already registered')) {
      return 'このメールアドレスはすでに登録されています。「ログイン」に切り替えてサインインしてください。';
    }
    if (lower.contains('weak_password') || lower.contains('at least')) {
      return 'パスワードは6文字以上で入力してください。';
    }
    return '認証に失敗しました（HTTP $statusCode${msg.isNotEmpty ? '：$msg' : ''}）。';
  }

  Future<void> signOut() async {
    await _storage.delete(key: _kAccessToken);
    await _storage.delete(key: _kRefreshToken);
    await _storage.delete(key: _kUserEmail);
  }

  @override
  Future<bool> isConfigured() async {
    try {
      final cfg = await getConfig();
      final token = await _storage.read(key: _kAccessToken);
      return cfg.url.startsWith('https://') &&
          cfg.anonKey.isNotEmpty &&
          token != null &&
          token.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<SyncBatchResponse> syncBatch({
    required String deviceId,
    required DateTime? since,
    required List<SyncPushOperation> operations,
  }) async {
    final cfg = await getConfig();
    _ensureHttpsConfig(cfg.url, cfg.anonKey);

    final token = await _storage.read(key: _kAccessToken);
    if (token == null || token.isEmpty) {
      throw const SyncApiException(
        'クラウド同期にはサインインが必要です。設定画面からサインインしてください。',
      );
    }

    final uri = Uri.parse('${cfg.url}/functions/v1/sync');
    try {
      final res = await _http.post(
        uri,
        headers: {
          'Authorization': 'Bearer $token',
          'apikey': cfg.anonKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'device_id': deviceId,
          'since': since?.toUtc().toIso8601String(),
          'operations': operations.map((o) => o.toJson()).toList(),
        }),
      );

      if (res.statusCode == 401) {
        throw const SyncApiException(
          'クラウドの認証期限が切れました。設定画面から再度サインインしてください。',
        );
      }
      if (res.statusCode != 200) {
        throw SyncApiException(
          'クラウド同期に失敗しました（HTTP ${res.statusCode}）。ローカルデータは安全に保持されています。',
        );
      }

      final json = jsonDecode(res.body) as Map<String, dynamic>;
      return SyncBatchResponse.fromJson(json);
    } on SocketException {
      throw const SyncApiException(
        'オフラインのためクラウド同期を保留しました。接続復帰後に自動再試行できます。',
        isOffline: true,
      );
    }
  }

  void _ensureHttpsConfig(String url, String anonKey) {
    if (!url.startsWith('https://') || anonKey.isEmpty) {
      throw const SyncApiException(
        'Supabase の接続設定（HTTPS URL・Anon Key）が未設定です。設定画面から入力してください。',
      );
    }
  }
}
