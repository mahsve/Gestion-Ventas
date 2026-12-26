import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:inventario_app/data/green_api_service.dart';

void main() {
  group('GreenApiService', () {
    test('envía chatId, mensaje y devuelve el idMessage', () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({'idMessage': 'ABC123'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final service = GreenApiService(client: client);

      final id = await service.sendMessage(
        idInstance: '1101000000',
        apiToken: 'token-secreto',
        phoneDigits: '584141234567',
        message: 'Hola *Luis* 👋\nTotal: \$ 10,00',
      );

      expect(id, 'ABC123');
      expect(captured.method, 'POST');
      expect(
        captured.url.toString(),
        'https://api.greenapi.com/waInstance1101000000/sendMessage/token-secreto',
      );
      expect(captured.headers['Content-Type'], contains('application/json'));
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['chatId'], '584141234567@c.us');
      expect(body['message'], 'Hola *Luis* 👋\nTotal: \$ 10,00');
    });

    test('traduce credenciales rechazadas a un mensaje claro', () async {
      final client = MockClient(
        (_) async => http.Response('<html>Forbidden</html>', 403),
      );
      final service = GreenApiService(client: client);

      await expectLater(
        service.sendMessage(
          idInstance: '1',
          apiToken: 'malo',
          phoneDigits: '584141234567',
          message: 'Hola',
        ),
        throwsA(
          isA<GreenApiException>().having(
            (error) => error.message,
            'message',
            allOf(contains('rechazó las credenciales'), contains('vinculado')),
          ),
        ),
      );
    });

    test(
      'muestra el detalle de error de la API cuando responde JSON',
      () async {
        final client = MockClient(
          (_) async => http.Response(
            jsonEncode({'message': 'Instance is not authorized'}),
            400,
          ),
        );
        final service = GreenApiService(client: client);

        await expectLater(
          service.sendMessage(
            idInstance: '1',
            apiToken: 'token',
            phoneDigits: '584141234567',
            message: 'Hola',
          ),
          throwsA(
            isA<GreenApiException>().having(
              (error) => error.message,
              'message',
              allOf(contains('(400)'), contains('Instance is not authorized')),
            ),
          ),
        );
      },
    );

    test('valida credenciales vacías y fallos de red', () async {
      final service = GreenApiService(
        client: MockClient((_) async => throw Exception('sin red')),
      );

      await expectLater(
        service.sendMessage(
          idInstance: '',
          apiToken: 'x',
          phoneDigits: '584141234567',
          message: 'Hola',
        ),
        throwsA(isA<GreenApiException>()),
      );

      await expectLater(
        service.sendMessage(
          idInstance: '1',
          apiToken: 'x',
          phoneDigits: '',
          message: 'Hola',
        ),
        throwsA(isA<GreenApiException>()),
      );

      await expectLater(
        service.sendMessage(
          idInstance: '1',
          apiToken: 'x',
          phoneDigits: '584141234567',
          message: 'Hola',
        ),
        throwsA(
          isA<GreenApiException>().having(
            (error) => error.message,
            'message',
            contains('No se pudo conectar'),
          ),
        ),
      );
    });

    test('falla si la respuesta 200 no trae idMessage', () async {
      final service = GreenApiService(
        client: MockClient((_) async => http.Response('{}', 200)),
      );

      await expectLater(
        service.sendMessage(
          idInstance: '1',
          apiToken: 'x',
          phoneDigits: '584141234567',
          message: 'Hola',
        ),
        throwsA(
          isA<GreenApiException>().having(
            (error) => error.message,
            'message',
            contains('sin idMessage'),
          ),
        ),
      );
    });
  });
}
