import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/money.dart';
import '../../data/exceptions.dart';
import '../../data/models.dart';
import '../../state/catalog_controller.dart';
import '../widgets/common.dart';

/// Abre el diálogo para registrar una entrada o salida manual de inventario.
/// Devuelve `true` si el ajuste se guardó.
Future<bool> showStockAdjustDialog(
  BuildContext context, {
  required Product product,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _StockAdjustDialog(product: product),
  );
  return result ?? false;
}

class _StockAdjustDialog extends StatefulWidget {
  const _StockAdjustDialog({required this.product});

  final Product product;

  @override
  State<_StockAdjustDialog> createState() => _StockAdjustDialogState();
}

class _StockAdjustDialogState extends State<_StockAdjustDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController();
  final _reasonController = TextEditingController();
  bool _isEntry = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _quantityController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;

    final quantity = parseWholeNumber(_quantityController.text);
    if (quantity == null || quantity <= 0) return;

    if (!_isEntry && quantity > widget.product.stock) {
      setState(() {
        _error =
            'No puedes sacar $quantity unidades. Stock disponible: ${widget.product.stock}.';
      });
      return;
    }

    final productId = widget.product.id;
    if (productId == null) {
      setState(() => _error = 'El producto no es válido.');
      return;
    }

    setState(() => _saving = true);
    try {
      await context.read<CatalogController>().adjustStock(
        productId: productId,
        delta: _isEntry ? quantity : -quantity,
        type: _isEntry ? StockMovementTypes.entrada : StockMovementTypes.ajuste,
        reason: _reasonController.text,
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
    final scheme = Theme.of(context).colorScheme;
    final stock = widget.product.stock;

    return AlertDialog(
      title: const Text('Ajustar stock'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${widget.product.name} · Stock actual: $stock',
                style: TextStyle(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 14),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                expandedInsets: EdgeInsets.zero,
                segments: const [
                  ButtonSegment<bool>(
                    value: true,
                    icon: Icon(Icons.add_box_outlined, size: 18),
                    label: Text('Entrada'),
                  ),
                  ButtonSegment<bool>(
                    value: false,
                    icon: Icon(
                      Icons.indeterminate_check_box_outlined,
                      size: 18,
                    ),
                    label: Text('Salida'),
                  ),
                ],
                selected: {_isEntry},
                onSelectionChanged: _saving
                    ? null
                    : (selection) => setState(() => _isEntry = selection.first),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _quantityController,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Cantidad',
                  prefixIcon: const Icon(Icons.inventory_2_outlined),
                  helperText: _isEntry
                      ? 'Unidades que ingresan al inventario'
                      : 'Unidades que salen del inventario',
                ),
                validator: (value) {
                  final quantity = parseWholeNumber(value ?? '');
                  if (quantity == null || quantity <= 0) {
                    return 'Ingresa una cantidad mayor a cero.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reasonController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Motivo (opcional)',
                  prefixIcon: Icon(Icons.notes_rounded),
                  hintText: 'Compra, merma, conteo físico…',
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
                      color: AppColors.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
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
              : const Text('Aplicar ajuste'),
        ),
      ],
    );
  }
}
