import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_theme.dart';
import '../../data/exceptions.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';

/// Configuración de los recordatorios por WhatsApp: enlace directo con la app
/// del teléfono y, opcionalmente, envío automático con Green API.
class ReminderSettingsCard extends StatelessWidget {
  const ReminderSettingsCard({super.key});

  Future<void> _editGreenApi(BuildContext context) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => const _GreenApiDialog(),
    );
    if (saved == true && context.mounted) {
      showAppSnack(context, 'Configuración de Green API guardada.');
    }
  }

  Future<void> _removeGreenApi(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '¿Quitar Green API?',
      message:
          'Se borrarán IdInstance y ApiToken de este dispositivo. Los recordatorios por WhatsApp desde tu teléfono seguirán funcionando.',
      confirmLabel: 'Quitar',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    await context.read<SettingsController>().clearGreenApiConfig();
    if (!context.mounted) return;
    showAppSnack(context, 'Configuración de Green API eliminada.');
  }

  Future<void> _openGreenApiConsole(BuildContext context) async {
    try {
      final opened = await launchUrl(
        Uri.parse('https://console.green-api.com/'),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) {
        showAppSnack(
          context,
          'No se pudo abrir la consola de Green API.',
          isError: true,
        );
      }
    } catch (_) {
      if (!context.mounted) return;
      showAppSnack(
        context,
        'No se pudo abrir la consola de Green API.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final scheme = Theme.of(context).colorScheme;
    const green = Color(0xFF15803D);
    const greenDark = Color(0xFF166534);
    const greenLight = Color(0xFFDCFCE7);

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              _HeaderIcon(
                icon: Icons.chat_rounded,
                color: green,
                background: greenLight,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recordatorios por WhatsApp',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    SizedBox(height: 1),
                    Text(
                      'Cobros en USD y Bs con la tasa del día',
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
          const SizedBox(height: 16),
          const _ChannelBlock(
            icon: Icons.phone_iphone_rounded,
            color: green,
            background: greenLight,
            title: 'Desde tu WhatsApp (recomendado)',
            description:
                'Abre WhatsApp con el mensaje listo para enviar; solo pulsas enviar desde tu propio número. Es gratis, sin límites ni API.',
            tagLabel: 'Siempre disponible',
            tagColor: greenDark,
            tagBackground: greenLight,
          ),
          const Divider(height: 26),
          _ChannelBlock(
            icon: Icons.send_rounded,
            color: AppColors.brand,
            background: const Color(0xFFDCEFEC),
            title: 'Green API (envío automático opcional)',
            description:
                'Envía el recordatorio sin abrir WhatsApp usando tu número vinculado por QR. El plan Developer gratuito permite 1 instancia y hasta 3 chats.',
            tagLabel: settings.hasGreenApi ? 'Configurado' : 'Opcional',
            tagColor: settings.hasGreenApi
                ? greenDark
                : const Color(0xFF5B6768),
            tagBackground: settings.hasGreenApi
                ? greenLight
                : const Color(0xFFE8EDED),
          ),
          if (settings.hasGreenApi) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F7F7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 17,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'IdInstance ${settings.greenApiIdInstance} · ApiToken guardado solo en este dispositivo.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 2,
              children: [
                TextButton.icon(
                  onPressed: () => _editGreenApi(context),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Editar'),
                ),
                TextButton.icon(
                  onPressed: () => _removeGreenApi(context),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 17),
                  label: const Text('Quitar'),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _editGreenApi(context),
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: const Text('Configurar Green API'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Green API es una API no oficial de WhatsApp: puede restringir números que envían spam. Úsala solo con clientes que esperan tu mensaje. Tu ApiToken se guarda localmente y no se incluye en los respaldos.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: () => _openGreenApiConsole(context),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: const Size(0, 36),
            ),
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: const Text('Abrir consola de Green API'),
          ),
        ],
      ),
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.icon,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Icon(icon, size: 20, color: color),
    );
  }
}

class _ChannelBlock extends StatelessWidget {
  const _ChannelBlock({
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.description,
    required this.tagLabel,
    required this.tagColor,
    required this.tagBackground,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String description;
  final String tagLabel;
  final Color tagColor;
  final Color tagBackground;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: tagBackground,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  tagLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: tagColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GreenApiDialog extends StatefulWidget {
  const _GreenApiDialog();

  @override
  State<_GreenApiDialog> createState() => _GreenApiDialogState();
}

class _GreenApiDialogState extends State<_GreenApiDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _idController;
  late final TextEditingController _tokenController;
  bool _obscureToken = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsController>();
    _idController = TextEditingController(text: settings.greenApiIdInstance);
    _tokenController = TextEditingController(text: settings.greenApiToken);
  }

  @override
  void dispose() {
    _idController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<SettingsController>().saveGreenApiConfig(
        idInstance: _idController.text,
        apiToken: _tokenController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Configurar Green API'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '1. Crea una cuenta en console.green-api.com y una instancia con el plan Developer (gratis, hasta 3 chats).\n'
                '2. Escanea el QR para vincular tu WhatsApp.\n'
                '3. Copia IdInstance y ApiToken y pégalos aquí.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _idController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'IdInstance *',
                  prefixIcon: Icon(Icons.numbers_rounded),
                  hintText: 'Ej.: 1101000000',
                ),
                validator: (value) {
                  final text = (value ?? '').trim();
                  if (text.isEmpty) return 'Ingresa el IdInstance.';
                  if (!RegExp(r'^\d+$').hasMatch(text)) {
                    return 'Solo debe contener números.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _tokenController,
                obscureText: _obscureToken,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'ApiToken *',
                  prefixIcon: const Icon(Icons.key_rounded),
                  suffixIcon: IconButton(
                    tooltip: _obscureToken ? 'Mostrar token' : 'Ocultar token',
                    onPressed: () =>
                        setState(() => _obscureToken = !_obscureToken),
                    icon: Icon(
                      _obscureToken
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (value) {
                  if ((value ?? '').trim().isEmpty) {
                    return 'Ingresa el ApiToken.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),
              Text(
                'El token se guarda solo en este dispositivo y no se incluye en los respaldos de Google Drive.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.35,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDECEC),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(foregroundColor: const Color(0xFF5B6768)),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Colors.white,
                  ),
                )
              : const Text('Guardar'),
        ),
      ],
    );
  }
}
