import 'package:flutter/foundation.dart';

import '../data/inventory_repository.dart';
import '../data/models.dart';

/// Clientes del negocio.
class ClientsController extends ChangeNotifier {
  ClientsController(this._repository);

  final InventoryRepository _repository;

  List<Client> _clients = [];
  bool _loading = true;
  Object? _loadError;
  bool _disposed = false;

  List<Client> get clients => List.unmodifiable(_clients);
  bool get loading => _loading;
  Object? get loadError => _loadError;

  List<Client> get activeClients =>
      _clients.where((client) => client.active).toList();

  Client? findById(int? id) {
    if (id == null) return null;
    for (final client in _clients) {
      if (client.id == id) return client;
    }
    return null;
  }

  Future<void> load() async {
    try {
      _clients = await _repository.getClients();
      _loadError = null;
    } catch (error) {
      _loadError = error;
    } finally {
      _loading = false;
      _notify();
    }
  }

  Future<int> createClient(Client client) async {
    final id = await _repository.createClient(client);
    await load();
    return id;
  }

  Future<void> updateClient(Client client) async {
    await _repository.updateClient(client);
    await load();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
