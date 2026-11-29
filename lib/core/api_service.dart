import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';

import '../models/models.dart';
import '../models/saved_contact.dart';
import 'api_client.dart';

/// Every backend endpoint. UI code only talks to this class.
class ApiService {
  ApiService._();
  static final ApiService instance = ApiService._();
  final ApiClient _c = ApiClient.instance;

  Map<String, dynamic> _data(Map<String, dynamic> b) {
    final d = b['data'];
    return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
  }

  List<dynamic> _list(Map<String, dynamic> b) {
    final d = b['data'];
    return d is List ? d : const [];
  }

  Map<String, dynamic> _clean(Map<String, dynamic> m) => {
        for (final e in m.entries)
          if (e.value != null && '${e.value}'.isNotEmpty) e.key: e.value,
      };

  Future<FormData> _form(
      Map<String, String?> fields, String path, String name) async {
    final mime = lookupMimeType(name) ?? 'application/octet-stream';
    return FormData.fromMap({
      for (final e in fields.entries)
        if (e.value != null && e.value!.isNotEmpty) e.key: e.value,
      'file': await MultipartFile.fromFile(path,
          filename: name, contentType: MediaType.parse(mime)),
    });
  }

  // ───────────── Auth ─────────────
  Future<void> login(String email, String password) async {
    final b = await _c.send('POST', '/api/auth/login',
        data: {'email': email, 'password': password});
    await _c.tokens.save(_data(b)['token'] as String);
  }
  // ───────────── Saved contacts ─────────────
  Future<PageResult<SavedContact>> savedContacts(
      {String? userId, String? after, int limit = 100}) async {
    final b = await _c.send('GET', '/api/saved-contacts',
        query: _clean({'userId': userId, 'after': after, 'limit': limit}));
    return PageResult(
      _list(b).map((e) => SavedContact.fromJson(e as Map)).toList(),
      b['nextCursor']?.toString(),
    );
  }

  Future<SavedContact> createSavedContact(
      {required String name, required String phoneNumber, String? userId}) async {
    final b = await _c.send('POST', '/api/saved-contacts',
        data: _clean({'name': name, 'phoneNumber': phoneNumber, 'userId': userId}));
    return SavedContact.fromJson(_data(b));
  }

  Future<SavedContact> updateSavedContact(String id,
      {String? name, String? phoneNumber}) async {
    final b = await _c.send('PATCH', '/api/saved-contacts/$id',
        data: _clean({'name': name, 'phoneNumber': phoneNumber}));
    return SavedContact.fromJson(_data(b));
  }

  Future<void> deleteSavedContact(String id) =>
      _c.send('DELETE', '/api/saved-contacts/$id');

  Future<AppUser> me() async =>
      AppUser.fromJson(_data(await _c.send('GET', '/api/auth/me')));

  Future<void> logout() => _c.send('POST', '/api/auth/logout');

  // ───────────── Users ─────────────
  Future<List<AppUser>> users() async =>
      _list(await _c.send('GET', '/api/admin/users'))
          .map((e) => AppUser.fromJson(e as Map))
          .toList();

  Future<PageResult<AppUser>> usersPage({String? after, int limit = 50}) async {
    final b = await _c.send('GET', '/api/admin/users',
        query: _clean({'after': after, 'limit': limit}));
    return PageResult(
      _list(b).map((e) => AppUser.fromJson(e as Map)).toList(),
      b['nextCursor']?.toString(),
    );
  }

  Future<AppUser> createUser({
    required String name,
    required String email,
    required String password,
    String? role,
    String? adminId,
  }) async {
    final b = await _c.send('POST', '/api/admin/users',
        data: _clean({
          'name': name,
          'email': email,
          'password': password,
          'role': role,
          'adminId': adminId,
        }));
    return AppUser.fromJson(_data(b));
  }

  Future<AppUser> updateUser(String id, Map<String, dynamic> changes) async =>
      AppUser.fromJson(
          _data(await _c.send('PATCH', '/api/admin/users/$id', data: changes)));

  // ───────────── WhatsApp settings ─────────────
  Future<List<WaConfig>> whatsappConfigs({String? userId}) async {
    try {
      final b = await _c.send('GET', '/api/settings/whatsapp',
          query: userId == null ? null : {'userId': userId});
      final d = b['data'];
      if (d is List) return d.map((e) => WaConfig.fromJson(e as Map)).toList();
      if (d is Map) return [WaConfig.fromJson(d)];
      return [];
    } on ApiException catch (e) {
      if (e.statusCode == 404) return [];
      rethrow;
    }
  }

  Future<WaConfig> saveWhatsAppConfig(Map<String, dynamic> body) async =>
      WaConfig.fromJson(
          _data(await _c.send('PUT', '/api/settings/whatsapp', data: body)));

  Future<WaConfig> deactivateWhatsAppConfig({String? userId}) async =>
      WaConfig.fromJson(_data(await _c.send('DELETE', '/api/settings/whatsapp',
          data: userId == null ? null : {'userId': userId})));

  // ───────────── Inbox ─────────────
  Future<PageResult<Contact>> contacts(
      {String? search, String? after, int limit = 50}) async {
    final b = await _c.send('GET', '/api/contacts',
        query: _clean({'search': search, 'after': after, 'limit': limit}));
    return PageResult(
      _list(b).map((e) => Contact.fromJson(e as Map)).toList(),
      b['nextCursor']?.toString(),
    );
  }

  Future<PageResult<Conversation>> conversations(
      {String? status, String? after, int limit = 50}) async {
    final b = await _c.send('GET', '/api/conversations',
        query: _clean({'status': status, 'after': after, 'limit': limit}));
    return PageResult(
      _list(b).map((e) => Conversation.fromJson(e as Map)).toList(),
      b['nextCursor']?.toString(),
    );
  }

  /// One page of messages (oldest first). Pass the previous [PageResult.nextCursor]
  /// as [before] to load older messages.
  Future<PageResult<Message>> messages(String conversationId,
      {int limit = 50, String? before}) async {
    final b = await _c.send('GET', '/api/conversations/$conversationId/messages',
        query: _clean({'limit': limit, 'before': before}));
    return PageResult(
      _list(b).map((e) => Message.fromJson(e as Map)).toList(),
      b['nextCursor']?.toString(),
    );
  }

  Future<void> setConversationStatus(String id, String status) =>
      _c.send('PATCH', '/api/conversations/$id', data: {'status': status});

  // ───────────── Sending ─────────────
  /// Text, uploaded file (filePath) or remote media (mediaType + mediaUrl).
  Future<Message?> sendMessage({
    String? conversationId,
    String? to,
    String? text,
    String? userId,
    String? filePath,
    String? fileName,
    String? mediaType,
    String? mediaUrl,
  }) async {
    final Map<String, dynamic> b;
    if (filePath != null) {
      b = await _c.upload(
        '/api/whatsapp/send',
        await _form({
          'conversationId': conversationId,
          'to': conversationId == null ? to : null,
          'text': text,
          'userId': userId,
        }, filePath, fileName ?? filePath.split('/').last),
      );
    } else {
      b = await _c.send('POST', '/api/whatsapp/send',
          data: _clean({
            'conversationId': conversationId,
            'to': conversationId == null ? to : null,
            'text': text,
            'userId': userId,
            'mediaType': mediaType,
            'mediaUrl': mediaUrl,
            'fileName': mediaUrl != null ? fileName : null,
          }));
    }
    final m = _data(b)['message'];
    return m is Map ? Message.fromJson(m) : null;
  }

  Future<BulkResult> sendBulk({
    List<String>? recipients,
    List<String>? conversationIds,
    String? text,
    String? userId,
    String? filePath,
    String? fileName,
    String? mediaType,
    String? mediaUrl,
  }) async {
    try {
      final Map<String, dynamic> b;
      if (filePath != null) {
        b = await _c.upload(
          '/api/whatsapp/send/bulk',
          await _form({
            'text': text,
            'userId': userId,
            if (recipients != null) 'recipients': jsonEncode(recipients),
            if (conversationIds != null)
              'conversationIds': jsonEncode(conversationIds),
          }, filePath, fileName ?? filePath.split('/').last),
        );
      } else {
        b = await _c.send('POST', '/api/whatsapp/send/bulk',
            data: _clean({
              'recipients': recipients,
              'conversationIds': conversationIds,
              'text': text,
              'userId': userId,
              'mediaType': mediaType,
              'mediaUrl': mediaUrl,
              'fileName': mediaUrl != null ? fileName : null,
            }));
      }
      return BulkResult.fromJson(_data(b));
    } on ApiException catch (e) {
      final d = e.body?['data'];
      if (e.statusCode == 502 && d is Map) {
        return BulkResult.fromJson(Map<String, dynamic>.from(d));
      }
      rethrow;
    }
  }

  // ───────────── Push Notifications ─────────────
  Future<Map<String, dynamic>> registerDevice({
    required String token,
    required String platform,
    required bool enabled,
  }) async {
    final b = await _c.send('POST', '/api/notifications/devices',
        data: {'token': token, 'platform': platform, 'enabled': enabled});
    return _data(b);
  }

  Future<void> unregisterDevice(String deviceId) =>
      _c.send('DELETE', '/api/notifications/devices/$deviceId');

  Future<List<PushDevice>> pushDevices() async =>
      _list(await _c.send('GET', '/api/notifications/devices'))
          .map((e) => PushDevice.fromJson(e as Map))
          .toList();

  Future<PushDevice> setDeviceEnabled(String deviceId, bool enabled) async =>
      PushDevice.fromJson(_data(await _c.send(
          'PATCH', '/api/notifications/devices/$deviceId',
          data: {'enabled': enabled})));

  // ───────────── Export (admin only) ─────────────
  /// CSV bytes for [type] (all, users, contacts, saved-contacts,
  /// conversations, messages). [userId] = one of the admin's own staff.
  Future<List<int>> exportCsv({String type = 'all', String? userId}) =>
      _c.download('/api/admin/exports',
          query: _clean({'type': type, 'userId': userId}));
}
