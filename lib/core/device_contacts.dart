import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'contact_utils.dart';

class DeviceEntry {
  const DeviceEntry(this.name, this.phones);
  final String name;
  final List<String> phones;
}

/// Optional, opt-in read access to the phone's address book, used only to
/// suggest names (matched on the last 10 digits). Nothing is uploaded.
/// On web / unsupported platforms everything is a safe no-op.
class DeviceContacts extends ChangeNotifier {
  DeviceContacts._();
  static final DeviceContacts instance = DeviceContacts._();

  static const _prefKey = 'device_contacts_enabled';

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool enabled = false, loading = false;
  List<DeviceEntry> entries = const [];
  final Map<String, String> _byKey = {};
  bool _inited = false;

  /// Call once at startup; reloads silently only if the user opted in before.
  Future<void> ensureInit() async {
    if (_inited) return;
    _inited = true;
    if (!supported) return;
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool(_prefKey) == true) await _load();
    } catch (_) {}
  }

  /// Asks for permission (first time) and loads contacts. False if denied.
  Future<bool> enable() async {
    if (!supported) return false;
    final ok = await _load();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_prefKey, ok);
    } catch (_) {}
    return ok;
  }

  Future<void> disable() async {
    enabled = false;
    entries = const [];
    _byKey.clear();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_prefKey, false);
    } catch (_) {}
    notifyListeners();
  }

  Future<bool> _load() async {
    loading = true;
    notifyListeners();
    try {
      final status = await FlutterContacts.permissions.request(PermissionType.read);
      final granted = status == PermissionStatus.granted || status == PermissionStatus.limited;
      if (!granted) {
        enabled = false;
        return false;
      }
      final list = await FlutterContacts.getAll(properties: {ContactProperty.name, ContactProperty.phone});
      final out = <DeviceEntry>[];
      _byKey.clear();
      for (final c in list) {
        final name = (c.displayName ?? '').trim();
        final phones =
            c.phones.map((p) => p.number.trim()).where((n) => n.isNotEmpty).toList();
        if (name.isEmpty || phones.isEmpty) continue;
        out.add(DeviceEntry(name, phones));
        for (final p in phones) {
          final k = PhoneUtils.key(p);
          if (k.length >= 7) _byKey.putIfAbsent(k, () => name);
        }
      }
      out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      entries = out;
      enabled = true;
      return true;
    } catch (_) {
      enabled = false;
      return false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Name of the phone contact whose number ends with the same 10 digits.
  String? nameFor(String? phone) {
    if (!enabled) return null;
    final k = PhoneUtils.key(phone);
    return k.length >= 7 ? _byKey[k] : null;
  }
}
