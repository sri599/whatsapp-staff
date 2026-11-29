import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app.dart';
import '../models/models.dart';
import '../screens/chat_screen.dart';
import 'api_client.dart';
import 'api_service.dart';

/// FCM push handling. Push payloads are generic (no message text, no phone
/// numbers); they only carry `data.type` plus identifiers. After a tap we
/// open the right screen and always re-fetch current state from the API.
class PushNotifications {
  PushNotifications._();
  static final PushNotifications instance = PushNotifications._();

  static const _kDeviceId = 'pushDeviceId';
  static const _kUserPref = 'pushUserEnabled';
  static const _channelId = 'whatsapp_messages';

  final _local = FlutterLocalNotificationsPlugin();
  final _storage = const FlutterSecureStorage();
  final _events = StreamController<Map<String, dynamic>>.broadcast();

  Future<void>? _initFuture;
  String? _deviceId;
  bool _granted = true; // OS permission
  bool userEnabled = true; // this user's choice for this device
  bool _ready = false; // HomeShell mounted (signed in)
  Map<String, dynamic>? _pending;

  /// Foreground push events (data payload). Screens listen to refresh.
  Stream<Map<String, dynamic>> get events => _events.stream;

  /// Asks HomeShell to switch tab: 'inbox', 'users', 'settings'.
  final ValueNotifier<String?> tabRequest = ValueNotifier<String?>(null);

  /// Push is effectively on only when the OS allows it and the user wants it.
  bool get enabled => userEnabled && _granted;
  bool get osPermissionGranted => _granted;

  bool _ok(AuthorizationStatus s) =>
      s == AuthorizationStatus.authorized || s == AuthorizationStatus.provisional;

  Future<void> init() => _initFuture ??= _init();

  Future<void> _init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      userEnabled = prefs.getBool(_kUserPref) ?? true;
    } catch (_) {}

    try {
      final settings = await FirebaseMessaging.instance
          .requestPermission(alert: true, badge: true, sound: true);
      _granted = _ok(settings.authorizationStatus);
      debugPrint('FCM permission: ${settings.authorizationStatus}');

      // iOS shows the system banner itself while in the foreground.
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
              alert: true, badge: true, sound: true);

      const initSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      );
      await _local.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (r) {
          final p = r.payload;
          if (p == null || p.isEmpty) return;
          _handleTap(_decodePayload(p));
        },
      );

      if (Platform.isAndroid) {
        const channel = AndroidNotificationChannel(
          _channelId,
          'WhatsApp messages',
          description: 'WhatsApp inbox updates',
          importance: Importance.high,
        );
        final android = _local.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await android?.createNotificationChannel(channel);
        final ok = await android?.requestNotificationsPermission();
        if (ok == false) _granted = false;
      }

      // Foreground: Android does not draw FCM notifications itself.
      FirebaseMessaging.onMessage.listen((message) {
        _events.add(Map<String, dynamic>.from(message.data));
        final n = message.notification;
        if (n == null || !Platform.isAndroid) return;
        _local.show(
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
          n.title ?? 'New message',
          n.body ?? '',
          const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              'WhatsApp messages',
              channelDescription: 'WhatsApp inbox updates',
              icon: '@mipmap/ic_launcher',
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          payload: jsonEncode(message.data),
        );
      });

      // Taps from background / terminated.
      FirebaseMessaging.onMessageOpenedApp
          .listen((m) => _handleTap(Map<String, dynamic>.from(m.data)));
      FirebaseMessaging.instance.getInitialMessage().then((m) {
        if (m != null) _handleTap(Map<String, dynamic>.from(m.data));
      });

      // Token refresh: register the new token (old registration is removed
      // only after the new one succeeded).
      FirebaseMessaging.instance.onTokenRefresh.listen((t) async {
        if (ApiClient.instance.tokens.accessToken == null) return;
        try {
          await _registerToken(t);
        } catch (e) {
          debugPrint('FCM token refresh register failed: $e');
        }
      });
    } catch (e) {
      debugPrint('Push init failed: $e');
    }
  }

  Map<String, dynamic> _decodePayload(String p) {
    try {
      final d = jsonDecode(p);
      if (d is Map) return Map<String, dynamic>.from(d);
    } catch (_) {}
    return {'conversationId': p}; // legacy payload: bare conversation id
  }

  Future<bool> refreshPermission() async {
    try {
      final s = await FirebaseMessaging.instance.getNotificationSettings();
      _granted = _ok(s.authorizationStatus);
    } catch (_) {}
    return _granted;
  }

  Future<String?> currentDeviceId() async {
    _deviceId ??= await _readStoredId();
    return _deviceId;
  }

  Future<String?> _readStoredId() async {
    try {
      return await _storage.read(key: _kDeviceId);
    } catch (_) {
      return null;
    }
  }

  /// Call after login / session restore.
  Future<void> register() async {
    try {
      await init();
      await refreshPermission();
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) {
        debugPrint('FCM getToken returned null (check Firebase setup)');
        return;
      }
      await _registerToken(token);
    } on ApiException catch (e) {
      debugPrint('FCM register failed: ${e.statusCode} ${e.message}');
    } catch (e) {
      debugPrint('FCM register failed: $e');
    }
  }

  Future<void> _registerToken(String token) async {
    _deviceId ??= await _readStoredId();
    final old = _deviceId;
    final res = await ApiService.instance.registerDevice(
      token: token,
      platform: Platform.isIOS ? 'ios' : 'android',
      enabled: enabled,
    );
    final d = res['data'] is Map ? res['data'] as Map : res;
    final newId = (d['_id'] ?? d['id'])?.toString();
    if (newId != null && newId.isNotEmpty) {
      _deviceId = newId;
      try {
        await _storage.write(key: _kDeviceId, value: newId);
      } catch (_) {}
      if (old != null && old != newId) {
        try {
          await ApiService.instance.unregisterDevice(old);
        } catch (_) {}
      }
    }
    debugPrint('FCM registered: $_deviceId (enabled=$enabled)');
  }

  /// Turn push on/off for THIS device only. Returns an error message or null.
  Future<String?> setEnabled(bool value) async {
    final previous = userEnabled;
    if (value) {
      try {
        final s = await FirebaseMessaging.instance
            .requestPermission(alert: true, badge: true, sound: true);
        _granted = _ok(s.authorizationStatus);
      } catch (_) {}
      if (!_granted) {
        return 'Notifications are blocked for this app. Enable them in your phone\'s system settings first.';
      }
    }
    userEnabled = value;
    try {
      final id = await currentDeviceId();
      if (id != null) {
        try {
          await ApiService.instance.setDeviceEnabled(id, value);
        } on ApiException catch (e) {
          if (e.statusCode != 404) rethrow;
          _deviceId = null; // registration vanished: register again below
        }
      }
      if (_deviceId == null) {
        final token = await FirebaseMessaging.instance.getToken();
        if (token == null || token.isEmpty) {
          throw const ApiException(
              message: 'Could not get a device token. Check your connection and Firebase setup.');
        }
        await _registerToken(token);
      }
      try {
        final p = await SharedPreferences.getInstance();
        await p.setBool(_kUserPref, value);
      } catch (_) {}
      return null;
    } on ApiException catch (e) {
      userEnabled = previous;
      if (e.statusCode == 503) {
        return 'Push notifications are not configured on the server yet.';
      }
      return e.message;
    } catch (_) {
      userEnabled = previous;
      return 'Could not update notifications, try again';
    }
  }

  /// Call BEFORE logout while the session is still valid.
  Future<void> unregister() async {
    try {
      _deviceId ??= await _readStoredId();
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

  // ───────────── Navigation ─────────────
  /// HomeShell calls this once it is on screen; runs a tap that arrived
  /// during a cold start.
  void markReady() {
    _ready = true;
    final p = _pending;
    _pending = null;
    if (p != null) _route(p);
  }

  void markNotReady() => _ready = false;

  void _handleTap(Map<String, dynamic> data) {
    if (!_ready) {
      _pending = data;
      return;
    }
    _route(data);
  }

  Future<void> _route(Map<String, dynamic> data) async {
    final type = data['type']?.toString();
    final convId = data['conversationId']?.toString();
    if (convId != null && convId.isNotEmpty) {
      final conv = await _lookup(convId);
      final nav = navKey.currentState;
      if (nav == null) return;
      nav.popUntil((r) => r.isFirst);
      nav.push(MaterialPageRoute(builder: (_) => ChatScreen(conversation: conv)));
      return;
    }
    switch (type) {
      case 'user_account_changed':
        tabRequest.value = 'users';
        break;
      case 'whatsapp_settings_changed':
        tabRequest.value = 'settings';
        break;
      default:
        tabRequest.value = 'inbox';
    }
  }

  /// There is no "get conversation" endpoint, so find it in the list to get
  /// the contact/saved name for the chat header.
  Future<Conversation> _lookup(String id) async {
    try {
      String? cursor;
      for (var i = 0; i < 3; i++) {
        final p = await ApiService.instance.conversations(after: cursor, limit: 100);
        for (final c in p.items) {
          if (c.id == id) return c;
        }
        cursor = p.nextCursor;
        if (cursor == null) break;
      }
    } catch (_) {}
    return Conversation(id: id, status: 'open');
  }
}
