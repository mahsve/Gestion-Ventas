import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_app/data/app_database.dart';
import 'package:inventario_app/data/exceptions.dart';
import 'package:inventario_app/data/inventory_repository.dart';
import 'package:inventario_app/data/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

  final createdAt = DateTime(2026, 1, 10, 9, 0);

  Future<int> addProduct({
    String name = 'Harina de maíz',
    int priceUsdCents = 1000,
    int stock = 10,
    int minStock = 2,
    bool active = true,
  }) {
    return repository.createProduct(
      Product(
        name: name,
        priceUsdCents: priceUsdCents,
        stock: stock,
        minStock: minStock,
        active: active,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );
  }

  Future<int> addClient({
    String name = 'Ana Pérez',
    String? phone = '04141234567',
  }) {
    return repository.createClient(
      Client(
        name: name,
        phone: phone,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    );
  }

  group('Productos e inventario', () {
    test('crea producto con stock inicial y registra el movimiento', () async {
      final id = await addProduct(stock: 10);

      final products = await repository.getProducts();
      expect(products, hasLength(1));
      expect(products.first.id, id);
      expect(products.first.stock, 10);
      expect(products.first.category, isNull);

      final movements = await repository.getStockMovements(id);
      expect(movements, hasLength(1));
      expect(movements.first.type, StockMovementTypes.inicial);
      expect(movements.first.delta, 10);
    });

    test('no registra movimiento inicial si el stock es cero', () async {
      final id = await addProduct(stock: 0);
      expect(await repository.getStockMovements(id), isEmpty);
    });

    test('editar producto no cambia el stock', () async {
      final id = await addProduct(stock: 7);
      await repository.adjustStock(
        productId: id,
        delta: 3,
        type: StockMovementTypes.entrada,
        reason: 'Compra de reposición',
      );

      final product = (await repository.getProducts()).single;
      expect(product.stock, 10);

      await repository.updateProduct(
        product.copyWith(
          name: 'Harina PAN 1 kg',
          priceUsdCents: 1500,
          stock: 999,
          active: false,
          updatedAt: DateTime(2026, 2, 1),
        ),
      );

      final updated = (await repository.getProducts()).single;
      expect(updated.name, 'Harina PAN 1 kg');
      expect(updated.priceUsdCents, 1500);
      expect(updated.active, isFalse);
      expect(updated.stock, 10, reason: 'updateProduct no debe tocar stock');
    });

    test('ajusta stock y bloquea salidas sin existencias', () async {
      final id = await addProduct(stock: 5);

      await repository.adjustStock(
        productId: id,
        delta: 2,
        type: StockMovementTypes.entrada,
        reason: 'Compra',
      );
      await repository.adjustStock(
        productId: id,
        delta: -3,
        type: StockMovementTypes.ajuste,
        reason: 'Merma',
      );

      expect((await repository.getProducts()).single.stock, 4);

      await expectLater(
        repository.adjustStock(
          productId: id,
          delta: -10,
          type: StockMovementTypes.ajuste,
        ),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            contains('Disponible: 4'),
          ),
        ),
      );
      expect((await repository.getProducts()).single.stock, 4);

      await expectLater(
        repository.adjustStock(
          productId: id,
          delta: 0,
          type: StockMovementTypes.ajuste,
        ),
        throwsA(isA<ValidationException>()),
      );

      final movements = await repository.getStockMovements(id);
      expect(movements.map((movement) => movement.delta).toList(), [-3, 2, 5]);
    });

    test('valida datos del producto', () async {
      await expectLater(
        repository.createProduct(
          Product(
            name: '   ',
            priceUsdCents: 100,
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        ),
        throwsA(isA<ValidationException>()),
      );

      await expectLater(
        repository.adjustStock(
          productId: 999,
          delta: 1,
          type: StockMovementTypes.entrada,
        ),
        throwsA(isA<NotFoundException>()),
      );
    });
  });

  group('Clientes', () {
    test('crea y actualiza clientes limpiando campos vacíos', () async {
      final id = await repository.createClient(
        Client(
          name: '  Luis Gómez  ',
          phone: '   ',
          address: 'Av. Principal',
          notes: '',
          createdAt: createdAt,
          updatedAt: createdAt,
        ),
      );

      var clients = await repository.getClients();
      expect(clients, hasLength(1));
      expect(clients.single.name, 'Luis Gómez');
      expect(clients.single.phone, isNull);
      expect(clients.single.address, 'Av. Principal');
      expect(clients.single.notes, isNull);
      expect(clients.single.initials, 'LG');

      await repository.updateClient(
        clients.single.copyWithForTest(name: 'Luis Gómez Jr.', phone: '0414'),
      );

      clients = await repository.getClients();
      expect(clients.single.name, 'Luis Gómez Jr.');
      expect(clients.single.phone, '0414');
      expect(clients.single.address, 'Av. Principal');
      expect(clients.single.id, id);
    });
  });

  group('Ventas a crédito y pagos', () {
    test(
      'venta a crédito por defecto con abono inicial y pago posterior',
      () async {
        final productA = await addProduct(name: 'Producto A', stock: 10);
        final productB = await addProduct(
          name: 'Producto B',
          priceUsdCents: 550,
          stock: 4,
        );
        final client = await addClient();

        final saleId = await repository.createSale(
          clientId: client,
          exchangeRate: 100,
          items: [
            SaleDraftItem(productId: productA, quantity: 2),
            SaleDraftItem(productId: productB, quantity: 3),
          ],
          initialPaymentUsdCents: 500,
          paymentMethod: 'efectivo',
        );

        var detail = await repository.getSaleDetail(saleId);
        var sale = detail.sale;
        expect(sale.paymentType, PaymentTypes.credito);
        expect(sale.clientName, 'Ana Pérez');
        expect(sale.exchangeRate, 100);
        expect(sale.totalUsdCents, 3650);
        expect(sale.totalVesCents, 365000);
        expect(sale.paidUsdCents, 500);
        expect(sale.balanceUsdCents, 3150);
        expect(sale.isPending, isTrue);
        expect(sale.isPaid, isFalse);
        expect(sale.statusLabel, 'Pendiente');

        expect(detail.items, hasLength(2));
        expect(detail.payments, hasLength(1));
        expect(detail.payments.single.kind, 'inicial');
        expect(detail.payments.single.amountUsdCents, 500);
        expect(detail.payments.single.amountVesCents, 50000);

        var products = await repository.getProducts();
        final updatedA = products.firstWhere(
          (product) => product.id == productA,
        );
        final updatedB = products.firstWhere(
          (product) => product.id == productB,
        );
        expect(updatedA.stock, 8);
        expect(updatedB.stock, 1);

        final movementA = await repository.getStockMovements(productA);
        expect(movementA.first.type, StockMovementTypes.salidaVenta);
        expect(movementA.first.delta, -2);
        expect(movementA.first.referenceId, saleId);

        await expectLater(
          repository.addPayment(
            saleId: saleId,
            amountUsdCents: 3200,
            exchangeRate: 110,
            method: 'efectivo',
          ),
          throwsA(
            isA<ValidationException>().having(
              (error) => error.message,
              'message',
              contains('supera el saldo pendiente'),
            ),
          ),
        );

        await repository.addPayment(
          saleId: saleId,
          amountUsdCents: 3150,
          exchangeRate: 110,
          method: 'pago_movil',
          note: 'Resto del pago',
        );

        detail = await repository.getSaleDetail(saleId);
        sale = detail.sale;
        expect(sale.paidUsdCents, 3650);
        expect(sale.balanceUsdCents, 0);
        expect(sale.isPaid, isTrue);
        expect(sale.isPending, isFalse);
        expect(sale.statusLabel, 'Pagada');
        expect(detail.payments, hasLength(2));
        expect(detail.payments.last.kind, 'abono');
        expect(detail.payments.last.method, 'pago_movil');
        expect(detail.payments.last.amountVesCents, 346500);
        expect(detail.payments.last.note, 'Resto del pago');

        final sales = await repository.getSales();
        expect(sales, hasLength(1));
        expect(sales.single.paidUsdCents, 3650);

        await expectLater(
          repository.addPayment(
            saleId: saleId,
            amountUsdCents: 1,
            exchangeRate: 110,
            method: 'efectivo',
          ),
          throwsA(
            isA<ValidationException>().having(
              (error) => error.message,
              'message',
              contains('ya está pagada'),
            ),
          ),
        );
      },
    );

    test('venta de contado registra el pago completo sin cliente', () async {
      final product = await addProduct(priceUsdCents: 2500, stock: 3);

      final saleId = await repository.createSale(
        clientId: null,
        paymentType: PaymentTypes.contado,
        exchangeRate: 50,
        items: [SaleDraftItem(productId: product, quantity: 2)],
      );

      final detail = await repository.getSaleDetail(saleId);
      final sale = detail.sale;
      expect(sale.isCredit, isFalse);
      expect(sale.clientId, isNull);
      expect(sale.clientName, isNull);
      expect(sale.totalUsdCents, 5000);
      expect(sale.totalVesCents, 250000);
      expect(sale.paidUsdCents, 5000);
      expect(sale.isPaid, isTrue);
      expect(sale.balanceUsdCents, 0);
      expect(sale.isPending, isFalse);

      expect(detail.payments, hasLength(1));
      expect(detail.payments.single.kind, 'contado');
      expect(detail.payments.single.amountUsdCents, 5000);
      expect(detail.payments.single.amountVesCents, 250000);
      expect(detail.payments.single.method, 'efectivo');

      expect((await repository.getProducts()).single.stock, 1);

      await expectLater(
        repository.addPayment(
          saleId: saleId,
          amountUsdCents: 100,
          exchangeRate: 50,
          method: 'efectivo',
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test('rechaza ventas inválidas sin afectar stock ni ventas', () async {
      final product = await addProduct(stock: 2);
      final client = await addClient();
      final item = [SaleDraftItem(productId: product, quantity: 3)];

      await expectLater(
        repository.createSale(
          clientId: null,
          exchangeRate: 100,
          items: [SaleDraftItem(productId: product, quantity: 1)],
        ),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            contains('Selecciona un cliente'),
          ),
        ),
      );

      await expectLater(
        repository.createSale(
          clientId: client,
          exchangeRate: 100,
          items: const [],
        ),
        throwsA(isA<ValidationException>()),
      );

      await expectLater(
        repository.createSale(clientId: client, exchangeRate: 0, items: item),
        throwsA(isA<ValidationException>()),
      );

      await expectLater(
        repository.createSale(clientId: client, exchangeRate: 100, items: item),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            contains('Stock insuficiente'),
          ),
        ),
      );

      await expectLater(
        repository.createSale(
          clientId: client,
          exchangeRate: 100,
          items: [SaleDraftItem(productId: product, quantity: 2)],
          initialPaymentUsdCents: 2001,
        ),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            contains('abono inicial'),
          ),
        ),
      );

      await expectLater(
        repository.createSale(
          clientId: 999,
          exchangeRate: 100,
          items: [SaleDraftItem(productId: product, quantity: 1)],
        ),
        throwsA(isA<ValidationException>()),
      );

      await expectLater(
        repository.createSale(
          clientId: client,
          exchangeRate: 100,
          items: const [SaleDraftItem(productId: 999, quantity: 1)],
        ),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            contains('ya no existe'),
          ),
        ),
      );

      expect((await repository.getProducts()).single.stock, 2);
      expect(await repository.getSales(), isEmpty);

      final productRow = (await repository.getProducts()).single;
      await repository.updateProduct(
        productRow.copyWith(active: false, updatedAt: DateTime(2026, 2, 2)),
      );
      await expectLater(
        repository.createSale(
          clientId: client,
          exchangeRate: 100,
          items: [SaleDraftItem(productId: product, quantity: 1)],
        ),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            contains('inactivo'),
          ),
        ),
      );
      expect((await repository.getProducts()).single.stock, 2);
      expect(await repository.getSales(), isEmpty);
    });

    test('usa el precio actual de la base de datos al vender', () async {
      final product = await addProduct(priceUsdCents: 1000, stock: 5);
      final client = await addClient();
      final productRow = (await repository.getProducts()).single;
      await repository.updateProduct(
        productRow.copyWith(
          priceUsdCents: 1250,
          updatedAt: DateTime(2026, 2, 3),
        ),
      );

      final saleId = await repository.createSale(
        clientId: client,
        exchangeRate: 80,
        items: [SaleDraftItem(productId: product, quantity: 2)],
      );

      final detail = await repository.getSaleDetail(saleId);
      expect(detail.sale.totalUsdCents, 2500);
      expect(detail.items.single.unitPriceUsdCents, 1250);
      expect(detail.items.single.subtotalUsdCents, 2500);
    });

    test('anular venta devuelve stock y excluye la deuda', () async {
      final product = await addProduct(stock: 5);
      final client = await addClient();
      final saleId = await repository.createSale(
        clientId: client,
        exchangeRate: 100,
        items: [SaleDraftItem(productId: product, quantity: 3)],
        initialPaymentUsdCents: 500,
      );

      expect((await repository.getProducts()).single.stock, 2);

      final voidTime = DateTime.now().add(const Duration(minutes: 1));
      await repository.voidSale(
        saleId,
        reason: 'Error de carga',
        now: voidTime,
      );

      final detail = await repository.getSaleDetail(saleId);
      expect(detail.sale.isVoided, isTrue);
      expect(detail.sale.isActive, isFalse);
      expect(detail.sale.isPending, isFalse);
      expect(detail.sale.balanceUsdCents, 0);
      expect(detail.sale.statusLabel, 'Anulada');
      expect(detail.sale.voidedAt, voidTime);
      expect(detail.sale.voidReason, 'Error de carga');
      expect(detail.payments, hasLength(1));

      expect((await repository.getProducts()).single.stock, 5);
      final movements = await repository.getStockMovements(product);
      expect(movements.first.type, StockMovementTypes.devolucion);
      expect(movements.first.delta, 3);

      final sales = await repository.getSales();
      expect(sales, hasLength(1));
      expect(sales.single.isVoided, isTrue);

      await expectLater(
        repository.addPayment(
          saleId: saleId,
          amountUsdCents: 100,
          exchangeRate: 100,
          method: 'efectivo',
        ),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            contains('anulada'),
          ),
        ),
      );

      await expectLater(
        repository.voidSale(saleId),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            contains('ya está anulada'),
          ),
        ),
      );
      expect((await repository.getProducts()).single.stock, 5);
    });

    test('detalle de venta inexistente lanza NotFoundException', () async {
      await expectLater(
        repository.getSaleDetail(123),
        throwsA(isA<NotFoundException>()),
      );
    });
  });

  group('Configuración', () {
    test('guarda y lee valores de configuración', () async {
      expect(await repository.getSettings(), isEmpty);

      await repository.setSettings({
        'bcv_rate': '949.2226',
        'bcv_rate_source': 'bcv',
      });
      await repository.setSetting('bcv_rate', '950.5');

      final settings = await repository.getSettings();
      expect(settings['bcv_rate'], '950.5');
      expect(settings['bcv_rate_source'], 'bcv');
    });
  });
}

extension on Client {
  Client copyWithForTest({String? name, String? phone}) {
    return Client(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      address: address,
      notes: notes,
      active: active,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
