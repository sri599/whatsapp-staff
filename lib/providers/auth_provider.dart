import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../core/api_service.dart';
import '../core/push_notifications.dart';
import '../core/saved_contacts_store.dart';
import '../models/models.dart';

enum AuthStatus { loading, signedOut, signedIn }

class AuthProvider extends ChangeNotifier {
  AuthProvider(this.allowedRoles) {
    ApiClient.onSessionExpired = _expired;
    _sub = PushNotifications.instance.events.listen((d) {
      if (d['type'] == 'user_account_changed') refreshUser();
    });
  }

  final Set<String> allowedRoles;
  final _svc = ApiService.instance;
  final _client = ApiClient.instance;
  StreamSubscription<Map<String, dynamic>>? _sub;

  AuthStatus status = AuthStatus.loading;
  AppUser? user;
  String? notice;

  bool get isSuper => user?.isSuper ?? false;
  bool get isAdmin => user?.isAdmin ?? false;
  bool get isStaff => user?.isStaff ?? false;
  bool get canSeePhones => !isStaff || (user?.canViewCustomerPhone ?? false);

  /// Staff whose admin is missing: a super admin must assign them first.
  bool get isUnassigned =>
      isStaff && (user?.adminId == null || user!.adminId!.isEmpty);

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> init() async {
    try {
      await _client.init();
      if (_client.tokens.accessToken == null) {
        status = AuthStatus.signedOut;
        return;
      }
      try {
        final u = await _svc.me();
        if (!allowedRoles.contains(u.role)) {
          await _client.tokens.clearSession();
          status = AuthStatus.signedOut;
          notice = _wrongApp(u);
          return;
        }
        user = u;
        status = AuthStatus.signedIn;
        PushNotifications.instance.register();
      } on ApiException catch (e) {
        status = AuthStatus.signedOut;
        if (e.statusCode != 401) notice = e.message;
      }
    } finally {
      notifyListeners();
    }
  }

  String _wrongApp(AppUser u) => u.isSuper
      ? 'Super admin accounts must use the Super Admin app.'
      : 'This account type cannot sign in to this app.';

  Future<void> login(String email, String password) async {
    notice = null;
    await _svc.login(email, password);
    final u = await _svc.me();
    if (!allowedRoles.contains(u.role)) {
      try {
        await _svc.logout();
      } catch (_) {}
      await _client.tokens.clearSession();
      throw ApiException(message: _wrongApp(u), statusCode: 403);
    }
    user = u;
    status = AuthStatus.signedIn;
    PushNotifications.instance.register();
    notifyListeners();
  }

  /// Re-reads the account (phone visibility, assignment, role can change while
  /// the app is open). A 401 is handled by the API client (session expired).
  Future<void> refreshUser() async {
    if (status != AuthStatus.signedIn) return;
    try {
      final u = await _svc.me();
      if (!allowedRoles.contains(u.role)) {
        notice = _wrongApp(u);
        await logout();
        notice = _wrongApp(u);
        notifyListeners();
        return;
      }
      final phoneChanged = user?.canViewCustomerPhone != u.canViewCustomerPhone;
      user = u;
      notifyListeners();
      if (phoneChanged) SavedContactsStore.instance.load(u);
    } on ApiException catch (_) {}
  }

  Future<void> logout() async {
    try {
      await PushNotifications.instance.unregister();
      await _svc.logout();
    } catch (_) {}
    await _client.tokens.clearSession();
    SavedContactsStore.instance.clear();
    user = null;
    status = AuthStatus.signedOut;
    notifyListeners();
  }

  void _expired() {
    PushNotifications.instance.unregister();
    SavedContactsStore.instance.clear();
    user = null;
    status = AuthStatus.signedOut;
    notice = 'Session expired. Please sign in again.';
    notifyListeners();
  }
}
