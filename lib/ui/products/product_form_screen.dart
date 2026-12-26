import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../core/money.dart';
import '../../data/exceptions.dart';
import '../../data/models.dart';
import '../../state/catalog_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import 'stock_adjust_dialog.dart';

/// Formulario para crear o editar un producto del catálogo.
class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, this.product});

  final Product? product;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _categoryController;
  late final TextEditingController _skuController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _priceController;
  late final TextEditingController _costController;
  late final TextEditingController _minStockController;
  late final TextEditingController _initialStockController;

  bool _active = true;
  bool _saving = false;
  int _currentStock = 0;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _nameController = TextEditingController(text: product?.name ?? '');
    _categoryController = TextEditingController(text: product?.category ?? '');
    _skuController = TextEditingController(text: product?.sku ?? '');
    _descriptionController = TextEditingController(
      text: product?.description ?? '',
    );
    _priceController = TextEditingController(
      text: product == null ? '' : centsToPlainInput(product.priceUsdCents),
    );
    _costController = TextEditingController(
      text: product?.costUsdCents == null
          ? ''
          : centsToPlainInput(product!.costUsdCents!),
    );
    _minStockController = TextEditingController(
      text: '${product?.minStock ?? 0}',
    );
    _initialStockController = TextEditingController(text: '0');
    _active = product?.active ?? true;
    _currentStock = product?.stock ?? 0;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _categoryController.dispose();
    _skuController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _costController.dispose();
    _minStockController.dispose();
    _initialStockController.dispose();
    super.dispose();
  }

  String? _clean(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _adjustStock() async {
    final product = widget.product;
    if (product == null) return;
    final updated = await showStockAdjustDialog(
      context,
      product: product.copyWith(stock: _currentStock),
    );
    if (!updated || !mounted) return;

    final products = context.read<CatalogController>().products;
    final latest = products.where((item) => item.id == product.id).toList();
    setState(() {
      _currentStock = latest.isNotEmpty ? latest.first.stock : _currentStock;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final priceCents = parseUsdToCents(_priceController.text);
    if (priceCents == null) return;

    final costText = _costController.text.trim();
    final costCents = costText.isEmpty ? null : parseUsdToCents(costText);
    final minStock = parseWholeNumber(_minStockController.text) ?? 0;
    final initialStock = _isEditing
        ? _currentStock
        : (parseWholeNumber(_initialStockController.text) ?? 0);

    final now = DateTime.now();
    final product = Product(
      id: widget.product?.id,
      name: _nameController.text.trim(),
      category: _clean(_categoryController.text),
      sku: _clean(_skuController.text),
      description: _clean(_descriptionController.text),
      priceUsdCents: priceCents,
      costUsdCents: costCents,
      stock: initialStock,
      minStock: minStock,
      active: _active,
      createdAt: widget.product?.createdAt ?? now,
      updatedAt: now,
    );

    final catalog = context.read<CatalogController>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() => _saving = true);
    try {
      if (_isEditing) {
        await catalog.updateProduct(product);
      } else {
        await catalog.createProduct(product);
      }
      if (!mounted) return;
      navigator.pop();
      showSnackOn(
        messenger,
        _isEditing ? 'Producto actualizado.' : 'Producto creado.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnack(context, friendlyError(error), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rate = context.watch<SettingsController>().rate;
    final priceCents = parseUsdToCents(_priceController.text);
    final previewCents = priceCents != null && priceCents > 0
        ? priceCents
        : null;

    final priceHelper = previewCents == null
        ? 'Precio de venta en dólares'
        : rate > 0
        ? '≈ ${Money.vesFromUsd(previewCents, rate)}'
        : 'Tasa BCV no disponible';

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Editar producto' : 'Nuevo producto'),
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              _FieldGroup(
                title: 'Información del producto',
                icon: Icons.inventory_2_outlined,
                children: [
                  TextFormField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del producto *',
                      prefixIcon: Icon(Icons.label_outline_rounded),
                      hintText: 'Ej.: Harina de maíz 1 kg',
                    ),
                    validator: (value) {
                      if ((value ?? '').trim().isEmpty) {
                        return 'El nombre es obligatorio.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _categoryController,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Categoría',
                      prefixIcon: Icon(Icons.category_outlined),
                      hintText: 'Ej.: Alimentos, Limpieza, Bebidas',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _skuController,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Código o SKU',
                      prefixIcon: Icon(Icons.qr_code_2_rounded),
                      hintText: 'Opcional',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _descriptionController,
                    textCapitalization: TextCapitalization.sentences,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Descripción',
                      prefixIcon: Icon(Icons.notes_rounded),
                      hintText: 'Detalles adicionales (opcional)',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _FieldGroup(
                title: 'Precio y costo',
                icon: Icons.sell_outlined,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _priceController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            ),
                          ],
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Precio (USD) *',
                            prefixText: '\$ ',
                            helperText: priceHelper,
                            helperMaxLines: 2,
                          ),
                          validator: (value) {
                            final cents = parseUsdToCents(value ?? '');
                            if (cents == null || cents <= 0) {
                              return 'Ingresa un precio mayor a cero.';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _costController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            ),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Costo (USD)',
                            prefixText: '\$ ',
                            helperText: 'Opcional',
                          ),
                          validator: (value) {
                            final text = (value ?? '').trim();
                            if (text.isEmpty) return null;
                            final cents = parseUsdToCents(text);
                            if (cents == null || cents < 0) {
                              return 'Costo no válido.';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _FieldGroup(
                title: 'Inventario',
                icon: Icons.warehouse_outlined,
                children: [
                  if (!_isEditing) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _initialStockController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Stock inicial',
                              prefixIcon: Icon(Icons.add_box_outlined),
                              helperText: 'Unidades disponibles',
                            ),
                            validator: (value) {
                              final quantity = parseWholeNumber(value ?? '');
                              if (quantity == null || quantity < 0) {
                                return 'Cantidad no válida.';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _minStockController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Stock mínimo',
                              prefixIcon: Icon(Icons.warning_amber_rounded),
                              helperText: 'Alerta de reposición',
                            ),
                            validator: (value) {
                              final quantity = parseWholeNumber(value ?? '');
                              if (quantity == null || quantity < 0) {
                                return 'Cantidad no válida.';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F7F7),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Stock actual',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$_currentStock unidades',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: _adjustStock,
                            icon: const Icon(Icons.tune_rounded, size: 18),
                            label: const Text('Ajustar'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 42),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'El stock solo cambia con entradas, salidas, ventas o anulaciones.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _minStockController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Stock mínimo',
                        prefixIcon: Icon(Icons.warning_amber_rounded),
                        helperText:
                            'Se avisará cuando el stock llegue a este nivel',
                      ),
                      validator: (value) {
                        final quantity = parseWholeNumber(value ?? '');
                        if (quantity == null || quantity < 0) {
                          return 'Cantidad no válida.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F7F7),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: SwitchListTile(
                        value: _active,
                        onChanged: (value) => setState(() => _active = value),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                        ),
                        title: const Text(
                          'Producto activo',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: const Text(
                          'Los productos inactivos no aparecen al vender.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(_isEditing ? 'Guardar cambios' : 'Crear producto'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldGroup extends StatelessWidget {
  const _FieldGroup({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.brand),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}
