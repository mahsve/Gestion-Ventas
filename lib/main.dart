import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/app_database.dart';
import 'data/bcv_rate_service.dart';
import 'data/inventory_repository.dart';
import 'state/catalog_controller.dart';
import 'state/clients_controller.dart';
import 'state/sales_controller.dart';
import 'state/settings_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final database = await AppDatabase.open();
  final repository = InventoryRepository(database);

  final settings = SettingsController(repository, BcvRateService());
  final catalog = CatalogController(repository);
  final clients = ClientsController(repository);
  final sales = SalesController(repository);

  await Future.wait([
    settings.load(),
    catalog.load(),
    clients.load(),
    sales.load(),
  ]);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsController>.value(value: settings),
        ChangeNotifierProvider<CatalogController>.value(value: catalog),
        ChangeNotifierProvider<ClientsController>.value(value: clients),
        ChangeNotifierProvider<SalesController>.value(value: sales),
      ],
      child: const InventarioApp(),
    ),
  );
}
