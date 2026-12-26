import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:inventario_app/data/product_image_service.dart';

Uint8List _noisyJpeg({int width = 1400, int height = 1050}) {
  final image = img.Image(width: width, height: height);
  var seed = 0x12345678;
  int nextByte() {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    return (seed >> 8) & 0xff;
  }

  for (final pixel in image) {
    final value = nextByte();
    pixel
      ..r = value
      ..g = (value * 3 + pixel.x) & 0xff
      ..b = (value * 7 + pixel.y) & 0xff;
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 96));
}

void main() {
  group('optimizeProductImageSync', () {
    test('redimensiona, comprime y reduce una foto ruidosa al objetivo', () {
      final input = _noisyJpeg();
      expect(input.length, greaterThan(kProductImageTargetBytes));

      final result = optimizeProductImageSync(input);

      expect(result.width, lessThanOrEqualTo(kProductImageMaxSide));
      expect(result.height, lessThanOrEqualTo(kProductImageMaxSide));
      // Para una imagen extremadamente ruidosa reduce tamaño y calidad hasta
      // cumplir el objetivo, sin deformar la proporción 4:3.
      expect(result.width, inInclusiveRange(360, 1024));
      expect(result.width / result.height, closeTo(4 / 3, 0.01));
      expect(result.sizeBytes, lessThanOrEqualTo(kProductImageTargetBytes));
      expect(result.sizeBytes, lessThan(input.length));
      expect(result.quality, inInclusiveRange(34, 70));

      final decoded = img.decodeJpg(result.bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, result.width);
      expect(decoded.height, result.height);
      // Al re-codificar en JPEG se eliminan metadatos EXIF/XMP.
      expect(decoded.exif.isEmpty, isTrue);
    });

    test('convierte PNG con transparencia a JPEG sobre fondo blanco', () {
      final png = img.Image(width: 240, height: 160, numChannels: 4);
      img.fill(png, color: img.ColorRgba8(0, 0, 0, 0));
      img.fillRect(
        png,
        x1: 40,
        y1: 30,
        x2: 200,
        y2: 130,
        color: img.ColorRgba8(11, 110, 105, 255),
      );
      final input = Uint8List.fromList(img.encodePng(png));

      final result = optimizeProductImageSync(input);
      final decoded = img.decodeJpg(result.bytes);

      expect(decoded, isNotNull);
      expect(decoded!.width, 240);
      expect(decoded.height, 160);
      expect(decoded.hasAlpha, isFalse);
      expect(result.sizeBytes, lessThan(input.length + 5000));
      // La zona transparente queda blanca, no negra.
      final corner = decoded.getPixel(2, 2);
      expect(corner.r, greaterThan(240));
      expect(corner.g, greaterThan(240));
      expect(corner.b, greaterThan(240));
    });

    test('no agranda imágenes pequeñas', () {
      final small = img.Image(width: 320, height: 200);
      img.fill(small, color: img.ColorRgb8(20, 120, 200));
      final input = Uint8List.fromList(img.encodePng(small));

      final result = optimizeProductImageSync(input);

      expect(result.width, 320);
      expect(result.height, 200);
      expect(result.sizeBytes, lessThanOrEqualTo(kProductImageTargetBytes));
    });

    test('rechaza archivos que no son imágenes', () {
      expect(
        () => optimizeProductImageSync(Uint8List.fromList([1, 2, 3, 4, 5])),
        throwsA(isA<ProductImageException>()),
      );
    });
  });

  group('ProductImageService', () {
    late Directory tempDir;
    late ProductImageService service;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('inventario_images_');
      service = ProductImageService(tempDir);
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test(
      'guarda la foto optimizada, la lee para respaldo y la elimina',
      () async {
        final source = img.Image(width: 300, height: 180);
        img.fill(source, color: img.ColorRgb8(250, 240, 230));
        final bytes = Uint8List.fromList(img.encodePng(source));

        final saved = await service.saveOptimizedBytes(bytes);

        expect(saved.relativePath, startsWith('product_images/prod_'));
        expect(saved.relativePath, endsWith('.jpg'));
        expect(saved.sizeBytes, lessThanOrEqualTo(kProductImageTargetBytes));
        expect(saved.width, 300);
        expect(saved.height, 180);

        final file = service.fileFor(saved.relativePath);
        expect(await file.exists(), isTrue);
        expect(await file.length(), saved.sizeBytes);

        final backupImages = await service.readImagesForBackup([
          saved.relativePath,
          saved.relativePath,
          null,
          '',
        ]);
        expect(backupImages.keys, [saved.relativePath]);
        expect(backupImages[saved.relativePath], await file.readAsBytes());

        await service.deleteImage(saved.relativePath);
        expect(await file.exists(), isFalse);

        // Borrar una imagen inexistente o nula no falla.
        await service.deleteImage(saved.relativePath);
        await service.deleteImage(null);
      },
    );

    test('ignora rutas fuera de su carpeta al preparar un respaldo', () async {
      final outside = File('${tempDir.parent.path}/inventario_fuera.txt');
      await outside.writeAsString('no debe incluirse');
      addTearDown(() async {
        if (await outside.exists()) await outside.delete();
      });

      final images = await service.readImagesForBackup([
        '../${outside.uri.pathSegments.last}',
        'product_images/inexistente.jpg',
      ]);
      expect(images, isEmpty);
    });
  });
}
