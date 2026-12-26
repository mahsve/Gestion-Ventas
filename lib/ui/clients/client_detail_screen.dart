import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/models.dart';
import '../../state/clients_controller.dart';
import '../../state/sales_controller.dart';
import '../../state/settings_controller.dart';
import '../catalog_share/catalog_share_screen.dart';
import '../reminders/reminder_sheet.dart';
import '../sales/payment_dialog.dart';
import '../sales/sale_detail_screen.dart';
import '../sales/sale_form_screen.dart';
import '../widgets/common.dart';
import '../widgets/sale_tile.dart';
import 'client_form_screen.dart';

/// Ficha del cliente: datos, deuda, cuentas pendientes e historial de ventas.
class ClientDetailScreen extends StatefulWidget {
  const ClientDetailScreen({super.key, required this.clientId});

  final int clientId;

  @override
  State<ClientDetailScreen> createState() => _ClientDetailScreenState();
}

class _ClientDetailScreenState extends State<ClientDetailScreen> {
  Future<void> _editClient(Client client) async {
    await Navigator.of(context).push(
      MaterialPageRoute<int>(builder: (_) => ClientFormScreen(client: client)),
    );
  }

  Future<void> _openNewSale(Client client) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SaleFormScreen(preselectedClientId: client.id),
      ),
    );
  }

  Future<void> _registerPayment(Sale sale) async {
    final paid = await showPaymentDialog(context, sale: sale);
    if (!mounted) return;
    if (paid) showAppSnack(context, 'Pago registrado correctamente.');
  }

  void _openSale(Sale sale) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SaleDetailScreen(saleId: sale.id),
      ),
    );
  }

  Future<void> _refresh() async {
    await Future.wait([
      context.read<ClientsController>().load(),
      context.read<SalesController>().load(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final clientsController = context.watch<ClientsController>();
    final salesController = context.watch<SalesController>();
    final rate = context.watch<SettingsController>().rate;
    final client = clientsController.findById(widget.clientId);

    if (client == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Cliente')),
        body: Center(
          child: clientsController.loading
              ? const CircularProgressIndicator()
              : const Padding(
                  padding: EdgeInsets.all(24),
                  child: AppEmptyState(
                    icon: Icons.person_off_outlined,
                    title: 'Cliente no encontrado',
                    message:
                        'No pudimos cargar la información de este cliente.',
                  ),
                ),
        ),
      );
    }

    final clientId = client.id!;
    final pendingSales = salesController.pendingSalesForClient(clientId);
    final history = salesController.salesForClient(clientId);
    final debtUsdCents = salesController.debtForClient(clientId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ficha del cliente'),
        actions: [
          IconButton(
            tooltip: 'Enviar catálogo por WhatsApp',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CatalogShareScreen(preselectedClient: client),
              ),
            ),
            icon: const Icon(Icons.share_outlined),
          ),
          IconButton(
            tooltip: 'Editar cliente',
            onPressed: () => _editClient(client),
            icon: const Icon(Icons.edit_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _ProfileCard(client: client),
            const SizedBox(height: 14),
            _DebtCard(
              debtUsdCents: debtUsdCents,
              rate: rate,
              pendingCount: pendingSales.length,
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => _openNewSale(client),
              icon: const Icon(Icons.add_shopping_cart_rounded),
              label: const Text('Nueva venta'),
            ),
            if (debtUsdCents > 0) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => showReminderSheet(context, client: client),
                icon: const Icon(Icons.chat_rounded, size: 19),
                label: const Text('Enviar recordatorio por WhatsApp'),
              ),
            ],
            if (pendingSales.isNotEmpty) ...[
              const SizedBox(height: 24),
              SectionHeader(
                title: 'Cuentas pendientes (${pendingSales.length})',
              ),
              const SizedBox(height: 10),
              for (final sale in pendingSales)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _PendingSaleCard(
                    sale: sale,
                    rate: rate,
                    onPay: () => _registerPayment(sale),
                    onView: () => _openSale(sale),
                  ),
                ),
            ],
            const SizedBox(height: 24),
            const SectionHeader(title: 'Historial de ventas'),
            const SizedBox(height: 10),
            if (history.isEmpty)
              const AppCard(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: AppEmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'Sin ventas todavía',
                  message:
                      'Cuando registres una venta para este cliente aparecerá aquí.',
                  compact: true,
                ),
              )
            else
              for (final sale in history)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SaleTile(
                    sale: sale,
                    rate: rate,
                    showClient: false,
                    onTap: () => _openSale(sale),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.client});

  final Client client;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final phone = (client.phone ?? '').trim();
    final address = (client.address ?? '').trim();
    final notes = (client.notes ?? '').trim();
    final hasContact =
        phone.isNotEmpty || address.isNotEmpty || notes.isNotEmpty;

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFFD6EFEC),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  client.initials,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppColors.brandDark,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      client.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Cliente desde ${Fmt.date(client.createdAt)}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!hasContact) ...[
            const SizedBox(height: 14),
            Text(
              'Sin datos de contacto. Puedes agregarlos con el botón de editar.',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
          ],
          if (phone.isNotEmpty) ...[
            const SizedBox(height: 14),
            _ContactLine(icon: Icons.phone_outlined, text: phone),
          ],
          if (address.isNotEmpty) ...[
            const SizedBox(height: 9),
            _ContactLine(icon: Icons.location_on_outlined, text: address),
          ],
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 9),
            _ContactLine(icon: Icons.notes_rounded, text: notes),
          ],
        ],
      ),
    );
  }
}

class _ContactLine extends StatelessWidget {
  const _ContactLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: AppColors.brand),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.35,
              color: scheme.onSurface,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _DebtCard extends StatelessWidget {
  const _DebtCard({
    required this.debtUsdCents,
    required this.rate,
    required this.pendingCount,
  });

  final int debtUsdCents;
  final double rate;
  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    final hasDebt = debtUsdCents > 0;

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
      child: hasDebt
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'SALDO PENDIENTE',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  Money.usd(debtUsdCents),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  Money.vesFromUsd(debtUsdCents, rate),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '$pendingCount ${pendingCount == 1 ? 'venta pendiente' : 'ventas pendientes'}',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            )
          : const Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: Colors.white,
                  size: 30,
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Al día',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Este cliente no tiene saldos pendientes.',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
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

class _PendingSaleCard extends StatelessWidget {
  const _PendingSaleCard({
    required this.sale,
    required this.rate,
    required this.onPay,
    required this.onView,
  });

  final Sale sale;
  final double rate;
  final VoidCallback onPay;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.amber.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.schedule_rounded,
                  color: AppColors.amber,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Venta #${sale.id}',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${Fmt.date(sale.createdAt)} · Total ${Money.usd(sale.totalUsdCents)}',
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
                    'Saldo',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    Money.usd(sale.balanceUsdCents),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF9A5400),
                    ),
                  ),
                  Text(
                    Money.vesFromUsd(sale.balanceUsdCents, rate),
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
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onPay,
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  label: const Text('Registrar abono'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton(onPressed: onView, child: const Text('Ver venta')),
            ],
          ),
        ],
      ),
    );
  }
}
