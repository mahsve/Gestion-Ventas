import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/catalog_message.dart';
import '../../core/formatters.dart';
import '../../core/whatsapp_launcher.dart';
import '../../core/whatsapp_links.dart';
import '../../data/models.dart';
import '../../state/catalog_controller.dart';
import '../../state/clients_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import '../widgets/product_image.dart';

/// Permite seleccionar productos o el catálogo completo para compartirlo por
/// WhatsApp con un cliente o eligiendo un contacto.
class CatalogShareScreen extends StatefulWidget {
  const CatalogShareScreen({super.key, this.preselectedClient});

  /// Si se indica, el catálogo se envía directamente a este cliente.
  final Client? preselectedClient;

  @override
  State<CatalogShareScreen> createState() => _CatalogShareScreenState();
}

class _CatalogShareScreenState extends State<CatalogShareScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<int> _selectedIds = {};
  bool _opening = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleProduct(Product product) {
    final id = product.id;
    if (id == null) return;
    setState(() {
      if (!_selectedIds.remove(id)) _selectedIds.add(id);
    });
  }

  void _toggleAll(List<Product> products, bool allSelected) {
    setState(() {
      if (allSelected) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(products.map((product) => product.id).whereType<int>());
      }
    });
  }

  Future<void> _send({
    required bool allProducts,
    required List<Product> activeProducts,
    required List<Product> selectedProducts,
    required SettingsController settings,
  }) async {
    if (_opening) return;

    final products = allProducts
        ? List<Product>.from(activeProducts)
        : List<Product>.from(selectedProducts);
    if (products.isEmpty) {
      showAppSnack(
        context,
        allProducts
            ? 'No hay productos activos para compartir.'
            : 'Selecciona al menos un producto.',
        isError: true,
      );
      return;
    }

    final message = buildCatalogMessage(
      businessName: settings.businessName,
      products: products,
      rate: settings.rate,
      rateValueDate: settings.valueDate,
      rateIsManual: settings.isManual,
    );

    final client = widget.preselectedClient;
    if (client != null) {
      final phone = normalizeWhatsAppPhone(client.phone);
      if (phone == null) {
        showAppSnack(
          context,
          '${client.name} no tiene un teléfono válido. Edita su ficha e incluye '
          'el código de país si es del exterior.',
          isError: true,
        );
        return;
      }

      setState(() => _opening = true);
      final opened = await launchWhatsApp(phoneDigits: phone, message: message);
      if (!mounted) return;
      setState(() => _opening = false);
      if (opened) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        showSnackOn(messenger, 'WhatsApp abierto con el catálogo.');
      } else {
        showAppSnack(
          context,
          'No se pudo abrir WhatsApp. Verifica que esté instalado en el teléfono.',
          isError: true,
        );
      }
      return;
    }

    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CatalogRecipientSheet(message: message),
    );
    if (!mounted) return;
    if (sent == true) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      showSnackOn(messenger, 'WhatsApp abierto con el catálogo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogController>();
    final settings = context.watch<SettingsController>();
    final scheme = Theme.of(context).colorScheme;

    final activeProducts = catalog.activeProducts;
    final validIds = activeProducts.map((product) => product.id).toSet();
    final selectedProducts = activeProducts
        .where(
          (product) =>
              validIds.contains(product.id) &&
              _selectedIds.contains(product.id),
        )
        .toList();
    final allSelected =
        activeProducts.isNotEmpty &&
        selectedProducts.length == activeProducts.length;

    final query = _searchController.text.trim().toLowerCase();
    final filtered = activeProducts.where((product) {
      if (query.isEmpty) return true;
      final haystack = [
        product.name,
        product.category ?? '',
        product.sku ?? '',
        product.barcode ?? '',
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();

    final client = widget.preselectedClient;

    return Scaffold(
      appBar: AppBar(title: const Text('Compartir catálogo')),
      body: activeProducts.isEmpty
          ? ListView(
              padding: const EdgeInsets.only(top: 60),
              children: const [
                AppEmptyState(
                  icon: Icons.storefront_outlined,
                  title: 'No hay productos activos',
                  message:
                      'Agrega productos al catálogo o reactiva los existentes para poder compartirlos por WhatsApp.',
                ),
              ],
            )
          : Column(
              children: [
                if (client != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCEFEC),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.send_rounded,
                            size: 18,
                            color: AppColors.brand,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              'Se enviará a ${client.name}'
                              '${(client.phone ?? '').trim().isEmpty ? '' : ' · ${client.phone!.trim()}'}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.brandDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Buscar producto para compartir',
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
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          settings.rate > 0
                              ? 'Tasa ${settings.isManual ? 'aplicada' : 'BCV'}: Bs ${Money.rate(settings.rate)} por USD'
                              : 'Tasa BCV no disponible',
                          maxLines: 2,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: settings.rate > 0
                                ? scheme.onSurfaceVariant
                                : const Color(0xFF9A5400),
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            _toggleAll(activeProducts, allSelected),
                        icon: Icon(
                          allSelected
                              ? Icons.deselect_rounded
                              : Icons.select_all_rounded,
                          size: 18,
                        ),
                        label: Text(
                          allSelected
                              ? 'Quitar selección'
                              : 'Seleccionar todos',
                        ),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                      ),
                    ],
                  ),
                ),
                if (settings.rate <= 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'El catálogo se enviará solo con precios en USD hasta que actualices la tasa.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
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
                      Text(
                        '${selectedProducts.length} seleccionados',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brand,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: filtered.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.only(top: 24),
                          children: const [
                            AppEmptyState(
                              icon: Icons.search_off_rounded,
                              title: 'Sin resultados',
                              message:
                                  'No encontramos productos con esa búsqueda.',
                              compact: true,
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 9),
                          itemBuilder: (context, index) {
                            final product = filtered[index];
                            final selected =
                                product.id != null &&
                                _selectedIds.contains(product.id);
                            return _ShareProductTile(
                              product: product,
                              rate: settings.rate,
                              selected: selected,
                              onTap: () => _toggleProduct(product),
                            );
                          },
                        ),
                ),
              ],
            ),
      bottomNavigationBar: activeProducts.isEmpty
          ? null
          : Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton.icon(
                        onPressed: _opening
                            ? null
                            : () => _send(
                                allProducts: true,
                                activeProducts: activeProducts,
                                selectedProducts: selectedProducts,
                                settings: settings,
                              ),
                        icon: _opening
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                        label: Text(
                          'Enviar catálogo completo (${activeProducts.length})',
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _opening || selectedProducts.isEmpty
                            ? null
                            : () => _send(
                                allProducts: false,
                                activeProducts: activeProducts,
                                selectedProducts: selectedProducts,
                                settings: settings,
                              ),
                        icon: const Icon(Icons.checklist_rounded, size: 19),
                        label: Text(
                          'Enviar seleccionados (${selectedProducts.length})',
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _ShareProductTile extends StatelessWidget {
  const _ShareProductTile({
    required this.product,
    required this.rate,
    required this.selected,
    required this.onTap,
  });

  final Product product;
  final double rate;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = [
      if ((product.category ?? '').trim().isNotEmpty) product.category!.trim(),
      if ((product.sku ?? '').trim().isNotEmpty) 'SKU ${product.sku!.trim()}',
      if ((product.barcode ?? '').trim().isNotEmpty) product.barcode!.trim(),
    ].join(' · ');

    return AppCard(
      onTap: onTap,
      color: selected ? const Color(0xFFF0FAF8) : null,
      borderColor: selected ? const Color(0xFF9FD5CE) : null,
      padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
      child: Row(
        children: [
          Checkbox(
            value: selected,
            onChanged: (_) => onTap(),
            activeColor: AppColors.brand,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          const SizedBox(width: 2),
          ProductImage(
            imagePath: product.imagePath,
            width: 46,
            height: 46,
            borderRadius: BorderRadius.circular(12),
            icon: Icons.inventory_2_outlined,
            iconSize: 21,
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
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: AppColors.ink,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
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
        ],
      ),
    );
  }
}

class _CatalogRecipientSheet extends StatefulWidget {
  const _CatalogRecipientSheet({required this.message});

  final String message;

  @override
  State<_CatalogRecipientSheet> createState() => _CatalogRecipientSheetState();
}

class _CatalogRecipientSheetState extends State<_CatalogRecipientSheet> {
  bool _launching = false;
  String? _error;

  Future<void> _launch({String? phoneDigits}) async {
    if (_launching) return;
    setState(() {
      _launching = true;
      _error = null;
    });
    final opened = await launchWhatsApp(
      phoneDigits: phoneDigits,
      message: widget.message,
    );
    if (!mounted) return;
    if (opened) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _launching = false;
        _error =
            'No se pudo abrir WhatsApp. Verifica que esté instalado en el teléfono.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final clients = context.watch<ClientsController>().activeClients;
    final clientsWithPhone = clients
        .where((client) => normalizeWhatsAppPhone(client.phone) != null)
        .toList();
    final maxHeight = MediaQuery.sizeOf(context).height * 0.78;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '¿A quién enviar el catálogo?',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Se abrirá WhatsApp con el mensaje listo para enviar.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              enabled: !_launching,
              onTap: () => _launch(),
              leading: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFFDCFCE7),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.contacts_rounded,
                  color: Color(0xFF15803D),
                  size: 20,
                ),
              ),
              title: const Text(
                'Elegir contacto en WhatsApp',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Tú eliges el chat dentro de WhatsApp',
                style: TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Divider(height: 20),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'CLIENTES CON TELÉFONO',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 4),
            if (clientsWithPhone.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Text(
                  'No tienes clientes con un teléfono válido. Usa "Elegir contacto en WhatsApp".',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  itemCount: clientsWithPhone.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 2),
                  itemBuilder: (context, index) {
                    final client = clientsWithPhone[index];
                    final phone = normalizeWhatsAppPhone(client.phone)!;
                    return ListTile(
                      enabled: !_launching,
                      onTap: () => _launch(phoneDigits: phone),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: CircleAvatar(
                        backgroundColor: const Color(0xFFD6EFEC),
                        foregroundColor: AppColors.brandDark,
                        child: Text(
                          client.initials,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      title: Text(
                        client.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        client.phone!.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.send_rounded,
                        color: AppColors.brand,
                        size: 20,
                      ),
                    );
                  },
                ),
              ),
            if (_launching)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                child: Container(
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
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
