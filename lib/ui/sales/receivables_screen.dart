import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/models.dart';
import '../../state/sales_controller.dart';
import '../../state/settings_controller.dart';
import '../reminders/reminders_screen.dart';
import '../widgets/common.dart';
import '../widgets/sale_tile.dart';
import 'sale_detail_screen.dart';

/// Listado de todas las ventas a crédito con saldo pendiente.
class ReceivablesScreen extends StatelessWidget {
  const ReceivablesScreen({super.key});

  void _openSale(BuildContext context, Sale sale) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SaleDetailScreen(saleId: sale.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final salesController = context.watch<SalesController>();
    final rate = context.watch<SettingsController>().rate;
    final scheme = Theme.of(context).colorScheme;

    // Primero las deudas más antiguas para priorizar su cobro.
    final pending = salesController.pendingSales.reversed.toList();
    final totalUsd = salesController.totalReceivableUsdCents;
    final debtorIds = pending
        .where((sale) => sale.clientId != null)
        .map((sale) => sale.clientId!)
        .toSet();
    final debtors = debtorIds.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cuentas por cobrar'),
        actions: [
          IconButton(
            tooltip: 'Recordatorios de pago',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const RemindersScreen()),
            ),
            icon: Badge.count(
              count: debtors,
              isLabelVisible: debtors > 0,
              backgroundColor: AppColors.amber,
              textColor: Colors.white,
              child: const Icon(Icons.notifications_active_outlined),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: pending.isEmpty
          ? RefreshIndicator(
              onRefresh: salesController.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 80),
                  AppEmptyState(
                    icon: Icons.task_alt_rounded,
                    title: 'Todo al día',
                    message:
                        'No tienes ventas a crédito con saldo pendiente. Cuando registres una, aparecerá aquí.',
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: salesController.load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  _ReceivablesHero(
                    totalUsdCents: totalUsd,
                    rate: rate,
                    pendingCount: pending.length,
                    debtors: debtors,
                  ),
                  const SizedBox(height: 22),
                  SectionHeader(title: 'Ventas pendientes (${pending.length})'),
                  const SizedBox(height: 10),
                  for (final sale in pending)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SaleTile(
                        sale: sale,
                        rate: rate,
                        onTap: () => _openSale(context, sale),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'Los saldos se llevan en USD. Su equivalente en Bs se calcula con la tasa BCV actual.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _ReceivablesHero extends StatelessWidget {
  const _ReceivablesHero({
    required this.totalUsdCents,
    required this.rate,
    required this.pendingCount,
    required this.debtors,
  });

  final int totalUsdCents;
  final double rate;
  final int pendingCount;
  final int debtors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF074B48), Color(0xFF0E8279)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.brand.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'TOTAL POR COBRAR',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            Money.usd(totalUsdCents),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 31,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              height: 1.1,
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
          Text(
            '$pendingCount ${pendingCount == 1 ? 'venta pendiente' : 'ventas pendientes'} · $debtors ${debtors == 1 ? 'cliente con deuda' : 'clientes con deuda'}',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
