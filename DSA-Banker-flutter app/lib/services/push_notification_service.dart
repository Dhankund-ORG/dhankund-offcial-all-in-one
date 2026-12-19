import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'api_service.dart';

/// Top-level background FCM handler required by firebase_messaging.
/// Strictly FCM push notifications only (no other Firebase services).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (kIsWeb) return;
  try {
    await Firebase.initializeApp();
  } catch (_) {}
}

class PushNotificationService {
  static bool _initialized = false;
  static StreamSubscription<String>? _tokenSub;
  static StreamSubscription<RemoteMessage>? _foregroundSub;
  static StreamSubscription<RemoteMessage>? _openedAppSub;

  static void Function(String title, String body, Map<String, dynamic> data)?
      onForegroundNotification;
  static void Function(Map<String, dynamic> data)? onNotificationTap;

  static Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen((RemoteMessage msg) {
        final title = msg.notification?.title ?? msg.data['title']?.toString() ?? 'Dhankund Reminder';
        final body = msg.notification?.body ?? msg.data['body']?.toString() ?? '';
        onForegroundNotification?.call(title, body, msg.data);
      });

      _openedAppSub?.cancel();
      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage msg) {
        onNotificationTap?.call(msg.data);
      });

      _tokenSub?.cancel();
      _tokenSub = messaging.onTokenRefresh.listen((newToken) {
        _registerTokenWithBackend(newToken);
      });

      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        Future.delayed(const Duration(milliseconds: 500), () {
          onNotificationTap?.call(initialMsg.data);
        });
      }

      _initialized = true;
    } catch (e) {
      debugPrint('FCM initialization skipped/failed: $e');
    }
  }

  /// Syncs the device's FCM token to the Dhankund Cloudflare API once authenticated.
  static Future<void> syncDeviceToken() async {
    if (kIsWeb) return;
    if (ApiClient.token == null || ApiClient.token!.isEmpty) return;
    try {
      if (!_initialized) {
        await initialize();
      }
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.trim().isNotEmpty) {
        await _registerTokenWithBackend(token.trim());
      }
    } catch (e) {
      debugPrint('FCM token sync skipped: $e');
    }
  }

  static Future<void> _registerTokenWithBackend(String token) async {
    if (ApiClient.token == null || ApiClient.token!.isEmpty) return;
    try {
      final platform = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
      await ApiService().registerDevice(token, platform: platform);
    } catch (e) {
      debugPrint('FCM backend token registration failed: $e');
    }
  }
}
