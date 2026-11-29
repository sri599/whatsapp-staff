/// Phone helpers shared by saved contacts, device-contact matching and chats.
class PhoneUtils {
  PhoneUtils._();

  /// Used when a user types a bare 10-digit national number.
  static const defaultCountryCode = '91';

  static final _allowed = RegExp(r'^\+?[0-9\s().\-]+$');

  /// Digits only, international format (7-15 digits, no leading 0), or null.
  static String? normalize(String raw, {String cc = defaultCountryCode}) {
    final s = raw.trim();
    if (s.isEmpty || s.length > 30 || !_allowed.hasMatch(s)) return null;
    var d = s.replaceAll(RegExp(r'\D'), '');
    if (!s.startsWith('+')) {
      if (d.startsWith('00')) {
        d = d.substring(2);
      } else if (d.length == 11 && d.startsWith('0')) {
        d = '$cc${d.substring(1)}';
      } else if (d.length == 10) {
        d = '$cc$d';
      }
    }
    if (d.length < 7 || d.length > 15 || d.startsWith('0')) return null;
    return d;
  }

  /// Form validator message, or null when valid.
  static String? validate(String raw) {
    if (raw.trim().isEmpty) return 'Enter a phone number';
    if (raw.trim().length > 30 || !_allowed.hasMatch(raw.trim())) {
      return 'Use digits, +, spaces, ( ) . - only';
    }
    if (normalize(raw) == null) {
      return 'Enter a valid number with country code (7-15 digits)';
    }
    return null;
  }

  /// Last 10 digits: the key used to match chat numbers with phone contacts.
  static String key(String? phone) {
    final d = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    return d.length > 10 ? d.substring(d.length - 10) : d;
  }

  /// "+91 98765 43210" style display. Returns null for empty input.
  static String? format(String? phone) {
    final d = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    if (d.isEmpty) return null;
    if (d.startsWith('91') && d.length == 12) {
      return '+91 ${d.substring(2, 7)} ${d.substring(7)}';
    }
    if (d.startsWith('1') && d.length == 11) {
      return '+1 ${d.substring(1, 4)} ${d.substring(4, 7)} ${d.substring(7)}';
    }
    return '+$d';
  }
}
