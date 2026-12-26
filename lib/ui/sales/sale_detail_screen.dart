import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/exceptions.dart';
import '../../data/models.dart';
import '../../state/catalog_controller.dart';
import '../../state/sales_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import 'payment_dialog.dart';

/// Detalle de una venta: productos, totales, pagos y acciones.
class SaleDetailScreen extends StatefulWidget {
  const SaleDetailScreen({super.key, required this.saleId});

  final int saleId;

  @override
  State<SaleDetailScreen> createState() => _SaleDetailScreenState();
}

class _SaleDetailScreenState extends State<SaleDetailScreen> {
  SaleDetail? _detail;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final detail = await context.read<SalesController>().getSaleDetail(
        widget.saleId,
      );
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(error);
      });
    }
  }

  Future<void> _registerPayment(Sale sale) async {
    final paid = await showPaymentDialog(context, sale: sale);
    if (!mounted) return;
    if (paid) {
      showAppSnack(context, 'Pago registrado correctamente.');
      await _load();
    }
  }

  Future<void> _voidSale(Sale sale) async {
    final inventoryNote = sale.deductsInventory
        ? 'Los productos volverán al inventario.'
        : 'Esta venta no descontó inventario, así que el stock no cambiará.';
    final confirmed = await showConfirmDialog(
      context,
      title: '¿Anular la venta #${sale.id}?',
      message: sale.isPending
          ? 'La venta dejará de contar en ingresos y cuentas por cobrar. $inventoryNote Los abonos ya registrados se conservarán solo como historial.'
          : 'La venta dejará de contar en ingresos. $inventoryNote Esta acción no se puede deshacer.',
      confirmLabel: 'Anular venta',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final sales = context.read<SalesController>();
    final catalog = context.read<CatalogController>();
    final messenger = ScaffoldMessenger.of(context);

    setState(() => _busy = true);
    try {
      await sales.voidSale(sale.id, reason: 'Anulada por el usuario');
      await catalog.load();
      await _load();
      if (!mounted) return;
      maybeAutoBackup(context);
      showSnackOn(
        messenger,
        sale.deductsInventory
            ? 'Venta anulada y stock devuelto.'
            : 'Venta anulada. El stock no cambió porque era una venta histórica.',
      );
    } catch (error) {
      if (!mounted) return;
      showAppSnack(context, friendlyError(error), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final rate = context.watch<SettingsController>().rate;
    final sale = detail?.sale;
    final showPayBar = sale != null && sale.isActive && sale.isPending;

    return Scaffold(
      appBar: AppBar(
        title: Text('Venta #${widget.saleId}'),
        actions: [
          if (sale != null && sale.isActive)
            PopupMenuButton<String>(
              enabled: !_busy,
              tooltip: 'Opciones de la venta',
              icon: const Icon(Icons.more_vert_rounded),
              color: Colors.white,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              onSelected: (value) {
                if (value == 'void') _voidSale(sale);
              },
              itemBuilder: (_) => const [
                PopupMenuItem<String>(
                  value: 'void',
                  height: 42,
                  child: Row(
                    children: [
                      Icon(
                        Icons.block_rounded,
                        size: 19,
                        color: AppColors.danger,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Anular venta',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: _buildBody(detail, rate),
      bottomNavigationBar: showPayBar
          ? _PaymentBar(
              sale: sale,
              rate: rate,
              busy: _busy,
              onPay: () => _registerPayment(sale),
            )
          : null,
    );
  }

  Widget _buildBody(SaleDetail? detail, double rate) {
    if (_loading && detail == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && detail == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppEmptyState(
                icon: Icons.error_outline_rounded,
                title: 'No se pudo cargar la venta',
                message: _error!,
              ),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  _load();
                },
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
              ),
            ],
          ),
        ),
      );
    }

    if (detail == null) {
      return const SizedBox.shrink();
    }

    final sale = detail.sale;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (sale.isVoided) ...[
            _VoidedBanner(sale: sale),
            const SizedBox(height: 14),
          ],
          _SaleSummaryCard(sale: sale, rate: rate),
          if (sale.note != null && sale.note!.trim().isNotEmpty) ...[
            const SizedBox(height: 20),
            const SectionHeader(title: 'Nota'),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Text(
                sale.note!.trim(),
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
          const SizedBox(height: 22),
          SectionHeader(title: 'Productos (${detail.items.length})'),
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              children: [
                for (var index = 0; index < detail.items.length; index++) ...[
                  if (index > 0) const Divider(height: 1),
                  _SaleItemRow(item: detail.items[index]),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
          SectionHeader(title: 'Pagos (${detail.payments.length})'),
          const SizedBox(height: 10),
          if (detail.payments.isEmpty)
            const AppCard(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: AppEmptyState(
                icon: Icons.payments_outlined,
                title: 'Sin pagos registrados',
                message:
                    'Esta venta a crédito todavía no tiene abonos. Usa el botón de abajo para registrar el primero.',
                compact: true,
              ),
            )
          else
            for (final payment in detail.payments)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _PaymentTile(payment: payment),
              ),
        ],
      ),
    );
  }
}

class _VoidedBanner extends StatelessWidget {
  const _VoidedBanner({required this.sale});

  final Sale sale;

  @override
  Widget build(BuildContext context) {
    final reason = sale.voidReason?.trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F4F4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD8DFE1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.block_rounded, color: Color(0xFF5B6768), size: 21),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Venta anulada',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF3E4A4B),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    'Los productos fueron devueltos al inventario y la venta no cuenta en ingresos ni deudas.',
                    if (sale.voidedAt != null)
                      'Anulada el ${Fmt.dateTime(sale.voidedAt!)}.',
                    if (reason != null && reason.isNotEmpty) 'Motivo: $reason.',
                  ].join(' '),
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: Color(0xFF5B6768),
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

class _SaleSummaryCard extends StatelessWidget {
  const _SaleSummaryCard({required this.sale, required this.rate});

  final Sale sale;
  final double rate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final double paid = sale.paidUsdCents
        .clamp(0, sale.totalUsdCents)
        .toDouble();
    final double progress = sale.totalUsdCents <= 0
        ? 0.0
        : paid / sale.totalUsdCents;
    final isCredit = sale.isCredit;

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFFD6EFEC),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isCredit ? Icons.schedule_rounded : Icons.payments_outlined,
                  size: 20,
                  color: AppColors.brand,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sale.clientName ?? 'Consumidor final',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      Fmt.dateTime(sale.createdAt),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (sale.isVoided)
                const StatusChip.voided()
              else if (sale.isPending)
                const StatusChip.pending()
              else
                const StatusChip.paid(),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),
          if (sale.hasDiscount) ...[
            Row(
              children: [
                Text(
                  'Subtotal',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  Money.usd(sale.subtotalUsdCents),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _discountLabel(sale),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF166534),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '- ${Money.usd(sale.discountUsdCents)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF166534),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Text(
            'TOTAL DE LA VENTA',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            Money.usd(sale.totalUsdCents),
            style: TextStyle(
              fontSize: 29,
              fontWeight: FontWeight.w800,
              height: 1.1,
              letterSpacing: -0.5,
              color: sale.isVoided
                  ? scheme.onSurface.withValues(alpha: 0.5)
                  : AppColors.ink,
              decoration: sale.isVoided ? TextDecoration.lineThrough : null,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${Money.ves(sale.totalVesCents)} · Tasa de la venta ${Money.rate(sale.exchangeRate)} Bs/USD',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Tag(
                icon: isCredit
                    ? Icons.schedule_rounded
                    : Icons.payments_outlined,
                label: labelFor(paymentTypeLabels, sale.paymentType),
                color: isCredit ? const Color(0xFF9A5400) : AppColors.success,
                background: isCredit
                    ? const Color(0xFFFDEBD0)
                    : const Color(0xFFDCFCE7),
              ),
              _Tag(
                icon: Icons.currency_exchange_rounded,
                label: 'Tasa actual: Bs ${Money.rate(rate)}',
                color: AppColors.brandDark,
                background: const Color(0xFFDCEFEC),
              ),
              if (!sale.deductsInventory)
                const _Tag(
                  icon: Icons.history_rounded,
                  label: 'Venta histórica · sin descontar inventario',
                  color: Color(0xFF7A4300),
                  background: Color(0xFFFFF7EA),
                ),
            ],
          ),
          if (!sale.isVoided && sale.isPending) ...[
            const SizedBox(height: 18),
            const Divider(height: 1),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Pagado: ${Money.usd(sale.paidUsdCents)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  '${(progress * 100).round()}%',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.brand,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0).toDouble(),
                minHeight: 8,
                backgroundColor: const Color(0xFFE6ECEC),
                color: AppColors.amber,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Saldo pendiente',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              Money.usd(sale.balanceUsdCents),
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w800,
                color: Color(0xFF9A5400),
                height: 1.15,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${Money.vesFromUsd(sale.balanceUsdCents, rate)} a la tasa BCV actual',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (!sale.isVoided && sale.isPaid) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF3),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFC8EBCF)),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    color: Color(0xFF166534),
                    size: 19,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Venta pagada en su totalidad.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF166534),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SaleItemRow extends StatelessWidget {
  const _SaleItemRow({required this.item});

  final SaleItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.brand.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.inventory_2_outlined,
              size: 17,
              color: AppColors.brand,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.productName,
                  style: const TextStyle(
                    fontSize: 13.8,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.quantity} × ${Money.usd(item.unitPriceUsdCents)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            Money.usd(item.subtotalUsdCents),
            style: const TextStyle(
              fontSize: 13.8,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final note = payment.note?.trim();

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.payments_outlined,
              size: 19,
              color: AppColors.success,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        payment.kindLabel,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      Money.usd(payment.amountUsdCents),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${payment.methodLabel} · ${Fmt.dateTime(payment.createdAt)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${Money.ves(payment.amountVesCents)} · Tasa ${Money.rate(payment.exchangeRate)}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (note != null && note.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F7F7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      note,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        fontStyle: FontStyle.italic,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentBar extends StatelessWidget {
  const _PaymentBar({
    required this.sale,
    required this.rate,
    required this.busy,
    required this.onPay,
  });

  final Sale sale;
  final double rate;
  final bool busy;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Saldo pendiente',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          Money.usd(sale.balanceUsdCents),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF9A5400),
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        Money.vesFromUsd(sale.balanceUsdCents, rate),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        'Tasa BCV actual',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: busy ? null : onPay,
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Registrar pago'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _discountLabel(Sale sale) {
  if (sale.discountType == DiscountTypes.porcentaje &&
      sale.discountValue != null) {
    final value = sale.discountValue!;
    final text = value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value
              .toStringAsFixed(2)
              .replaceFirst(RegExp(r'0+$'), '')
              .replaceFirst(RegExp(r'\.$'), '');
    return 'Descuento ($text %)';
  }
  return 'Descuento (${Money.usd(sale.discountUsdCents)})';
}
