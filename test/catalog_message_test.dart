import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_app/core/catalog_message.dart';
import 'package:inventario_app/core/whatsapp_links.dart';
import 'package:inventario_app/data/models.dart';

Product _product({
  required String name,
  int priceCents = 1000,
  String? category,
}) {
  return Product(
    name: name,
    category: category,
    priceUsdCents: priceCents,
    stock: 5,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

void main() {
  group('buildCatalogMessage', () {
    test('incluye cada producto con precio USD/Bs, categoría y tasa BCV', () {
      final message = buildCatalogMessage(
        businessName: 'Bodega Ana',
        products: [
          _product(
            name: 'Harina PAN 1 kg',
            priceCents: 1000,
            category: 'Alimentos',
          ),
          _product(name: 'Jabón', priceCents: 550),
        ],
        rate: 949.2226,
        rateValueDate: DateTime(2026, 12, 28),
      );

      expect(message, startsWith('*Bodega Ana*\n_Catálogo de productos_'));
      expect(
        message,
        contains('*Harina PAN 1 kg*\n_Alimentos_\n\$ 10,00 · Bs 9.492,23'),
      );
      expect(message, contains('*Jabón*\n\$ 5,50 · Bs 5.220,72'));
      expect(
        message,
        contains('*Tasa BCV:* Bs 949,2226 por USD (valor 28/12/2026)'),
      );
      expect(
        message,
        contains('Precios en Bs referenciales según la tasa del día.'),
      );
    });

    test('indica cuando la tasa es manual y omite el aviso de tasa BCV', () {
      final message = buildCatalogMessage(
        businessName: 'Mi negocio',
        products: [_product(name: 'Café', priceCents: 1000)],
        rate: 100,
        rateIsManual: true,
      );

      expect(message, contains('*Tasa aplicada:* Bs 100,00 por USD'));
      expect(message, isNot(contains('Tasa BCV')));
      expect(message, isNot(contains('referenciales')));
    });

    test('si no hay tasa muestra solo precios en USD', () {
      final message = buildCatalogMessage(
        businessName: 'Mi negocio',
        products: [_product(name: 'Café', priceCents: 1000)],
        rate: 0,
      );

      expect(message, contains('*Café*\n\$ 10,00'));
      expect(message, isNot(contains('Bs ')));
      expect(
        message,
        contains('Tasa BCV no disponible: precios mostrados solo en dólares.'),
      );
    });

    test('usa "Catálogo" si el negocio no tiene nombre', () {
      final message = buildCatalogMessage(
        businessName: '   ',
        products: [_product(name: 'Producto')],
        rate: 50,
      );

      expect(message, startsWith('*Catálogo*\n'));
    });
  });

  group('enlaces para elegir contacto de WhatsApp', () {
    test('construye enlaces sin teléfono con el texto codificado', () {
      const message = 'Catálogo\nHarina: \$ 10,00';
      final appUri = buildWhatsAppContactPickerAppUri(message);
      final webUri = buildWhatsAppContactPickerWebUri(message);

      expect(appUri.scheme, 'whatsapp');
      expect(appUri.host, 'send');
      expect(appUri.queryParameters['text'], message);
      expect(
        appUri.toString(),
        startsWith('whatsapp://send?text=Cat%C3%A1logo'),
      );

      expect(webUri.scheme, 'https');
      expect(webUri.host, 'wa.me');
      expect(webUri.path, '/');
      expect(webUri.queryParameters['text'], message);
    });
  });
}
