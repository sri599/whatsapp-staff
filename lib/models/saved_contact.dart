/// Address-book entry (`/api/saved-contacts`). Not a WhatsApp customer record.
class SavedContact {
  const SavedContact({
    required this.id,
    required this.userId,
    required this.name,
    required this.phoneNumber,
    this.updatedAt,
  });

  final String id, userId, name;

  /// Canonical digits-only international number.
  final String phoneNumber;
  final DateTime? updatedAt;

  /// True when the backend hid the number (staff without phone visibility).
  bool get phoneHidden => phoneNumber.isEmpty;

  factory SavedContact.fromJson(Map j) {
    final u = j['userId'];
    return SavedContact(
      id: '${j['_id'] ?? j['id']}',
      userId: u is Map ? '${u['_id'] ?? u['id'] ?? ''}' : '${u ?? ''}',
      name: '${j['name'] ?? ''}',
      phoneNumber: '${j['phoneNumber'] ?? ''}',
      updatedAt: DateTime.tryParse('${j['updatedAt']}')?.toLocal(),
    );
  }
}
