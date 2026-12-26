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
    tempDir = await Directory.systemTemp.createTemp(
      'inventario_reminder_widget_',
    );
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

  testWidgets(
    'lista deudores y genera recordatorio editable con USD, Bs y tasa',
    (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final productId = await catalog.createProduct(
        Product(
          name: 'Harina 1 kg',
          priceUsdCents: 1500,
          stock: 5,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final clientId = await clients.createClient(
        Client(
          name: 'Luis Gómez',
          phone: '0414-1234567',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await sales.createSale(
        clientId: clientId,
        exchangeRate: 100,
        items: [SaleDraftItem(productId: productId, quantity: 2)],
        initialPaymentUsdCents: 500,
      );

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
      await tester.pumpAndSettle();

      // Ir a Clientes y abrir Recordatorios desde la campanita.
      final nav = find.byType(NavigationBar);
      await tester.tap(
        find.descendant(
          of: nav,
          matching: find.byIcon(Icons.people_outline_rounded),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Luis Gómez'), findsOneWidget);
      expect(find.text('1 con deuda'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.notifications_active_outlined));
      await tester.pumpAndSettle();

      expect(find.text('Recordatorios de pago'), findsOneWidget);
      expect(find.text('1 cliente con deuda'), findsOneWidget);
      expect(find.text(r'$ 25,00 · Bs 2.500,00'), findsOneWidget);

      await tester.tap(
        find.widgetWithText(FilledButton, 'Enviar recordatorio'),
      );
      await tester.pumpAndSettle();

      final messageField = find.byType(TextField);
      expect(messageField, findsOneWidget);
      final message = tester.widget<TextField>(messageField).controller!.text;

      expect(message, contains('Hola *Luis Gómez*'));
      expect(message, contains('*Total pendiente:* \$ 25,00'));
      expect(message, contains('*Equivalente en bolívares:* Bs 2.500,00'));
      expect(message, contains('*Tasa aplicada:* Bs 100,00 por USD'));
      expect(message, contains('Venta #1'));
      expect(message, contains('Bs 2.500,00'));

      final whatsappButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Abrir WhatsApp y enviar'),
      );
      expect(whatsappButton.onPressed, isNotNull);
      expect(
        find.textContaining('El envío automático es opcional'),
        findsOneWidget,
      );

      // El mensaje se puede editar antes de enviarlo.
      await tester.enterText(messageField, 'Mensaje personalizado');
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Mensaje personalizado',
      );
    },
  );
}
