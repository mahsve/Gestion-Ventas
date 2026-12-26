/// Normaliza un teléfono para usarlo en WhatsApp.
///
/// - Si el número viene con `+`, se respeta como internacional.
/// - Los números locales venezolanos (`0414...`, `414...`, `0212...`) se
///   convierten a `58...`.
/// - Devuelve `null` si no parece un número válido (10 a 15 dígitos).
String? normalizeWhatsAppPhone(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  var digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;

  if (digits.startsWith('00')) {
    digits = digits.substring(2);
  } else if (!trimmed.startsWith('+')) {
    if (digits.startsWith('0')) {
      // 04141234567 -> 584141234567 / 02121234567 -> 582121234567
      digits = '58${digits.substring(1)}';
    } else if (digits.startsWith('58')) {
      // Ya viene con código país.
    } else if (digits.length == 10) {
      // 4141234567 -> 584141234567
      digits = '58$digits';
    }
  }

  if (digits.length < 10 || digits.length > 15) return null;
  return digits;
}

/// Enlace que abre la app de WhatsApp con el chat y el mensaje listos.
Uri buildWhatsAppAppUri(String phoneDigits, String message) {
  return Uri.parse(
    'whatsapp://send?phone=$phoneDigits&text=${Uri.encodeComponent(message)}',
  );
}

/// Enlace web universal de WhatsApp (fallback si la app no está instalada).
Uri buildWhatsAppWebUri(String phoneDigits, String message) {
  return Uri.parse(
    'https://wa.me/$phoneDigits?text=${Uri.encodeComponent(message)}',
  );
}

/// Abre WhatsApp para elegir un contacto y enviarle el mensaje.
Uri buildWhatsAppContactPickerAppUri(String message) {
  return Uri.parse('whatsapp://send?text=${Uri.encodeComponent(message)}');
}

/// Fallback web para elegir un contacto de WhatsApp.
Uri buildWhatsAppContactPickerWebUri(String message) {
  return Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}');
}
