import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../core/reminder_message.dart';
import '../../core/whatsapp_links.dart';
import '../../data/exceptions.dart';
import '../../data/green_api_service.dart';
import '../../data/models.dart';
import '../../state/sales_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';

/// Muestra una vista previa editable del recordatorio y permite enviarlo
/// abriendo WhatsApp o, si está configurado, mediante Green API.
Future<void> showReminderSheet(BuildContext context, {required Client client}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ReminderSheet(client: client),
  );
}

class _ReminderSheet extends StatefulWidget {
  const _ReminderSheet({required this.client});

  final Client client;

  @override
  State<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends State<_ReminderSheet> {
  final TextEditingController _messageController = TextEditingController();

  bool _messageInitialized = false;
  bool _openingWhatsApp = false;
  bool _sendingApi = false;
  String? _error;

  bool get _busy => _openingWhatsApp || _sendingApi;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  String _buildMessage(SettingsController settings, List<Sale> pending) {
    return buildReminderMessage(
      businessName: settings.businessName,
      clientName: widget.client.name,
      pendingSales: pending,
      rate: settings.rate,
      rateValueDate: settings.valueDate,
      rateIsManual: settings.isManual,
    );
  }

  void _ensureMessage(SettingsController settings, List<Sale> pending) {
    if (_messageInitialized || settings.rate <= 0) return;
    _messageController.text = _buildMessage(settings, pending);
    _messageInitialized = true;
  }

  void _regenerate(SettingsController settings, List<Sale> pending) {
    if (settings.rate <= 0) return;
    setState(() {
      _messageController.text = _buildMessage(settings, pending);
      _messageInitialized = true;
      _error = null;
    });
  }

  Future<void> _copyMessage() async {
    final message = _messageController.text.trim();
    if (message.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: message));
    if (!mounted) return;
    showAppSnack(context, 'Mensaje copiado al portapapeles.');
  }

  Future<void> _syncRate() async {
    final settings = context.read<SettingsController>();
    final ok = await settings.syncFromBcv();
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _error =
            settings.errorMessage ?? 'No se pudo actualizar la tasa del BCV.';
      });
    } else {
      setState(() => _error = null);
    }
  }

  Future<void> _openWhatsApp(String phone) async {
    if (_busy) return;
    final message = _messageController.text.trim();
    if (message.isEmpty) {
      setState(() => _error = 'El mensaje del recordatorio está vacío.');
      return;
    }

    setState(() {
      _openingWhatsApp = true;
      _error = null;
    });

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    var opened = false;
    try {
      opened = await launchUrl(
        buildWhatsAppAppUri(phone, message),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened) {
      try {
        opened = await launchUrl(
          buildWhatsAppWebUri(phone, message),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        opened = false;
      }
    }

    if (!mounted) return;
    setState(() => _openingWhatsApp = false);

    if (opened) {
      navigator.pop();
      showSnackOn(
        messenger,
        'WhatsApp abierto con el recordatorio listo para enviar.',
      );
    } else {
      setState(() {
        _error =
            'No se pudo abrir WhatsApp. Verifica que esté instalado en el teléfono.';
      });
    }
  }

  Future<void> _sendWithGreenApi(String phone) async {
    if (_busy) return;
    final message = _messageController.text.trim();
    if (message.isEmpty) {
      setState(() => _error = 'El mensaje del recordatorio está vacío.');
      return;
    }

    final settings = context.read<SettingsController>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() {
      _sendingApi = true;
      _error = null;
    });

    try {
      await settings.sendGreenApiMessage(phoneDigits: phone, message: message);
      if (!mounted) return;
      navigator.pop();
      showSnackOn(
        messenger,
        'Recordatorio enviado por WhatsApp vía Green API.',
      );
    } on GreenApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _sendingApi = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sendingApi = false;
        _error = friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sales = context.watch<SalesController>();
    final settings = context.watch<SettingsController>();
    final scheme = Theme.of(context).colorScheme;
    final client = widget.client;
    final pending = client.id == null
        ? const <Sale>[]
        : sales.pendingSalesForClient(client.id!);
    final totalUsdCents = pending.fold<int>(
      0,
      (sum, sale) => sum + sale.balanceUsdCents,
    );
    final rate = settings.rate;
    final phone = normalizeWhatsAppPhone(client.phone);

    _ensureMessage(settings, pending);

    final hasDebt = pending.isNotEmpty && totalUsdCents > 0;
    final canOpenWhatsApp = hasDebt && phone != null && rate > 0 && !_busy;
    final canUseGreenApi = canOpenWhatsApp && settings.hasGreenApi && !_busy;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Color(0xFFD6EFEC),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    client.initials,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.brandDark,
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        client.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        (client.phone ?? '').trim().isEmpty
                            ? 'Sin teléfono registrado'
                            : client.phone!.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF5E6),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFF6DDB7)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SALDO PENDIENTE',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: Color(0xFF9A5400),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    Money.usd(totalUsdCents),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    Money.vesFromUsd(totalUsdCents, rate),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF9A5400),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    rate > 0
                        ? '${settings.isManual ? 'Tasa aplicada' : 'Tasa BCV'}: '
                              'Bs ${Money.rate(rate)} por USD'
                              '${settings.valueDate != null ? ' · valor ${Fmt.date(settings.valueDate!)}' : ''}'
                        : 'Tasa BCV no disponible',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (rate <= 0) ...[
              const SizedBox(height: 12),
              _WarningBox(
                text:
                    'No hay tasa disponible. Actualiza la tasa BCV para poder calcular el monto en bolívares del recordatorio.',
                action: OutlinedButton.icon(
                  onPressed: settings.syncing ? null : _syncRate,
                  icon: settings.syncing
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync_rounded, size: 17),
                  label: const Text('Actualizar tasa BCV'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                ),
              ),
            ],
            if (phone == null) ...[
              const SizedBox(height: 12),
              const _WarningBox(
                text:
                    'El cliente no tiene un teléfono válido. Agrega o corrige su número (si es del exterior, incluye el código de país con +) para poder enviar el recordatorio por WhatsApp.',
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Mensaje para WhatsApp',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Regenerar mensaje',
                  onPressed: _busy || rate <= 0
                      ? null
                      : () => _regenerate(settings, pending),
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
                IconButton(
                  tooltip: 'Copiar mensaje',
                  onPressed: _busy ? null : _copyMessage,
                  icon: const Icon(Icons.copy_rounded, size: 19),
                ),
              ],
            ),
            TextField(
              controller: _messageController,
              enabled: !_busy,
              minLines: 8,
              maxLines: 14,
              keyboardType: TextInputType.multiline,
              style: const TextStyle(fontSize: 13.5, height: 1.4),
              decoration: const InputDecoration(
                hintText: 'Escribe el recordatorio…',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Puedes editar el mensaje antes de enviarlo.',
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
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
                      color: AppColors.danger,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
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
              onPressed: canOpenWhatsApp ? () => _openWhatsApp(phone) : null,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(
                  0xFF25D366,
                ).withValues(alpha: 0.35),
              ),
              icon: _openingWhatsApp
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.chat_rounded),
              label: const Text('Abrir WhatsApp y enviar'),
            ),
            const SizedBox(height: 8),
            if (settings.hasGreenApi) ...[
              OutlinedButton.icon(
                onPressed: canUseGreenApi
                    ? () => _sendWithGreenApi(phone)
                    : null,
                icon: _sendingApi
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _sendingApi ? 'Enviando…' : 'Enviar automático con Green API',
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Green API usa tu WhatsApp vinculado. El plan Developer gratuito permite hasta 3 chats; es una API no oficial, evita enviar mensajes masivos.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.35,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ] else ...[
              Text(
                'El envío automático es opcional. Puedes configurar Green API en Ajustes → Recordatorios por WhatsApp.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.35,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WarningBox extends StatelessWidget {
  const _WarningBox({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7EA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF6DDB7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: AppColors.amber,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF7A4300),
                  ),
                ),
              ),
            ],
          ),
          if (action != null) ...[const SizedBox(height: 8), action!],
        ],
      ),
    );
  }
}
