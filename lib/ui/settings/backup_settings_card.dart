import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/exceptions.dart';
import '../../data/google_drive_service.dart';
import '../../state/backup_controller.dart';
import '../widgets/common.dart';

/// Datos de configuración de este APK de depuración. Si la firma cambia
/// (otro equipo o build release), hay que crear/actualizar el cliente Android
/// en Google Cloud con el SHA-1 correspondiente.
const String kAndroidPackageName = 'com.miguelherrera.inventario_app';
const String kDebugSha1 =
    '33:10:DE:3E:6D:CF:57:D2:06:7C:0B:7B:B2:77:FA:67:40:D5:F4:AF';

/// Tarjeta de ajustes para el respaldo manual/automático en Google Drive.
class BackupSettingsCard extends StatelessWidget {
  const BackupSettingsCard({super.key});

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    return '${(kb / 1024).toStringAsFixed(2)} MB';
  }

  Future<void> _editClientId(BuildContext context) async {
    final backup = context.read<BackupController>();
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _WebClientIdDialog(initialValue: backup.webClientId),
    );
    if (value == null || !context.mounted) return;

    try {
      await backup.setWebClientId(value);
      if (!context.mounted) return;
      showAppSnack(
        context,
        backup.isConnected
            ? 'Client ID guardado. Reinicia la app para aplicar el nuevo Client ID.'
            : 'Client ID guardado.',
      );
    } catch (error) {
      if (!context.mounted) return;
      showAppSnack(context, friendlyError(error), isError: true);
    }
  }

  Future<void> _connect(BuildContext context) async {
    final backup = context.read<BackupController>();
    final ok = await backup.connect();
    if (!context.mounted) return;
    if (ok) {
      showAppSnack(context, 'Google Drive conectado: ${backup.accountEmail}.');
    } else {
      showAppSnack(
        context,
        backup.errorMessage ?? 'No se pudo conectar con Google Drive.',
        isError: true,
      );
    }
  }

  Future<void> _backupNow(BuildContext context) async {
    final backup = context.read<BackupController>();
    final result = await backup.backupNow();
    if (!context.mounted) return;
    if (result != null) {
      showAppSnack(
        context,
        'Respaldo subido a Google Drive: ${result.fileName} '
        '(${_formatBytes(result.sizeBytes)}).',
      );
    } else {
      showAppSnack(
        context,
        backup.errorMessage ?? 'No se pudo subir el respaldo.',
        isError: true,
      );
    }
  }

  Future<void> _disconnect(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '¿Desconectar Google Drive?',
      message:
          'Se cerrará la sesión de Google en la app. Los respaldos que ya están en tu Drive no se borran.',
      confirmLabel: 'Desconectar',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    await context.read<BackupController>().disconnect();
    if (!context.mounted) return;
    showAppSnack(context, 'Cuenta de Google desconectada.');
  }

  Future<void> _toggleAuto(BuildContext context, bool value) async {
    await context.read<BackupController>().setAutoBackup(value);
  }

  void _showHelp(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Configurar Google Drive'),
        content: SingleChildScrollView(
          child: SelectableText(
            'El respaldo usa Google Drive API con permiso drive.file: la app solo '
            've la carpeta y los archivos que ella misma crea.\n\n'
            '1. Entra a console.cloud.google.com con la cuenta de Google cuyo Drive usarás y crea o selecciona un proyecto.\n\n'
            '2. En "APIs y servicios → Biblioteca", habilita Google Drive API.\n\n'
            '3. Configura la "Pantalla de consentimiento OAuth": tipo Externo, modo Prueba y agrega tu correo como usuario de prueba.\n\n'
            '4. En "Credenciales", crea un ID de cliente OAuth de tipo Android con:\n'
            '   • Nombre del paquete: $kAndroidPackageName\n'
            '   • SHA-1: $kDebugSha1\n'
            '   (Este SHA-1 corresponde al APK debug de este equipo. Si compilas release o desde otro equipo, agrega también su SHA-1).\n\n'
            '5. Crea otro ID de cliente OAuth de tipo "Aplicación web" y copia su Client ID (termina en .apps.googleusercontent.com). Pégalo con "Configurar Client ID".\n\n'
            '6. Pulsa "Conectar con Google Drive" y acepta el permiso. Los respaldos se guardan en la carpeta "${GoogleDriveService.backupFolderName}" de tu Drive.\n\n'
            'El respaldo JSON incluye productos, clientes, ventas, pagos, movimientos de inventario, configuración e imágenes de productos. No incluye el ApiToken de Green API ni credenciales de Google.',
            style: const TextStyle(fontSize: 13, height: 1.4),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final backup = context.watch<BackupController>();
    final scheme = Theme.of(context).colorScheme;
    final configured = backup.isConfigured;
    final connected = backup.isConnected;
    final busy = backup.busy || backup.connecting;
    final lastBackupAt = backup.lastBackupAt;
    const googleBlue = Color(0xFF1A73E8);

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFFE8F0FE),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cloud_upload_outlined,
                  size: 20,
                  color: googleBlue,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Respaldo en Google Drive',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    SizedBox(height: 1),
                    Text(
                      'Copia de tus movimientos e imágenes',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF5C6E6F),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Sube un archivo JSON a la carpeta "${GoogleDriveService.backupFolderName}" de tu Drive con productos, clientes, ventas, pagos, movimientos de inventario, configuración e imágenes de productos. No incluye el ApiToken de Green API.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          _BackupInfoRow(
            label: 'Cuenta',
            value: backup.accountEmail ?? 'Sin conectar',
            valueColor: connected ? const Color(0xFF166534) : null,
          ),
          const SizedBox(height: 8),
          _BackupInfoRow(
            label: 'Último respaldo',
            value: lastBackupAt != null
                ? Fmt.dateTime(lastBackupAt)
                : 'Aún no hay respaldos',
          ),
          if (backup.lastBackupName != null) ...[
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.only(left: 112),
              child: Text(
                backup.lastBackupName!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(
                width: 104,
                child: Text(
                  'Client ID',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF5C6E6F),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  configured ? 'Configurado' : 'Sin configurar',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: configured ? AppColors.ink : const Color(0xFF9A5400),
                  ),
                ),
              ),
              TextButton(
                onPressed: busy ? null : () => _editClientId(context),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(configured ? 'Cambiar' : 'Configurar'),
              ),
            ],
          ),
          if (!configured) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7EA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF6DDB7)),
              ),
              child: const Text(
                'Para activar el respaldo necesitas un Client ID de OAuth (Web) de Google Cloud. Pulsa "¿Cómo configurar Google Drive?" para ver los pasos.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF7A4300),
                ),
              ),
            ),
          ],
          if (backup.errorMessage != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 18,
                    color: AppColors.danger,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      backup.errorMessage!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: configured && !busy ? () => _backupNow(context) : null,
            style: FilledButton.styleFrom(
              backgroundColor: googleBlue,
              foregroundColor: Colors.white,
              disabledBackgroundColor: googleBlue.withValues(alpha: 0.35),
            ),
            icon: backup.busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.cloud_upload_outlined),
            label: Text(backup.busy ? 'Respaldando…' : 'Respaldar ahora'),
          ),
          const SizedBox(height: 8),
          if (!connected)
            OutlinedButton.icon(
              onPressed: configured && !busy ? () => _connect(context) : null,
              icon: backup.connecting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.login_rounded, size: 18),
              label: Text(
                backup.connecting ? 'Conectando…' : 'Conectar con Google Drive',
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
              ),
            )
          else
            Center(
              child: TextButton.icon(
                onPressed: busy ? null : () => _disconnect(context),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF5B6768),
                ),
                icon: const Icon(Icons.logout_rounded, size: 17),
                label: const Text('Desconectar cuenta'),
              ),
            ),
          const SizedBox(height: 4),
          SwitchListTile(
            value: backup.autoBackupEnabled && connected,
            onChanged: connected && !busy
                ? (value) => _toggleAuto(context, value)
                : null,
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              'Respaldo automático',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              connected
                  ? 'Sube un respaldo unos segundos después de guardar ventas, pagos, productos o clientes.'
                  : 'Conecta tu cuenta de Google para activarlo.',
              style: const TextStyle(fontSize: 11.5, height: 1.35),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _showHelp(context),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(0, 36),
              ),
              icon: const Icon(Icons.help_outline_rounded, size: 17),
              label: const Text('¿Cómo configurar Google Drive?'),
            ),
          ),
        ],
      ),
    );
  }
}

class _BackupInfoRow extends StatelessWidget {
  const _BackupInfoRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 104,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: valueColor ?? AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}

class _WebClientIdDialog extends StatefulWidget {
  const _WebClientIdDialog({required this.initialValue});

  final String initialValue;

  @override
  State<_WebClientIdDialog> createState() => _WebClientIdDialogState();
}

class _WebClientIdDialogState extends State<_WebClientIdDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Client ID de OAuth (Web)'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pega el Client ID del cliente OAuth de tipo "Aplicación web" que creaste en Google Cloud para habilitar Google Drive API.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _controller,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Client ID *',
                  prefixIcon: Icon(Icons.key_rounded),
                  hintText: '1234567890-abc.apps.googleusercontent.com',
                  helperText:
                      'No es una contraseña; puedes verlo en Google Cloud.',
                  helperMaxLines: 2,
                ),
                validator: (value) {
                  final text = (value ?? '').trim();
                  if (text.isEmpty) return 'Ingresa el Client ID.';
                  if (!text.endsWith('.apps.googleusercontent.com')) {
                    return 'Debe terminar en .apps.googleusercontent.com.';
                  }
                  return null;
                },
                onFieldSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: const Color(0xFF5B6768)),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
