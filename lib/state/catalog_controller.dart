import 'package:flutter/foundation.dart';

import '../data/inventory_repository.dart';
import '../data/models.dart';

/// Catálogo de productos e inventario.
class CatalogController extends ChangeNotifier {
  CatalogController(this._repository);

  final InventoryRepository _repository;

  List<Product> _products = [];
  bool _loading = true;
  Object? _loadError;
  bool _disposed = false;

  List<Product> get products => List.unmodifiable(_products);
  bool get loading => _loading;
  Object? get loadError => _loadError;

  List<Product> get activeProducts =>
      _products.where((product) => product.active).toList();

  /// Busca un producto activo por su código de barras exacto.
  Product? findByBarcode(String code) {
    final normalized = code.trim();
    if (normalized.isEmpty) return null;
    for (final product in _products) {
      if (product.active && product.barcode == normalized) return product;
    }
    return null;
  }

  List<Product> get lowStockProducts {
    final list = _products
        .where((product) => product.active && product.isLowStock)
        .toList();
    list.sort((a, b) {
      final byStock = a.stock.compareTo(b.stock);
      if (byStock != 0) return byStock;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  int get lowStockCount => lowStockProducts.length;

  List<String> get categories {
    final values = <String>{};
    for (final product in _products) {
      final category = product.category?.trim();
      if (category != null && category.isNotEmpty) values.add(category);
    }
    final list = values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  Future<void> load() async {
    try {
      _products = await _repository.getProducts();
      _loadError = null;
    } catch (error) {
      _loadError = error;
    } finally {
      _loading = false;
      _notify();
    }
  }

  Future<int> createProduct(Product product) async {
    final id = await _repository.createProduct(product);
    await load();
    return id;
  }

  Future<void> updateProduct(Product product) async {
    await _repository.updateProduct(product);
    await load();
  }

  Future<void> adjustStock({
    required int productId,
    required int delta,
    required String type,
    String? reason,
  }) async {
    await _repository.adjustStock(
      productId: productId,
      delta: delta,
      type: type,
      reason: reason,
    );
    await load();
  }

  Future<List<StockMovement>> getMovements(int productId) =>
      _repository.getStockMovements(productId);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
