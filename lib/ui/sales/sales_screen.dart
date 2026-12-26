import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../data/models.dart';
import '../../state/sales_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import '../widgets/sale_tile.dart';
import 'receivables_screen.dart';
import 'sale_detail_screen.dart';
import 'sale_form_screen.dart';

enum _SaleFilter { todas, pendientes, credito, contado, anuladas }

/// Historial de ventas con filtros por tipo y estado.
class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  _SaleFilter _filter = _SaleFilter.todas;

  Future<void> _openNewSale() {
    return Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const SaleFormScreen()));
  }

  void _openSale(Sale sale) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SaleDetailScreen(saleId: sale.id),
      ),
    );
  }

  void _openReceivables() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const ReceivablesScreen()));
  }

  bool _matches(Sale sale, _SaleFilter filter) {
    switch (filter) {
      case _SaleFilter.todas:
        return true;
      case _SaleFilter.pendientes:
        return sale.isPending;
      case _SaleFilter.credito:
        return sale.isActive && sale.isCredit;
      case _SaleFilter.contado:
        return sale.isActive && !sale.isCredit;
      case _SaleFilter.anuladas:
        return sale.isVoided;
    }
  }

  String _filterLabel(_SaleFilter filter, {int pendingCount = 0}) {
    switch (filter) {
      case _SaleFilter.todas:
        return 'Todas';
      case _SaleFilter.pendientes:
        return pendingCount > 0 ? 'Pendientes ($pendingCount)' : 'Pendientes';
      case _SaleFilter.credito:
        return 'Crédito';
      case _SaleFilter.contado:
        return 'Contado';
      case _SaleFilter.anuladas:
        return 'Anuladas';
    }
  }

  @override
  Widget build(BuildContext context) {
    final salesController = context.watch<SalesController>();
    final rate = context.watch<SettingsController>().rate;
    final scheme = Theme.of(context).colorScheme;

    final allSales = salesController.sales;
    final filtered = allSales.where((sale) => _matches(sale, _filter)).toList();
    final pendingCount = salesController.pendingCount;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ventas'),
        actions: [
          IconButton(
            tooltip: 'Cuentas por cobrar',
            onPressed: _openReceivables,
            icon: Badge.count(
              count: pendingCount,
              isLabelVisible: pendingCount > 0,
              backgroundColor: AppColors.amber,
              textColor: Colors.white,
              child: const Icon(Icons.account_balance_wallet_outlined),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'ventas-fab',
        onPressed: _openNewSale,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva venta'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                for (final filter in _SaleFilter.values) ...[
                  ChoiceChip(
                    label: Text(
                      _filterLabel(filter, pendingCount: pendingCount),
                    ),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Text(
                  '${filtered.length} ${filtered.length == 1 ? 'venta' : 'ventas'}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                if (pendingCount > 0)
                  GestureDetector(
                    onTap: _openReceivables,
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 15,
                          color: AppColors.amber,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$pendingCount ${pendingCount == 1 ? 'pendiente' : 'pendientes'}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF9A5400),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _buildList(
              salesController: salesController,
              allSales: allSales,
              filtered: filtered,
              rate: rate,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList({
    required SalesController salesController,
    required List<Sale> allSales,
    required List<Sale> filtered,
    required double rate,
  }) {
    if (salesController.loading && allSales.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (allSales.isEmpty) {
      return RefreshIndicator(
        onRefresh: salesController.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 48),
            AppEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Aún no hay ventas',
              message:
                  'Registra tu primera venta. Por defecto será a crédito, con la opción de cobrarla completa de contado.',
              actionLabel: 'Registrar primera venta',
              onAction: _openNewSale,
            ),
          ],
        ),
      );
    }

    if (filtered.isEmpty) {
      return RefreshIndicator(
        onRefresh: salesController.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 24),
            AppEmptyState(
              icon: Icons.filter_alt_off_outlined,
              title: 'Sin ventas en este filtro',
              message: _filter == _SaleFilter.pendientes
                  ? 'No tienes ventas a crédito con saldo pendiente. ¡Todo está al día!'
                  : 'No hay ventas que coincidan con el filtro seleccionado.',
              compact: true,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: salesController.load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 104),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: filtered.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final sale = filtered[index];
          return SaleTile(sale: sale, rate: rate, onTap: () => _openSale(sale));
        },
      ),
    );
  }
}
