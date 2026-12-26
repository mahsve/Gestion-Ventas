import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class GreenApiException implements Exception {
  const GreenApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Envío de mensajes de WhatsApp a través de Green API (opcional).
///
/// Green API vincula un número de WhatsApp escaneando un QR y expone una API
/// HTTP no oficial. Su plan Developer es gratuito pero limitado (1 instancia
/// y hasta 3 chats). WhatsApp puede restringir números que envían spam.
class GreenApiService {
  GreenApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String baseUrl = 'https://api.greenapi.com';
  static const Duration timeout = Duration(seconds: 20);

  Future<String> sendMessage({
    required String idInstance,
    required String apiToken,
    required String phoneDigits,
    required String message,
  }) async {
    final instance = idInstance.trim();
    final token = apiToken.trim();
    if (instance.isEmpty || token.isEmpty) {
      throw const GreenApiException(
        'Configura IdInstance y ApiToken de Green API en Ajustes.',
      );
    }
    if (phoneDigits.trim().isEmpty) {
      throw const GreenApiException('El cliente no tiene un teléfono válido.');
    }

    final uri = Uri.parse('$baseUrl/waInstance$instance/sendMessage/$token');

    try {
      final response = await _client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json; charset=utf-8'},
            body: jsonEncode({
              'chatId': '${phoneDigits.trim()}@c.us',
              'message': message,
            }),
          )
          .timeout(timeout);

      Map<String, dynamic>? body;
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) body = decoded;
      } catch (_) {
        // Algunas respuestas de error de Green API vienen en HTML.
      }

      if (response.statusCode == 200) {
        final id = body?['idMessage'];
        if (id is String && id.isNotEmpty) return id;
        throw const GreenApiException(
          'Green API respondió correctamente pero sin idMessage.',
        );
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const GreenApiException(
          'Green API rechazó las credenciales o la instancia no está '
          'autorizada. Revisa IdInstance, ApiToken y que tu WhatsApp esté '
          'vinculado en la consola de Green API.',
        );
      }

      final detail = body?['message'] ?? body?['error'] ?? body?['description'];
      throw GreenApiException(
        'Green API respondió con error (${response.statusCode})'
        '${detail is String && detail.isNotEmpty ? ': $detail' : '.'}',
      );
    } on GreenApiException {
      rethrow;
    } on TimeoutException {
      throw const GreenApiException(
        'Green API tardó demasiado en responder. Intenta nuevamente.',
      );
    } catch (_) {
      throw const GreenApiException(
        'No se pudo conectar con Green API. Revisa tu conexión a internet.',
      );
    }
  }
}
