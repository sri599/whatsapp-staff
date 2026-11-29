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
  }

  final Set<String> allowedRoles;
  final _svc = ApiService.instance;
  final _client = ApiClient.instance;

  AuthStatus status = AuthStatus.loading;
  AppUser? user;
  String? notice;

  bool get isSuper => user?.isSuper ?? false;
  bool get isAdmin => user?.isAdmin ?? false;
  bool get isStaff => user?.isStaff ?? false;
  bool get canSeePhones => !isStaff || (user?.canViewCustomerPhone ?? false);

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

  Future<void> login(String email, String password) async {
    notice = null;
    await _svc.login(email, password);
    final u = await _svc.me();
    if (!allowedRoles.contains(u.role)) {
      try {
        await _svc.logout();
      } catch (_) {}
      await _client.tokens.clearSession();
      throw ApiException(
        message: u.isSuper
            ? 'Super admin accounts must use the Super Admin app.'
            : 'This app is for super admin accounts only.',
        statusCode: 403,
      );
    }
    user = u;
    status = AuthStatus.signedIn;
    PushNotifications.instance.register();
    notifyListeners();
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