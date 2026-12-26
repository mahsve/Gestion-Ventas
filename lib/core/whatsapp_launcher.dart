import 'package:url_launcher/url_launcher.dart';

import 'whatsapp_links.dart';

/// Abre WhatsApp con un mensaje precargado.
///
/// Si [phoneDigits] se indica, abre el chat de ese número; si es `null`, abre
/// el selector de contactos de WhatsApp. Primero intenta la app y luego el
/// enlace web `wa.me`.
Future<bool> launchWhatsApp({
  String? phoneDigits,
  required String message,
}) async {
  final appUri = phoneDigits == null
      ? buildWhatsAppContactPickerAppUri(message)
      : buildWhatsAppAppUri(phoneDigits, message);
  final webUri = phoneDigits == null
      ? buildWhatsAppContactPickerWebUri(message)
      : buildWhatsAppWebUri(phoneDigits, message);

  try {
    if (await launchUrl(appUri, mode: LaunchMode.externalApplication)) {
      return true;
    }
  } catch (_) {
    // Probamos el enlace web como alternativa.
  }

  try {
    return await launchUrl(webUri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
