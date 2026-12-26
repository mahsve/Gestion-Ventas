import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:inventario_app/data/app_database.dart';
import 'package:inventario_app/data/bcv_rate_service.dart';
import 'package:inventario_app/data/exceptions.dart';
import 'package:inventario_app/data/green_api_service.dart';
import 'package:inventario_app/data/inventory_repository.dart';
import 'package:inventario_app/data/models.dart';
import 'package:inventario_app/state/catalog_controller.dart';
import 'package:inventario_app/state/clients_controller.dart';
import 'package:inventario_app/state/sales_controller.dart';
import 'package:inventario_app/state/settings_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late InventoryRepository repository;

  setUp(() async {
    database = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    repository = InventoryRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  group('SettingsController', () {
    test(
      'sin tasa, autoSyncIfNeeded consulta el BCV y persiste la tasa',
      () async {
        final fake = FakeBcvRateService(
          rate: 949.2226,
          valueDate: DateTime(2026, 12, 28),
        );
        final controller = SettingsController(repository, fake);
        await controller.load();

        expect(controller.hasRate, isFalse);
        expect(controller.rate, 0);
        expect(controller.isStale, isTrue);
        expect(fake.callCount, 0);

        await controller.autoSyncIfNeeded();

        expect(fake.callCount, 1);
        expect(controller.hasRate, isTrue);
        expect(controller.rate, 949.2226);
        expect(controller.valueDate, DateTime(2026, 12, 28));
        expect(controller.isManual, isFalse);
        expect(controller.errorMessage, isNull);
        expect(controller.isStale, isFalse);

        // Una segunda llamada inmediata no vuelve a consultar.
        await controller.autoSyncIfNeeded();
        expect(fake.callCount, 1);

        // Otro controlador lee la tasa persistida.
        final reloaded = SettingsController(repository, FakeBcvRateService());
        await reloaded.load();
        expect(reloaded.rate, 949.2226);
        expect(reloaded.source, 'bcv');
        expect(reloaded.valueDate, DateTime(2026, 12, 28));
        controller.dispose();
        reloaded.dispose();
      },
    );

    test('si el BCV falla conserva la tasa previa y expone el error', () async {
      final fake = FakeBcvRateService(
        rate: 100,
        error: const BcvRateException('Sin conexión con el BCV'),
      );
      final controller = SettingsController(repository, fake);
      await controller.load();
      await repository.setSettings({
        SettingsController.rateKey: '90.5',
        SettingsController.updatedAtKey: DateTime.now()
            .subtract(const Duration(hours: 8))
            .toIso8601String(),
        SettingsController.sourceKey: 'bcv',
      });
      await controller.load();

      expect(controller.rate, 90.5);
      expect(controller.isStale, isTrue);

      await controller.autoSyncIfNeeded();

      expect(fake.callCount, 1);
      expect(controller.rate, 90.5, reason: 'mantiene la última tasa guardada');
      expect(controller.errorMessage, 'Sin conexión con el BCV');
      expect(controller.syncing, isFalse);
      controller.dispose();
    });

    test('la tasa manual se guarda como respaldo y se valida', () async {
      final controller = SettingsController(repository, FakeBcvRateService());
      await controller.load();

      await controller.setManualRate(120.75);

      expect(controller.rate, 120.75);
      expect(controller.isManual, isTrue);
      expect(controller.errorMessage, isNull);

      final reloaded = SettingsController(repository, FakeBcvRateService());
      await reloaded.load();
      expect(reloaded.rate, 120.75);
      expect(reloaded.isManual, isTrue);

      await expectLater(
        controller.setManualRate(0),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        controller.setManualRate(double.nan),
        throwsA(isA<ValidationException>()),
      );
      controller.dispose();
      reloaded.dispose();
    });
  });

  group('Controladores de inventario y ventas', () {
    test('flujo completo: vender a crédito, abonar y anular', () async {
      final catalog = CatalogController(repository);
      final clients = ClientsController(repository);
      final sales = SalesController(repository);
      await Future.wait([catalog.load(), clients.load(), sales.load()]);

      final now = DateTime.now();
      final productId = await catalog.createProduct(
        Product(
          name: 'Arroz 1 kg',
          priceUsdCents: 1200,
          stock: 10,
          minStock: 2,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final clientId = await clients.createClient(
        Client(name: 'Carlos Ruiz', createdAt: now, updatedAt: now),
      );

      expect(catalog.products, hasLength(1));
      expect(catalog.lowStockCount, 0);

      final saleId = await sales.createSale(
        clientId: clientId,
        exchangeRate: 100,
        items: [SaleDraftItem(productId: productId, quantity: 3)],
      );
      await catalog.load();

      expect(sales.sales, hasLength(1));
      expect(sales.pendingCount, 1);
      expect(sales.totalReceivableUsdCents, 3600);
      expect(sales.debtForClient(clientId), 3600);
      expect(sales.pendingSalesForClient(clientId), hasLength(1));
      expect(sales.salesForClient(clientId), hasLength(1));
      expect(sales.activeSales, hasLength(1));
      expect(catalog.products.single.stock, 7);

      await sales.addPayment(
        saleId: saleId,
        amountUsdCents: 1600,
        exchangeRate: 105,
        method: 'transferencia',
      );

      expect(sales.debtForClient(clientId), 2000);
      expect(sales.totalReceivableUsdCents, 2000);
      final detail = await sales.getSaleDetail(saleId);
      expect(detail.payments, hasLength(1));
      expect(detail.payments.single.amountVesCents, 168000);

      await sales.voidSale(saleId, reason: 'Prueba');
      await catalog.load();

      expect(sales.sales.single.isVoided, isTrue);
      expect(sales.pendingCount, 0);
      expect(sales.totalReceivableUsdCents, 0);
      expect(sales.debtForClient(clientId), 0);
      expect(sales.activeSales, isEmpty);
      expect(catalog.products.single.stock, 10);

      // Al dejar el stock en el mínimo, aparece como stock bajo.
      await catalog.adjustStock(
        productId: productId,
        delta: -8,
        type: StockMovementTypes.ajuste,
        reason: 'Conteo',
      );
      expect(catalog.products.single.stock, 2);
      expect(catalog.lowStockCount, 1);
      expect(catalog.lowStockProducts.single.name, 'Arroz 1 kg');
      expect(catalog.categories, isEmpty);

      catalog.dispose();
      clients.dispose();
      sales.dispose();
    });
  });

  group('SettingsController: negocio y Green API', () {
    test('guarda nombre del negocio y lo restaura', () async {
      final controller = SettingsController(repository, FakeBcvRateService());
      await controller.load();
      expect(controller.businessName, 'Mi negocio');

      await controller.setBusinessName('  Bodega Ana  ');
      expect(controller.businessName, 'Bodega Ana');

      final reloaded = SettingsController(repository, FakeBcvRateService());
      await reloaded.load();
      expect(reloaded.businessName, 'Bodega Ana');

      await reloaded.setBusinessName('   ');
      expect(reloaded.businessName, 'Mi negocio');

      controller.dispose();
      reloaded.dispose();
    });

    test('valida, guarda, usa y limpia credenciales de Green API', () async {
      late http.Request captured;
      final fakeClient = MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode({'idMessage': 'MSG-1'}), 200);
      });
      final controller = SettingsController(
        repository,
        FakeBcvRateService(),
        greenApiService: GreenApiService(client: fakeClient),
      );
      await controller.load();
      expect(controller.hasGreenApi, isFalse);

      await expectLater(
        () => controller.sendGreenApiMessage(
          phoneDigits: '584141234567',
          message: 'Hola',
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        controller.saveGreenApiConfig(idInstance: 'abc', apiToken: 'token'),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        controller.saveGreenApiConfig(idInstance: '123', apiToken: '   '),
        throwsA(isA<ValidationException>()),
      );

      await controller.saveGreenApiConfig(
        idInstance: ' 1101000000 ',
        apiToken: ' token-secreto ',
      );
      expect(controller.hasGreenApi, isTrue);
      expect(controller.greenApiIdInstance, '1101000000');

      final messageId = await controller.sendGreenApiMessage(
        phoneDigits: '584141234567',
        message: 'Hola Luis',
      );
      expect(messageId, 'MSG-1');
      expect(captured.url.toString(), contains('/waInstance1101000000/'));
      expect(jsonDecode(captured.body)['chatId'], '584141234567@c.us');

      final reloaded = SettingsController(
        repository,
        FakeBcvRateService(),
        greenApiService: GreenApiService(client: fakeClient),
      );
      await reloaded.load();
      expect(reloaded.hasGreenApi, isTrue);
      expect(reloaded.greenApiToken, 'token-secreto');

      await reloaded.clearGreenApiConfig();
      expect(reloaded.hasGreenApi, isFalse);
      expect((await repository.getSettings())['green_api_token'], '');

      controller.dispose();
      reloaded.dispose();
    });
  });
}
