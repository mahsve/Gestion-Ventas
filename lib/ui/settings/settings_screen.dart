import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/bcv_rate_service.dart';
import '../../data/exceptions.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import 'backup_settings_card.dart';
import 'reminder_settings_card.dart';

/// Configuración de la tasa BCV y explicación del manejo de monedas.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _sync(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final ok = await settings.syncFromBcv();
    if (!context.mounted) return;
    if (ok) {
      showAppSnack(
        context,
        'Tasa BCV actualizada: ${Money.rate(settings.rate)} Bs por USD.',
      );
    } else {
      showAppSnack(
        context,
        settings.errorMessage ?? 'No se pudo actualizar la tasa BCV.',
        isError: true,
      );
    }
  }

  Future<void> _editManual(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final newRate = await showDialog<double>(
      context: context,
      builder: (_) => _ManualRateDialog(
        initialRate: settings.hasRate ? settings.rate : null,
      ),
    );
    if (newRate == null || !context.mounted) return;

    try {
      await settings.setManualRate(newRate);
      if (!context.mounted) return;
      showAppSnack(
        context,
        'Tasa manual guardada: ${Money.rate(newRate)} Bs por USD.',
      );
    } catch (error) {
      if (!context.mounted) return;
      showAppSnack(context, friendlyError(error), isError: true);
    }
  }

  Future<void> _editBusinessName(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _BusinessNameDialog(initialValue: settings.businessName),
    );
    if (value == null || !context.mounted) return;
    await settings.setBusinessName(value);
    if (!context.mounted) return;
    showAppSnack(context, 'Nombre del negocio actualizado.');
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final scheme = Theme.of(context).colorScheme;
    final hasRate = settings.hasRate;
    final updatedAt = settings.updatedAt;
    final valueDate = settings.valueDate;

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          const SectionHeader(title: 'Negocio'),
          const SizedBox(height: 10),
          AppCard(
            onTap: () => _editBusinessName(context),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: Color(0xFFDCEFEC),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.storefront_outlined,
                    size: 20,
                    color: AppColors.brand,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nombre del negocio',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        settings.businessName,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.edit_outlined,
                  size: 20,
                  color: AppColors.brand,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Se usa en el inicio y como firma en los recordatorios de pago.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.35,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 22),
          const SectionHeader(title: 'Tasa de cambio'),
          const SizedBox(height: 10),
          AppCard(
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
                        color: Color(0xFFDCEFEC),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.currency_exchange_rounded,
                        size: 20,
                        color: AppColors.brand,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Tasa BCV',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Dólar oficial · bolívares por USD',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (hasRate)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: settings.isManual
                              ? const Color(0xFFFDEBD0)
                              : const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          settings.isManual ? 'Manual' : 'BCV',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: settings.isManual
                                ? const Color(0xFF9A5400)
                                : const Color(0xFF166534),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                if (hasRate)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                          'Bs',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            Money.rate(settings.rate),
                            style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.8,
                              height: 1.05,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                          'por USD',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  const Text(
                    'Sin tasa configurada',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF7B8B8C),
                    ),
                  ),
                const SizedBox(height: 14),
                _InfoRow(
                  icon: Icons.event_outlined,
                  text: valueDate != null
                      ? 'Tasa valor: ${Fmt.date(valueDate)}'
                      : settings.isManual
                      ? 'Valor ingresado manualmente'
                      : 'Fecha valor no disponible',
                ),
                const SizedBox(height: 7),
                _InfoRow(
                  icon: Icons.schedule_rounded,
                  text: updatedAt != null
                      ? 'Última actualización: ${Fmt.dateTime(updatedAt)}'
                      : 'Aún no se ha actualizado',
                ),
                const SizedBox(height: 7),
                const _InfoRow(
                  icon: Icons.public_rounded,
                  text: 'Fuente: www.bcv.org.ve (elemento #dolar)',
                ),
                if (settings.isStale && hasRate) ...[
                  const SizedBox(height: 12),
                  const _NoticeBox(
                    color: Color(0xFF9A5400),
                    background: Color(0xFFFFF7EA),
                    border: Color(0xFFF6DDB7),
                    icon: Icons.update_rounded,
                    text:
                        'La tasa tiene más de 6 horas sin actualizarse. Pulsa “Actualizar desde BCV” para consultar el valor más reciente.',
                  ),
                ],
                if (settings.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  _NoticeBox(
                    color: const Color(0xFF991B1B),
                    background: const Color(0xFFFDECEC),
                    border: const Color(0xFFF7C6C6),
                    icon: Icons.error_outline_rounded,
                    text: settings.errorMessage!,
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: settings.syncing ? null : () => _sync(context),
                  icon: settings.syncing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.sync_rounded),
                  label: Text(
                    settings.syncing
                        ? 'Consultando BCV…'
                        : hasRate
                        ? 'Actualizar desde BCV'
                        : 'Obtener tasa del BCV',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: settings.syncing
                      ? null
                      : () => _editManual(context),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(
                    settings.isManual
                        ? 'Cambiar tasa manual'
                        : 'Ingresar tasa manual',
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionHeader(title: 'Recordatorios por WhatsApp'),
          const SizedBox(height: 10),
          const ReminderSettingsCard(),
          const SizedBox(height: 22),
          const SectionHeader(title: 'Respaldo en Google Drive'),
          const SizedBox(height: 10),
          const BackupSettingsCard(),
          const SizedBox(height: 22),
          const SectionHeader(title: 'Monedas y funcionamiento'),
          const SizedBox(height: 10),
          const AppCard(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                _InfoPoint(
                  icon: Icons.attach_money_rounded,
                  color: AppColors.brand,
                  background: Color(0xFFDCEFEC),
                  title: 'Dólar (USD) como moneda principal',
                  description:
                      'Los precios, ventas, pagos y deudas se guardan en dólares.',
                ),
                Divider(height: 1),
                _InfoPoint(
                  icon: Icons.currency_exchange_rounded,
                  color: Color(0xFF9A5400),
                  background: Color(0xFFFDEBD0),
                  title: 'Bolívares (Bs) como moneda secundaria',
                  description:
                      'El equivalente en Bs usa la tasa BCV vigente. Cada venta y cada pago guardan su propia tasa para conservar el monto histórico en bolívares.',
                ),
                Divider(height: 1),
                _InfoPoint(
                  icon: Icons.cloud_off_outlined,
                  color: Color(0xFF3730A3),
                  background: Color(0xFFE4E7FF),
                  title: 'Funciona sin conexión',
                  description:
                      'La tasa se guarda en el teléfono para seguir vendiendo sin internet. Se intenta sincronizar al abrir la app cuando tiene más de 6 horas.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionHeader(title: 'Datos y privacidad'),
          const SizedBox(height: 10),
          const AppCard(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                _InfoPoint(
                  icon: Icons.phone_iphone_rounded,
                  color: AppColors.success,
                  background: Color(0xFFDCFCE7),
                  title: 'Datos guardados en este dispositivo',
                  description:
                      'Tu inventario, clientes, ventas y pagos se guardan localmente en SQLite. Solo salen del teléfono si activas un respaldo en Google Drive o un envío por Green API.',
                ),
                Divider(height: 1),
                _InfoPoint(
                  icon: Icons.info_outline_rounded,
                  color: Color(0xFF5B6768),
                  background: Color(0xFFE8EDED),
                  title: 'Inventario App · Versión 1.2.0',
                  description:
                      'Inventario, catálogo con fotos y códigos de barras, clientes, ventas con descuentos o históricas, cuentas por cobrar, catálogo y recordatorios por WhatsApp, y respaldo en Google Drive.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.brand),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              fontWeight: FontWeight.w500,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _NoticeBox extends StatelessWidget {
  const _NoticeBox({
    required this.color,
    required this.background,
    required this.border,
    required this.icon,
    required this.text,
  });

  final Color color;
  final Color background;
  final Color border;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPoint extends StatelessWidget {
  const _InfoPoint({
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ManualRateDialog extends StatefulWidget {
  const _ManualRateDialog({this.initialRate});

  final double? initialRate;

  @override
  State<_ManualRateDialog> createState() => _ManualRateDialogState();
}

class _ManualRateDialogState extends State<_ManualRateDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialRate == null
          ? ''
          : widget.initialRate!.toStringAsFixed(4),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final rate = BcvRateService.parseRateText(_controller.text);
    if (rate == null) return;
    Navigator.of(context).pop(rate);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Ingresar tasa manual'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Usa esta opción solo como respaldo si la página del BCV no responde. La tasa se expresa en bolívares por 1 dólar.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Tasa (Bs por USD) *',
                  prefixText: 'Bs ',
                  prefixIcon: Icon(Icons.currency_exchange_rounded),
                  hintText: 'Ej.: 949,2226',
                ),
                validator: (value) {
                  final parsed = BcvRateService.parseRateText(value ?? '');
                  if (parsed == null) {
                    return 'Ingresa una tasa válida mayor a cero.';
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
          child: const Text('Guardar tasa'),
        ),
      ],
    );
  }
}

class _BusinessNameDialog extends StatefulWidget {
  const _BusinessNameDialog({required this.initialValue});

  final String initialValue;

  @override
  State<_BusinessNameDialog> createState() => _BusinessNameDialogState();
}

class _BusinessNameDialogState extends State<_BusinessNameDialog> {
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
    return AlertDialog(
      title: const Text('Nombre del negocio'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Nombre *',
            prefixIcon: Icon(Icons.storefront_outlined),
            hintText: 'Ej.: Mi negocio',
          ),
          validator: (value) {
            if ((value ?? '').trim().isEmpty) {
              return 'Escribe un nombre o deja "Mi negocio".';
            }
            return null;
          },
          onFieldSubmitted: (_) => _submit(),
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
