import 'number_input.dart';
import 'saudi_phone.dart';

/// Builds the links a support or contact row opens. Pure, so the number
/// handling is unit-tested.
abstract final class ContactLinks {
  /// `https://wa.me/<digits>` — WhatsApp wants the full international
  /// number as digits only (no `+`, spaces or leading zeros). A Saudi
  /// mobile in any spelling (`05…`, `5…`, `+966…`, `00966…`) becomes
  /// `9665…`; any other number keeps its own country code (a leading `00`
  /// or `+` is dropped). Null when nothing dialable is left.
  static Uri? whatsApp(String phone) {
    final String digits = _digits(phone);
    if (digits.isEmpty) return null;
    final String international = SaudiPhone.isValid(phone)
        ? '966${SaudiPhone.national(phone)}'
        : digits.startsWith('00')
        ? digits.substring(2)
        : digits;
    return international.isEmpty ? null : Uri.https('wa.me', '/$international');
  }

  /// `tel:` with the number's own `+` and digits. Null for no digits.
  static Uri? phone(String phone) {
    final String normalized = NumberInput.normalizeDigits(phone).trim();
    final String digits = _digits(phone);
    if (digits.isEmpty) return null;
    return Uri(
      scheme: 'tel',
      path: normalized.startsWith('+') ? '+$digits' : digits,
    );
  }

  /// `mailto:`; null for anything that isn't shaped like an address.
  static Uri? email(String email) {
    final String trimmed = email.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) return null;
    return Uri(scheme: 'mailto', path: trimmed);
  }

  static String _digits(String input) =>
      NumberInput.normalizeDigits(input).replaceAll(RegExp(r'\D'), '');
}
