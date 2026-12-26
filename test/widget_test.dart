import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_app/app.dart';
import 'package:inventario_app/data/app_database.dart';
import 'package:inventario_app/data/backup_service.dart';
import 'package:inventario_app/data/google_drive_service.dart';
import 'package:inventario_app/data/inventory_repository.dart';
import 'package:inventario_app/data/models.dart';
import 'package:inventario_app/data/product_image_service.dart';
import 'package:inventario_app/state/backup_controller.dart';
import 'package:inventario_app/state/catalog_controller.dart';
import 'package:inventario_app/state/clients_controller.dart';
import 'package:inventario_app/state/sales_controller.dart';
import 'package:inventario_app/state/settings_controller.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late InventoryRepository repository;
  late FakeBcvRateService fakeBcv;
  late SettingsController settings;
  late CatalogController catalog;
  late ClientsController clients;
  late SalesController sales;
  late ProductImageService imageService;
  late BackupController backup;
  late Directory tempDir;

  setUp(() async {
    database = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    repository = InventoryRepository(database);
    fakeBcv = FakeBcvRateService();
    settings = SettingsController(repository, fakeBcv);
    catalog = CatalogController(repository);
    clients = ClientsController(repository);
    sales = SalesController(repository);
    tempDir = await Directory.systemTemp.createTemp('inventario_widget_');
    imageService = ProductImageService(tempDir);
    backup = BackupController(
      repository: repository,
      backupService: BackupService(repository, imageService),
      driveService: GoogleDriveService(),
    );

    await Future.wait([
      settings.load(),
      catalog.load(),
      clients.load(),
      sales.load(),
      backup.load(),
    ]);
    // Tasa reciente para que la sincronización automática no salga a la red.
    await settings.setManualRate(100);
  });

  tearDown(() async {
    settings.dispose();
    catalog.dispose();
    clients.dispose();
    sales.dispose();
    backup.dispose();
    await database.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Future<void> settle(WidgetTester tester) {
    return tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 4),
    );
  }

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ProductImageService>.value(value: imageService),
          ChangeNotifierProvider<SettingsController>.value(value: settings),
          ChangeNotifierProvider<CatalogController>.value(value: catalog),
          ChangeNotifierProvider<ClientsController>.value(value: clients),
          ChangeNotifierProvider<SalesController>.value(value: sales),
          ChangeNotifierProvider<BackupController>.value(value: backup),
        ],
        child: const InventarioApp(),
      ),
    );
    await settle(tester);
  }

  Future<void> tapNav(WidgetTester tester, IconData icon) async {
    final finder = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.byIcon(icon),
    );
    await tester.tap(finder);
    await settle(tester);
  }

  Finder fieldWithLabel(String label) {
    return find.ancestor(
      of: find.text(label),
      matching: find.byType(TextFormField),
    );
  }

  testWidgets('muestra el panel vacío y navega por las secciones', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('Mi negocio'), findsOneWidget);
    expect(find.text('Tasa BCV: Bs 100,00 por USD'), findsOneWidget);
    expect(find.text('POR COBRAR'), findsOneWidget);
    expect(find.text('Últimas ventas'), findsOneWidget);
    expect(find.text('Sin ventas todavía'), findsOneWidget);

    await tapNav(tester, Icons.inventory_2_outlined);
    expect(find.text('Tu catálogo está vacío'), findsOneWidget);
    expect(find.text('Nuevo producto'), findsOneWidget);

    await tapNav(tester, Icons.people_outline_rounded);
    expect(find.text('Aún no tienes clientes'), findsOneWidget);

    await tapNav(tester, Icons.receipt_long_outlined);
    expect(find.text('Aún no hay ventas'), findsOneWidget);
    expect(find.text('Registrar primera venta'), findsOneWidget);

    await tapNav(tester, Icons.settings_outlined);
    expect(find.text('Tasa de cambio'), findsOneWidget);
    expect(find.text('100,00'), findsOneWidget);
    expect(find.text('Actualizar desde BCV'), findsOneWidget);
    expect(find.text('Cambiar tasa manual'), findsOneWidget);
  });

  testWidgets('registra una venta a crédito y luego cobra el saldo', (
    tester,
  ) async {
    final now = DateTime.now();
    final productId = await catalog.createProduct(
      Product(
        name: 'Harina 1 kg',
        category: 'Alimentos',
        priceUsdCents: 1000,
        stock: 5,
        minStock: 1,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await clients.createClient(
      Client(
        name: 'Ana Pérez',
        phone: '04141234567',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await pumpApp(tester);
    expect(find.text('Harina 1 kg'), findsNothing);

    await tapNav(tester, Icons.receipt_long_outlined);
    await tester.tap(find.text('Registrar primera venta'));
    await settle(tester);

    expect(find.text('Nueva venta'), findsOneWidget);
    expect(find.text('Registrar venta a crédito'), findsOneWidget);
    expect(find.text('Selecciona un cliente'), findsOneWidget);

    // 1. Seleccionar cliente.
    await tester.tap(find.byType(DropdownButtonFormField<int>).first);
    await settle(tester);
    await tester.tap(find.text('Ana Pérez').last);
    await settle(tester);

    // 2. Agregar producto desde el catálogo.
    await tester.tap(find.widgetWithText(OutlinedButton, 'Agregar'));
    await settle(tester);
    await tester.tap(find.text('Harina 1 kg'));
    await settle(tester);

    expect(find.text('Harina 1 kg'), findsOneWidget);
    await tester.tap(find.byTooltip('Agregar una unidad'));
    await settle(tester);

    // 3. Abono inicial de $5 sobre un total de $20.
    final initialField = fieldWithLabel('Abono inicial (opcional)');
    await tester.ensureVisible(initialField);
    await settle(tester);
    await tester.enterText(initialField, '5');
    await settle(tester);

    expect(find.text(r'$ 20,00'), findsWidgets);
    expect(find.text(r'$ 15,00'), findsWidgets);
    expect(find.text('Método del abono'), findsOneWidget);

    await tester.tap(
      find.widgetWithText(FilledButton, 'Registrar venta a crédito'),
    );
    await settle(tester);

    // 4. La venta quedó a crédito con saldo pendiente y stock descontado.
    expect(sales.sales, hasLength(1));
    final createdSale = sales.sales.single;
    expect(createdSale.paymentType, PaymentTypes.credito);
    expect(createdSale.totalUsdCents, 2000);
    expect(createdSale.paidUsdCents, 500);
    expect(createdSale.balanceUsdCents, 1500);
    expect(catalog.products.single.stock, 3);
    expect(catalog.products.first.id, productId);

    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('Pendiente'), findsOneWidget);
    expect(find.text(r'$ 15,00'), findsOneWidget);

    // 5. Abrir el detalle y cobrar el saldo completo.
    await tester.tap(find.text('Ana Pérez'));
    await settle(tester);

    expect(find.text('Venta #1'), findsOneWidget);
    expect(find.text('Harina 1 kg'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Registrar pago'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Registrar pago'));
    await settle(tester);

    await tester.tap(find.text('Pagar todo'));
    await settle(tester);

    expect(find.text('Equivale a Bs 1.500,00'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Registrar pago'),
      ),
    );
    await settle(tester);

    expect(sales.sales.single.paidUsdCents, 2000);
    expect(sales.sales.single.balanceUsdCents, 0);
    expect(sales.pendingCount, 0);
    expect(catalog.products.single.stock, 3);
    expect(find.text('Venta pagada en su totalidad.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Registrar pago'), findsNothing);

    // Los pagos están más abajo en el detalle: desplazar hasta verlos.
    await tester.scrollUntilVisible(
      find.text('Abono'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(tester);

    expect(find.text('Abono inicial'), findsOneWidget);
    expect(find.text('Abono'), findsOneWidget);
    expect(find.text(r'$ 5,00'), findsOneWidget);
    expect(find.text(r'$ 15,00'), findsOneWidget);
  });

  testWidgets('aplica un descuento porcentual y lo refleja en el detalle', (
    tester,
  ) async {
    final now = DateTime.now();
    await catalog.createProduct(
      Product(
        name: 'Harina 1 kg',
        priceUsdCents: 1000,
        stock: 5,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await clients.createClient(
      Client(name: 'Ana Pérez', createdAt: now, updatedAt: now),
    );

    await pumpApp(tester);
    await tapNav(tester, Icons.receipt_long_outlined);
    await tester.tap(find.text('Registrar primera venta'));
    await settle(tester);

    await tester.tap(find.byType(DropdownButtonFormField<int>).first);
    await settle(tester);
    await tester.tap(find.text('Ana Pérez').last);
    await settle(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Agregar'));
    await settle(tester);
    await tester.tap(find.text('Harina 1 kg'));
    await settle(tester);

    final discountChip = find.widgetWithText(ChoiceChip, 'Porcentaje (%)');
    await tester.scrollUntilVisible(
      discountChip,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(tester);
    await tester.tap(discountChip);
    await settle(tester);

    final discountField = fieldWithLabel('Descuento (%)');
    await tester.ensureVisible(discountField);
    await settle(tester);
    await tester.enterText(discountField, '10');
    await settle(tester);

    expect(find.textContaining(r'Descuento aplicado: -$ 1,00'), findsOneWidget);
    expect(find.text(r'$ 9,00'), findsWidgets);

    await tester.tap(
      find.widgetWithText(FilledButton, 'Registrar venta a crédito'),
    );
    await settle(tester);

    expect(sales.sales, hasLength(1));
    final sale = sales.sales.single;
    expect(sale.subtotalUsdCents, 1000);
    expect(sale.discountUsdCents, 100);
    expect(sale.discountType, DiscountTypes.porcentaje);
    expect(sale.discountValue, 10);
    expect(sale.totalUsdCents, 900);
    expect(sale.balanceUsdCents, 900);
    expect(catalog.products.single.stock, 4);
    expect(find.text('Pendiente'), findsOneWidget);
    expect(find.text(r'$ 9,00'), findsOneWidget);

    await tester.tap(find.text('Ana Pérez'));
    await settle(tester);
    expect(find.text('Descuento (10 %)'), findsOneWidget);
    expect(find.text(r'- $ 1,00'), findsOneWidget);
    expect(find.text('Subtotal'), findsOneWidget);
    expect(find.text(r'$ 10,00'), findsWidgets);
  });

  testWidgets('registra una venta histórica sin rebajar inventario', (
    tester,
  ) async {
    final now = DateTime.now();
    await catalog.createProduct(
      Product(
        name: 'Harina 1 kg',
        priceUsdCents: 1000,
        stock: 1,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await clients.createClient(
      Client(name: 'Ana Pérez', createdAt: now, updatedAt: now),
    );

    await pumpApp(tester);
    await tapNav(tester, Icons.receipt_long_outlined);
    await tester.tap(find.text('Registrar primera venta'));
    await settle(tester);

    await tester.tap(find.byType(DropdownButtonFormField<int>).first);
    await settle(tester);
    await tester.tap(find.text('Ana Pérez').last);
    await settle(tester);

    final toggle = find.text('Descontar inventario');
    await tester.scrollUntilVisible(
      toggle,
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(tester);
    await tester.tap(toggle);
    await settle(tester);
    expect(find.textContaining('Modo venta histórica activo'), findsOneWidget);

    final addButton = find.widgetWithText(OutlinedButton, 'Agregar');
    await tester.scrollUntilVisible(
      addButton,
      -220,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(tester);
    await tester.tap(addButton);
    await settle(tester);
    await tester.tap(find.text('Harina 1 kg'));
    await settle(tester);

    // Con stock 1, el modo histórico permite aumentar a 3 unidades.
    final plusButton = find.byTooltip('Agregar una unidad');
    await tester.ensureVisible(plusButton);
    await settle(tester);
    await tester.tap(plusButton);
    await settle(tester);
    await tester.ensureVisible(plusButton);
    await settle(tester);
    await tester.tap(plusButton);
    await settle(tester);
    expect(find.text('3'), findsOneWidget);

    await tester.tap(
      find.widgetWithText(FilledButton, 'Registrar venta a crédito'),
    );
    await settle(tester);

    expect(sales.sales, hasLength(1));
    final sale = sales.sales.single;
    expect(sale.totalUsdCents, 3000);
    expect(sale.deductsInventory, isFalse);
    expect(catalog.products.single.stock, 1);
    final movements = await catalog.getMovements(catalog.products.single.id!);
    expect(movements, hasLength(1));
    expect(movements.single.type, StockMovementTypes.inicial);
    expect(find.textContaining('Histórica'), findsOneWidget);

    await tester.tap(find.text('Ana Pérez'));
    await settle(tester);
    expect(
      find.text('Venta histórica · sin descontar inventario'),
      findsOneWidget,
    );
    expect(find.text('3 × \$ 10,00'), findsOneWidget);
    expect(find.text(r'$ 30,00'), findsWidgets);
  });

  testWidgets('comparte catálogo: selecciona productos o envía el completo', (
    tester,
  ) async {
    final now = DateTime.now();
    await catalog.createProduct(
      Product(
        name: 'Harina 1 kg',
        category: 'Alimentos',
        priceUsdCents: 1000,
        stock: 5,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await catalog.createProduct(
      Product(
        name: 'Jabón',
        priceUsdCents: 550,
        stock: 3,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await clients.createClient(
      Client(
        name: 'Ana Pérez',
        phone: '04141234567',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await pumpApp(tester);
    await tapNav(tester, Icons.inventory_2_outlined);
    await tester.tap(find.byTooltip('Compartir catálogo por WhatsApp'));
    await settle(tester);

    expect(find.text('Compartir catálogo'), findsOneWidget);
    expect(find.text('Enviar catálogo completo (2)'), findsOneWidget);
    expect(find.text('Enviar seleccionados (0)'), findsOneWidget);
    expect(find.text('0 seleccionados'), findsOneWidget);

    final emptySelectionButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Enviar seleccionados (0)'),
    );
    expect(emptySelectionButton.onPressed, isNull);

    await tester.tap(find.text('Harina 1 kg'));
    await settle(tester);
    expect(find.text('Enviar seleccionados (1)'), findsOneWidget);
    expect(find.text('1 seleccionados'), findsOneWidget);

    await tester.tap(find.text('Seleccionar todos'));
    await settle(tester);
    expect(find.text('2 seleccionados'), findsOneWidget);
    expect(find.text('Quitar selección'), findsOneWidget);

    await tester.tap(find.text('Quitar selección'));
    await settle(tester);
    expect(find.text('0 seleccionados'), findsOneWidget);

    await tester.tap(find.text('Seleccionar todos'));
    await settle(tester);
    expect(find.text('2 seleccionados'), findsOneWidget);
    final fullSelectionButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Enviar seleccionados (2)'),
    );
    expect(fullSelectionButton.onPressed, isNotNull);

    await tester.tap(
      find.widgetWithText(FilledButton, 'Enviar catálogo completo (2)'),
    );
    await settle(tester);

    expect(find.text('¿A quién enviar el catálogo?'), findsOneWidget);
    expect(find.text('Elegir contacto en WhatsApp'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('04141234567'), findsOneWidget);
  });
}
