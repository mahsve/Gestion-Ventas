import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/models.dart';
import '../widgets/common.dart';
import '../widgets/product_image.dart';

/// Abre una hoja inferior para elegir un producto del catálogo.
Future<Product?> showProductPickerSheet(
  BuildContext context, {
  required List<Product> products,
  required double rate,
  bool ignoreStock = false,
}) {
  return showModalBottomSheet<Product>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      final insets = MediaQuery.viewInsetsOf(sheetContext).bottom;
      final available = MediaQuery.sizeOf(sheetContext).height - insets;
      return Padding(
        padding: EdgeInsets.only(bottom: insets),
        child: SizedBox(
          height: available * 0.82,
          child: _ProductPickerSheet(
            products: products,
            rate: rate,
            ignoreStock: ignoreStock,
          ),
        ),
      );
    },
  );
}

class _ProductPickerSheet extends StatefulWidget {
  const _ProductPickerSheet({
    required this.products,
    required this.rate,
    required this.ignoreStock,
  });

  final List<Product> products;
  final double rate;
  final bool ignoreStock;

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = _searchController.text.trim().toLowerCase();
    final filtered = widget.products.where((product) {
      if (query.isEmpty) return true;
      final haystack = [
        product.name,
        product.category ?? '',
        product.sku ?? '',
        product.barcode ?? '',
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Agregar producto',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.ignoreStock
                    ? 'Venta histórica: no se descontará inventario, puedes elegir cualquier producto.'
                    : 'Toca un producto para sumarlo a la venta.',
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Buscar producto…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Limpiar búsqueda',
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: AppEmptyState(
                    icon: widget.products.isEmpty
                        ? Icons.inventory_2_outlined
                        : Icons.search_off_rounded,
                    title: widget.products.isEmpty
                        ? 'No hay productos activos'
                        : 'Sin resultados',
                    message: widget.products.isEmpty
                        ? 'Crea productos en el catálogo para poder venderlos.'
                        : 'No encontramos productos con esa búsqueda.',
                    compact: true,
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 9),
                  itemBuilder: (context, index) {
                    final product = filtered[index];
                    return _PickerTile(
                      product: product,
                      rate: widget.rate,
                      ignoreStock: widget.ignoreStock,
                      onTap: widget.ignoreStock || product.stock > 0
                          ? () => Navigator.of(context).pop(product)
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.product,
    required this.rate,
    required this.ignoreStock,
    required this.onTap,
  });

  final Product product;
  final double rate;
  final bool ignoreStock;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final out = !ignoreStock && product.stock <= 0;
    final stockColor = product.stock <= 0
        ? (ignoreStock ? AppColors.amber : AppColors.danger)
        : product.isLowStock
        ? AppColors.amber
        : AppColors.success;
    final subtitle = [
      if ((product.category ?? '').trim().isNotEmpty) product.category!.trim(),
      if ((product.sku ?? '').trim().isNotEmpty) product.sku!.trim(),
      if ((product.barcode ?? '').trim().isNotEmpty) product.barcode!.trim(),
    ].join(' · ');

    return Opacity(
      opacity: out ? 0.55 : 1,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        child: Row(
          children: [
            ProductImage(
              imagePath: product.imagePath,
              width: 40,
              height: 40,
              borderRadius: BorderRadius.circular(12),
              icon: Icons.inventory_2_outlined,
              iconSize: 20,
              iconColor: AppColors.brand,
              backgroundColor: AppColors.brand.withValues(alpha: 0.10),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle.isEmpty ? 'Sin categoría' : subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${Money.usd(product.priceUsdCents)} · ${Money.vesFromUsd(product.priceUsdCents, rate)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.brandDark,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Icon(
                  out ? Icons.block_rounded : Icons.add_circle_rounded,
                  color: out ? AppColors.danger : AppColors.brand,
                  size: 24,
                ),
                const SizedBox(height: 5),
                Text(
                  out ? 'Agotado' : 'Stock ${product.stock}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: out ? AppColors.danger : stockColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
