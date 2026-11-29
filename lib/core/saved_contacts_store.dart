import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../models/saved_contact.dart';
import 'api_client.dart';
import 'api_service.dart';
import 'contact_utils.dart';

/// In-memory cache of the signed-in user's own address book. Used to decide
/// whether a chat/customer is already saved and whether it is editable.
class SavedContactsStore extends ChangeNotifier {
  SavedContactsStore._();
  static final SavedContactsStore instance = SavedContactsStore._();

  AppUser? _me;
  List<SavedContact> _items = const [];
  bool _loading = false, _again = false;

  List<SavedContact> get items => _items;

  /// Fetches every page (limit 100, capped at 50 pages).
  static Future<List<SavedContact>> fetchAll({String? userId}) async {
    final out = <SavedContact>[];
    String? cursor;
    for (var i = 0; i < 50; i++) {
      final p = await ApiService.instance
          .savedContacts(userId: userId, after: cursor, limit: 100);
      out.addAll(p.items);
      cursor = p.nextCursor;
      if (cursor == null) break;
    }
    return out;
  }

  Future<void> load(AppUser me) async {
    _me = me;
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    try {
      do {
        _again = false;
        // A superadmin without userId would receive everyone's contacts.
        _items = await fetchAll(userId: me.isSuper ? me.id : null);
        notifyListeners();
      } while (_again);
    } on ApiException catch (_) {
    } finally {
      _loading = false;
    }
  }

  Future<void> reload() async {
    final m = _me;
    if (m != null) await load(m);
  }

  SavedContact? byId(String? id) {
    if (id == null) return null;
    for (final c in _items) {
      if (c.id == id) return c;
    }
    return null;
  }

  SavedContact? byPhone(String? phone) {
    final k = PhoneUtils.key(phone);
    if (k.length < 7) return null;
    for (final c in _items) {
      if (PhoneUtils.key(c.phoneNumber) == k) return c;
    }
    return null;
  }

  void clear() {
    _me = null;
    _items = const [];
    notifyListeners();
  }
}
