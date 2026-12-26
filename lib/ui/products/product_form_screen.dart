import 'dart:async';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../core/money.dart';
import '../../data/exceptions.dart';
import '../../data/models.dart';
import '../../data/product_image_service.dart';
import '../../state/catalog_controller.dart';
import '../../state/settings_controller.dart';
import '../scanner/barcode_scanner_screen.dart';
import '../widgets/common.dart';
import '../widgets/product_image.dart';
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
  final ImagePicker _picker = ImagePicker();

  late final ProductImageService _imageService;
  late final TextEditingController _nameController;
  late final TextEditingController _categoryController;
  late final TextEditingController _skuController;
  late final TextEditingController _barcodeController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _priceController;
  late final TextEditingController _costController;
  late final TextEditingController _minStockController;
  late final TextEditingController _initialStockController;

  bool _active = true;
  bool _saving = false;
  bool _imageBusy = false;
  bool _saved = false;
  int _currentStock = 0;
  String? _originalImagePath;
  String? _imagePath;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    _imageService = context.read<ProductImageService>();
    final product = widget.product;
    _originalImagePath = product?.imagePath;
    _imagePath = product?.imagePath;
    _nameController = TextEditingController(text: product?.name ?? '');
    _categoryController = TextEditingController(text: product?.category ?? '');
    _skuController = TextEditingController(text: product?.sku ?? '');
    _barcodeController = TextEditingController(text: product?.barcode ?? '');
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
    if (!_saved) {
      final pending = _imagePath;
      if (pending != null && pending != _originalImagePath) {
        unawaited(_imageService.deleteImage(pending));
      }
    }
    _nameController.dispose();
    _categoryController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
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

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 10) return '${kb.toStringAsFixed(1)} KB';
    return '${kb.round()} KB';
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_imageBusy || _saving) return;
    setState(() => _imageBusy = true);

    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 88,
        requestFullMetadata: false,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      final saved = await _imageService.saveOptimizedBytes(bytes);

      if (!mounted) {
        await _imageService.deleteImage(saved.relativePath);
        return;
      }

      final previous = _imagePath;
      setState(() {
        _imagePath = saved.relativePath;
        _imageBusy = false;
      });

      if (previous != null && previous != _originalImagePath) {
        await _imageService.deleteImage(previous);
      }

      if (!mounted) return;
      showAppSnack(
        context,
        'Foto optimizada: ${_formatSize(saved.sizeBytes)} '
        '(${saved.width}×${saved.height} px).',
      );
    } on ProductImageException catch (error) {
      if (!mounted) return;
      setState(() => _imageBusy = false);
      showAppSnack(context, error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _imageBusy = false);
      showAppSnack(
        context,
        source == ImageSource.camera
            ? 'No se pudo tomar la foto. Revisa el permiso de cámara.'
            : 'No se pudo abrir la galería. Revisa el permiso de fotos.',
        isError: true,
      );
    } finally {
      if (mounted && _imageBusy) {
        setState(() => _imageBusy = false);
      }
    }
  }

  Future<void> _removeImage() async {
    if (_imageBusy || _saving) return;
    final previous = _imagePath;
    setState(() => _imagePath = null);
    if (previous != null && previous != _originalImagePath) {
      await _imageService.deleteImage(previous);
    }
  }

  Future<void> _scanBarcode() async {
    if (_saving) return;
    final code = await scanBarcode(context);
    if (code == null || !mounted) return;
    final trimmed = code.trim();
    if (trimmed.isEmpty) return;
    _barcodeController.text = trimmed;
    _barcodeController.selection = TextSelection.collapsed(
      offset: trimmed.length,
    );
    setState(() {});
  }

  Future<void> _generateBarcode() async {
    if (_saving) return;
    if (_barcodeController.text.trim().isNotEmpty) {
      final confirmed = await showConfirmDialog(
        context,
        title: '¿Reemplazar código de barras?',
        message:
            'Se reemplazará el código actual por un código interno generado automáticamente para este producto.',
        confirmLabel: 'Generar',
      );
      if (!confirmed || !mounted) return;
    }

    final code =
        'INV-${DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}';
    _barcodeController.text = code;
    _barcodeController.selection = TextSelection.collapsed(offset: code.length);
    setState(() {});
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
    if (_saving || _imageBusy) return;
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
      barcode: _clean(_barcodeController.text),
      imagePath: _imagePath,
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

      final oldImage = _originalImagePath;
      _saved = true;
      maybeAutoBackup(context);
      navigator.pop();
      if (oldImage != null && oldImage != _imagePath) {
        unawaited(_imageService.deleteImage(oldImage));
      }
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

    final barcodeValue = _barcodeController.text.trim();
    final canPreviewBarcode =
        barcodeValue.isNotEmpty &&
        barcodeValue.length <= 48 &&
        barcodeValue.codeUnits.every((unit) => unit >= 32 && unit <= 126);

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
              _ImagePickerCard(
                imagePath: _imagePath,
                busy: _imageBusy || _saving,
                onCamera: () => _pickImage(ImageSource.camera),
                onGallery: () => _pickImage(ImageSource.gallery),
                onRemove: _imagePath == null ? null : _removeImage,
              ),
              const SizedBox(height: 16),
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
                      prefixIcon: Icon(Icons.tag_rounded),
                      hintText: 'Opcional',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _barcodeController,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Código de barras',
                      prefixIcon: const Icon(Icons.qr_code_2_rounded),
                      hintText: 'Escanea, escribe o genera un código',
                      helperText: 'EAN, UPC, Code128 o interno (único).',
                      suffixIcon: IconButton(
                        tooltip: 'Escanear con la cámara',
                        onPressed: _saving ? null : _scanBarcode,
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                      ),
                    ),
                    validator: (value) {
                      final text = (value ?? '').trim();
                      if (text.isEmpty) return null;
                      if (text.length > 64) {
                        return 'Máximo 64 caracteres.';
                      }
                      if (text.codeUnits.any((u) => u < 32 || u > 126)) {
                        return 'Solo se permiten caracteres ASCII imprimibles.';
                      }
                      return null;
                    },
                  ),
                  if (barcodeValue.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: canPreviewBarcode
                          ? BarcodeWidget(
                              barcode: Barcode.code128(),
                              data: barcodeValue,
                              height: 60,
                              drawText: true,
                              color: AppColors.ink,
                              backgroundColor: Colors.white,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'La vista previa no está disponible para este código; se guardará igualmente.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: schemeMuted(context),
                                ),
                              ),
                            ),
                    ),
                  ],
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _saving ? null : _generateBarcode,
                      icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                      label: const Text('Generar código interno'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(0, 38),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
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
                onPressed: _saving || _imageBusy ? null : _save,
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

  Color schemeMuted(BuildContext context) =>
      Theme.of(context).colorScheme.onSurfaceVariant;
}

class _ImagePickerCard extends StatelessWidget {
  const _ImagePickerCard({
    required this.imagePath,
    required this.busy,
    required this.onCamera,
    required this.onGallery,
    required this.onRemove,
  });

  final String? imagePath;
  final bool busy;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasImage = imagePath != null && imagePath!.trim().isNotEmpty;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.photo_camera_outlined,
                size: 18,
                color: AppColors.brand,
              ),
              SizedBox(width: 8),
              Text(
                'Foto del producto',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            height: 172,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ProductImage(
                  imagePath: imagePath,
                  icon: Icons.add_a_photo_outlined,
                  iconSize: 36,
                  iconColor: AppColors.brand,
                  borderRadius: BorderRadius.circular(15),
                  cacheWidth: 720,
                ),
                if (busy)
                  Container(
                    color: Colors.black.withValues(alpha: 0.42),
                    alignment: Alignment.center,
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Colors.white),
                        SizedBox(height: 10),
                        Text(
                          'Optimizando foto…',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : onCamera,
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: const Text('Tomar foto'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : onGallery,
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Galería'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ),
              if (hasImage) ...[
                const SizedBox(width: 6),
                IconButton.outlined(
                  onPressed: busy ? null : onRemove,
                  tooltip: 'Quitar foto',
                  iconSize: 20,
                  style: IconButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: Color(0xFFF2C4C4)),
                    minimumSize: const Size(44, 44),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'La foto se comprime automáticamente (máx. 1024 px y ~90 KB) antes '
            'de guardarse para ocupar el menor espacio posible.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.35,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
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
