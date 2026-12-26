import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_app/core/reminder_message.dart';
import 'package:inventario_app/core/whatsapp_links.dart';
import 'package:inventario_app/data/models.dart';

Sale _sale({
  required int id,
  required int totalCents,
  required int paidCents,
  required DateTime createdAt,
}) {
  return Sale(
    id: id,
    clientId: 1,
    clientName: 'Luis Gómez',
    paymentType: PaymentTypes.credito,
    exchangeRate: 100,
    totalUsdCents: totalCents,
    totalVesCents: totalCents * 100,
    createdAt: createdAt,
    paidUsdCents: paidCents,
  );
}

void main() {
  group('normalizeWhatsAppPhone', () {
    test('convierte números locales venezolanos a formato internacional', () {
      expect(normalizeWhatsAppPhone('0414-1234567'), '584141234567');
      expect(normalizeWhatsAppPhone('4141234567'), '584141234567');
      expect(normalizeWhatsAppPhone('02121234567'), '582121234567');
      expect(normalizeWhatsAppPhone('584141234567'), '584141234567');
      expect(normalizeWhatsAppPhone('00584141234567'), '584141234567');
      expect(normalizeWhatsAppPhone('+58 414-123.45.67'), '584141234567');
    });

    test('respeta números internacionales con +', () {
      expect(normalizeWhatsAppPhone('+1 (555) 123-4567'), '15551234567');
      expect(normalizeWhatsAppPhone('+57 300 123 4567'), '573001234567');
    });

    test('rechaza números vacíos o demasiado cortos', () {
      expect(normalizeWhatsAppPhone(null), isNull);
      expect(normalizeWhatsAppPhone(''), isNull);
      expect(normalizeWhatsAppPhone('123'), isNull);
      expect(normalizeWhatsAppPhone('sin número'), isNull);
      expect(normalizeWhatsAppPhone('+1234567890123456'), isNull);
    });
  });

  group('enlaces de WhatsApp', () {
    test('codifica el mensaje para la app y para wa.me', () {
      const message = 'Hola Luis\nTotal: \$ 35,00 · Bs 33.222,79';
      final appUri = buildWhatsAppAppUri('584141234567', message);
      final webUri = buildWhatsAppWebUri('584141234567', message);

      expect(appUri.scheme, 'whatsapp');
      expect(appUri.host, 'send');
      expect(appUri.queryParameters['phone'], '584141234567');
      expect(appUri.queryParameters['text'], message);
      expect(appUri.toString(), contains('Hola%20Luis%0ATotal'));

      expect(webUri.scheme, 'https');
      expect(webUri.host, 'wa.me');
      expect(webUri.path, '/584141234567');
      expect(webUri.queryParameters['text'], message);
      expect(webUri.toString(), contains('Hola%20Luis%0ATotal'));
    });
  });

  group('buildReminderMessage', () {
    test('incluye saldo USD, equivalente en Bs y tasa BCV con fecha valor', () {
      final message = buildReminderMessage(
        businessName: 'Bodega Ana',
        clientName: 'Luis Gómez',
        pendingSales: [
          _sale(
            id: 2,
            totalCents: 2500,
            paidCents: 0,
            createdAt: DateTime(2026, 12, 27, 10),
          ),
          _sale(
            id: 1,
            totalCents: 1000,
            paidCents: 0,
            createdAt: DateTime(2026, 12, 26, 9),
          ),
        ],
        rate: 949.2226,
        rateValueDate: DateTime(2026, 12, 28),
      );

      expect(message, contains('Hola *Luis Gómez*'));
      expect(message, contains('Te escribe *Bodega Ana*'));
      expect(message, contains('*Total pendiente:* \$ 35,00'));
      expect(message, contains('*Equivalente en bolívares:* Bs 33.222,79'));
      expect(
        message,
        contains('*Tasa BCV vigente:* Bs 949,2226 por USD (valor 28/12/2026)'),
      );
      expect(message, contains('• Venta #1 del 26/12/2026: \$ 10,00'));
      expect(message, contains('• Venta #2 del 27/12/2026: \$ 25,00'));
      // Ordenadas de la más antigua a la más reciente.
      expect(
        message.indexOf('Venta #1'),
        lessThan(message.indexOf('Venta #2')),
      );
    });

    test('solo suma saldos pendientes e indica tasa manual', () {
      final message = buildReminderMessage(
        businessName: 'Mi negocio',
        clientName: 'Ana',
        pendingSales: [
          _sale(
            id: 3,
            totalCents: 2000,
            paidCents: 500,
            createdAt: DateTime(2026, 1, 5),
          ),
        ],
        rate: 100,
        rateIsManual: true,
      );

      expect(message, contains('*Total pendiente:* \$ 15,00'));
      expect(message, contains('*Equivalente en bolívares:* Bs 1.500,00'));
      expect(message, contains('*Tasa aplicada:* Bs 100,00 por USD'));
      expect(message, isNot(contains('Tasa BCV')));
    });

    test('resume el detalle cuando hay más de seis ventas pendientes', () {
      final sales = [
        for (var i = 1; i <= 8; i++)
          _sale(
            id: i,
            totalCents: 1000,
            paidCents: 0,
            createdAt: DateTime(2026, 1, i),
          ),
      ];
      final message = buildReminderMessage(
        businessName: 'Mi negocio',
        clientName: 'Pedro',
        pendingSales: sales,
        rate: 50,
      );

      expect(message, contains('*Total pendiente:* \$ 80,00'));
      expect(message, contains('• y 2 ventas más'));
      expect(message, isNot(contains('Venta #8')));
    });
  });
}
