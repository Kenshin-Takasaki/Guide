import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/// Google OAuth 認証エラー（原因と対処法を日本語で保持する）。
class GoogleAuthException implements Exception {
  const GoogleAuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Windows デスクトップ向け Google OAuth 2.0（PKCE + ループバックサーバー）。
///
/// - 最小権限（読み取り専用）のスコープのみを要求する（設計書 §5.6, §9）
/// - トークンは `flutter_secure_storage`（Windows DPAPI）へ保存し、ログには出力しない
class GoogleOAuthService {
  GoogleOAuthService({
    FlutterSecureStorage? storage,
    http.Client? httpClient,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _http = httpClient ?? http.Client();

  final FlutterSecureStorage _storage;
  final http.Client _http;

  /// `--dart-define=GOOGLE_OAUTH_CLIENT_ID=...` による事前注入に対応。
  static const String _envClientId =
      String.fromEnvironment('GOOGLE_OAUTH_CLIENT_ID');
  static const String _envClientSecret =
      String.fromEnvironment('GOOGLE_OAUTH_CLIENT_SECRET');

  static const _kClientId = 'guide_google_client_id';
  static const _kClientSecret = 'guide_google_client_secret';
  static const _kAccessToken = 'guide_google_access_token';
  static const _kRefreshToken = 'guide_google_refresh_token';
  static const _kExpiresAt = 'guide_google_expires_at';

  /// 読み取り専用の最小権限スコープ（設計書 §5.6, ADR-0004）。
  static const List<String> scopes = [
    'https://www.googleapis.com/auth/classroom.courses.readonly',
    'https://www.googleapis.com/auth/classroom.coursework.me.readonly',
  ];

  static final Uri _authEndpoint =
      Uri.parse('https://accounts.google.com/o/oauth2/v2/auth');
  static final Uri _tokenEndpoint =
      Uri.parse('https://oauth2.googleapis.com/token');

  /// 保存済みまたは環境指定の OAuth クライアント設定を取得する。
  Future<({String clientId, String clientSecret})> getClientConfig() async {
    final storedId = await _storage.read(key: _kClientId);
    final storedSecret = await _storage.read(key: _kClientSecret);
    return (
      clientId: (storedId != null && storedId.isNotEmpty)
          ? storedId
          : _envClientId,
      clientSecret: (storedSecret != null && storedSecret.isNotEmpty)
          ? storedSecret
          : _envClientSecret,
    );
  }

  /// OAuth クライアント設定を安全な領域に保存する。
  Future<void> saveClientConfig({
    required String clientId,
    String clientSecret = '',
  }) async {
    await _storage.write(key: _kClientId, value: clientId.trim());
    await _storage.write(key: _kClientSecret, value: clientSecret.trim());
  }

  /// 接続済み（有効なアクセストークンまたは更新トークンを保持）かどうか。
  Future<bool> isConnected() async {
    final access = await _storage.read(key: _kAccessToken);
    final refresh = await _storage.read(key: _kRefreshToken);
    return (access != null && access.isNotEmpty) ||
        (refresh != null && refresh.isNotEmpty);
  }

  /// ブラウザを開いて Google OAuth 2.0（PKCE）認証を実行する。
  Future<void> signIn() async {
    final config = await getClientConfig();
    if (config.clientId.isEmpty) {
      throw const GoogleAuthException(
        'Google OAuth クライアント ID が未設定です。「接続設定」からデスクトップアプリ用のクライアント ID を入力してください。',
      );
    }

    final codeVerifier = _randomBase64Url(64);
    final codeChallenge = base64UrlEncode(
      sha256.convert(utf8.encode(codeVerifier)).bytes,
    ).replaceAll('=', '');
    final state = _randomBase64Url(24);

    // ループバック（127.0.0.1 の空きポート）で一時サーバーを起動
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirectUri = 'http://127.0.0.1:${server.port}/callback';

    try {
      final authUri = _authEndpoint.replace(
        queryParameters: {
          'client_id': config.clientId,
          'redirect_uri': redirectUri,
          'response_type': 'code',
          'scope': scopes.join(' '),
          'code_challenge': codeChallenge,
          'code_challenge_method': 'S256',
          'state': state,
          'access_type': 'offline',
          'prompt': 'consent',
        },
      );

      final launched = await launchUrl(
        authUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw const GoogleAuthException(
          'ブラウザを起動できませんでした。既定のブラウザ設定を確認してください。',
        );
      }

      // コールバック待機（最大3分）
      final request = await server.first.timeout(
        const Duration(minutes: 3),
        onTimeout: () => throw const GoogleAuthException(
          'Google 認証がタイムアウトしました。もう一度お試しください。',
        ),
      );

      final params = request.uri.queryParameters;
      final error = params['error'];
      final returnedState = params['state'];
      final code = params['code'];

      if (error != null) {
        await _writeHtmlResponse(
          request.response,
          title: '認証が完了しませんでした',
          body: 'このタブを閉じて Guide に戻ってください。',
        );
        if (error == 'access_denied' || error == 'admin_policy_enforced') {
          throw const GoogleAuthException(
            '学校アカウントの管理者ポリシー、または権限の拒否により接続できませんでした。学校の Google Workspace で外部アプリの Classroom 接続が許可されているかご確認ください。',
          );
        }
        throw GoogleAuthException('Google 認証でエラーが発生しました（$error）。');
      }

      if (returnedState != state || code == null || code.isEmpty) {
        await _writeHtmlResponse(
          request.response,
          title: '認証情報が一致しません',
          body: 'このタブを閉じて Guide からもう一度お試しください。',
        );
        throw const GoogleAuthException('認証応答の検証に失敗しました。もう一度お試しください。');
      }

      await _writeHtmlResponse(
        request.response,
        title: 'Google 認証が完了しました',
        body: 'このタブを閉じて Guide に戻ってください。',
      );

      await _exchangeCodeForTokens(
        code: code,
        codeVerifier: codeVerifier,
        redirectUri: redirectUri,
        clientId: config.clientId,
        clientSecret: config.clientSecret,
      );
    } finally {
      await server.close(force: true);
    }
  }

  /// 有効なアクセストークンを返す（期限切れが近ければ自動更新）。
  Future<String> getValidAccessToken() async {
    final accessToken = await _storage.read(key: _kAccessToken);
    final expiresAtStr = await _storage.read(key: _kExpiresAt);

    if (accessToken != null &&
        accessToken.isNotEmpty &&
        expiresAtStr != null) {
      final expiresAt = DateTime.tryParse(expiresAtStr);
      if (expiresAt != null &&
          expiresAt.isAfter(DateTime.now().toUtc().add(const Duration(minutes: 2)))) {
        return accessToken;
      }
    }

    final refreshToken = await _storage.read(key: _kRefreshToken);
    if (refreshToken == null || refreshToken.isEmpty) {
      throw const GoogleAuthException(
        'Google アカウントの認証期限が切れました。もう一度接続してください。',
      );
    }

    final config = await getClientConfig();
    if (config.clientId.isEmpty) {
      throw const GoogleAuthException('Google OAuth クライアント ID が未設定です。');
    }

    final body = <String, String>{
      'client_id': config.clientId,
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
      if (config.clientSecret.isNotEmpty) 'client_secret': config.clientSecret,
    };

    final response = await _http.post(_tokenEndpoint, body: body);
    if (response.statusCode != 200) {
      throw const GoogleAuthException(
        '認証トークンの更新に失敗しました（テスト公開アプリの場合は7日で失効します）。もう一度 Google アカウントで接続してください。',
      );
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final newAccess = json['access_token'] as String?;
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
    if (newAccess == null || newAccess.isEmpty) {
      throw const GoogleAuthException('認証トークンの取得に失敗しました。もう一度接続してください。');
    }

    final newExpiresAt =
        DateTime.now().toUtc().add(Duration(seconds: expiresIn));
    await _storage.write(key: _kAccessToken, value: newAccess);
    await _storage.write(
      key: _kExpiresAt,
      value: newExpiresAt.toIso8601String(),
    );
    return newAccess;
  }

  /// 保存済みトークンをすべて削除して連携を解除する（ローカルの課題データは削除しない）。
  Future<void> signOut() async {
    await _storage.delete(key: _kAccessToken);
    await _storage.delete(key: _kRefreshToken);
    await _storage.delete(key: _kExpiresAt);
  }

  Future<void> _exchangeCodeForTokens({
    required String code,
    required String codeVerifier,
    required String redirectUri,
    required String clientId,
    required String clientSecret,
  }) async {
    final body = <String, String>{
      'client_id': clientId,
      'code': code,
      'code_verifier': codeVerifier,
      'grant_type': 'authorization_code',
      'redirect_uri': redirectUri,
      if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
    };

    final response = await _http.post(_tokenEndpoint, body: body);
    if (response.statusCode != 200) {
      throw const GoogleAuthException(
        'Google からのトークン取得に失敗しました。クライアント ID / シークレットとリダイレクト設定をご確認ください。',
      );
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final accessToken = json['access_token'] as String?;
    final refreshToken = json['refresh_token'] as String?;
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;

    if (accessToken == null || accessToken.isEmpty) {
      throw const GoogleAuthException('アクセストークンを取得できませんでした。');
    }

    final expiresAt = DateTime.now().toUtc().add(Duration(seconds: expiresIn));
    await _storage.write(key: _kAccessToken, value: accessToken);
    await _storage.write(key: _kExpiresAt, value: expiresAt.toIso8601String());
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _storage.write(key: _kRefreshToken, value: refreshToken);
    }
  }

  Future<void> _writeHtmlResponse(
    HttpResponse response, {
    required String title,
    required String body,
  }) async {
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.html;
    response.write('''
<!DOCTYPE html>
<html lang="ja">
<head><meta charset="utf-8"><title>Guide - $title</title></head>
<body style="font-family:'Yu Gothic UI',sans-serif;padding:40px;text-align:center;">
  <h2>$title</h2>
  <p>$body</p>
</body>
</html>
''');
    await response.close();
  }

  String _randomBase64Url(int length) {
    final rand = Random.secure();
    final bytes = List<int>.generate(length, (_) => rand.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}
