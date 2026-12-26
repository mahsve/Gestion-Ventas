import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/models.dart';
import 'common.dart';

/// Fila reutilizable para mostrar una venta en distintos listados.
///
/// Si la venta está pendiente, muestra el saldo en USD y su equivalente en Bs
/// a la tasa actual. Si está pagada o anulada, muestra el total de la venta.
class SaleTile extends StatelessWidget {
  const SaleTile({
    super.key,
    required this.sale,
    required this.rate,
    this.onTap,
    this.showClient = true,
  });

  final Sale sale;
  final double rate;
  final VoidCallback? onTap;
  final bool showClient;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final Color accent;
    if (sale.isVoided) {
      accent = scheme.outline;
    } else if (sale.isPending) {
      accent = AppColors.amber;
    } else {
      accent = AppColors.success;
    }

    final title = showClient
        ? (sale.clientName ?? 'Consumidor final')
        : 'Venta #${sale.id}';
    final typeLabel =
        '${labelFor(paymentTypeLabels, sale.paymentType)}'
        '${sale.deductsInventory ? '' : ' · Histórica'}';

    final primaryCents = sale.isPending
        ? sale.balanceUsdCents
        : sale.totalUsdCents;
    final statusLabel = sale.statusLabel;
    final secondaryText = sale.isPending
        ? Money.vesFromUsd(sale.balanceUsdCents, rate)
        : Money.ves(sale.totalVesCents);

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              sale.isCredit ? Icons.schedule_rounded : Icons.payments_outlined,
              color: accent,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: sale.isVoided
                        ? scheme.onSurface.withValues(alpha: 0.55)
                        : scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Venta #${sale.id} · $typeLabel · ${Fmt.relativeDay(sale.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                statusLabel,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: accent,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                Money.usd(primaryCents),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: sale.isVoided
                      ? scheme.onSurface.withValues(alpha: 0.5)
                      : (sale.isPending
                            ? const Color(0xFF9A5400)
                            : AppColors.ink),
                  decoration: sale.isVoided ? TextDecoration.lineThrough : null,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                secondaryText,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
