import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:html/dom.dart' show Document;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'bcv_certificates.dart';

/// Resultado de consultar la tasa oficial del BCV.
class BcvRateResult {
  const BcvRateResult({
    required this.rate,
    required this.fetchedAt,
    this.valueDate,
  });

  /// Bolívares por 1 dólar estadounidense.
  final double rate;

  /// Momento en que la app consultó la página.
  final DateTime fetchedAt;

  /// Fecha valor publicada por el BCV (sin hora).
  final DateTime? valueDate;
}

class BcvRateException implements Exception {
  const BcvRateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Obtiene la tasa del dólar desde https://www.bcv.org.ve/.
///
/// La página publica el valor dentro del elemento `div#dolar`, en un
/// `<strong>` con formato venezolano, por ejemplo `949,22260000`.
class BcvRateService {
  BcvRateService({http.Client? client})
    : _client = client ?? _createBcvHttpClient();

  final http.Client _client;

  /// Crea un cliente TLS que confía en los roots del sistema y además en el
  /// intermedio público de Sectigo que el servidor del BCV omite enviar.
  ///
  /// La verificación del certificado y del hostname sigue activa: solo se
  /// amplía el conjunto de anclas de confianza para este cliente, que se usa
  /// exclusivamente contra https://www.bcv.org.ve/.
  static http.Client _createBcvHttpClient() {
    final context = SecurityContext(withTrustedRoots: true);
    context.setTrustedCertificatesBytes(
      utf8.encode(bcvIntermediateCertificatePem),
    );
    final httpClient = HttpClient(context: context)
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 5);
    return IOClient(httpClient);
  }

  static const String sourceUrl = 'https://www.bcv.org.ve/';
  static const Duration timeout = Duration(seconds: 20);

  static const Map<String, String> _headers = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'es-VE,es;q=0.9,en;q=0.6',
    'Cache-Control': 'no-cache',
    'Pragma': 'no-cache',
  };

  Future<BcvRateResult> fetchRate() async {
    try {
      final response = await _client
          .get(Uri.parse(sourceUrl), headers: _headers)
          .timeout(timeout);

      if (response.statusCode != 200) {
        throw BcvRateException(
          'El BCV respondió con error (${response.statusCode}). Intenta nuevamente.',
        );
      }

      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      return parseHtml(body, fetchedAt: DateTime.now());
    } on BcvRateException {
      rethrow;
    } on TimeoutException {
      throw const BcvRateException(
        'El BCV tardó demasiado en responder. Revisa tu conexión e intenta de nuevo.',
      );
    } catch (_) {
      throw const BcvRateException(
        'No se pudo conectar con el BCV. Revisa tu conexión a internet o ingresa la tasa manualmente.',
      );
    }
  }

  /// Analiza el HTML de la página del BCV.
  static BcvRateResult parseHtml(String html, {DateTime? fetchedAt}) {
    final document = html_parser.parse(html);
    final dollarBlock = document.querySelector('#dolar');
    if (dollarBlock == null) {
      throw const BcvRateException(
        'No se encontró el valor del dólar en la página del BCV (#dolar).',
      );
    }

    final strong = dollarBlock.querySelector('strong');
    final rawValue = (strong?.text ?? dollarBlock.text).trim();
    final rate = parseRateText(rawValue);
    if (rate == null) {
      throw const BcvRateException(
        'El valor publicado en #dolar no tiene un formato reconocible.',
      );
    }

    return BcvRateResult(
      rate: rate,
      fetchedAt: fetchedAt ?? DateTime.now(),
      valueDate: _parseValueDate(document),
    );
  }

  /// Convierte textos como `949,22260000`, `1.234,56` o `1,234.56` a double.
  static double? parseRateText(String raw) {
    final match = RegExp(r'\d[\d.,]*').firstMatch(raw);
    if (match == null) return null;

    var text = match.group(0)!.replaceAll(RegExp(r'[.,]+$'), '');
    if (text.isEmpty) return null;

    final hasComma = text.contains(',');
    final hasDot = text.contains('.');

    if (hasComma && hasDot) {
      if (text.lastIndexOf(',') > text.lastIndexOf('.')) {
        // 1.234,56 -> 1234.56
        text = text.replaceAll('.', '').replaceAll(',', '.');
      } else {
        // 1,234.56 -> 1234.56
        text = text.replaceAll(',', '');
      }
    } else if (hasComma) {
      final count = ','.allMatches(text).length;
      // Una coma es separador decimal; varias se tratan como miles.
      text = count > 1 ? text.replaceAll(',', '') : text.replaceAll(',', '.');
    } else if (hasDot) {
      final count = '.'.allMatches(text).length;
      // Varios puntos se tratan como separadores de miles.
      if (count > 1) text = text.replaceAll('.', '');
    }

    final value = double.tryParse(text);
    if (value == null || !value.isFinite || value <= 0 || value >= 1e9) {
      return null;
    }
    return value;
  }

  static DateTime? _parseValueDate(Document document) {
    final element = document.querySelector('[property="dc:date"]');
    final content = element?.attributes['content'];
    if (content == null) return null;

    // El contenido viene como 2026-12-28T00:00:00-04:00. Guardamos solo la
    // fecha civil publicada para no correr el día por zona horaria.
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(content);
    if (match == null) return null;

    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) return null;

    return DateTime(year, month, day);
  }
}
