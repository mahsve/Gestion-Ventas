import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ProductImageException implements Exception {
  const ProductImageException(this.message);

  final String message;

  @override
  String toString() => message;
}

class OptimizedProductImage {
  const OptimizedProductImage({
    required this.bytes,
    required this.width,
    required this.height,
    required this.quality,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final int quality;

  int get sizeBytes => bytes.length;
}

class SavedProductImage {
  const SavedProductImage({
    required this.relativePath,
    required this.sizeBytes,
    required this.width,
    required this.height,
  });

  final String relativePath;
  final int sizeBytes;
  final int width;
  final int height;
}

/// Lado máximo de la foto optimizada.
const int kProductImageMaxSide = 1024;

/// Peso objetivo de la foto optimizada (90 KB).
const int kProductImageTargetBytes = 90 * 1024;

const List<int> _qualitySteps = [70, 56, 44, 34];

/// Optimiza una imagen de producto de forma síncrona (para ejecutar en un
/// isolate): corrige orientación EXIF, elimina metadatos, redimensiona a un
/// máximo de 1024 px, aplana transparencia sobre blanco y codifica en JPEG
/// bajando calidad y tamaño hasta acercarse al objetivo de 90 KB.
OptimizedProductImage optimizeProductImageSync(Uint8List input) {
  final decoded = img.decodeImage(input);
  if (decoded == null) {
    throw const ProductImageException(
      'No se pudo leer la imagen. Prueba con una foto JPG, PNG o WebP.',
    );
  }

  var image = img.bakeOrientation(decoded);

  if (image.hasAlpha) {
    final background = img.Image(
      width: image.width,
      height: image.height,
      numChannels: 3,
    );
    img.fill(background, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(background, image);
    image = background;
  }

  if (math.max(image.width, image.height) > kProductImageMaxSide) {
    image = image.width >= image.height
        ? img.copyResize(
            image,
            width: kProductImageMaxSide,
            interpolation: img.Interpolation.average,
          )
        : img.copyResize(
            image,
            height: kProductImageMaxSide,
            interpolation: img.Interpolation.average,
          );
  }

  Uint8List? bestBytes;
  int bestQuality = _qualitySteps.first;
  int bestWidth = image.width;
  int bestHeight = image.height;

  for (var round = 0; round < 5; round++) {
    for (final quality in _qualitySteps) {
      final bytes = img.encodeJpg(image, quality: quality);
      if (bestBytes == null || bytes.length < bestBytes.length) {
        bestBytes = bytes;
        bestQuality = quality;
        bestWidth = image.width;
        bestHeight = image.height;
      }
      if (bytes.length <= kProductImageTargetBytes) {
        return OptimizedProductImage(
          bytes: bytes,
          width: image.width,
          height: image.height,
          quality: quality,
        );
      }
    }

    final newWidth = math.max(1, (image.width * 0.8).round());
    final newHeight = math.max(1, (image.height * 0.8).round());
    if (math.max(newWidth, newHeight) < 360) break;
    image = img.copyResize(
      image,
      width: newWidth,
      height: newHeight,
      interpolation: img.Interpolation.average,
    );
  }

  return OptimizedProductImage(
    bytes: bestBytes!,
    width: bestWidth,
    height: bestHeight,
    quality: bestQuality,
  );
}

/// Ejecuta la optimización fuera del isolate de UI.
Future<OptimizedProductImage> optimizeProductImage(Uint8List input) {
  return Isolate.run(() => optimizeProductImageSync(input));
}

/// Guarda y elimina las fotos optimizadas de los productos dentro de la
/// carpeta de documentos de la app.
///
/// En la base de datos solo se guarda la ruta relativa
/// (`product_images/prod_xxx.jpg`), nunca la ruta absoluta del dispositivo.
class ProductImageService {
  ProductImageService(this.rootDirectory);

  final Directory rootDirectory;

  static const String imagesFolder = 'product_images';

  static Future<ProductImageService> create() async {
    final documents = await getApplicationDocumentsDirectory();
    final root = Directory(p.join(documents.path, 'inventario_media'));
    await root.create(recursive: true);
    return ProductImageService(root);
  }

  File fileFor(String relativePath) {
    return File(p.join(rootDirectory.path, relativePath));
  }

  Future<SavedProductImage> saveOptimizedBytes(Uint8List input) async {
    final OptimizedProductImage optimized;
    try {
      optimized = await optimizeProductImage(input);
    } on ProductImageException {
      rethrow;
    } catch (_) {
      throw const ProductImageException(
        'No se pudo optimizar la imagen. Prueba con otra foto.',
      );
    }

    try {
      final folder = Directory(p.join(rootDirectory.path, imagesFolder));
      if (!await folder.exists()) {
        await folder.create(recursive: true);
      }
      final fileName =
          'prod_${DateTime.now().toUtc().microsecondsSinceEpoch}.jpg';
      final relativePath = '$imagesFolder/$fileName';
      final file = fileFor(relativePath);
      await file.writeAsBytes(optimized.bytes, flush: true);
      return SavedProductImage(
        relativePath: relativePath,
        sizeBytes: optimized.sizeBytes,
        width: optimized.width,
        height: optimized.height,
      );
    } on FileSystemException {
      throw const ProductImageException(
        'No se pudo guardar la foto en el dispositivo.',
      );
    }
  }

  Future<void> deleteImage(String? relativePath) async {
    final path = relativePath?.trim();
    if (path == null || path.isEmpty) return;
    try {
      final file = fileFor(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // La limpieza de una foto no debe bloquear la app.
    }
  }

  /// Lee las imágenes existentes para incluirlas en un respaldo.
  Future<Map<String, Uint8List>> readImagesForBackup(
    Iterable<String?> relativePaths,
  ) async {
    final result = <String, Uint8List>{};
    for (final raw in relativePaths) {
      final path = raw?.trim();
      if (path == null || path.isEmpty || result.containsKey(path)) continue;
      final file = fileFor(path);
      final rootPath = p.normalize(rootDirectory.path);
      final filePath = p.normalize(file.path);
      if (!p.isWithin(rootPath, filePath)) continue;
      try {
        if (await file.exists()) {
          result[path] = await file.readAsBytes();
        }
      } catch (_) {
        // Si una imagen no se puede leer, el respaldo sigue sin ella.
      }
    }
    return result;
  }
}
