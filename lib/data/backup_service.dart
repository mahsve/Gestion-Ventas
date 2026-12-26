import 'dart:convert';
import 'dart:typed_data';

import 'inventory_repository.dart';
import 'product_image_service.dart';

class BackupBundle {
  const BackupBundle({
    required this.fileName,
    required this.bytes,
    required this.counts,
  });

  final String fileName;
  final Uint8List bytes;
  final Map<String, dynamic> counts;

  int get sizeBytes => bytes.length;
}

/// Construye el archivo JSON de respaldo con todos los movimientos del
/// negocio y, opcionalmente, las fotos optimizadas de los productos.
class BackupService {
  BackupService(this._repository, this._imageService);

  final InventoryRepository _repository;
  final ProductImageService _imageService;

  static const int backupVersion = 1;

  Future<BackupBundle> buildBackup({
    DateTime? now,
    bool includeImages = true,
  }) async {
    final timestamp = now ?? DateTime.now();
    final snapshot = await _repository.exportBackupSnapshot();

    final images = <String, Map<String, dynamic>>{};
    if (includeImages) {
      final data = snapshot['data'] as Map<String, dynamic>;
      final productRows = (data['products'] as List)
          .cast<Map<String, Object?>>();
      final paths = productRows
          .map((row) => row['image_path'] as String?)
          .whereType<String>();
      final files = await _imageService.readImagesForBackup(paths);
      final sortedPaths = files.keys.toList()..sort();
      for (final path in sortedPaths) {
        final bytes = files[path]!;
        images[path] = {
          'base64': base64Encode(bytes),
          'size_bytes': bytes.length,
        };
      }
    }

    final counts = Map<String, dynamic>.from(snapshot['counts'] as Map);
    counts['images'] = images.length;

    final payload = <String, dynamic>{
      ...snapshot,
      'backup_version': backupVersion,
      'generated_at': timestamp.toUtc().toIso8601String(),
      'summary': counts,
      'images': images,
      'note':
          'Respaldo de Inventario App. No incluye el token de Green API ni '
          'credenciales de Google.',
    };

    final bytes = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(payload)),
    );
    final fileName = 'respaldo_inventario_${_stamp(timestamp)}.json';

    return BackupBundle(fileName: fileName, bytes: bytes, counts: counts);
  }

  String _stamp(DateTime date) {
    final local = date.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}${two(local.month)}${two(local.day)}_'
        '${two(local.hour)}${two(local.minute)}${two(local.second)}';
  }
}
