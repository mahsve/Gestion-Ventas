import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/exceptions.dart';
import '../../data/models.dart';
import '../../state/catalog_controller.dart';
import '../../state/settings_controller.dart';
import '../catalog_share/catalog_share_screen.dart';
import '../widgets/common.dart';
import '../widgets/product_image.dart';
import 'product_form_screen.dart';
import 'product_movements_sheet.dart';
import 'stock_adjust_dialog.dart';

enum _ProductAction { edit, adjust, movements, toggle }

/// Catálogo de productos con búsqueda, filtro por categoría y stock.
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedCategory = 'Todas';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openForm([Product? product]) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductFormScreen(product: product),
      ),
    );
  }

  Future<void> _adjustStock(Product product) async {
    final updated = await showStockAdjustDialog(context, product: product);
    if (!updated || !mounted) return;
    showAppSnack(context, 'Stock actualizado.');
  }

  Future<void> _showMovements(Product product) {
    return showProductMovementsSheet(context, product: product);
  }

  Future<void> _toggleActive(Product product) async {
    if (product.id == null) return;
    if (product.active) {
      final confirmed = await showConfirmDialog(
        context,
        title: '¿Desactivar producto?',
        message:
            '“${product.name}” dejará de aparecer al registrar ventas. Su historial y stock se conservarán y podrás reactivarlo cuando quieras.',
        confirmLabel: 'Desactivar',
        destructive: true,
      );
      if (!confirmed || !mounted) return;
    }

    try {
      await context.read<CatalogController>().updateProduct(
        product.copyWith(active: !product.active, updatedAt: DateTime.now()),
      );
      if (!mounted) return;
      maybeAutoBackup(context);
      showAppSnack(
        context,
        product.active ? 'Producto desactivado.' : 'Producto reactivado.',
      );
    } catch (error) {
      if (!mounted) return;
      showAppSnack(context, friendlyError(error), isError: true);
    }
  }

  void _handleAction(_ProductAction action, Product product) {
    switch (action) {
      case _ProductAction.edit:
        _openForm(product);
      case _ProductAction.adjust:
        _adjustStock(product);
      case _ProductAction.movements:
        _showMovements(product);
      case _ProductAction.toggle:
        _toggleActive(product);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogController>();
    final rate = context.watch<SettingsController>().rate;
    final scheme = Theme.of(context).colorScheme;

    final categories = catalog.categories;
    final selectedCategory = categories.contains(_selectedCategory)
        ? _selectedCategory
        : 'Todas';
    final query = _searchController.text.trim().toLowerCase();

    final filtered = catalog.products.where((product) {
      if (selectedCategory != 'Todas' &&
          (product.category ?? '') != selectedCategory) {
        return false;
      }
      if (query.isEmpty) return true;
      final haystack = [
        product.name,
        product.category ?? '',
        product.sku ?? '',
        product.barcode ?? '',
        product.description ?? '',
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Catálogo'),
        actions: [
          IconButton(
            tooltip: 'Compartir catálogo por WhatsApp',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CatalogShareScreen(),
              ),
            ),
            icon: const Icon(Icons.share_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'productos-fab',
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo producto'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Buscar por nombre, código o categoría',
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
          ),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: categories.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final category = index == 0 ? 'Todas' : categories[index - 1];
                  return ChoiceChip(
                    label: Text(category),
                    selected: category == selectedCategory,
                    onSelected: (_) =>
                        setState(() => _selectedCategory = category),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Text(
                  '${filtered.length} ${filtered.length == 1 ? 'producto' : 'productos'}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                if (catalog.lowStockCount > 0)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: AppColors.amber,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${catalog.lowStockCount} con stock bajo',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF9A5400),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(child: _buildList(catalog, filtered, rate)),
        ],
      ),
    );
  }

  Widget _buildList(
    CatalogController catalog,
    List<Product> filtered,
    double rate,
  ) {
    if (catalog.loading && catalog.products.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (catalog.products.isEmpty) {
      return RefreshIndicator(
        onRefresh: catalog.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 48),
            AppEmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'Tu catálogo está vacío',
              message:
                  'Agrega tus productos con precio, stock y categoría para empezar a vender y controlar tu inventario.',
              actionLabel: 'Agregar producto',
              onAction: () => _openForm(),
            ),
          ],
        ),
      );
    }

    if (filtered.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 24),
          AppEmptyState(
            icon: Icons.search_off_rounded,
            title: 'Sin resultados',
            message:
                'No encontramos productos con esa búsqueda o categoría. Prueba con otros términos.',
            compact: true,
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: catalog.load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 104),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: filtered.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final product = filtered[index];
          return _ProductTile(
            product: product,
            rate: rate,
            onTap: () => _openForm(product),
            onAction: (action) => _handleAction(action, product),
          );
        },
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.product,
    required this.rate,
    required this.onTap,
    required this.onAction,
  });

  final Product product;
  final double rate;
  final VoidCallback onTap;
  final ValueChanged<_ProductAction> onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inactive = !product.active;
    final stockColor = product.stock <= 0
        ? AppColors.danger
        : product.isLowStock
        ? AppColors.amber
        : AppColors.success;

    final sku = (product.sku ?? '').trim();
    final barcode = (product.barcode ?? '').trim();
    final subtitle = [
      if ((product.category ?? '').trim().isNotEmpty) product.category!.trim(),
      if (sku.isNotEmpty) 'SKU $sku',
      if (sku.isEmpty && barcode.isNotEmpty) 'Cód. $barcode',
    ].join(' · ');

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Opacity(
            opacity: inactive ? 0.55 : 1,
            child: ProductImage(
              imagePath: product.imagePath,
              width: 44,
              height: 44,
              borderRadius: BorderRadius.circular(14),
              icon: Icons.inventory_2_outlined,
              iconSize: 22,
              iconColor: inactive ? scheme.outline : AppColors.brand,
              backgroundColor: inactive
                  ? scheme.surfaceContainerHighest
                  : AppColors.brand.withValues(alpha: 0.10),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: inactive
                              ? scheme.onSurface.withValues(alpha: 0.55)
                              : AppColors.ink,
                        ),
                      ),
                    ),
                    if (inactive) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Inactivo',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 7),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        Money.usd(product.priceUsdCents),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: inactive
                              ? scheme.onSurfaceVariant
                              : AppColors.brandDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '· ${Money.vesFromUsd(product.priceUsdCents, rate)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                if (product.active && product.isLowStock) ...[
                  const SizedBox(height: 7),
                  StatusChip(
                    label: product.stock <= 0 ? 'Agotado' : 'Stock bajo',
                    foreground: product.stock <= 0
                        ? const Color(0xFF991B1B)
                        : const Color(0xFF9A5400),
                    background: product.stock <= 0
                        ? const Color(0xFFFEE2E2)
                        : const Color(0xFFFDEBD0),
                    icon: Icons.warning_amber_rounded,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 2),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SizedBox(
                width: 36,
                height: 34,
                child: PopupMenuButton<_ProductAction>(
                  padding: EdgeInsets.zero,
                  iconSize: 22,
                  tooltip: 'Opciones del producto',
                  color: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  position: PopupMenuPosition.under,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                  onSelected: onAction,
                  itemBuilder: (_) => [
                    _menuItem(
                      _ProductAction.edit,
                      Icons.edit_outlined,
                      'Editar',
                    ),
                    _menuItem(
                      _ProductAction.adjust,
                      Icons.tune_rounded,
                      'Ajustar stock',
                    ),
                    _menuItem(
                      _ProductAction.movements,
                      Icons.history_rounded,
                      'Movimientos',
                    ),
                    _menuItem(
                      _ProductAction.toggle,
                      product.active
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      product.active ? 'Desactivar' : 'Reactivar',
                      destructive: product.active,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Stock',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '${product.stock}',
                      style: TextStyle(
                        fontSize: 20,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        color: inactive ? scheme.outline : stockColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  PopupMenuItem<_ProductAction> _menuItem(
    _ProductAction action,
    IconData icon,
    String label, {
    bool destructive = false,
  }) {
    final color = destructive ? const Color(0xFFB42318) : AppColors.ink;
    return PopupMenuItem<_ProductAction>(
      value: action,
      height: 42,
      child: Row(
        children: [
          Icon(icon, size: 19, color: destructive ? color : AppColors.brand),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
