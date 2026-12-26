import 'package:flutter/foundation.dart';

import '../data/inventory_repository.dart';
import '../data/models.dart';

/// Ventas, cuentas por cobrar y pagos.
class SalesController extends ChangeNotifier {
  SalesController(this._repository);

  final InventoryRepository _repository;

  List<Sale> _sales = [];
  bool _loading = true;
  Object? _loadError;
  bool _disposed = false;

  List<Sale> get sales => List.unmodifiable(_sales);
  bool get loading => _loading;
  Object? get loadError => _loadError;

  List<Sale> get activeSales => _sales.where((sale) => !sale.isVoided).toList();

  List<Sale> get pendingSales =>
      _sales.where((sale) => sale.isPending).toList();

  int get totalReceivableUsdCents =>
      pendingSales.fold(0, (sum, sale) => sum + sale.balanceUsdCents);

  int get pendingCount => pendingSales.length;

  int debtForClient(int clientId) {
    var total = 0;
    for (final sale in _sales) {
      if (sale.isActive && sale.clientId == clientId) {
        total += sale.balanceUsdCents;
      }
    }
    return total;
  }

  int pendingCountForClient(int clientId) => _sales
      .where((sale) => sale.isPending && sale.clientId == clientId)
      .length;

  List<Sale> salesForClient(int clientId) =>
      _sales.where((sale) => sale.clientId == clientId).toList();

  List<Sale> pendingSalesForClient(int clientId) => _sales
      .where((sale) => sale.isPending && sale.clientId == clientId)
      .toList();

  Future<void> load() async {
    try {
      _sales = await _repository.getSales();
      _loadError = null;
    } catch (error) {
      _loadError = error;
    } finally {
      _loading = false;
      _notify();
    }
  }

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
  }) async {
    final id = await _repository.createSale(
      clientId: clientId,
      paymentType: paymentType,
      exchangeRate: exchangeRate,
      items: items,
      note: note,
      initialPaymentUsdCents: initialPaymentUsdCents,
      paymentMethod: paymentMethod,
      discountType: discountType,
      discountValue: discountValue,
      deductsInventory: deductsInventory,
    );
    await load();
    return id;
  }

  Future<void> addPayment({
    required int saleId,
    required int amountUsdCents,
    required double exchangeRate,
    required String method,
    String? note,
  }) async {
    await _repository.addPayment(
      saleId: saleId,
      amountUsdCents: amountUsdCents,
      exchangeRate: exchangeRate,
      method: method,
      note: note,
    );
    await load();
  }

  Future<void> voidSale(int saleId, {String? reason}) async {
    await _repository.voidSale(saleId, reason: reason);
    await load();
  }

  Future<SaleDetail> getSaleDetail(int saleId) =>
      _repository.getSaleDetail(saleId);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
