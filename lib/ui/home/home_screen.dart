import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/models.dart';
import '../../state/catalog_controller.dart';
import '../../state/clients_controller.dart';
import '../../state/sales_controller.dart';
import '../../state/settings_controller.dart';
import '../clients/client_form_screen.dart';
import '../products/product_form_screen.dart';
import '../sales/receivables_screen.dart';
import '../sales/sale_detail_screen.dart';
import '../sales/sale_form_screen.dart';
import '../widgets/common.dart';
import '../widgets/sale_tile.dart';

/// Panel principal con resumen del negocio y accesos rápidos.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onSelectTab});

  final ValueChanged<int> onSelectTab;

  Future<void> _refresh(BuildContext context) async {
    await Future.wait([
      context.read<SalesController>().load(),
      context.read<CatalogController>().load(),
      context.read<ClientsController>().load(),
    ]);
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final sales = context.watch<SalesController>();
    final catalog = context.watch<CatalogController>();
    final clients = context.watch<ClientsController>();
    final scheme = Theme.of(context).colorScheme;

    final rate = settings.rate;
    final now = DateTime.now();

    final todaySales = sales.activeSales
        .where((sale) => Fmt.isSameLocalDay(sale.createdAt, now))
        .toList();
    final todayTotal = todaySales.fold(
      0,
      (sum, sale) => sum + sale.totalUsdCents,
    );
    final todayCreditCount = todaySales.where((sale) => sale.isCredit).length;

    final receivable = sales.totalReceivableUsdCents;
    final pendingCount = sales.pendingCount;
    final debtors = clients.clients
        .where(
          (client) => client.id != null && sales.debtForClient(client.id!) > 0,
        )
        .length;

    final lowStock = catalog.lowStockProducts;
    final recentSales = sales.activeSales.take(4).toList();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => _refresh(context),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          settings.businessName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            letterSpacing: -0.6,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          Fmt.longDate(now),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Actualizar datos',
                    onPressed: () => _refresh(context),
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFFDCEFEC),
                      foregroundColor: AppColors.brand,
                    ),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _RatePill(settings: settings, onTap: () => onSelectTab(4)),
              const SizedBox(height: 16),
              _ReceivablesCard(
                totalUsdCents: receivable,
                rate: rate,
                pendingCount: pendingCount,
                debtors: debtors,
                onTap: () => _push(context, const ReceivablesScreen()),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.add_shopping_cart_rounded,
                      label: 'Vender',
                      color: AppColors.brand,
                      background: const Color(0xFFDCEFEC),
                      onTap: () => _push(context, const SaleFormScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.inventory_2_outlined,
                      label: 'Producto',
                      color: const Color(0xFF9A5400),
                      background: const Color(0xFFFDEBD0),
                      onTap: () => _push(context, const ProductFormScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.person_add_alt_1_rounded,
                      label: 'Cliente',
                      color: const Color(0xFF3730A3),
                      background: const Color(0xFFE4E7FF),
                      onTap: () => _push(context, const ClientFormScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.request_quote_outlined,
                      label: 'Cobrar',
                      color: const Color(0xFF166534),
                      background: const Color(0xFFDCFCE7),
                      onTap: () => _push(context, const ReceivablesScreen()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const SectionHeader(title: 'Resumen de hoy'),
              const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _TodaySalesCard(
                        totalUsdCents: todayTotal,
                        rate: rate,
                        count: todaySales.length,
                        creditCount: todayCreditCount,
                        onTap: () => onSelectTab(3),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _LowStockSummaryCard(
                        count: lowStock.length,
                        onTap: () => onSelectTab(1),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              SectionHeader(
                title: 'Últimas ventas',
                actionLabel: recentSales.isNotEmpty ? 'Ver todas' : null,
                onAction: recentSales.isNotEmpty ? () => onSelectTab(3) : null,
              ),
              const SizedBox(height: 10),
              if (recentSales.isEmpty)
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: AppEmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Sin ventas todavía',
                    message:
                        'Registra tu primera venta; por defecto quedará a crédito y podrás cambiarla a contado.',
                    actionLabel: 'Registrar venta',
                    onAction: () => _push(context, const SaleFormScreen()),
                    compact: true,
                  ),
                )
              else
                for (final sale in recentSales)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SaleTile(
                      sale: sale,
                      rate: rate,
                      onTap: () =>
                          _push(context, SaleDetailScreen(saleId: sale.id)),
                    ),
                  ),
              if (lowStock.isNotEmpty) ...[
                const SizedBox(height: 14),
                const SectionHeader(title: 'Para reponer'),
                const SizedBox(height: 10),
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      for (
                        var index = 0;
                        index < lowStock.take(3).length;
                        index++
                      ) ...[
                        if (index > 0) const Divider(height: 1),
                        _LowStockRow(
                          product: lowStock[index],
                          rate: rate,
                          onTap: () => _push(
                            context,
                            ProductFormScreen(product: lowStock[index]),
                          ),
                        ),
                      ],
                      if (lowStock.length > 3)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: TextButton(
                            onPressed: () => onSelectTab(1),
                            child: Text(
                              'Ver ${lowStock.length - 3} productos más',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RatePill extends StatelessWidget {
  const _RatePill({required this.settings, required this.onTap});

  final SettingsController settings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasError = settings.errorMessage != null && !settings.syncing;
    final hasRate = settings.hasRate;

    final String status;
    if (settings.syncing) {
      status = 'Actualizando desde bcv.org.ve…';
    } else if (hasError) {
      status = settings.errorMessage!;
    } else if (!hasRate) {
      status = 'Toca aquí para actualizar o configurar la tasa';
    } else {
      final updated = settings.updatedAt;
      final valueDate = settings.valueDate;
      final source = settings.isManual ? 'Tasa manual' : 'BCV';
      final parts = <String>[
        source,
        if (valueDate != null) 'valor ${Fmt.date(valueDate)}',
        if (updated != null)
          'sincronizada ${Fmt.relativeDay(updated).replaceFirst('Hoy', 'hoy')}',
      ];
      status = parts.join(' · ');
    }

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: Color(0xFFDCEFEC),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.currency_exchange_rounded,
              size: 18,
              color: AppColors.brand,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasRate
                      ? 'Tasa BCV: Bs ${Money.rate(settings.rate)} por USD'
                      : 'Tasa BCV no disponible',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: hasError
                        ? const Color(0xFFB91C1C)
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (settings.syncing)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            )
          else
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }
}

class _ReceivablesCard extends StatelessWidget {
  const _ReceivablesCard({
    required this.totalUsdCents,
    required this.rate,
    required this.pendingCount,
    required this.debtors,
    required this.onTap,
  });

  final int totalUsdCents;
  final double rate;
  final int pendingCount;
  final int debtors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF074B48), Color(0xFF0F8A7E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.brand.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Positioned(
                right: -34,
                top: -40,
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                ),
              ),
              Positioned(
                right: 34,
                bottom: -52,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'POR COBRAR',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.3,
                            ),
                          ),
                        ),
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      Money.usd(totalUsdCents),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      Money.vesFromUsd(totalUsdCents, rate),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          color: Colors.white70,
                          size: 15,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            '$pendingCount ${pendingCount == 1 ? 'venta pendiente' : 'ventas pendientes'} · $debtors ${debtors == 1 ? 'cliente con deuda' : 'clientes con deuda'}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Column(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.8,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodaySalesCard extends StatelessWidget {
  const _TodaySalesCard({
    required this.totalUsdCents,
    required this.rate,
    required this.count,
    required this.creditCount,
    required this.onTap,
  });

  final int totalUsdCents;
  final double rate;
  final int count;
  final int creditCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.brand.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.receipt_long_outlined,
                  size: 17,
                  color: AppColors.brand,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Ventas de hoy',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              Money.usd(totalUsdCents),
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w800,
                color: AppColors.brandDark,
                height: 1.1,
                letterSpacing: -0.4,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            Money.vesFromUsd(totalUsdCents, rate),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$count ${count == 1 ? 'venta' : 'ventas'} · $creditCount a crédito',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _LowStockSummaryCard extends StatelessWidget {
  const _LowStockSummaryCard({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasLowStock = count > 0;
    final color = hasLowStock ? AppColors.amber : AppColors.success;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  hasLowStock
                      ? Icons.warning_amber_rounded
                      : Icons.check_circle_outline_rounded,
                  size: 17,
                  color: color,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Stock bajo',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: hasLowStock ? const Color(0xFF9A5400) : AppColors.success,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            count == 1 ? 'producto por reponer' : 'productos por reponer',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            hasLowStock ? 'Toca para revisar' : 'Inventario al día',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _LowStockRow extends StatelessWidget {
  const _LowStockRow({
    required this.product,
    required this.rate,
    required this.onTap,
  });

  final Product product;
  final double rate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final out = product.stock <= 0;
    final color = out ? AppColors.danger : AppColors.amber;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(Icons.inventory_2_outlined, size: 18, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    out
                        ? 'Agotado · ${Money.vesFromUsd(product.priceUsdCents, rate)}'
                        : 'Quedan ${product.stock} · mínimo ${product.minStock}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: out
                          ? const Color(0xFFB91C1C)
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${product.stock}',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
