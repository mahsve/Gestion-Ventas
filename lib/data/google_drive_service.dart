import 'dart:typed_data';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;

import 'app_database.dart';

class DriveBackupException implements Exception {
  const DriveBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GoogleDriveAccount {
  const GoogleDriveAccount({required this.email, this.displayName});

  final String email;
  final String? displayName;
}

class DriveUploadResult {
  const DriveUploadResult({
    required this.fileId,
    required this.fileName,
    required this.folderId,
    required this.sizeBytes,
  });

  final String fileId;
  final String fileName;
  final String folderId;
  final int sizeBytes;
}

/// Inicio de sesión con Google y subida de respaldos a Google Drive.
///
/// Usa el scope `drive.file`: la app solo puede ver y administrar la carpeta y
/// los archivos que ella misma crea. El respaldo queda visible en la carpeta
/// "Inventario App - Respaldos" del Drive del usuario.
class GoogleDriveService {
  static const String backupFolderName = 'Inventario App - Respaldos';
  static const List<String> _scopes = [drive.DriveApi.driveFileScope];

  String? _initializedClientId;
  GoogleSignInAccount? _account;

  bool get isInitialized => _initializedClientId != null;
  String? get initializedClientId => _initializedClientId;
  String? get connectedEmail => _account?.email;

  Future<void> _ensureInitialized(String clientId) async {
    final trimmed = clientId.trim();
    if (trimmed.isEmpty) {
      throw const DriveBackupException(
        'Configura primero tu Client ID de OAuth (Web) de Google.',
      );
    }
    if (_initializedClientId == trimmed) return;
    if (_initializedClientId != null) {
      throw const DriveBackupException(
        'El Client ID cambió con la app abierta. Ciérrala y vuelve a abrirla '
        'para aplicar la nueva configuración.',
      );
    }

    try {
      await GoogleSignIn.instance.initialize(serverClientId: trimmed);
      _initializedClientId = trimmed;
    } catch (_) {
      throw const DriveBackupException(
        'No se pudo inicializar Google Sign-In. Revisa el Client ID de OAuth.',
      );
    }
  }

  /// Intenta recuperar una sesión anterior sin mostrar interfaz.
  Future<GoogleDriveAccount?> restoreSession(String clientId) async {
    await _ensureInitialized(clientId);
    if (_account != null) return _toInfo(_account);

    try {
      _account = await GoogleSignIn.instance.attemptLightweightAuthentication();
    } on GoogleSignInException {
      return null;
    } catch (_) {
      return null;
    }
    return _toInfo(_account);
  }

  /// Inicia sesión con Google y solicita permiso de Drive.
  Future<GoogleDriveAccount> connect(String clientId) async {
    await _ensureInitialized(clientId);

    try {
      final account =
          _account ??
          await GoogleSignIn.instance.authenticate(scopeHint: _scopes);
      _account = account;
      await _authorize(account);
      return _toInfo(account)!;
    } on DriveBackupException {
      rethrow;
    } catch (error) {
      throw DriveBackupException(_describeError(error));
    }
  }

  Future<void> disconnect() async {
    if (_initializedClientId == null) {
      _account = null;
      return;
    }
    try {
      await GoogleSignIn.instance.disconnect();
    } catch (_) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // La sesión local se limpia igualmente.
      }
    }
    _account = null;
  }

  Future<GoogleSignInClientAuthorization> _authorize(
    GoogleSignInAccount account,
  ) async {
    final existing = await account.authorizationClient.authorizationForScopes(
      _scopes,
    );
    if (existing != null) return existing;
    return account.authorizationClient.authorizeScopes(_scopes);
  }

  /// Sube un respaldo JSON a la carpeta de la app en Google Drive.
  ///
  /// Si [allowInteractiveSignIn] es `false` (respaldo automático), no muestra
  /// interfaz de inicio de sesión: exige una cuenta ya conectada.
  Future<DriveUploadResult> uploadBackup({
    required String clientId,
    required String fileName,
    required Uint8List bytes,
    bool allowInteractiveSignIn = true,
  }) async {
    await _ensureInitialized(clientId);

    try {
      var account = _account;
      if (account == null) {
        account = await GoogleSignIn.instance
            .attemptLightweightAuthentication();
        _account = account;
      }
      if (account == null) {
        if (!allowInteractiveSignIn) {
          throw const DriveBackupException(
            'No hay una cuenta de Google conectada para el respaldo automático.',
          );
        }
        account = await GoogleSignIn.instance.authenticate(scopeHint: _scopes);
        _account = account;
      }

      final authorization = await _authorize(account);
      final authClient = authorization.authClient(scopes: _scopes);

      try {
        final api = drive.DriveApi(authClient);
        final folderId = await _ensureBackupFolder(api);

        final metadata = drive.File()
          ..name = fileName
          ..parents = [folderId]
          ..mimeType = 'application/json'
          ..appProperties = {
            'app': 'inventario_app',
            'type': 'backup',
            'schema': '${AppDatabase.schemaVersion}',
          };

        final uploaded = await api.files.create(
          metadata,
          uploadMedia: drive.Media(
            Stream<List<int>>.value(bytes),
            bytes.length,
            contentType: 'application/json',
          ),
          $fields: 'id,name,size,webViewLink',
        );

        final id = uploaded.id;
        if (id == null || id.isEmpty) {
          throw const DriveBackupException(
            'Google Drive no devolvió el identificador del respaldo.',
          );
        }

        return DriveUploadResult(
          fileId: id,
          fileName: fileName,
          folderId: folderId,
          sizeBytes: bytes.length,
        );
      } finally {
        authClient.close();
      }
    } on DriveBackupException {
      rethrow;
    } catch (error) {
      throw DriveBackupException(_describeError(error));
    }
  }

  Future<String> _ensureBackupFolder(drive.DriveApi api) async {
    final escapedName = backupFolderName.replaceAll("'", r"\'");
    final existing = await api.files.list(
      q:
          "mimeType = 'application/vnd.google-apps.folder' "
          "and name = '$escapedName' and trashed = false "
          "and 'root' in parents",
      pageSize: 10,
      $fields: 'files(id,name)',
    );

    final folders = existing.files;
    if (folders != null && folders.isNotEmpty) {
      final id = folders.first.id;
      if (id != null && id.isNotEmpty) return id;
    }

    final folder = drive.File()
      ..name = backupFolderName
      ..mimeType = 'application/vnd.google-apps.folder'
      ..parents = ['root'];

    final created = await api.files.create(folder, $fields: 'id,name');
    final id = created.id;
    if (id == null || id.isEmpty) {
      throw const DriveBackupException(
        'No se pudo crear la carpeta de respaldos en Google Drive.',
      );
    }
    return id;
  }

  GoogleDriveAccount? _toInfo(GoogleSignInAccount? account) {
    if (account == null) return null;
    return GoogleDriveAccount(
      email: account.email,
      displayName: account.displayName,
    );
  }

  String _describeError(Object error) {
    if (error is GoogleSignInException) {
      switch (error.code) {
        case GoogleSignInExceptionCode.canceled:
          return 'Inicio de sesión con Google cancelado.';
        case GoogleSignInExceptionCode.interrupted:
          return 'El inicio de sesión con Google fue interrumpido.';
        case GoogleSignInExceptionCode.clientConfigurationError:
        case GoogleSignInExceptionCode.providerConfigurationError:
          return 'La configuración de Google OAuth no es correcta. Revisa el '
              'Client ID, el package name, el SHA-1 y que tu correo esté como '
              'usuario de prueba.';
        case GoogleSignInExceptionCode.uiUnavailable:
          return 'No se pudo mostrar la ventana de inicio de sesión de Google.';
        case GoogleSignInExceptionCode.userMismatch:
          return 'La cuenta de Google no coincide con la sesión actual.';
        case GoogleSignInExceptionCode.unknownError:
          final description = error.description;
          if (description != null && description.trim().isNotEmpty) {
            return 'No se pudo iniciar sesión con Google: $description';
          }
          return 'No se pudo iniciar sesión con Google.';
      }
    }

    if (error is drive.DetailedApiRequestError) {
      final status = error.status;
      if (status == 401 || status == 403) {
        return 'Google Drive rechazó el acceso. Desconecta y vuelve a conectar '
            'tu cuenta para renovar el permiso.';
      }
      if (status == 429) {
        return 'Google Drive recibió demasiadas solicitudes. Espera un momento '
            'e intenta de nuevo.';
      }
      return 'Google Drive respondió con error'
          '${status != null ? ' ($status)' : ''}. Intenta nuevamente.';
    }

    return 'No se pudo conectar con Google Drive. Revisa tu conexión y la '
        'configuración de OAuth.';
  }
}
