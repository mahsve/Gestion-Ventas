import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/app_database.dart';
import 'data/backup_service.dart';
import 'data/bcv_rate_service.dart';
import 'data/google_drive_service.dart';
import 'data/inventory_repository.dart';
import 'data/product_image_service.dart';
import 'state/backup_controller.dart';
import 'state/catalog_controller.dart';
import 'state/clients_controller.dart';
import 'state/sales_controller.dart';
import 'state/settings_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final database = await AppDatabase.open();
  final repository = InventoryRepository(database);
  final imageService = await ProductImageService.create();

  final settings = SettingsController(repository, BcvRateService());
  final catalog = CatalogController(repository);
  final clients = ClientsController(repository);
  final sales = SalesController(repository);
  final backup = BackupController(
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

  runApp(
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
}
