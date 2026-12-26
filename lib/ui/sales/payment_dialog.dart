import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../core/money.dart';
import '../../data/exceptions.dart';
import '../../data/models.dart';
import '../../state/sales_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';

/// Abre el diálogo para registrar un abono a una venta.
/// Devuelve `true` si el pago se guardó.
Future<bool> showPaymentDialog(
  BuildContext context, {
  required Sale sale,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _PaymentDialog(sale: sale),
  );
  return result ?? false;
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.sale});

  final Sale sale;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  String _method = 'efectivo';
  bool _saving = false;
  String? _error;

  int get _remainingCents => widget.sale.balanceUsdCents;

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _fillFullAmount() {
    _amountController.text = centsToPlainInput(_remainingCents);
    _amountController.selection = TextSelection.collapsed(
      offset: _amountController.text.length,
    );
    setState(() => _error = null);
  }

  Future<void> _syncRate() async {
    final settings = context.read<SettingsController>();
    final ok = await settings.syncFromBcv();
    if (!mounted) return;
    setState(() {
      _error = ok
          ? null
          : (settings.errorMessage ?? 'No se pudo actualizar la tasa BCV.');
    });
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;

    final amountCents = parseUsdToCents(_amountController.text);
    if (amountCents == null || amountCents <= 0) {
      setState(() => _error = 'Ingresa un monto mayor a cero.');
      return;
    }
    if (amountCents > _remainingCents) {
      setState(() {
        _error =
            'El pago no puede superar el saldo pendiente (${Money.usd(_remainingCents)}).';
      });
      return;
    }

    final rate = context.read<SettingsController>().rate;
    if (rate <= 0) {
      setState(() {
        _error =
            'Actualiza la tasa BCV para poder registrar el pago en bolívares.';
      });
      return;
    }

    setState(() => _saving = true);
    try {
      await context.read<SalesController>().addPayment(
        saleId: widget.sale.id,
        amountUsdCents: amountCents,
        exchangeRate: rate,
        method: _method,
        note: _noteController.text,
      );
      if (!mounted) return;
      maybeAutoBackup(context);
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
    final settings = context.watch<SettingsController>();
    final rate = settings.rate;
    final scheme = Theme.of(context).colorScheme;
    final amountCents = parseUsdToCents(_amountController.text);
    final hasAmount = amountCents != null && amountCents > 0;

    return AlertDialog(
      title: const Text('Registrar pago'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.sale.clientName ?? 'Consumidor final',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Venta #${widget.sale.id} · ${labelFor(paymentTypeLabels, widget.sale.paymentType)}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF5E6),
                  borderRadius: BorderRadius.circular(14),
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
                      Money.usd(_remainingCents),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      Money.vesFromUsd(_remainingCents, rate),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF9A5400),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _saving ? null : _fillFullAmount,
                  icon: const Icon(Icons.done_all_rounded, size: 18),
                  label: const Text('Pagar todo'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                onChanged: (_) => setState(() => _error = null),
                decoration: InputDecoration(
                  labelText: 'Monto (USD) *',
                  prefixText: '\$ ',
                  prefixIcon: const Icon(Icons.payments_outlined),
                  helperText: hasAmount && rate > 0
                      ? 'Equivale a ${Money.vesFromUsd(amountCents, rate)}'
                      : 'Escribe el monto en dólares',
                ),
                validator: (value) {
                  final cents = parseUsdToCents(value ?? '');
                  if (cents == null || cents <= 0) {
                    return 'Ingresa un monto mayor a cero.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              PaymentMethodField(
                value: _method,
                onChanged: (value) => setState(() => _method = value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _noteController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nota (opcional)',
                  prefixIcon: Icon(Icons.notes_rounded),
                  hintText: 'Ej.: abono en efectivo',
                ),
              ),
              if (rate <= 0) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDECEC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'No hay tasa BCV disponible. Sin ella no se puede calcular el monto en bolívares.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF991B1B),
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: settings.syncing ? null : _syncRate,
                        icon: settings.syncing
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sync_rounded, size: 17),
                        label: const Text('Actualizar tasa BCV'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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
          onPressed: _saving ? null : _submit,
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
              : const Text('Registrar pago'),
        ),
      ],
    );
  }
}
