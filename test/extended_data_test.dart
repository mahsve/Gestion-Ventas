import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_app/data/app_database.dart';
import 'package:inventario_app/data/exceptions.dart';
import 'package:inventario_app/data/inventory_repository.dart';
import 'package:inventario_app/data/models.dart';
import 'package:inventario_app/state/catalog_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  final now = DateTime(2026, 2, 10, 9, 0);

  group('Código de barras e imagen del producto', () {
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

    Product product({
      required String name,
      String? barcode,
      String? imagePath,
      int price = 1000,
      int stock = 0,
    }) {
      return Product(
        name: name,
        barcode: barcode,
        imagePath: imagePath,
        priceUsdCents: price,
        stock: stock,
        createdAt: now,
        updatedAt: now,
      );
    }

    test('normaliza el código, guarda la imagen y evita duplicados', () async {
      final firstId = await repository.createProduct(
        product(
          name: 'Harina',
          barcode: '  7591234567890  ',
          imagePath: 'product_images/prod_1.jpg',
        ),
      );
      await repository.createProduct(product(name: 'Arroz'));

      var products = await repository.getProducts();
      final first = products.firstWhere((item) => item.id == firstId);
      expect(first.barcode, '7591234567890');
      expect(first.imagePath, 'product_images/prod_1.jpg');

      await expectLater(
        repository.createProduct(
          product(name: 'Otro', barcode: '7591234567890'),
        ),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            contains('ya está asignado a "Harina"'),
          ),
        ),
      );

      final second = products.firstWhere((item) => item.name == 'Arroz');
      await expectLater(
        repository.updateProduct(
          second.copyWith(
            barcode: '7591234567890',
            updatedAt: DateTime(2026, 2, 11),
          ),
        ),
        throwsA(isA<ValidationException>()),
      );

      // El mismo producto puede conservar su propio código.
      await repository.updateProduct(
        first.copyWith(name: 'Harina PAN', updatedAt: DateTime(2026, 2, 11)),
      );

      // Al liberar el código, otro producto puede usarlo.
      await repository.updateProduct(
        Product(
          id: first.id,
          name: 'Harina PAN',
          priceUsdCents: first.priceUsdCents,
          stock: first.stock,
          createdAt: first.createdAt,
          updatedAt: DateTime(2026, 2, 12),
        ),
      );
      await repository.updateProduct(
        second.copyWith(
          barcode: '7591234567890',
          updatedAt: DateTime(2026, 2, 12),
        ),
      );

      products = await repository.getProducts();
      expect(products.firstWhere((item) => item.id == firstId).barcode, isNull);
      expect(
        products.firstWhere((item) => item.name == 'Arroz').barcode,
        '7591234567890',
      );

      // Los campos vacíos se guardan como NULL.
      await repository.updateProduct(
        products
            .firstWhere((item) => item.id == firstId)
            .copyWith(
              barcode: '   ',
              imagePath: 'product_images/prod_2.jpg',
              updatedAt: DateTime(2026, 2, 13),
            ),
      );
      final updated = (await repository.getProducts()).firstWhere(
        (item) => item.id == firstId,
      );
      expect(updated.barcode, isNull);
      expect(updated.imagePath, 'product_images/prod_2.jpg');
    });

    test(
      'rechaza códigos demasiado largos o con caracteres inválidos',
      () async {
        await expectLater(
          repository.createProduct(product(name: 'Largo', barcode: '1' * 65)),
          throwsA(isA<ValidationException>()),
        );
        await expectLater(
          repository.createProduct(
            product(name: 'Raro', barcode: 'código\nroto'),
          ),
          throwsA(isA<ValidationException>()),
        );
        expect(await repository.getProducts(), isEmpty);
      },
    );

    test(
      'CatalogController.findByBarcode solo devuelve productos activos',
      () async {
        final controller = CatalogController(repository);
        await controller.load();
        final id = await controller.createProduct(
          product(name: 'Café', barcode: 'CAFE-001'),
        );

        expect(controller.findByBarcode(' CAFE-001 ')?.id, id);
        expect(controller.findByBarcode('CAFE-002'), isNull);
        expect(controller.findByBarcode('   '), isNull);

        final current = controller.products.single;
        await controller.updateProduct(
          current.copyWith(active: false, updatedAt: DateTime(2026, 2, 14)),
        );
        expect(controller.findByBarcode('CAFE-001'), isNull);

        controller.dispose();
      },
    );

    test(
      'exportBackupSnapshot incluye tablas y excluye el token de Green API',
      () async {
        final productId = await repository.createProduct(
          product(
            name: 'Harina',
            barcode: '123',
            imagePath: 'img.jpg',
            stock: 2,
          ),
        );
        final clientId = await repository.createClient(
          Client(name: 'Ana', createdAt: now, updatedAt: now),
        );
        await repository.setSettings({
          'bcv_rate': '100',
          'business_name': 'Bodega Ana',
          'green_api_token': 'token-super-secreto',
          'green_api_id_instance': '12345',
        });
        final saleId = await repository.createSale(
          clientId: clientId,
          exchangeRate: 100,
          items: [SaleDraftItem(productId: productId, quantity: 1)],
          initialPaymentUsdCents: 400,
        );
        await repository.addPayment(
          saleId: saleId,
          amountUsdCents: 200,
          exchangeRate: 100,
          method: 'efectivo',
        );

        final snapshot = await repository.exportBackupSnapshot();

        expect(snapshot['app'], 'inventario_app');
        expect(snapshot['schema_version'], 2);
        expect(snapshot['counts'], {
          'products': 1,
          'clients': 1,
          'sales': 1,
          'sale_items': 1,
          'payments': 2,
          'stock_movements': 2,
        });
        final data = snapshot['data'] as Map<String, dynamic>;
        expect((data['products'] as List).single['barcode'], '123');
        expect((data['products'] as List).single['image_path'], 'img.jpg');
        final settings = data['settings'] as Map<String, dynamic>;
        expect(settings['bcv_rate'], '100');
        expect(settings['business_name'], 'Bodega Ana');
        expect(settings['green_api_id_instance'], '12345');
        expect(settings.containsKey('green_api_token'), isFalse);
      },
    );
  });

  group('Migración de base de datos v1 a v2', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('inventario_migration_');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('agrega columnas e índice sin perder productos existentes', () async {
      final path = '${tempDir.path}/inventario_v1.db';
      final oldDb = await databaseFactoryFfiNoIsolate.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE products (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                category TEXT,
                sku TEXT,
                description TEXT,
                price_usd_cents INTEGER NOT NULL,
                cost_usd_cents INTEGER,
                stock INTEGER NOT NULL DEFAULT 0,
                min_stock INTEGER NOT NULL DEFAULT 0,
                active INTEGER NOT NULL DEFAULT 1,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
              )
            ''');
            await db.insert('products', {
              'name': 'Producto v1',
              'price_usd_cents': 1500,
              'stock': 4,
              'min_stock': 1,
              'active': 1,
              'created_at': now.toUtc().toIso8601String(),
              'updated_at': now.toUtc().toIso8601String(),
            });
          },
        ),
      );
      await oldDb.close();

      final upgraded = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate,
        path: path,
      );
      final repository = InventoryRepository(upgraded);

      final products = await repository.getProducts();
      expect(products, hasLength(1));
      expect(products.single.name, 'Producto v1');
      expect(products.single.stock, 4);
      expect(products.single.barcode, isNull);
      expect(products.single.imagePath, isNull);

      final columns = await upgraded.db.rawQuery('PRAGMA table_info(products)');
      final columnNames = columns.map((row) => row['name']).toSet();
      expect(columnNames, containsAll(['barcode', 'image_path']));

      final indexes = await upgraded.db.rawQuery(
        "PRAGMA index_list('products')",
      );
      expect(
        indexes.any((row) => row['name'] == 'idx_products_barcode'),
        isTrue,
      );

      // El índice único parcial impide códigos repetidos.
      await expectLater(
        upgraded.db.insert('products', {
          'name': 'Duplicado',
          'barcode': 'ABC',
          'price_usd_cents': 100,
          'stock': 0,
          'min_stock': 0,
          'active': 1,
          'created_at': now.toUtc().toIso8601String(),
          'updated_at': now.toUtc().toIso8601String(),
        }),
        completes,
      );
      await expectLater(
        upgraded.db.insert('products', {
          'name': 'Duplicado 2',
          'barcode': 'ABC',
          'price_usd_cents': 100,
          'stock': 0,
          'min_stock': 0,
          'active': 1,
          'created_at': now.toUtc().toIso8601String(),
          'updated_at': now.toUtc().toIso8601String(),
        }),
        throwsA(isA<DatabaseException>()),
      );

      await upgraded.close();
    });
  });
}
