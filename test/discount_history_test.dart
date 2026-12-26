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
  final now = DateTime(2026, 3, 1, 10, 0);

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

  Future<int> addProduct({
    String name = 'Producto',
    int price = 1000,
    int stock = 10,
    bool active = true,
  }) {
    return repository.createProduct(
      Product(
        name: name,
        priceUsdCents: price,
        stock: stock,
        minStock: 0,
        active: active,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<int> addClient({String name = 'Ana Pérez'}) {
    return repository.createClient(
      Client(name: name, createdAt: now, updatedAt: now),
    );
  }

  group('Descuentos en ventas', () {
    test(
      'descuento por porcentaje en venta a crédito con abono inicial',
      () async {
        final productId = await addProduct(price: 1000, stock: 10);
        final clientId = await addClient();

        final saleId = await repository.createSale(
          clientId: clientId,
          exchangeRate: 100,
          items: [SaleDraftItem(productId: productId, quantity: 3)],
          initialPaymentUsdCents: 500,
          discountType: DiscountTypes.porcentaje,
          discountValue: 10,
        );

        var detail = await repository.getSaleDetail(saleId);
        var sale = detail.sale;
        expect(sale.subtotalUsdCents, 3000);
        expect(sale.discountUsdCents, 300);
        expect(sale.discountType, DiscountTypes.porcentaje);
        expect(sale.discountValue, 10);
        expect(sale.totalUsdCents, 2700);
        expect(sale.totalVesCents, 270000);
        expect(sale.paidUsdCents, 500);
        expect(sale.balanceUsdCents, 2200);
        expect(sale.deductsInventory, isTrue);
        expect(detail.payments.single.amountUsdCents, 500);
        expect((await repository.getProducts()).single.stock, 7);

        await expectLater(
          repository.addPayment(
            saleId: saleId,
            amountUsdCents: 2201,
            exchangeRate: 100,
            method: 'efectivo',
          ),
          throwsA(isA<ValidationException>()),
        );
        await repository.addPayment(
          saleId: saleId,
          amountUsdCents: 2200,
          exchangeRate: 100,
          method: 'pago_movil',
        );
        detail = await repository.getSaleDetail(saleId);
        sale = detail.sale;
        expect(sale.isPaid, isTrue);
        expect(sale.balanceUsdCents, 0);
        expect(detail.payments, hasLength(2));
      },
    );

    test('descuento por monto absoluto en venta de contado', () async {
      final productId = await addProduct(price: 1250, stock: 5);

      final saleId = await repository.createSale(
        clientId: null,
        paymentType: PaymentTypes.contado,
        exchangeRate: 100,
        items: [SaleDraftItem(productId: productId, quantity: 2)],
        discountType: DiscountTypes.monto,
        discountValue: 3.75,
      );

      final detail = await repository.getSaleDetail(saleId);
      final sale = detail.sale;
      expect(sale.subtotalUsdCents, 2500);
      expect(sale.discountUsdCents, 375);
      expect(sale.discountType, DiscountTypes.monto);
      expect(sale.discountValue, 3.75);
      expect(sale.totalUsdCents, 2125);
      expect(sale.totalVesCents, 212500);
      expect(sale.isPaid, isTrue);
      expect(detail.payments.single.amountUsdCents, 2125);
      expect(detail.payments.single.kind, 'contado');
      expect((await repository.getProducts()).single.stock, 3);
    });

    test('redondea el descuento porcentual a centavos', () async {
      final productId = await addProduct(price: 333, stock: 5);
      final clientId = await addClient();

      final saleId = await repository.createSale(
        clientId: clientId,
        exchangeRate: 100,
        items: [SaleDraftItem(productId: productId, quantity: 1)],
        discountType: DiscountTypes.porcentaje,
        discountValue: 10,
      );

      final sale = (await repository.getSaleDetail(saleId)).sale;
      expect(sale.subtotalUsdCents, 333);
      expect(sale.discountUsdCents, 33);
      expect(sale.totalUsdCents, 300);
    });

    test('un descuento en cero se guarda como venta sin descuento', () async {
      final productId = await addProduct(price: 1000, stock: 5);
      final clientId = await addClient();

      final saleId = await repository.createSale(
        clientId: clientId,
        exchangeRate: 100,
        items: [SaleDraftItem(productId: productId, quantity: 1)],
        discountType: DiscountTypes.porcentaje,
        discountValue: 0,
      );

      final sale = (await repository.getSaleDetail(saleId)).sale;
      expect(sale.discountUsdCents, 0);
      expect(sale.discountType, isNull);
      expect(sale.discountValue, isNull);
      expect(sale.totalUsdCents, 1000);
    });

    test(
      'rechaza descuentos inválidos sin crear venta ni tocar stock',
      () async {
        final productId = await addProduct(price: 1000, stock: 5);
        final clientId = await addClient();
        final item = [SaleDraftItem(productId: productId, quantity: 2)];

        Future<void> expectInvalid({
          required String? type,
          required double? value,
          String? messagePart,
          int initialPayment = 0,
        }) async {
          await expectLater(
            repository.createSale(
              clientId: clientId,
              exchangeRate: 100,
              items: item,
              discountType: type,
              discountValue: value,
              initialPaymentUsdCents: initialPayment,
            ),
            throwsA(
              isA<ValidationException>().having(
                (error) => error.message,
                'message',
                messagePart == null ? isNotEmpty : contains(messagePart),
              ),
            ),
          );
        }

        await expectInvalid(
          type: 'regalo',
          value: 10,
          messagePart: 'no válido',
        );
        await expectInvalid(
          type: DiscountTypes.porcentaje,
          value: -5,
          messagePart: 'no es válido',
        );
        await expectInvalid(
          type: DiscountTypes.porcentaje,
          value: 100,
          messagePart: 'menor a 100',
        );
        await expectInvalid(
          type: DiscountTypes.porcentaje,
          value: 150,
          messagePart: 'menor a 100',
        );
        await expectInvalid(
          type: DiscountTypes.monto,
          value: 20,
          messagePart: 'menor al subtotal',
        );
        await expectInvalid(
          type: DiscountTypes.monto,
          value: 20.01,
          messagePart: 'no puede superar el subtotal',
        );
        await expectInvalid(
          type: DiscountTypes.porcentaje,
          value: 50,
          messagePart: 'abono inicial',
          initialPayment: 1001,
        );

        expect(await repository.getSales(), isEmpty);
        expect((await repository.getProducts()).single.stock, 5);

        // Con el descuento aplicado, el abono se compara contra el total final.
        final saleId = await repository.createSale(
          clientId: clientId,
          exchangeRate: 100,
          items: item,
          discountType: DiscountTypes.porcentaje,
          discountValue: 50,
          initialPaymentUsdCents: 1000,
        );
        final sale = (await repository.getSaleDetail(saleId)).sale;
        expect(sale.totalUsdCents, 1000);
        expect(sale.paidUsdCents, 1000);
        expect(sale.balanceUsdCents, 0);
      },
    );
  });

  group('Ventas históricas sin descontar inventario', () {
    test(
      'permite vender sin stock y no crea movimientos ni modifica stock',
      () async {
        final productId = await addProduct(price: 1000, stock: 0);
        final clientId = await addClient();
        expect(await repository.getStockMovements(productId), isEmpty);

        final saleId = await repository.createSale(
          clientId: clientId,
          exchangeRate: 100,
          items: [SaleDraftItem(productId: productId, quantity: 5)],
          initialPaymentUsdCents: 500,
          discountType: DiscountTypes.porcentaje,
          discountValue: 10,
          deductsInventory: false,
        );

        final detail = await repository.getSaleDetail(saleId);
        final sale = detail.sale;
        expect(sale.deductsInventory, isFalse);
        expect(sale.subtotalUsdCents, 5000);
        expect(sale.discountUsdCents, 500);
        expect(sale.totalUsdCents, 4500);
        expect(sale.paidUsdCents, 500);
        expect(sale.balanceUsdCents, 4000);
        expect(sale.isPending, isTrue);
        expect(detail.items.single.quantity, 5);

        final product = (await repository.getProducts()).single;
        expect(product.stock, 0);
        expect(await repository.getStockMovements(productId), isEmpty);

        // Anular una venta histórica no devuelve stock ni agrega movimientos.
        final voidTime = DateTime.now().add(const Duration(minutes: 1));
        await repository.voidSale(saleId, now: voidTime);
        expect((await repository.getProducts()).single.stock, 0);
        expect(await repository.getStockMovements(productId), isEmpty);
        final voided = await repository.getSaleDetail(saleId);
        expect(voided.sale.isVoided, isTrue);
        expect(voided.sale.balanceUsdCents, 0);
      },
    );

    test('permite productos inactivos y cantidades mayores al stock', () async {
      final productId = await addProduct(price: 800, stock: 2);
      final current = (await repository.getProducts()).single;
      await repository.updateProduct(
        current.copyWith(active: false, updatedAt: now),
      );
      final clientId = await addClient();

      final saleId = await repository.createSale(
        clientId: clientId,
        exchangeRate: 50,
        items: [SaleDraftItem(productId: productId, quantity: 4)],
        deductsInventory: false,
      );

      final sale = (await repository.getSaleDetail(saleId)).sale;
      expect(sale.totalUsdCents, 3200);
      expect(sale.totalVesCents, 160000);
      expect(sale.deductsInventory, isFalse);
      expect((await repository.getProducts()).single.stock, 2);

      // La misma venta con descuento de inventario sí es rechazada.
      await expectLater(
        repository.createSale(
          clientId: clientId,
          exchangeRate: 50,
          items: [SaleDraftItem(productId: productId, quantity: 1)],
        ),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            contains('inactivo'),
          ),
        ),
      );
    });

    test('venta histórica de contado registra el pago completo', () async {
      final productId = await addProduct(price: 500, stock: 1);

      final saleId = await repository.createSale(
        clientId: null,
        paymentType: PaymentTypes.contado,
        exchangeRate: 200,
        items: [SaleDraftItem(productId: productId, quantity: 3)],
        discountType: DiscountTypes.monto,
        discountValue: 1.5,
        deductsInventory: false,
      );

      final detail = await repository.getSaleDetail(saleId);
      expect(detail.sale.totalUsdCents, 1350);
      expect(detail.sale.totalVesCents, 270000);
      expect(detail.sale.isPaid, isTrue);
      expect(detail.payments.single.amountUsdCents, 1350);
      expect(detail.payments.single.kind, 'contado');
      expect((await repository.getProducts()).single.stock, 1);
      final movements = await repository.getStockMovements(productId);
      expect(movements, hasLength(1));
      expect(movements.single.type, StockMovementTypes.inicial);
    });
  });
}
