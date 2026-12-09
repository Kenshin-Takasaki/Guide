import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Windows デスクトップ通知サービス（設計書 §5.3, §5.4, §10）。
///
/// 通知設定が失敗してもアプリ本体をクラッシュさせず、安全にフォールバックする。
class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  bool _tzInitialized = false;

  static const _windowsSettings = WindowsInitializationSettings(
    appName: 'Guide',
    appUserModelId: 'App.Guide.Desktop',
    guid: 'b5a8d1a4-6f9c-4e68-9c6b-8b0d3e7a4f12',
  );

  static const _notificationDetails = NotificationDetails(
    windows: WindowsNotificationDetails(),
  );

  /// プラグインとタイムゾーンを初期化する。
  Future<bool> initialize() async {
    if (_initialized) return true;
    try {
      if (!_tzInitialized) {
        tz_data.initializeTimeZones();
        tz.setLocalLocation(tz.getLocation('Asia/Tokyo'));
        _tzInitialized = true;
      }
      final ok = await _plugin.initialize(
        settings: const InitializationSettings(windows: _windowsSettings),
      );
      _initialized = ok ?? true;
      return _initialized;
    } catch (e) {
      debugPrint('NotificationService.initialize failed: $e');
      return false;
    }
  }

  /// 文字列IDから安定した31bit正の整数通知IDを作る。
  int _stableId(String key) => key.hashCode & 0x7FFFFFFF;

  /// 指定時刻にリマインダー通知を予約する。
  Future<bool> scheduleReminder({
    required String itemId,
    required String title,
    required String body,
    required DateTime notifyAt,
    required bool enabled,
  }) async {
    if (!enabled) {
      await cancelReminder(itemId);
      return false;
    }
    if (!notifyAt.isAfter(DateTime.now())) {
      return false;
    }
    try {
      final ready = await initialize();
      if (!ready) return false;
      final scheduled = tz.TZDateTime.from(notifyAt, tz.local);
      await _plugin.zonedSchedule(
        id: _stableId(itemId),
        title: title,
        body: body,
        scheduledDate: scheduled,
        notificationDetails: _notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return true;
    } catch (e) {
      debugPrint('NotificationService.scheduleReminder failed: $e');
      return false;
    }
  }

  /// テスト通知を即時送信する（設定画面から動作確認用）。
  Future<bool> showTestNotification() async {
    try {
      final ready = await initialize();
      if (!ready) return false;
      await _plugin.show(
        id: _stableId('guide_test_notification'),
        title: 'Guide',
        body: 'デスクトップ通知は正常に動作しています。',
        notificationDetails: _notificationDetails,
      );
      return true;
    } catch (e) {
      debugPrint('NotificationService.showTestNotification failed: $e');
      return false;
    }
  }

  /// 予約済み通知をキャンセルする。
  Future<void> cancelReminder(String itemId) async {
    try {
      if (!_initialized) return;
      await _plugin.cancel(id: _stableId(itemId));
    } catch (e) {
      debugPrint('NotificationService.cancelReminder failed: $e');
    }
  }
}
