import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../app.dart';
import '../models/models.dart';
import '../screens/chat_screen.dart';
import 'api_client.dart';
import 'api_service.dart';

class PushNotifications {
  PushNotifications._();
  static final PushNotifications instance = PushNotifications._();

  static const _kDeviceId = 'pushDeviceId';
  static const _channelId = 'whatsapp_messages';

  final _localNotifications = FlutterLocalNotificationsPlugin();
  final _storage = const FlutterSecureStorage();
  String? _deviceId;
  bool _initialized = false;
  bool _granted = true;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      // FCM permission
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      _granted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
              settings.authorizationStatus == AuthorizationStatus.provisional;
      debugPrint('FCM permission: ${settings.authorizationStatus}');

      // iOS: show notifications while app is in foreground
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      // Local notifications setup
      const androidSettings =
      AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosSettings = DarwinInitializationSettings();
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (response) {
          final p = response.payload;
          if (p != null && p.isNotEmpty) _navigateToConversation(p);
        },
      );

      // Android: channel + Android 13+ runtime permission
      if (Platform.isAndroid) {
        const channel = AndroidNotificationChannel(
          _channelId,
          'WhatsApp messages',
          description: 'WhatsApp inbox updates',
          importance: Importance.high,
        );
        final android = _localNotifications
            .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await android?.createNotificationChannel(channel);
        final ok = await android?.requestNotificationsPermission();
        if (ok == false) _granted = false;
      }

      // Foreground message -> local notification (Android needs this)
      FirebaseMessaging.onMessage.listen((message) {
        final n = message.notification;
        final convId = message.data['conversationId']?.toString();
        if (n == null) return;
        _localNotifications.show(
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
          n.title ?? 'New Message',
          n.body ?? '',
          NotificationDetails(
            android: const AndroidNotificationDetails(
              _channelId,
              'WhatsApp messages',
              channelDescription: 'WhatsApp inbox updates',
              icon: '@mipmap/ic_launcher',
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: const DarwinNotificationDetails(),
          ),
          payload: convId,
        );
      });

      // Tap handlers (background / terminated)
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _handleMessageData(message.data);
      });

      FirebaseMessaging.instance.getInitialMessage().then((message) {
        if (message != null) _handleMessageData(message.data);
      });

      // Token refresh: only register when signed in
      FirebaseMessaging.instance.onTokenRefresh.listen((t) {
        if (ApiClient.instance.tokens.accessToken != null) {
          _registerToken(t);
        }
      });
    } catch (e) {
      debugPrint('Push init failed: $e');
    }
  }

  /// Call after login / session restore.
  Future<void> register() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      debugPrint('FCM token present: ${token != null && token.isNotEmpty}');
      if (token != null && token.isNotEmpty) {
        await _registerToken(token);
      } else {
        debugPrint('FCM getToken returned null (check Firebase setup)');
      }
    } catch (e) {
      debugPrint('FCM getToken failed: $e');
    }
  }

  Future<void> _registerToken(String token) async {
    try {
      final platform = Platform.isIOS ? 'ios' : 'android';
      final res = await ApiService.instance.registerDevice(
        token: token,
        platform: platform,
        enabled: _granted,
      );
      final d = res['data'] is Map ? res['data'] as Map : res;
      final newId = (d['_id'] ?? d['id'])?.toString();
      if (newId != null && newId.isNotEmpty) {
        _deviceId = newId;
        try {
          await _storage.write(key: _kDeviceId, value: newId);
        } catch (_) {}
      }
      debugPrint('FCM registered: $_deviceId (enabled=$_granted)');
    } on ApiException catch (e) {
      debugPrint('FCM register failed: ${e.statusCode} ${e.message}');
    } catch (e) {
      debugPrint('FCM register failed: $e');
    }
  }

  /// Call BEFORE logout while the session is still valid.
  Future<void> unregister() async {
    try {
      _deviceId ??= await _storage.read(key: _kDeviceId);
      if (_deviceId != null) {
        await ApiService.instance.unregisterDevice(_deviceId!);
      }
    } catch (e) {
      debugPrint('FCM unregister failed: $e');
    } finally {
      _deviceId = null;
      try {
        await _storage.delete(key: _kDeviceId);
      } catch (_) {}
    }
  }

  void _handleMessageData(Map<String, dynamic> data) {
    final convId = data['conversationId']?.toString();
    if (convId != null && convId.isNotEmpty) {
      _navigateToConversation(convId);
    }
  }

  void _navigateToConversation(String conversationId) {
    final nav = navKey.currentState;
    if (nav == null) return;
    try {
      final conv = Conversation(id: conversationId, status: 'open');
      nav.push(
        MaterialPageRoute(builder: (_) => ChatScreen(conversation: conv)),
      );
    } catch (_) {}
  }
}