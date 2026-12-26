import 'package:flutter/foundation.dart';

import '../data/bcv_rate_service.dart';
import '../data/exceptions.dart';
import '../data/green_api_service.dart';
import '../data/inventory_repository.dart';

/// Estado de la tasa de cambio y configuración general.
///
/// La tasa se guarda en la base local para que la app funcione sin conexión.
/// Se actualiza desde el BCV y, como contingencia, permite ingreso manual.
class SettingsController extends ChangeNotifier {
  SettingsController(
    this._repository,
    this._bcvService, {
    GreenApiService? greenApiService,
  }) : _greenApi = greenApiService ?? GreenApiService();

  final InventoryRepository _repository;
  final BcvRateService _bcvService;
  final GreenApiService _greenApi;

  static const String rateKey = 'bcv_rate';
  static const String updatedAtKey = 'bcv_rate_updated_at';
  static const String valueDateKey = 'bcv_rate_value_date';
  static const String sourceKey = 'bcv_rate_source';
  static const String businessNameKey = 'business_name';
  static const String greenApiIdKey = 'green_api_id_instance';
  static const String greenApiTokenKey = 'green_api_token';

  static const String defaultBusinessName = 'Mi negocio';

  static const Duration staleAfter = Duration(hours: 6);

  double? _rate;
  DateTime? _updatedAt;
  DateTime? _valueDate;
  String _source = 'bcv';
  String _businessName = defaultBusinessName;
  String _greenApiIdInstance = '';
  String _greenApiToken = '';
  bool _syncing = false;
  bool _loading = true;
  String? _errorMessage;
  DateTime? _lastAutoAttempt;
  bool _disposed = false;

  bool get hasRate => _rate != null && _rate!.isFinite && _rate! > 0;
  double get rate => hasRate ? _rate! : 0;
  DateTime? get updatedAt => _updatedAt;
  DateTime? get valueDate => _valueDate;
  String get source => _source;
  bool get isManual => _source == 'manual';
  bool get syncing => _syncing;
  bool get loading => _loading;
  String? get errorMessage => _errorMessage;

  String get businessName {
    final trimmed = _businessName.trim();
    return trimmed.isEmpty ? defaultBusinessName : trimmed;
  }

  bool get hasGreenApi =>
      _greenApiIdInstance.trim().isNotEmpty && _greenApiToken.trim().isNotEmpty;
  String get greenApiIdInstance => _greenApiIdInstance;
  String get greenApiToken => _greenApiToken;

  bool get isStale {
    final updated = _updatedAt;
    if (updated == null) return true;
    return DateTime.now().difference(updated) > staleAfter;
  }

  Future<void> load() async {
    try {
      final settings = await _repository.getSettings();
      final rawRate = double.tryParse(settings[rateKey] ?? '');
      _rate = rawRate != null && rawRate.isFinite && rawRate > 0
          ? rawRate
          : null;
      _updatedAt = DateTime.tryParse(settings[updatedAtKey] ?? '');
      _valueDate = DateTime.tryParse(settings[valueDateKey] ?? '');
      _source = settings[sourceKey] ?? 'bcv';
      _businessName = (settings[businessNameKey] ?? '').trim().isEmpty
          ? defaultBusinessName
          : settings[businessNameKey]!.trim();
      _greenApiIdInstance = settings[greenApiIdKey] ?? '';
      _greenApiToken = settings[greenApiTokenKey] ?? '';
    } finally {
      _loading = false;
      _notify();
    }
  }

  /// Consulta la tasa en el BCV y la guarda localmente.
  ///
  /// Devuelve `true` si se actualizó. Si falla, conserva la última tasa
  /// disponible y expone el error en [errorMessage].
  Future<bool> syncFromBcv() async {
    if (_syncing) return false;

    _syncing = true;
    _errorMessage = null;
    _notify();

    try {
      final result = await _bcvService.fetchRate();
      _rate = result.rate;
      _updatedAt = result.fetchedAt;
      _valueDate = result.valueDate;
      _source = 'bcv';
      _errorMessage = null;

      await _repository.setSettings({
        rateKey: result.rate.toString(),
        updatedAtKey: result.fetchedAt.toIso8601String(),
        if (result.valueDate != null)
          valueDateKey: result.valueDate!.toIso8601String(),
        sourceKey: 'bcv',
      });
      return true;
    } on BcvRateException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'No se pudo actualizar la tasa del BCV.';
      return false;
    } finally {
      _syncing = false;
      _notify();
    }
  }

  /// Sincroniza automáticamente al abrir la app si la tasa está vencida.
  Future<void> autoSyncIfNeeded() async {
    if (_syncing) return;

    final now = DateTime.now();
    if (_lastAutoAttempt != null &&
        now.difference(_lastAutoAttempt!) < const Duration(minutes: 5)) {
      return;
    }

    final updated = _updatedAt;
    final stale = updated == null || now.difference(updated) > staleAfter;
    if (!stale) return;

    _lastAutoAttempt = now;
    await syncFromBcv();
  }

  /// Permite fijar una tasa manual como respaldo si el BCV no responde.
  Future<void> setManualRate(double newRate) async {
    if (!newRate.isFinite || newRate <= 0) {
      throw const ValidationException('Ingresa una tasa válida mayor a cero.');
    }

    final now = DateTime.now();
    _rate = newRate;
    _updatedAt = now;
    _valueDate = null;
    _source = 'manual';
    _errorMessage = null;

    await _repository.setSettings({
      rateKey: newRate.toString(),
      updatedAtKey: now.toIso8601String(),
      sourceKey: 'manual',
    });
    _notify();
  }

  /// Nombre del negocio usado en el inicio y en los recordatorios.
  Future<void> setBusinessName(String value) async {
    final trimmed = value.trim();
    _businessName = trimmed.isEmpty ? defaultBusinessName : trimmed;
    await _repository.setSetting(businessNameKey, _businessName);
    _notify();
  }

  /// Guarda credenciales de Green API para el envío automático opcional.
  Future<void> saveGreenApiConfig({
    required String idInstance,
    required String apiToken,
  }) async {
    final id = idInstance.trim();
    final token = apiToken.trim();
    if (id.isEmpty || !RegExp(r'^\d+$').hasMatch(id)) {
      throw const ValidationException(
        'El IdInstance de Green API debe contener solo números.',
      );
    }
    if (token.isEmpty) {
      throw const ValidationException('El ApiToken es obligatorio.');
    }

    _greenApiIdInstance = id;
    _greenApiToken = token;
    await _repository.setSettings({greenApiIdKey: id, greenApiTokenKey: token});
    _notify();
  }

  Future<void> clearGreenApiConfig() async {
    _greenApiIdInstance = '';
    _greenApiToken = '';
    await _repository.setSettings({greenApiIdKey: '', greenApiTokenKey: ''});
    _notify();
  }

  /// Envía un mensaje por Green API usando las credenciales guardadas.
  Future<String> sendGreenApiMessage({
    required String phoneDigits,
    required String message,
  }) {
    if (!hasGreenApi) {
      throw const ValidationException(
        'Configura Green API en Ajustes para usar el envío automático.',
      );
    }
    return _greenApi.sendMessage(
      idInstance: _greenApiIdInstance,
      apiToken: _greenApiToken,
      phoneDigits: phoneDigits,
      message: message,
    );
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    _notify();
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
