import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/backup_service.dart';
import '../data/exceptions.dart';
import '../data/google_drive_service.dart';
import '../data/inventory_repository.dart';

class BackupUploadResult {
  const BackupUploadResult({
    required this.fileName,
    required this.fileId,
    required this.folderId,
    required this.sizeBytes,
    required this.createdAt,
  });

  final String fileName;
  final String fileId;
  final String folderId;
  final int sizeBytes;
  final DateTime createdAt;
}

/// Controla la conexión con Google Drive y los respaldos manuales o
/// automáticos de los movimientos del negocio.
class BackupController extends ChangeNotifier {
  BackupController({
    required InventoryRepository repository,
    required BackupService backupService,
    required GoogleDriveService driveService,
  }) : _repository = repository,
       _backupService = backupService,
       _drive = driveService;

  final InventoryRepository _repository;
  final BackupService _backupService;
  final GoogleDriveService _drive;

  static const String webClientIdKey = 'drive_web_client_id';
  static const String accountEmailKey = 'drive_account_email';
  static const String lastBackupAtKey = 'drive_last_backup_at';
  static const String lastBackupNameKey = 'drive_last_backup_name';
  static const String lastBackupIdKey = 'drive_last_backup_id';
  static const String autoBackupKey = 'drive_auto_backup';

  static const Duration autoBackupDelay = Duration(seconds: 6);

  String _webClientId = '';
  String? _accountEmail;
  DateTime? _lastBackupAt;
  String? _lastBackupName;
  String? _lastBackupId;
  bool _autoBackupEnabled = false;
  bool _connecting = false;
  bool _busy = false;
  bool _loading = true;
  String? _errorMessage;
  BackupUploadResult? _lastResult;
  Timer? _autoTimer;
  bool _disposed = false;

  String get webClientId => _webClientId;
  String? get accountEmail => _accountEmail;
  DateTime? get lastBackupAt => _lastBackupAt;
  String? get lastBackupName => _lastBackupName;
  String? get lastBackupId => _lastBackupId;
  bool get autoBackupEnabled => _autoBackupEnabled;
  bool get connecting => _connecting;
  bool get busy => _busy;
  bool get loading => _loading;
  String? get errorMessage => _errorMessage;
  BackupUploadResult? get lastResult => _lastResult;
  bool get isConnected => _accountEmail != null && _accountEmail!.isNotEmpty;
  bool get isConfigured => _webClientId.trim().isNotEmpty;

  Future<void> load() async {
    try {
      final settings = await _repository.getSettings();
      _webClientId = settings[webClientIdKey] ?? '';
      final email = (settings[accountEmailKey] ?? '').trim();
      _accountEmail = email.isEmpty ? null : email;
      _lastBackupAt = DateTime.tryParse(settings[lastBackupAtKey] ?? '');
      final name = (settings[lastBackupNameKey] ?? '').trim();
      _lastBackupName = name.isEmpty ? null : name;
      final id = (settings[lastBackupIdKey] ?? '').trim();
      _lastBackupId = id.isEmpty ? null : id;
      _autoBackupEnabled = settings[autoBackupKey] == '1';
    } finally {
      _loading = false;
      _notify();
    }

    if (_webClientId.isNotEmpty) {
      unawaited(_restoreSession());
    }
  }

  Future<void> _restoreSession() async {
    try {
      final account = await _drive.restoreSession(_webClientId);
      if (account == null) return;
      if (_disposed) return;
      _accountEmail = account.email;
      await _repository.setSetting(accountEmailKey, account.email);
      _notify();
    } catch (_) {
      // Si no hay sesión previa o falla Google Sign-In, el usuario puede
      // conectar manualmente desde Ajustes.
    }
  }

  /// Guarda el Client ID de OAuth (Web) creado en Google Cloud.
  Future<void> setWebClientId(String value) async {
    final trimmed = value.trim();
    if (trimmed.isNotEmpty &&
        !trimmed.endsWith('.apps.googleusercontent.com')) {
      throw const ValidationException(
        'El Client ID debe terminar en .apps.googleusercontent.com.',
      );
    }
    _webClientId = trimmed;
    _errorMessage = null;
    await _repository.setSetting(webClientIdKey, trimmed);
    _notify();
  }

  Future<void> setAutoBackup(bool enabled) async {
    _autoBackupEnabled = enabled;
    if (!enabled) {
      _autoTimer?.cancel();
      _autoTimer = null;
    }
    await _repository.setSetting(autoBackupKey, enabled ? '1' : '0');
    _notify();
  }

  /// Conecta la cuenta de Google y solicita permiso para Google Drive.
  Future<bool> connect() async {
    if (_connecting || _busy) return false;
    _connecting = true;
    _errorMessage = null;
    _notify();

    try {
      final account = await _drive.connect(_webClientId);
      _accountEmail = account.email;
      await _repository.setSetting(accountEmailKey, account.email);
      return true;
    } on DriveBackupException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'No se pudo conectar con Google Drive.';
      return false;
    } finally {
      _connecting = false;
      _notify();
    }
  }

  Future<void> disconnect() async {
    _autoTimer?.cancel();
    _autoTimer = null;
    try {
      await _drive.disconnect();
    } catch (_) {
      // Limpiamos la sesión local aunque el SDK falle.
    }
    _accountEmail = null;
    _errorMessage = null;
    await _repository.setSetting(accountEmailKey, '');
    _notify();
  }

  /// Ejecuta un respaldo completo y lo sube a Google Drive.
  ///
  /// Devuelve `null` si falla; el motivo queda en [errorMessage].
  Future<BackupUploadResult?> backupNow({
    bool allowInteractiveSignIn = true,
  }) async {
    if (_busy || _connecting) return null;
    if (_webClientId.trim().isEmpty) {
      _errorMessage =
          'Configura primero tu Client ID de OAuth (Web) de Google en Ajustes.';
      _notify();
      return null;
    }
    _busy = true;
    _errorMessage = null;
    _notify();

    try {
      final bundle = await _backupService.buildBackup();
      final uploaded = await _drive.uploadBackup(
        clientId: _webClientId,
        fileName: bundle.fileName,
        bytes: bundle.bytes,
        allowInteractiveSignIn: allowInteractiveSignIn,
      );

      final now = DateTime.now();
      _lastBackupAt = now;
      _lastBackupName = bundle.fileName;
      _lastBackupId = uploaded.fileId;
      _lastResult = BackupUploadResult(
        fileName: uploaded.fileName,
        fileId: uploaded.fileId,
        folderId: uploaded.folderId,
        sizeBytes: uploaded.sizeBytes,
        createdAt: now,
      );

      if (!isConnected) {
        final email = _drive.connectedEmail;
        if (email != null && email.isNotEmpty) {
          _accountEmail = email;
        }
      }

      await _repository.setSettings({
        lastBackupAtKey: now.toUtc().toIso8601String(),
        lastBackupNameKey: _lastBackupName!,
        lastBackupIdKey: _lastBackupId!,
        accountEmailKey: ?_accountEmail,
      });
      return _lastResult;
    } on DriveBackupException catch (error) {
      _errorMessage = error.message;
      return null;
    } catch (_) {
      _errorMessage =
          'No se pudo crear o subir el respaldo. Intenta nuevamente.';
      return null;
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Programa un respaldo automático si está activado y hay una cuenta
  /// conectada. Se agrupan varios cambios seguidos en un solo respaldo.
  void scheduleAutoBackup() {
    if (!_autoBackupEnabled || _webClientId.isEmpty || !isConnected) return;
    _autoTimer?.cancel();
    _autoTimer = Timer(autoBackupDelay, () {
      _autoTimer = null;
      if (_disposed) return;
      unawaited(backupNow(allowInteractiveSignIn: false));
    });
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
    _autoTimer?.cancel();
    super.dispose();
  }
}
