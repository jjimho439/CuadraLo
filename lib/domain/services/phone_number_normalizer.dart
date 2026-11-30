/// Utilidad de normalización de teléfonos con prefijo internacional
/// (por defecto `+34` para números nacionales españoles de 9 cifras).
abstract final class PhoneNumberNormalizer {
  static final RegExp _nonDialableChars = RegExp(r'[\s\-\(\)\.]');
  static final RegExp _digitsOnly = RegExp(r'^\d+$');

  /// Normaliza [rawPhone] devolviendo un formato limpio (ej. `+34600112233`)
  /// o `null` si la entrada está vacía o no contiene dígitos válidos.
  static String? normalize(String? rawPhone, {String defaultCountryCode = '+34'}) {
    if (rawPhone == null) return null;
    var cleaned = rawPhone.trim().replaceAll(_nonDialableChars, '');
    if (cleaned.isEmpty) return null;

    if (cleaned.startsWith('00')) {
      cleaned = '+${cleaned.substring(2)}';
    }

    if (cleaned.startsWith('+')) {
      final rest = cleaned.substring(1).replaceAll(RegExp(r'\D'), '');
      return rest.isEmpty ? null : '+$rest';
    }

    final digits = cleaned.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty || !_digitsOnly.hasMatch(digits)) {
      return null;
    }

    if (digits.length == 9 &&
        (digits.startsWith('6') ||
            digits.startsWith('7') ||
            digits.startsWith('8') ||
            digits.startsWith('9'))) {
      return '$defaultCountryCode$digits';
    }

    return digits;
  }
}
