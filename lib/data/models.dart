import 'dart:math' as math;

/// Tipos de venta.
class PaymentTypes {
  PaymentTypes._();

  static const String contado = 'contado';
  static const String credito = 'credito';
}

/// Estados de una venta.
class SaleStatuses {
  SaleStatuses._();

  static const String activa = 'activa';
  static const String anulada = 'anulada';
}

/// Tipos de descuento aplicables al subtotal de una venta.
class DiscountTypes {
  DiscountTypes._();

  static const String porcentaje = 'porcentaje';
  static const String monto = 'monto';
}

/// Tipos de movimiento de inventario.
class StockMovementTypes {
  StockMovementTypes._();

  static const String inicial = 'inicial';
  static const String entrada = 'entrada';
  static const String salidaVenta = 'salida_venta';
  static const String devolucion = 'devolucion';
  static const String ajuste = 'ajuste';
}

const Map<String, String> paymentTypeLabels = {
  PaymentTypes.contado: 'Contado',
  PaymentTypes.credito: 'Crédito',
};

const Map<String, String> discountTypeLabels = {
  DiscountTypes.porcentaje: 'Porcentaje',
  DiscountTypes.monto: 'Monto fijo',
};

const Map<String, String> paymentMethodLabels = {
  'efectivo': 'Efectivo',
  'pago_movil': 'Pago móvil',
  'transferencia': 'Transferencia',
  'zelle': 'Zelle',
  'otro': 'Otro',
};

const Map<String, String> paymentKindLabels = {
  'contado': 'Pago de contado',
  'inicial': 'Abono inicial',
  'abono': 'Abono',
};

const Map<String, String> stockMovementLabels = {
  StockMovementTypes.inicial: 'Stock inicial',
  StockMovementTypes.entrada: 'Entrada',
  StockMovementTypes.salidaVenta: 'Venta',
  StockMovementTypes.devolucion: 'Devolución',
  StockMovementTypes.ajuste: 'Ajuste',
};

String labelFor(Map<String, String> labels, String key) => labels[key] ?? key;

DateTime _dateFromDb(Object? value) =>
    DateTime.parse(value as String).toLocal();

DateTime? _nullableDateFromDb(Object? value) =>
    value == null ? null : DateTime.parse(value as String).toLocal();

int _boolToInt(bool value) => value ? 1 : 0;

bool _intToBool(Object? value) => (value as int? ?? 0) == 1;

class Product {
  const Product({
    this.id,
    required this.name,
    this.category,
    this.sku,
    this.barcode,
    this.imagePath,
    this.description,
    required this.priceUsdCents,
    this.costUsdCents,
    this.stock = 0,
    this.minStock = 0,
    this.active = true,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String name;
  final String? category;
  final String? sku;
  final String? barcode;

  /// Ruta relativa (dentro de la carpeta de medios de la app) de la foto
  /// optimizada del producto. `null` si no tiene imagen.
  final String? imagePath;
  final String? description;
  final int priceUsdCents;
  final int? costUsdCents;
  final int stock;
  final int minStock;
  final bool active;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isLowStock => active && stock <= minStock;
  bool get isOutOfStock => stock <= 0;

  Product copyWith({
    String? name,
    String? category,
    String? sku,
    String? barcode,
    String? imagePath,
    String? description,
    int? priceUsdCents,
    int? costUsdCents,
    int? stock,
    int? minStock,
    bool? active,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id,
      name: name ?? this.name,
      category: category ?? this.category,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      imagePath: imagePath ?? this.imagePath,
      description: description ?? this.description,
      priceUsdCents: priceUsdCents ?? this.priceUsdCents,
      costUsdCents: costUsdCents ?? this.costUsdCents,
      stock: stock ?? this.stock,
      minStock: minStock ?? this.minStock,
      active: active ?? this.active,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory Product.fromMap(Map<String, Object?> map) {
    return Product(
      id: map['id'] as int?,
      name: map['name'] as String,
      category: map['category'] as String?,
      sku: map['sku'] as String?,
      barcode: map['barcode'] as String?,
      imagePath: map['image_path'] as String?,
      description: map['description'] as String?,
      priceUsdCents: map['price_usd_cents'] as int,
      costUsdCents: map['cost_usd_cents'] as int?,
      stock: map['stock'] as int,
      minStock: map['min_stock'] as int,
      active: _intToBool(map['active']),
      createdAt: _dateFromDb(map['created_at']),
      updatedAt: _dateFromDb(map['updated_at']),
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) {
    return {
      if (includeId && id != null) 'id': id,
      'name': name,
      'category': category,
      'sku': sku,
      'barcode': barcode,
      'image_path': imagePath,
      'description': description,
      'price_usd_cents': priceUsdCents,
      'cost_usd_cents': costUsdCents,
      'stock': stock,
      'min_stock': minStock,
      'active': _boolToInt(active),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }
}

class Client {
  const Client({
    this.id,
    required this.name,
    this.phone,
    this.address,
    this.notes,
    this.active = true,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String name;
  final String? phone;
  final String? address;
  final String? notes;
  final bool active;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  factory Client.fromMap(Map<String, Object?> map) {
    return Client(
      id: map['id'] as int?,
      name: map['name'] as String,
      phone: map['phone'] as String?,
      address: map['address'] as String?,
      notes: map['notes'] as String?,
      active: _intToBool(map['active']),
      createdAt: _dateFromDb(map['created_at']),
      updatedAt: _dateFromDb(map['updated_at']),
    );
  }

  Map<String, Object?> toMap({bool includeId = false}) {
    return {
      if (includeId && id != null) 'id': id,
      'name': name,
      'phone': phone,
      'address': address,
      'notes': notes,
      'active': _boolToInt(active),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }
}

/// Línea que el usuario arma en la pantalla de nueva venta.
class SaleDraftItem {
  const SaleDraftItem({required this.productId, required this.quantity});

  final int productId;
  final int quantity;
}

/// Resumen de una venta con el total pagado ya agregado.
class Sale {
  const Sale({
    required this.id,
    this.clientId,
    this.clientName,
    required this.paymentType,
    required this.exchangeRate,
    required this.totalUsdCents,
    int? subtotalUsdCents,
    this.discountUsdCents = 0,
    this.discountType,
    this.discountValue,
    this.deductsInventory = true,
    required this.totalVesCents,
    this.note,
    required this.createdAt,
    this.status = SaleStatuses.activa,
    this.voidedAt,
    this.voidReason,
    this.paidUsdCents = 0,
    this.paymentsCount = 0,
  }) : subtotalUsdCents = subtotalUsdCents ?? totalUsdCents;

  final int id;
  final int? clientId;
  final String? clientName;
  final String paymentType;
  final double exchangeRate;

  /// Suma de los productos antes del descuento.
  final int subtotalUsdCents;

  /// Descuento aplicado en centavos de USD.
  final int discountUsdCents;

  /// [DiscountTypes.porcentaje], [DiscountTypes.monto] o `null`.
  final String? discountType;

  /// Porcentaje (0-100) o monto en USD del descuento original.
  final double? discountValue;

  /// `false` para ventas históricas que no movieron inventario.
  final bool deductsInventory;

  /// Total final de la venta (subtotal menos descuento).
  final int totalUsdCents;
  final int totalVesCents;
  final String? note;
  final DateTime createdAt;
  final String status;
  final DateTime? voidedAt;
  final String? voidReason;
  final int paidUsdCents;
  final int paymentsCount;

  bool get isCredit => paymentType == PaymentTypes.credito;
  bool get isVoided => status == SaleStatuses.anulada;
  bool get isActive => !isVoided;
  bool get isPaid => !isVoided && paidUsdCents >= totalUsdCents;
  int get balanceUsdCents =>
      isVoided ? 0 : math.max(0, totalUsdCents - paidUsdCents);
  bool get isPending => isActive && balanceUsdCents > 0;
  bool get hasDiscount => discountUsdCents > 0;

  String get statusLabel {
    if (isVoided) return 'Anulada';
    if (isPending) return 'Pendiente';
    return 'Pagada';
  }

  factory Sale.fromMap(Map<String, Object?> map) {
    final total = map['total_usd_cents'] as int;
    return Sale(
      id: map['id'] as int,
      clientId: map['client_id'] as int?,
      clientName: map['client_name'] as String?,
      paymentType: map['payment_type'] as String,
      exchangeRate: (map['exchange_rate'] as num).toDouble(),
      subtotalUsdCents: (map['subtotal_usd_cents'] as int?) ?? total,
      discountUsdCents: (map['discount_usd_cents'] as int?) ?? 0,
      discountType: map['discount_type'] as String?,
      discountValue: (map['discount_value'] as num?)?.toDouble(),
      deductsInventory: ((map['deducts_inventory'] as int?) ?? 1) == 1,
      totalUsdCents: total,
      totalVesCents: map['total_ves_cents'] as int,
      note: map['note'] as String?,
      createdAt: _dateFromDb(map['created_at']),
      status: map['status'] as String? ?? SaleStatuses.activa,
      voidedAt: _nullableDateFromDb(map['voided_at']),
      voidReason: map['void_reason'] as String?,
      paidUsdCents: (map['paid_usd_cents'] as int?) ?? 0,
      paymentsCount: (map['payments_count'] as int?) ?? 0,
    );
  }
}

class SaleItem {
  const SaleItem({
    required this.id,
    required this.saleId,
    this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPriceUsdCents,
    required this.subtotalUsdCents,
  });

  final int id;
  final int saleId;
  final int? productId;
  final String productName;
  final int quantity;
  final int unitPriceUsdCents;
  final int subtotalUsdCents;

  factory SaleItem.fromMap(Map<String, Object?> map) {
    return SaleItem(
      id: map['id'] as int,
      saleId: map['sale_id'] as int,
      productId: map['product_id'] as int?,
      productName: map['product_name'] as String,
      quantity: map['quantity'] as int,
      unitPriceUsdCents: map['unit_price_usd_cents'] as int,
      subtotalUsdCents: map['subtotal_usd_cents'] as int,
    );
  }
}

class Payment {
  const Payment({
    required this.id,
    required this.saleId,
    required this.amountUsdCents,
    required this.amountVesCents,
    required this.exchangeRate,
    required this.method,
    required this.kind,
    this.note,
    required this.createdAt,
  });

  final int id;
  final int saleId;
  final int amountUsdCents;
  final int amountVesCents;
  final double exchangeRate;
  final String method;
  final String kind;
  final String? note;
  final DateTime createdAt;

  String get kindLabel => labelFor(paymentKindLabels, kind);
  String get methodLabel => labelFor(paymentMethodLabels, method);

  factory Payment.fromMap(Map<String, Object?> map) {
    return Payment(
      id: map['id'] as int,
      saleId: map['sale_id'] as int,
      amountUsdCents: map['amount_usd_cents'] as int,
      amountVesCents: map['amount_ves_cents'] as int,
      exchangeRate: (map['exchange_rate'] as num).toDouble(),
      method: map['method'] as String,
      kind: map['kind'] as String? ?? 'abono',
      note: map['note'] as String?,
      createdAt: _dateFromDb(map['created_at']),
    );
  }
}

class SaleDetail {
  const SaleDetail({
    required this.sale,
    required this.items,
    required this.payments,
  });

  final Sale sale;
  final List<SaleItem> items;
  final List<Payment> payments;
}

class StockMovement {
  const StockMovement({
    required this.id,
    required this.productId,
    required this.delta,
    required this.type,
    this.reason,
    this.referenceId,
    required this.createdAt,
  });

  final int id;
  final int productId;
  final int delta;
  final String type;
  final String? reason;
  final int? referenceId;
  final DateTime createdAt;

  String get typeLabel => labelFor(stockMovementLabels, type);

  factory StockMovement.fromMap(Map<String, Object?> map) {
    return StockMovement(
      id: map['id'] as int,
      productId: map['product_id'] as int,
      delta: map['delta'] as int,
      type: map['type'] as String,
      reason: map['reason'] as String?,
      referenceId: map['reference_id'] as int?,
      createdAt: _dateFromDb(map['created_at']),
    );
  }
}
