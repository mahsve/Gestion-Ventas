import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:inventario_app/data/app_database.dart';
import 'package:inventario_app/data/backup_service.dart';
import 'package:inventario_app/data/google_drive_service.dart';
import 'package:inventario_app/data/inventory_repository.dart';
import 'package:inventario_app/data/models.dart';
import 'package:inventario_app/data/product_image_service.dart';
import 'package:inventario_app/state/backup_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeDriveService extends GoogleDriveService {
  int restoreCalls = 0;
  int connectCalls = 0;
  int uploadCalls = 0;
  int disconnectCalls = 0;
  String? lastClientId;
  String? lastFileName;
  Uint8List? lastBytes;
  bool? lastAllowInteractive;
  String? email;
  DriveBackupException? failure;

  @override
  String? get connectedEmail => email;

  @override
  Future<GoogleDriveAccount?> restoreSession(String clientId) async {
    restoreCalls += 1;
    lastClientId = clientId;
    if (email == null) return null;
    return GoogleDriveAccount(email: email!);
  }

  @override
  Future<GoogleDriveAccount> connect(String clientId) async {
    connectCalls += 1;
    lastClientId = clientId;
    final error = failure;
    if (error != null) throw error;
    email ??= 'dueno@gmail.com';
    return GoogleDriveAccount(email: email!);
  }

  @override
  Future<void> disconnect() async {
    disconnectCalls += 1;
    email = null;
  }

  @override
  Future<DriveUploadResult> uploadBackup({
    required String clientId,
    required String fileName,
    required Uint8List bytes,
    bool allowInteractiveSignIn = true,
  }) async {
    uploadCalls += 1;
    lastClientId = clientId;
    lastFileName = fileName;
    lastBytes = bytes;
    lastAllowInteractive = allowInteractiveSignIn;
    final error = failure;
    if (error != null) throw error;
    email ??= 'dueno@gmail.com';
    return DriveUploadResult(
      fileId: 'drive-file-1',
      fileName: fileName,
      folderId: 'folder-1',
      sizeBytes: bytes.length,
    );
  }
}

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late InventoryRepository repository;
  late Directory tempDir;
  late ProductImageService imageService;
  late BackupService backupService;

  setUp(() async {
    database = await AppDatabase.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    repository = InventoryRepository(database);
    tempDir = await Directory.systemTemp.createTemp('inventario_backup_');
    imageService = ProductImageService(tempDir);
    backupService = BackupService(repository, imageService);
  });

  tearDown(() async {
    await database.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Future<String> seedData() async {
    final now = DateTime(2026, 12, 26, 10);
    final image = img.Image(width: 180, height: 120);
    img.fill(image, color: img.ColorRgb8(10, 120, 110));
    final saved = await imageService.saveOptimizedBytes(
      Uint8List.fromList(img.encodePng(image)),
    );
    final productId = await repository.createProduct(
      Product(
        name: 'Harina PAN 1 kg',
        category: 'Alimentos',
        barcode: '7591234567890',
        imagePath: saved.relativePath,
        priceUsdCents: 1000,
        stock: 5,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final clientId = await repository.createClient(
      Client(
        name: 'Ana Pérez',
        phone: '04141234567',
        createdAt: now,
        updatedAt: now,
      ),
    );
    final saleId = await repository.createSale(
      clientId: clientId,
      exchangeRate: 949.2226,
      items: [SaleDraftItem(productId: productId, quantity: 2)],
      initialPaymentUsdCents: 500,
      now: now,
    );
    await repository.addPayment(
      saleId: saleId,
      amountUsdCents: 300,
      exchangeRate: 949.2226,
      method: 'efectivo',
      now: now.add(const Duration(hours: 1)),
    );
    await repository.setSettings({
      'bcv_rate': '949.2226',
      'business_name': 'Bodega Ana',
      'green_api_id_instance': '1101000000',
      'green_api_token': 'token-secreto',
    });
    return saved.relativePath;
  }

  group('BackupService', () {
    test(
      'construye un JSON con movimientos, configuración e imágenes',
      () async {
        final imagePath = await seedData();
        final generatedAt = DateTime(2026, 12, 26, 14, 30, 5);

        final bundle = await backupService.buildBackup(now: generatedAt);

        expect(bundle.fileName, 'respaldo_inventario_20261226_143005.json');
        expect(bundle.sizeBytes, bundle.bytes.length);
        expect(bundle.counts['products'], 1);
        expect(bundle.counts['clients'], 1);
        expect(bundle.counts['sales'], 1);
        expect(bundle.counts['sale_items'], 1);
        expect(bundle.counts['payments'], 2);
        expect(bundle.counts['stock_movements'], 2);
        expect(bundle.counts['images'], 1);

        final payload =
            jsonDecode(utf8.decode(bundle.bytes)) as Map<String, dynamic>;
        expect(payload['app'], 'inventario_app');
        expect(payload['schema_version'], 2);
        expect(payload['backup_version'], 1);
        expect(payload['generated_at'], generatedAt.toUtc().toIso8601String());
        expect(payload['summary'], bundle.counts);

        final data = payload['data'] as Map<String, dynamic>;
        final product =
            (data['products'] as List).single as Map<String, dynamic>;
        expect(product['barcode'], '7591234567890');
        expect(product['image_path'], imagePath);

        final settings = data['settings'] as Map<String, dynamic>;
        expect(settings['business_name'], 'Bodega Ana');
        expect(settings['bcv_rate'], '949.2226');
        expect(settings.containsKey('green_api_token'), isFalse);
        expect(utf8.decode(bundle.bytes), isNot(contains('token-secreto')));

        final images = payload['images'] as Map<String, dynamic>;
        expect(images.keys, [imagePath]);
        final imageEntry = images[imagePath] as Map<String, dynamic>;
        final decodedImage = base64Decode(imageEntry['base64'] as String);
        expect(
          decodedImage,
          await imageService.fileFor(imagePath).readAsBytes(),
        );
        expect(imageEntry['size_bytes'], decodedImage.length);
      },
    );

    test('puede omitir las imágenes', () async {
      await seedData();

      final bundle = await backupService.buildBackup(includeImages: false);
      final payload =
          jsonDecode(utf8.decode(bundle.bytes)) as Map<String, dynamic>;

      expect(bundle.counts['images'], 0);
      expect(payload['images'], isEmpty);
    });
  });

  group('BackupController', () {
    late _FakeDriveService drive;
    late BackupController controller;

    setUp(() async {
      drive = _FakeDriveService();
      controller = BackupController(
        repository: repository,
        backupService: backupService,
        driveService: drive,
      );
      await controller.load();
    });

    tearDown(() {
      controller.dispose();
    });

    test('valida y guarda el Client ID', () async {
      await expectLater(
        controller.setWebClientId('no-es-un-client-id'),
        throwsA(isA<Exception>()),
      );
      expect(controller.webClientId, isEmpty);

      await controller.setWebClientId(' 123-abc.apps.googleusercontent.com ');
      expect(controller.webClientId, '123-abc.apps.googleusercontent.com');
      expect(controller.isConfigured, isTrue);

      final reloaded = BackupController(
        repository: repository,
        backupService: backupService,
        driveService: _FakeDriveService(),
      );
      await reloaded.load();
      expect(reloaded.webClientId, '123-abc.apps.googleusercontent.com');
      reloaded.dispose();
    });

    test('sin Client ID, respaldar falla con un mensaje claro', () async {
      final result = await controller.backupNow();

      expect(result, isNull);
      expect(
        controller.errorMessage,
        contains('Configura primero tu Client ID'),
      );
      expect(drive.uploadCalls, 0);
      expect(controller.busy, isFalse);
    });

    test('conecta, respalda, persiste metadatos y desconecta', () async {
      await seedData();
      await controller.setWebClientId('123-abc.apps.googleusercontent.com');

      expect(await controller.connect(), isTrue);
      expect(controller.accountEmail, 'dueno@gmail.com');
      expect(controller.isConnected, isTrue);
      expect(drive.connectCalls, 1);

      final result = await controller.backupNow();

      expect(result, isNotNull);
      expect(result!.fileName, drive.lastFileName);
      expect(result.folderId, 'folder-1');
      expect(result.sizeBytes, drive.lastBytes!.length);
      expect(result.sizeBytes, greaterThan(500));
      expect(drive.uploadCalls, 1);
      expect(drive.lastAllowInteractive, isTrue);
      expect(controller.lastBackupAt, isNotNull);
      expect(controller.lastBackupName, result.fileName);
      expect(controller.errorMessage, isNull);

      final payload =
          jsonDecode(utf8.decode(drive.lastBytes!)) as Map<String, dynamic>;
      expect(payload['app'], 'inventario_app');
      expect(payload['images'], isNotEmpty);

      final settings = await repository.getSettings();
      expect(settings[BackupController.accountEmailKey], 'dueno@gmail.com');
      expect(settings[BackupController.lastBackupIdKey], 'drive-file-1');
      expect(settings[BackupController.lastBackupNameKey], result.fileName);
      expect(
        DateTime.tryParse(settings[BackupController.lastBackupAtKey] ?? ''),
        isNotNull,
      );

      await controller.setAutoBackup(true);
      expect(controller.autoBackupEnabled, isTrue);
      expect(
        (await repository.getSettings())[BackupController.autoBackupKey],
        '1',
      );

      // Al recargar se restauran los datos y la sesión guardada.
      final reloadedDrive = _FakeDriveService()..email = 'dueno@gmail.com';
      final reloaded = BackupController(
        repository: repository,
        backupService: backupService,
        driveService: reloadedDrive,
      );
      await reloaded.load();
      await Future<void>.delayed(Duration.zero);
      expect(reloaded.accountEmail, 'dueno@gmail.com');
      expect(reloaded.lastBackupName, result.fileName);
      expect(reloaded.autoBackupEnabled, isTrue);
      expect(reloadedDrive.restoreCalls, 1);
      expect(reloadedDrive.lastClientId, '123-abc.apps.googleusercontent.com');
      reloaded.dispose();

      await controller.disconnect();
      expect(controller.isConnected, isFalse);
      expect(drive.disconnectCalls, 1);
      expect(
        (await repository.getSettings())[BackupController.accountEmailKey],
        '',
      );
    });

    test(
      'un fallo de Drive conserva los datos previos y expone el error',
      () async {
        await controller.setWebClientId('123-abc.apps.googleusercontent.com');
        await controller.connect();
        expect(await controller.backupNow(), isNotNull);
        final firstBackupAt = controller.lastBackupAt;

        drive.failure = const DriveBackupException('Sin espacio en Drive');
        final result = await controller.backupNow();

        expect(result, isNull);
        expect(controller.errorMessage, 'Sin espacio en Drive');
        expect(controller.lastBackupAt, firstBackupAt);
        expect(controller.busy, isFalse);
        expect(controller.isConnected, isTrue);
      },
    );
  });
}
