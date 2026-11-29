import '../core/contact_utils.dart';
import 'saved_contact.dart';

DateTime? _dt(dynamic v) =>
    v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
String? _s(dynamic v) => v?.toString();
String? _id(dynamic v) => v is Map ? _s(v['_id'] ?? v['id']) : _s(v);
String? _err(dynamic e) =>
    e == null ? null : (e is Map ? (_s(e['message']) ?? _s(e)) : _s(e));

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.adminId,
    this.canViewCustomerPhone = false,
    this.isActive = true,
  });

  final String id, name, email, role;
  final String? adminId;
  final bool canViewCustomerPhone, isActive;

  bool get isSuper => role == 'superadmin';
  bool get isAdmin => role == 'admin';
  bool get isStaff => role == 'staff';

  factory AppUser.fromJson(Map j) => AppUser(
        id: '${j['id'] ?? j['_id']}',
        name: '${j['name'] ?? ''}',
        email: '${j['email'] ?? ''}',
        role: '${j['role'] ?? 'staff'}',
        adminId: _id(j['adminId']),
        canViewCustomerPhone: j['canViewCustomerPhone'] == true,
        isActive: j['isActive'] != false,
      );

  AppUser copyWith({bool? canViewCustomerPhone}) => AppUser(
        id: id,
        name: name,
        email: email,
        role: role,
        adminId: adminId,
        canViewCustomerPhone: canViewCustomerPhone ?? this.canViewCustomerPhone,
        isActive: isActive,
      );
}

class Contact {
  const Contact({
    required this.id,
    this.phoneNumber,
    this.whatsappUserId,
    this.name,
    this.profileName,
    this.updatedAt,
  });

  final String id;
  final String? phoneNumber, whatsappUserId, name, profileName;
  final DateTime? updatedAt;

  String get displayName {
    for (final v in [name, profileName, phoneNumber]) {
      if (v != null && v.trim().isNotEmpty) return v;
    }
    return 'Unknown contact';
  }

  Contact copyWith({String? name, bool clearName = false}) => Contact(
        id: id,
        phoneNumber: phoneNumber,
        whatsappUserId: whatsappUserId,
        name: clearName ? null : (name ?? this.name),
        profileName: profileName,
        updatedAt: updatedAt,
      );

  factory Contact.fromJson(Map j) => Contact(
        id: '${j['_id'] ?? j['id']}',
        phoneNumber: _s(j['phoneNumber']),
        whatsappUserId: _s(j['whatsappUserId']),
        name: _s(j['name']),
        profileName: _s(j['profileName']),
        updatedAt: _dt(j['updatedAt']),
      );
}

class SavedRef {
  const SavedRef(this.id, this.name);
  final String id, name;
}

class Conversation {
  const Conversation({
    required this.id,
    required this.status,
    this.contact,
    this.lastMessageAt,
    this.allIds = const [],
    this.saved,
  });

  final String id, status;
  final Contact? contact;
  final DateTime? lastMessageAt;
  final List<String> allIds;
  final SavedRef? saved; // set when the number is in a saved contact

  bool get isOpen => status == 'open';

  /// WhatsApp-style title: saved name, else the number, else profile name.
  String get title {
    final s = saved?.name.trim();
    if (s != null && s.isNotEmpty) return s;
    final p = PhoneUtils.format(contact?.phoneNumber);
    if (p != null) return p;
    return contact?.displayName ?? 'Unknown contact';
  }

  /// Saved: number under the name. Unsaved: "~ profile name" under the number.
  String? get subtitle {
    final p = PhoneUtils.format(contact?.phoneNumber);
    if (saved != null) return p;
    final pn = contact?.profileName?.trim();
    return (p != null && pn != null && pn.isNotEmpty) ? '~ $pn' : null;
  }

  factory Conversation.fromJson(Map j) {
    final sc = j['savedContact'];
    return Conversation(
      id: '${j['_id'] ?? j['id']}',
      status: '${j['status'] ?? 'open'}',
      contact: j['contactId'] is Map ? Contact.fromJson(j['contactId']) : null,
      lastMessageAt: _dt(j['lastMessageAt'] ?? j['updatedAt']),
      saved: sc is Map ? SavedRef('${sc['_id'] ?? sc['id']}', '${sc['name'] ?? ''}') : null,
    );
  }

  Conversation copyWith({String? status, List<String>? allIds}) => Conversation(
        id: id,
        status: status ?? this.status,
        contact: contact,
        lastMessageAt: lastMessageAt,
        allIds: allIds ?? this.allIds,
        saved: saved,
      );

  /// Local update after save/edit (pass the contact) or delete (pass null).
  Conversation withSaved(SavedContact? s) => Conversation(
        id: id,
        status: status,
        lastMessageAt: lastMessageAt,
        allIds: allIds,
        contact: contact?.copyWith(name: s?.name, clearName: s == null),
        saved: s == null ? null : SavedRef(s.id, s.name),
      );
}

class Message {
  const Message({
    required this.id,
    required this.direction,
    required this.type,
    required this.createdAt,
    this.text,
    this.mediaUrl,
    this.status = 'sent',
    this.error,
  });

  final String id, direction, type, status;
  final String? text, mediaUrl, error;
  final DateTime createdAt;

  bool get isOut => direction == 'outgoing';
  bool get isMedia => type != 'text';

  factory Message.fromJson(Map j) => Message(
        id: '${j['_id'] ?? j['id']}',
        direction: '${j['direction'] ?? 'incoming'}',
        type: '${j['messageType'] ?? 'text'}',
        text: _s(j['messageText']),
        mediaUrl: _s(j['mediaUrl']),
        status: '${j['status'] ?? 'sent'}',
        error: _err(j['error']),
        createdAt: _dt(j['createdAt'] ?? j['whatsappTimestamp']) ?? DateTime.now(),
      );
}

class WaConfig {
  const WaConfig({
    this.ownerId,
    this.appId = '',
    this.businessAccountId = '',
    this.phoneNumberId = '',
    this.graphApiVersion = 'v23.0',
    this.isActive = true,
    this.credentialsConfigured = false,
    this.updatedAt,
  });

  final String? ownerId;
  final String appId, businessAccountId, phoneNumberId, graphApiVersion;
  final bool isActive, credentialsConfigured;
  final DateTime? updatedAt;

  factory WaConfig.fromJson(Map j) => WaConfig(
        ownerId: _id(j['ownerId']),
        appId: '${j['appId'] ?? ''}',
        businessAccountId: '${j['businessAccountId'] ?? ''}',
        phoneNumberId: '${j['phoneNumberId'] ?? ''}',
        graphApiVersion: '${j['graphApiVersion'] ?? 'v23.0'}',
        isActive: j['isActive'] != false,
        credentialsConfigured: j['credentialsConfigured'] == true,
        updatedAt: _dt(j['updatedAt']),
      );
}

class PageResult<T> {
  const PageResult(this.items, this.nextCursor);
  final List<T> items;
  final String? nextCursor;
}

class BulkItem {
  const BulkItem(this.target, this.success, this.error);
  final String target;
  final bool success;
  final String? error;
}

class BulkResult {
  const BulkResult(this.sent, this.failed, this.results);
  final int sent, failed;
  final List<BulkItem> results;

  factory BulkResult.fromJson(Map<String, dynamic> j) => BulkResult(
        (j['sent'] as num?)?.toInt() ?? 0,
        (j['failed'] as num?)?.toInt() ?? 0,
        ((j['results'] as List?) ?? [])
            .whereType<Map>()
            .map((r) => BulkItem(
                  '${r['to'] ?? r['conversationId'] ?? ''}',
                  r['success'] == true,
                  _err(r['error']),
                ))
            .toList(),
      );
}

class PushDevice {
  const PushDevice({
    required this.id,
    required this.platform,
    required this.enabled,
    this.lastRegisteredAt,
  });
  final String id, platform;
  final bool enabled;
  final DateTime? lastRegisteredAt;

  factory PushDevice.fromJson(Map j) => PushDevice(
        id: '${j['_id'] ?? j['id']}',
        platform: '${j['platform'] ?? ''}',
        enabled: j['enabled'] == true,
        lastRegisteredAt: _dt(j['lastRegisteredAt']),
      );
}
