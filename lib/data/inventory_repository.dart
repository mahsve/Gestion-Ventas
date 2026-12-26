import 'package:sqflite/sqflite.dart';

import '../core/formatters.dart';
import '../core/money.dart';
import 'app_database.dart';
import 'exceptions.dart';
import 'models.dart';

/// Acceso a datos de inventario, clientes, ventas, pagos y configuración.
///
/// Todas las operaciones que modifican stock y dinero se ejecutan dentro de
/// una transacción para mantener la información consistente.
class InventoryRepository {
  InventoryRepository(this._database);

  final AppDatabase _database;

  Database get _db => _database.db;

  // ---------------------------------------------------------------------------
  // Configuración
  // ---------------------------------------------------------------------------

  Future<Map<String, String>> getSettings() async {
    final rows = await _db.query('settings');
    return {
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
  }

  Future<void> setSetting(String key, String value) async {
    await _db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> setSettings(Map<String, String> values) async {
    await _db.transaction((txn) async {
      for (final entry in values.entries) {
        await txn.insert('settings', {
          'key': entry.key,
          'value': entry.value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Productos e inventario
  // ---------------------------------------------------------------------------

  Future<List<Product>> getProducts() async {
    final rows = await _db.query(
      'products',
      orderBy: 'active DESC, name COLLATE NOCASE ASC',
    );
    return rows.map(Product.fromMap).toList();
  }

  Future<int> createProduct(Product product, {DateTime? now}) async {
    final name = product.name.trim();
    if (name.isEmpty) {
      throw const ValidationException('El nombre del producto es obligatorio.');
    }
    if (product.priceUsdCents < 0) {
      throw const ValidationException('El precio no puede ser negativo.');
    }
    if (product.stock < 0) {
      throw const ValidationException(
        'El stock inicial no puede ser negativo.',
      );
    }
    if (product.minStock < 0) {
      throw const ValidationException('El stock mínimo no puede ser negativo.');
    }
    final barcode = _normalizeBarcode(product.barcode);

    final timestamp = (now ?? DateTime.now()).toUtc().toIso8601String();

    return _db.transaction((txn) async {
      if (barcode != null) {
        final duplicate = await txn.query(
          'products',
          columns: ['name'],
          where: 'barcode = ?',
          whereArgs: [barcode],
          limit: 1,
        );
        if (duplicate.isNotEmpty) {
          throw ValidationException(
            'El código de barras "$barcode" ya está asignado a '
            '"${duplicate.first['name']}".',
          );
        }
      }

      final id = await txn.insert('products', {
        ...product.toMap(),
        'name': name,
        'barcode': barcode,
        'image_path': _clean(product.imagePath),
        'created_at': timestamp,
        'updated_at': timestamp,
      });

      if (product.stock > 0) {
        await txn.insert('stock_movements', {
          'product_id': id,
          'delta': product.stock,
          'type': StockMovementTypes.inicial,
          'reason': 'Stock inicial del producto',
          'reference_id': null,
          'created_at': timestamp,
        });
      }
      return id;
    });
  }

  /// Actualiza los datos comerciales del producto sin tocar el stock.
  ///
  /// El stock solo cambia mediante [adjustStock] o una venta/anulación.
  Future<void> updateProduct(Product product, {DateTime? now}) async {
    final id = product.id;
    if (id == null) {
      throw const ValidationException('El producto no tiene identificador.');
    }
    final name = product.name.trim();
    if (name.isEmpty) {
      throw const ValidationException('El nombre del producto es obligatorio.');
    }
    if (product.priceUsdCents < 0) {
      throw const ValidationException('El precio no puede ser negativo.');
    }
    final barcode = _normalizeBarcode(product.barcode);

    if (barcode != null) {
      final duplicate = await _db.query(
        'products',
        columns: ['name'],
        where: 'barcode = ? AND id != ?',
        whereArgs: [barcode, id],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        throw ValidationException(
          'El código de barras "$barcode" ya está asignado a '
          '"${duplicate.first['name']}".',
        );
      }
    }

    final timestamp = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = await _db.update(
      'products',
      {
        'name': name,
        'category': _clean(product.category),
        'sku': _clean(product.sku),
        'barcode': barcode,
        'image_path': _clean(product.imagePath),
        'description': _clean(product.description),
        'price_usd_cents': product.priceUsdCents,
        'cost_usd_cents': product.costUsdCents,
        'min_stock': product.minStock,
        'active': product.active ? 1 : 0,
        'updated_at': timestamp,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw const NotFoundException('El producto ya no existe.');
    }
  }

  /// Suma [delta] (positivo o negativo) al stock y registra el movimiento.
  Future<void> adjustStock({
    required int productId,
    required int delta,
    required String type,
    String? reason,
    DateTime? now,
  }) async {
    if (delta == 0) {
      throw const ValidationException(
        'La cantidad del ajuste no puede ser cero.',
      );
    }
    const allowedTypes = {
      StockMovementTypes.entrada,
      StockMovementTypes.ajuste,
      StockMovementTypes.devolucion,
    };
    if (!allowedTypes.contains(type)) {
      throw const ValidationException('Tipo de movimiento no válido.');
    }

    final timestamp = (now ?? DateTime.now()).toUtc().toIso8601String();

    await _db.transaction((txn) async {
      final rows = await txn.query(
        'products',
        columns: ['id', 'name', 'stock'],
        where: 'id = ?',
        whereArgs: [productId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw const NotFoundException('El producto ya no existe.');
      }

      final currentStock = rows.first['stock'] as int;
      final newStock = currentStock + delta;
      if (newStock < 0) {
        throw ValidationException(
          'No hay stock suficiente. Disponible: $currentStock unidades.',
        );
      }

      await txn.update(
        'products',
        {'stock': newStock, 'updated_at': timestamp},
        where: 'id = ?',
        whereArgs: [productId],
      );
      await txn.insert('stock_movements', {
        'product_id': productId,
        'delta': delta,
        'type': type,
        'reason': _clean(reason),
        'reference_id': null,
        'created_at': timestamp,
      });
    });
  }

  Future<List<StockMovement>> getStockMovements(int productId) async {
    final rows = await _db.query(
      'stock_movements',
      where: 'product_id = ?',
      whereArgs: [productId],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(StockMovement.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // Clientes
  // ---------------------------------------------------------------------------

  Future<List<Client>> getClients() async {
    final rows = await _db.query(
      'clients',
      orderBy: 'active DESC, name COLLATE NOCASE ASC',
    );
    return rows.map(Client.fromMap).toList();
  }

  Future<int> createClient(Client client, {DateTime? now}) async {
    final name = client.name.trim();
    if (name.isEmpty) {
      throw const ValidationException('El nombre del cliente es obligatorio.');
    }
    final timestamp = (now ?? DateTime.now()).toUtc().toIso8601String();
    return _db.insert('clients', {
      ...client.toMap(),
      'name': name,
      'phone': _clean(client.phone),
      'address': _clean(client.address),
      'notes': _clean(client.notes),
      'created_at': timestamp,
      'updated_at': timestamp,
    });
  }

  Future<void> updateClient(Client client, {DateTime? now}) async {
    final id = client.id;
    if (id == null) {
      throw const ValidationException('El cliente no tiene identificador.');
    }
    final name = client.name.trim();
    if (name.isEmpty) {
      throw const ValidationException('El nombre del cliente es obligatorio.');
    }
    final timestamp = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = await _db.update(
      'clients',
      {
        'name': name,
        'phone': _clean(client.phone),
        'address': _clean(client.address),
        'notes': _clean(client.notes),
        'active': client.active ? 1 : 0,
        'updated_at': timestamp,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw const NotFoundException('El cliente ya no existe.');
    }
  }

  // ---------------------------------------------------------------------------
  // Ventas y pagos
  // ---------------------------------------------------------------------------

  static const String _saleSelect = '''
    SELECT s.*, c.name AS client_name,
      (SELECT COALESCE(SUM(p.amount_usd_cents), 0)
         FROM payments p WHERE p.sale_id = s.id) AS paid_usd_cents,
      (SELECT COUNT(*)
         FROM payments p WHERE p.sale_id = s.id) AS payments_count
    FROM sales s
    LEFT JOIN clients c ON c.id = s.client_id
  ''';

  Future<List<Sale>> getSales() async {
    final rows = await _db.rawQuery(
      '$_saleSelect ORDER BY s.created_at DESC, s.id DESC',
    );
    return rows.map(Sale.fromMap).toList();
  }

  Future<SaleDetail> getSaleDetail(int saleId) async {
    final saleRows = await _db.rawQuery('$_saleSelect WHERE s.id = ? LIMIT 1', [
      saleId,
    ]);
    if (saleRows.isEmpty) {
      throw const NotFoundException('La venta no existe.');
    }

    final itemRows = await _db.query(
      'sale_items',
      where: 'sale_id = ?',
      whereArgs: [saleId],
      orderBy: 'id ASC',
    );
    final paymentRows = await _db.query(
      'payments',
      where: 'sale_id = ?',
      whereArgs: [saleId],
      orderBy: 'created_at ASC, id ASC',
    );

    return SaleDetail(
      sale: Sale.fromMap(saleRows.first),
      items: itemRows.map(SaleItem.fromMap).toList(),
      payments: paymentRows.map(Payment.fromMap).toList(),
    );
  }

  /// Registra una venta de contado o a crédito.
  ///
  /// - [paymentType] es [PaymentTypes.credito] (por defecto) o
  ///   [PaymentTypes.contado].
  /// - En una venta de contado se registra automáticamente el pago completo.
  /// - En una venta a crédito se puede registrar un abono inicial opcional.
  /// - [discountType] puede ser [DiscountTypes.porcentaje] (valor 0-100) o
  ///   [DiscountTypes.monto] (valor en USD). El descuento se aplica al subtotal.
  /// - Si [deductsInventory] es `false`, la venta no valida ni descuenta stock
  ///   (útil para registrar ventas antiguas).
  /// - Los precios se toman de la base de datos para evitar inconsistencias.
  Future<int> createSale({
    required int? clientId,
    String paymentType = PaymentTypes.credito,
    required double exchangeRate,
    required List<SaleDraftItem> items,
    String? note,
    int initialPaymentUsdCents = 0,
    String paymentMethod = 'efectivo',
    String? discountType,
    double? discountValue,
    bool deductsInventory = true,
    DateTime? now,
  }) async {
    if (paymentType != PaymentTypes.credito &&
        paymentType != PaymentTypes.contado) {
      throw const ValidationException('Tipo de venta no válido.');
    }
    if (!exchangeRate.isFinite || exchangeRate <= 0) {
      throw const ValidationException(
        'Actualiza la tasa BCV antes de registrar la venta.',
      );
    }
    if (items.isEmpty) {
      throw const ValidationException(
        'Agrega al menos un producto a la venta.',
      );
    }
    if (paymentType == PaymentTypes.credito && clientId == null) {
      throw const ValidationException(
        'Selecciona un cliente para las ventas a crédito.',
      );
    }
    if (initialPaymentUsdCents < 0) {
      throw const ValidationException(
        'El abono inicial no puede ser negativo.',
      );
    }
    if (!paymentMethodLabels.containsKey(paymentMethod)) {
      throw const ValidationException('Método de pago no válido.');
    }
    if (discountType != null && !discountTypeLabels.containsKey(discountType)) {
      throw const ValidationException('Tipo de descuento no válido.');
    }
    if (discountType != null &&
        (discountValue == null ||
            !discountValue.isFinite ||
            discountValue < 0)) {
      throw const ValidationException('El descuento no es válido.');
    }

    final timestamp = (now ?? DateTime.now()).toUtc().toIso8601String();

    return _db.transaction((txn) async {
      if (clientId != null) {
        final clientRows = await txn.query(
          'clients',
          columns: ['id', 'active'],
          where: 'id = ?',
          whereArgs: [clientId],
          limit: 1,
        );
        if (clientRows.isEmpty || clientRows.first['active'] != 1) {
          throw const ValidationException(
            'El cliente seleccionado no es válido.',
          );
        }
      }

      // Agrupa cantidades si el mismo producto llegara repetido.
      final quantities = <int, int>{};
      for (final item in items) {
        if (item.quantity <= 0) {
          throw const ValidationException(
            'Las cantidades deben ser mayores a cero.',
          );
        }
        quantities.update(
          item.productId,
          (value) => value + item.quantity,
          ifAbsent: () => item.quantity,
        );
      }

      final prepared = <_PreparedLine>[];
      var subtotalUsdCents = 0;

      for (final entry in quantities.entries) {
        final productRows = await txn.query(
          'products',
          columns: ['id', 'name', 'price_usd_cents', 'stock', 'active'],
          where: 'id = ?',
          whereArgs: [entry.key],
          limit: 1,
        );
        if (productRows.isEmpty) {
          throw const ValidationException(
            'Uno de los productos de la venta ya no existe.',
          );
        }
        final product = productRows.first;
        final name = product['name'] as String;
        if (deductsInventory) {
          if (product['active'] != 1) {
            throw ValidationException(
              '"$name" está inactivo y no se puede vender.',
            );
          }
          final available = product['stock'] as int;
          if (available < entry.value) {
            throw ValidationException(
              'Stock insuficiente para "$name". Disponible: $available.',
            );
          }
        }
        final price = product['price_usd_cents'] as int;
        final subtotal = price * entry.value;
        prepared.add(
          _PreparedLine(
            productId: entry.key,
            productName: name,
            quantity: entry.value,
            unitPriceUsdCents: price,
            subtotalUsdCents: subtotal,
          ),
        );
        subtotalUsdCents += subtotal;
      }

      if (subtotalUsdCents <= 0) {
        throw const ValidationException(
          'El subtotal de la venta debe ser mayor a cero.',
        );
      }

      var discountUsdCents = 0;
      String? storedDiscountType;
      double? storedDiscountValue;
      if (discountType != null && (discountValue ?? 0) > 0) {
        final value = discountValue!;
        if (discountType == DiscountTypes.porcentaje) {
          if (value >= 100) {
            throw const ValidationException(
              'El descuento por porcentaje debe ser menor a 100 %.',
            );
          }
          discountUsdCents = (subtotalUsdCents * value / 100).round();
        } else {
          discountUsdCents = (value * 100).round();
          if (discountUsdCents > subtotalUsdCents) {
            throw ValidationException(
              'El descuento no puede superar el subtotal '
              '(${Money.usd(subtotalUsdCents)}).',
            );
          }
        }
        if (discountUsdCents >= subtotalUsdCents) {
          throw const ValidationException(
            'El descuento debe ser menor al subtotal de la venta.',
          );
        }
        if (discountUsdCents > 0) {
          storedDiscountType = discountType;
          storedDiscountValue = discountType == DiscountTypes.monto
              ? discountUsdCents / 100
              : value;
        }
      }

      final totalUsdCents = subtotalUsdCents - discountUsdCents;
      final totalVesCents = vesCentsFromUsd(totalUsdCents, exchangeRate);
      final isCredit = paymentType == PaymentTypes.credito;

      if (isCredit && initialPaymentUsdCents > totalUsdCents) {
        throw const ValidationException(
          'El abono inicial no puede superar el total de la venta.',
        );
      }

      final saleId = await txn.insert('sales', {
        'client_id': clientId,
        'payment_type': paymentType,
        'exchange_rate': exchangeRate,
        'subtotal_usd_cents': subtotalUsdCents,
        'discount_usd_cents': discountUsdCents,
        'discount_type': storedDiscountType,
        'discount_value': storedDiscountValue,
        'deducts_inventory': deductsInventory ? 1 : 0,
        'total_usd_cents': totalUsdCents,
        'total_ves_cents': totalVesCents,
        'note': _clean(note),
        'status': SaleStatuses.activa,
        'voided_at': null,
        'void_reason': null,
        'created_at': timestamp,
      });

      for (final line in prepared) {
        await txn.insert('sale_items', {
          'sale_id': saleId,
          'product_id': line.productId,
          'product_name': line.productName,
          'quantity': line.quantity,
          'unit_price_usd_cents': line.unitPriceUsdCents,
          'subtotal_usd_cents': line.subtotalUsdCents,
        });

        if (!deductsInventory) continue;

        final updated = await txn.rawUpdate(
          'UPDATE products SET stock = stock - ?, updated_at = ? '
          'WHERE id = ? AND stock >= ?',
          [line.quantity, timestamp, line.productId, line.quantity],
        );
        if (updated == 0) {
          throw ValidationException(
            'Stock insuficiente para "${line.productName}".',
          );
        }

        await txn.insert('stock_movements', {
          'product_id': line.productId,
          'delta': -line.quantity,
          'type': StockMovementTypes.salidaVenta,
          'reason': 'Venta #$saleId',
          'reference_id': saleId,
          'created_at': timestamp,
        });
      }

      // En contado se registra el pago completo; en crédito, el abono inicial.
      final paymentAmount = isCredit ? initialPaymentUsdCents : totalUsdCents;
      if (paymentAmount > 0) {
        await txn.insert('payments', {
          'sale_id': saleId,
          'amount_usd_cents': paymentAmount,
          'amount_ves_cents': vesCentsFromUsd(paymentAmount, exchangeRate),
          'exchange_rate': exchangeRate,
          'method': paymentMethod,
          'kind': isCredit ? 'inicial' : 'contado',
          'note': null,
          'created_at': timestamp,
        });
      }

      return saleId;
    });
  }

  /// Registra un abono a una venta a crédito.
  Future<int> addPayment({
    required int saleId,
    required int amountUsdCents,
    required double exchangeRate,
    required String method,
    String? note,
    DateTime? now,
  }) async {
    if (amountUsdCents <= 0) {
      throw const ValidationException(
        'El monto del pago debe ser mayor a cero.',
      );
    }
    if (!exchangeRate.isFinite || exchangeRate <= 0) {
      throw const ValidationException(
        'Actualiza la tasa BCV antes de registrar el pago.',
      );
    }
    if (!paymentMethodLabels.containsKey(method)) {
      throw const ValidationException('Método de pago no válido.');
    }

    final timestamp = (now ?? DateTime.now()).toUtc().toIso8601String();

    return _db.transaction((txn) async {
      final saleRows = await txn.query(
        'sales',
        columns: ['total_usd_cents', 'status'],
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );
      if (saleRows.isEmpty) {
        throw const NotFoundException('La venta no existe.');
      }
      if (saleRows.first['status'] == SaleStatuses.anulada) {
        throw const ValidationException(
          'No se pueden registrar pagos en una venta anulada.',
        );
      }

      final paidRows = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount_usd_cents), 0) AS paid '
        'FROM payments WHERE sale_id = ?',
        [saleId],
      );
      final total = saleRows.first['total_usd_cents'] as int;
      final paid = paidRows.first['paid'] as int;
      final balance = total - paid;

      if (balance <= 0) {
        throw const ValidationException('Esta venta ya está pagada.');
      }
      if (amountUsdCents > balance) {
        throw ValidationException(
          'El pago supera el saldo pendiente (${Money.usd(balance)}).',
        );
      }

      return txn.insert('payments', {
        'sale_id': saleId,
        'amount_usd_cents': amountUsdCents,
        'amount_ves_cents': vesCentsFromUsd(amountUsdCents, exchangeRate),
        'exchange_rate': exchangeRate,
        'method': method,
        'kind': 'abono',
        'note': _clean(note),
        'created_at': timestamp,
      });
    });
  }

  /// Anula una venta, devuelve el stock y deja de contarla en ingresos/deudas.
  ///
  /// Los pagos ya registrados se conservan como historial.
  Future<void> voidSale(int saleId, {String? reason, DateTime? now}) async {
    final timestamp = (now ?? DateTime.now()).toUtc().toIso8601String();

    await _db.transaction((txn) async {
      final saleRows = await txn.query(
        'sales',
        columns: ['id', 'status', 'deducts_inventory'],
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );
      if (saleRows.isEmpty) {
        throw const NotFoundException('La venta no existe.');
      }
      if (saleRows.first['status'] == SaleStatuses.anulada) {
        throw const ValidationException('La venta ya está anulada.');
      }

      // Las ventas históricas nunca descontaron inventario, por lo que
      // tampoco deben devolver stock al anularse.
      final deductsInventory =
          ((saleRows.first['deducts_inventory'] as int?) ?? 1) == 1;

      if (deductsInventory) {
        final itemRows = await txn.query(
          'sale_items',
          columns: ['product_id', 'quantity'],
          where: 'sale_id = ?',
          whereArgs: [saleId],
        );

        for (final item in itemRows) {
          final productId = item['product_id'] as int?;
          final quantity = item['quantity'] as int;
          if (productId == null) continue;

          final updated = await txn.rawUpdate(
            'UPDATE products SET stock = stock + ?, updated_at = ? '
            'WHERE id = ?',
            [quantity, timestamp, productId],
          );
          if (updated > 0) {
            await txn.insert('stock_movements', {
              'product_id': productId,
              'delta': quantity,
              'type': StockMovementTypes.devolucion,
              'reason': 'Anulación de venta #$saleId',
              'reference_id': saleId,
              'created_at': timestamp,
            });
          }
        }
      }

      await txn.update(
        'sales',
        {
          'status': SaleStatuses.anulada,
          'voided_at': timestamp,
          'void_reason': _clean(reason) ?? 'Sin motivo indicado',
        },
        where: 'id = ?',
        whereArgs: [saleId],
      );
    });
  }

  /// Exporta todas las tablas para respaldos (JSON).
  ///
  /// Excluye claves sensibles como el token de Green API. Las imágenes de
  /// productos se agregan en [BackupService], no aquí.
  Future<Map<String, dynamic>> exportBackupSnapshot() async {
    const tables = [
      'products',
      'clients',
      'sales',
      'sale_items',
      'payments',
      'stock_movements',
    ];
    final data = <String, dynamic>{};
    final counts = <String, int>{};

    for (final table in tables) {
      final rows = await _db.query(table, orderBy: 'id ASC');
      data[table] = rows;
      counts[table] = rows.length;
    }

    // El token de Green API nunca debe viajar a Google Drive.
    const excludedSettings = {'green_api_token'};
    final settingRows = await _db.query('settings', orderBy: 'key ASC');
    data['settings'] = {
      for (final row in settingRows)
        if (!excludedSettings.contains(row['key']))
          row['key'] as String: row['value'] as String,
    };

    return {
      'app': 'inventario_app',
      'schema_version': AppDatabase.schemaVersion,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'counts': counts,
      'data': data,
    };
  }

  String? _normalizeBarcode(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.length > 64) {
      throw const ValidationException(
        'El código de barras no puede superar los 64 caracteres.',
      );
    }
    if (trimmed.codeUnits.any((unit) => unit < 32 || unit > 126)) {
      throw const ValidationException(
        'El código de barras contiene caracteres no válidos.',
      );
    }
    return trimmed;
  }

  String? _clean(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}

class _PreparedLine {
  const _PreparedLine({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPriceUsdCents,
    required this.subtotalUsdCents,
  });

  final int productId;
  final String productName;
  final int quantity;
  final int unitPriceUsdCents;
  final int subtotalUsdCents;
}
