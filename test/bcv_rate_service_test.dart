import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:inventario_app/data/bcv_certificates.dart';
import 'package:inventario_app/data/bcv_rate_service.dart';

const String _fixtureHtml = '''
<!DOCTYPE html>
<html lang="es">
<body>
  <div id="euro" class="col-sm-12"><div class="row"><strong>1.020,50</strong></div></div>
  <div id="dolar" class="col-sm-12 col-xs-12 ">
    <div class="field-content">
      <div class="row recuadrotsmc">
        <div class="col-sm-6 col-xs-6">
          <span>USD</span>
        </div>
        <div class="col-sm-6 col-xs-6 centrado textp" style="font-weight: bold;">
          <strong class="strong-tb">949,22260000</strong>
        </div>
      </div>
    </div>
  </div>
  <div class="pull-right dinpro center">
    Fecha Valor:
    <span property="dc:date" datatype="xsd:dateTime"
      content="2026-12-28T00:00:00-04:00" class="date-display-single">
      Lunes, 28 Diciembre 2026
    </span>
  </div>
</body>
</html>
''';

void main() {
  group('BcvRateService.parseRateText', () {
    test('interpreta el formato publicado por el BCV', () {
      expect(BcvRateService.parseRateText('949,22260000'), 949.2226);
      expect(BcvRateService.parseRateText(' 36,50000000 '), 36.5);
    });

    test('soporta separadores de miles y textos con prefijo', () {
      expect(BcvRateService.parseRateText('1.234,56'), 1234.56);
      expect(BcvRateService.parseRateText('1,234.56'), 1234.56);
      expect(BcvRateService.parseRateText('Bs. 36,50'), 36.5);
      expect(BcvRateService.parseRateText('USD 38.50'), 38.5);
      expect(BcvRateService.parseRateText('1.234.567,89'), 1234567.89);
    });

    test('rechaza valores inválidos o fuera de rango', () {
      expect(BcvRateService.parseRateText(''), isNull);
      expect(BcvRateService.parseRateText('sin datos'), isNull);
      expect(BcvRateService.parseRateText('0,00'), isNull);
      expect(BcvRateService.parseRateText('-'), isNull);
    });
  });

  group('BcvRateService.parseHtml', () {
    test('lee la tasa del div#dolar y la fecha valor', () {
      final result = BcvRateService.parseHtml(
        _fixtureHtml,
        fetchedAt: DateTime(2026, 12, 26, 14, 30),
      );

      expect(result.rate, 949.2226);
      expect(result.valueDate, DateTime(2026, 12, 28));
      expect(result.fetchedAt, DateTime(2026, 12, 26, 14, 30));
    });

    test('ignora otros divisores como el euro', () {
      final html = _fixtureHtml.replaceFirst('949,22260000', '123,4567');
      final result = BcvRateService.parseHtml(html);
      expect(result.rate, 123.4567);
    });

    test('falla si no existe el bloque #dolar', () {
      expect(
        () => BcvRateService.parseHtml(
          '<html><body><div id="euro">1,00</div></body></html>',
        ),
        throwsA(isA<BcvRateException>()),
      );
    });

    test('falla si el contenido de #dolar no es un número', () {
      final html = _fixtureHtml.replaceFirst('949,22260000', 'N/D');
      expect(
        () => BcvRateService.parseHtml(html),
        throwsA(isA<BcvRateException>()),
      );
    });

    test('tolera la ausencia de fecha valor', () {
      final html = _fixtureHtml.replaceFirst(
        RegExp(
          r'<div class="pull-right dinpro center">.*?</div>',
          dotAll: true,
        ),
        '',
      );
      final result = BcvRateService.parseHtml(html);
      expect(result.rate, 949.2226);
      expect(result.valueDate, isNull);
    });
  });

  group('certificado intermedio del BCV', () {
    test('es un PEM válido que Dart puede cargar como ancla de confianza', () {
      final context = SecurityContext(withTrustedRoots: false);
      expect(
        () => context.setTrustedCertificatesBytes(
          utf8.encode(bcvIntermediateCertificatePem),
        ),
        returnsNormally,
      );
    });
  });

  group('BcvRateService.fetchRate', () {
    test('descarga y analiza la página del BCV', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), 'https://www.bcv.org.ve/');
        expect(request.headers['User-Agent'], contains('Mozilla'));
        return http.Response.bytes(
          utf8.encode(_fixtureHtml),
          200,
          headers: {'content-type': 'text/html; charset=utf-8'},
        );
      });
      final service = BcvRateService(client: client);
      final result = await service.fetchRate();
      expect(result.rate, 949.2226);
      expect(result.valueDate, DateTime(2026, 12, 28));
    });

    test('informa error cuando el BCV responde con otro estado', () async {
      final client = MockClient((_) async => http.Response('Error', 503));
      final service = BcvRateService(client: client);
      await expectLater(
        service.fetchRate(),
        throwsA(
          isA<BcvRateException>().having(
            (error) => error.message,
            'message',
            contains('503'),
          ),
        ),
      );
    });

    test('convierte fallos de red en un mensaje amigable', () async {
      final client = MockClient((_) async => throw Exception('sin red'));
      final service = BcvRateService(client: client);
      await expectLater(
        service.fetchRate(),
        throwsA(
          isA<BcvRateException>().having(
            (error) => error.message,
            'message',
            contains('No se pudo conectar'),
          ),
        ),
      );
    });
  });
}
