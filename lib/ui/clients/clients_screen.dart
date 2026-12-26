import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/models.dart';
import '../../state/clients_controller.dart';
import '../../state/sales_controller.dart';
import '../../state/settings_controller.dart';
import '../reminders/reminders_screen.dart';
import '../widgets/common.dart';
import 'client_detail_screen.dart';
import 'client_form_screen.dart';

/// Listado de clientes con su deuda total en USD y Bs.
class ClientsScreen extends StatefulWidget {
  const ClientsScreen({super.key});

  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openForm() {
    return Navigator.of(
      context,
    ).push(MaterialPageRoute<int>(builder: (_) => const ClientFormScreen()));
  }

  void _openDetail(Client client) {
    final id = client.id;
    if (id == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ClientDetailScreen(clientId: id)),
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
    final scheme = Theme.of(context).colorScheme;

    final query = _searchController.text.trim().toLowerCase();
    final clients = clientsController.clients.where((client) {
      if (query.isEmpty) return true;
      final haystack = [
        client.name,
        client.phone ?? '',
        client.address ?? '',
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();

    final debtors = clientsController.clients
        .where(
          (client) =>
              client.id != null &&
              salesController.debtForClient(client.id!) > 0,
        )
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Clientes'),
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
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'clientes-fab',
        onPressed: _openForm,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Nuevo cliente'),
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
                hintText: 'Buscar cliente por nombre o teléfono',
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
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Text(
                  '${clients.length} ${clients.length == 1 ? 'cliente' : 'clientes'}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                if (debtors > 0)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 15,
                        color: AppColors.amber,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '$debtors con deuda',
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
          Expanded(
            child: _buildList(
              clients: clients,
              loading:
                  clientsController.loading &&
                  clientsController.clients.isEmpty,
              rate: rate,
              salesController: salesController,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList({
    required List<Client> clients,
    required bool loading,
    required double rate,
    required SalesController salesController,
  }) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (clientsControllerEmpty(clients)) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 48),
            AppEmptyState(
              icon: Icons.people_outline_rounded,
              title: 'Aún no tienes clientes',
              message:
                  'Registra a tus clientes para llevar el control de sus compras a crédito y pagos.',
              actionLabel: 'Agregar cliente',
              onAction: _openForm,
            ),
          ],
        ),
      );
    }

    if (clients.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 24),
          AppEmptyState(
            icon: Icons.person_search_outlined,
            title: 'Sin resultados',
            message: 'No encontramos clientes con esa búsqueda.',
            compact: true,
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 104),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: clients.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final client = clients[index];
          final debt = client.id == null
              ? 0
              : salesController.debtForClient(client.id!);
          return _ClientTile(
            client: client,
            debtUsdCents: debt,
            rate: rate,
            onTap: () => _openDetail(client),
          );
        },
      ),
    );
  }

  bool clientsControllerEmpty(List<Client> filtered) {
    final all = context.read<ClientsController>().clients;
    return all.isEmpty && filtered.isEmpty;
  }
}

class _ClientTile extends StatelessWidget {
  const _ClientTile({
    required this.client,
    required this.debtUsdCents,
    required this.rate,
    required this.onTap,
  });

  final Client client;
  final int debtUsdCents;
  final double rate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inactive = !client.active;
    final contact = [
      if ((client.phone ?? '').trim().isNotEmpty) client.phone!.trim(),
      if ((client.address ?? '').trim().isNotEmpty) client.address!.trim(),
    ].join(' · ');

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: inactive
                  ? scheme.surfaceContainerHighest
                  : const Color(0xFFD6EFEC),
              shape: BoxShape.circle,
            ),
            child: Text(
              client.initials,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: inactive ? scheme.outline : AppColors.brandDark,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  client.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: inactive
                        ? scheme.onSurface.withValues(alpha: 0.55)
                        : AppColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  contact.isEmpty ? 'Sin datos de contacto' : contact,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.2,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (debtUsdCents > 0)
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
                const SizedBox(height: 1),
                Text(
                  Money.usd(debtUsdCents),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF9A5400),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  Money.vesFromUsd(debtUsdCents, rate),
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            )
          else
            const StatusChip(
              label: 'Al día',
              foreground: Color(0xFF166534),
              background: Color(0xFFDCFCE7),
              icon: Icons.check_circle_outline_rounded,
            ),
        ],
      ),
    );
  }
}
