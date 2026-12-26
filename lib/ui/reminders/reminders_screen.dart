import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/models.dart';
import '../../state/clients_controller.dart';
import '../../state/sales_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import 'reminder_sheet.dart';

/// Lista de clientes con deuda para enviarles un recordatorio de pago.
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key});

  Future<void> _refresh(BuildContext context) async {
    await Future.wait([
      context.read<ClientsController>().load(),
      context.read<SalesController>().load(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final clientsController = context.watch<ClientsController>();
    final sales = context.watch<SalesController>();
    final rate = context.watch<SettingsController>().rate;
    final scheme = Theme.of(context).colorScheme;

    final debtors =
        clientsController.clients
            .where(
              (client) =>
                  client.id != null && sales.debtForClient(client.id!) > 0,
            )
            .toList()
          ..sort(
            (a, b) => sales
                .debtForClient(b.id!)
                .compareTo(sales.debtForClient(a.id!)),
          );

    final totalUsdCents = debtors.fold<int>(
      0,
      (sum, client) => sum + sales.debtForClient(client.id!),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Recordatorios de pago')),
      body: debtors.isEmpty
          ? RefreshIndicator(
              onRefresh: () => _refresh(context),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 80),
                  AppEmptyState(
                    icon: Icons.task_alt_rounded,
                    title: 'No hay deudas por recordar',
                    message:
                        'Cuando tengas clientes con saldo pendiente aparecerán aquí para enviarles un recordatorio por WhatsApp con el monto en dólares, bolívares y la tasa del día.',
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: () => _refresh(context),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  AppCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.brand.withValues(alpha: 0.11),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.notifications_active_outlined,
                            color: AppColors.brand,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${debtors.length} ${debtors.length == 1 ? 'cliente con deuda' : 'clientes con deuda'}',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${Money.usd(totalUsdCents)} · ${Money.vesFromUsd(totalUsdCents, rate)}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const SectionHeader(title: 'Clientes con saldo pendiente'),
                  const SizedBox(height: 10),
                  for (final client in debtors)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _DebtorCard(
                        client: client,
                        debtUsdCents: sales.debtForClient(client.id!),
                        pendingCount: sales.pendingCountForClient(client.id!),
                        rate: rate,
                        onRemind: () =>
                            showReminderSheet(context, client: client),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'Cada recordatorio incluye el saldo en USD, su equivalente en Bs y la tasa del día. Puedes revisarlo y editarlo antes de enviarlo.',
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

class _DebtorCard extends StatelessWidget {
  const _DebtorCard({
    required this.client,
    required this.debtUsdCents,
    required this.pendingCount,
    required this.rate,
    required this.onRemind,
  });

  final Client client;
  final int debtUsdCents;
  final int pendingCount;
  final double rate;
  final VoidCallback onRemind;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final phone = (client.phone ?? '').trim();

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFFD6EFEC),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  client.initials,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.brandDark,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      client.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      phone.isEmpty
                          ? 'Sin teléfono registrado'
                          : '$phone · $pendingCount ${pendingCount == 1 ? 'venta pendiente' : 'ventas pendientes'}',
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
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Debe',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    Money.usd(debtUsdCents),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF9A5400),
                    ),
                  ),
                  Text(
                    Money.vesFromUsd(debtUsdCents, rate),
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
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onRemind,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF25D366),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(44),
            ),
            icon: const Icon(Icons.chat_rounded, size: 19),
            label: const Text('Enviar recordatorio'),
          ),
        ],
      ),
    );
  }
}
