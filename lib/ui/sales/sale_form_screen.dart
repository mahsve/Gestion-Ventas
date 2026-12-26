import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../core/money.dart';
import '../../data/exceptions.dart';
import '../../data/models.dart';
import '../../state/catalog_controller.dart';
import '../../state/clients_controller.dart';
import '../../state/sales_controller.dart';
import '../../state/settings_controller.dart';
import '../clients/client_form_screen.dart';
import '../scanner/barcode_scanner_screen.dart';
import '../widgets/common.dart';
import 'product_picker_sheet.dart';

class _CartLine {
  _CartLine({required this.product});

  final Product product;
  int quantity = 1;

  int get subtotalUsdCents => product.priceUsdCents * quantity;
}

class _SaleDiscount {
  const _SaleDiscount({
    this.type,
    this.value,
    this.cents = 0,
    this.error,
    this.empty = false,
  });

  final String? type;
  final double? value;
  final int cents;
  final String? error;
  final bool empty;

  bool get hasError => error != null || empty;
}

/// Pantalla para registrar una venta.
///
/// Por defecto la venta es a crédito. El usuario puede cambiarla a contado
/// para registrar el pago completo de inmediato.
class SaleFormScreen extends StatefulWidget {
  const SaleFormScreen({super.key, this.preselectedClientId});

  final int? preselectedClientId;

  @override
  State<SaleFormScreen> createState() => _SaleFormScreenState();
}

class _SaleFormScreenState extends State<SaleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _initialPaymentController = TextEditingController();
  final _discountController = TextEditingController();
  final _noteController = TextEditingController();

  final List<_CartLine> _items = [];

  int? _clientId;
  String _paymentType = PaymentTypes.credito;
  String _paymentMethod = 'efectivo';
  String? _discountType;
  bool _deductInventory = true;
  bool _saving = false;
  String? _clientError;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _clientId = widget.preselectedClientId;
  }

  @override
  void dispose() {
    _initialPaymentController.dispose();
    _discountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int get _subtotalUsdCents =>
      _items.fold(0, (sum, line) => sum + line.subtotalUsdCents);

  _SaleDiscount _calculateDiscount() {
    final type = _discountType;
    if (type == null) return const _SaleDiscount();

    final raw = _discountController.text.trim();
    if (raw.isEmpty) return _SaleDiscount(type: type, empty: true);

    // parseUsdToCents devuelve el valor multiplicado por 100: para porcentaje
    // son centésimas de porcentaje (10,5 % -> 1050) y para monto son centavos.
    final parsed = parseUsdToCents(raw);
    if (parsed == null || parsed <= 0) {
      return _SaleDiscount(
        type: type,
        error: 'Ingresa un descuento mayor a cero.',
      );
    }

    final subtotal = _subtotalUsdCents;
    if (type == DiscountTypes.porcentaje) {
      if (parsed >= 10000) {
        return _SaleDiscount(
          type: type,
          error: 'El porcentaje debe ser menor a 100 %.',
        );
      }
      final cents = (subtotal * parsed / 10000).round();
      if (subtotal > 0 && cents >= subtotal) {
        return _SaleDiscount(
          type: type,
          error: 'El descuento debe ser menor al subtotal.',
        );
      }
      return _SaleDiscount(type: type, value: parsed / 100, cents: cents);
    }

    if (parsed >= subtotal) {
      return _SaleDiscount(
        type: type,
        error: subtotal <= 0
            ? 'Agrega productos antes de aplicar un descuento.'
            : 'El descuento debe ser menor al subtotal (${Money.usd(subtotal)}).',
      );
    }
    return _SaleDiscount(type: type, value: parsed / 100, cents: parsed);
  }

  int get _totalUsdCents {
    final discount = _calculateDiscount();
    final discountCents = discount.hasError ? 0 : discount.cents;
    return math.max(0, _subtotalUsdCents - discountCents);
  }

  int get _initialPaymentUsdCents {
    if (_paymentType != PaymentTypes.credito) return 0;
    return parseUsdToCents(_initialPaymentController.text) ?? 0;
  }

  int get _balanceUsdCents =>
      math.max(0, _totalUsdCents - _initialPaymentUsdCents);

  Future<void> _addProduct() async {
    final catalog = context.read<CatalogController>();
    final rate = context.read<SettingsController>().rate;
    final product = await showProductPickerSheet(
      context,
      products: catalog.activeProducts,
      rate: rate,
      ignoreStock: !_deductInventory,
    );
    if (product == null || !mounted) return;
    _addToCart(product);
  }

  void _addToCart(Product product) {
    String? issue;
    setState(() {
      _formError = null;
      final index = _items.indexWhere((line) => line.product.id == product.id);
      if (index >= 0) {
        final line = _items[index];
        if (_deductInventory && line.quantity >= product.stock) {
          issue = 'Solo hay ${product.stock} unidades de "${product.name}".';
        } else {
          line.quantity += 1;
        }
      } else if (!_deductInventory || product.stock > 0) {
        _items.add(_CartLine(product: product));
      } else {
        issue = '"${product.name}" no tiene stock disponible.';
      }
    });

    if (issue != null) {
      showAppSnack(context, issue!, isError: true);
    }
  }

  Future<void> _scanAndAddProduct() async {
    if (_saving) return;
    final code = await scanBarcode(context);
    if (code == null || !mounted) return;

    final normalized = code.trim();
    final product = context.read<CatalogController>().findByBarcode(normalized);
    if (product == null) {
      showAppSnack(
        context,
        'No se encontró un producto activo con el código "$normalized".',
        isError: true,
      );
      return;
    }
    if (_deductInventory && product.stock <= 0) {
      showAppSnack(
        context,
        '"${product.name}" no tiene stock disponible.',
        isError: true,
      );
      return;
    }
    _addToCart(product);
  }

  void _increment(_CartLine line) {
    if (_deductInventory && line.quantity >= line.product.stock) {
      showAppSnack(
        context,
        'Solo hay ${line.product.stock} unidades de "${line.product.name}".',
        isError: true,
      );
      return;
    }
    setState(() {
      line.quantity += 1;
      _formError = null;
    });
  }

  void _onDiscountTypeChanged(String? type) {
    if (_discountType == type) return;
    setState(() {
      _discountType = type;
      _discountController.clear();
      _formError = null;
    });
  }

  void _decrement(_CartLine line) {
    if (line.quantity <= 1) return;
    setState(() {
      line.quantity -= 1;
      _formError = null;
    });
  }

  void _removeLine(_CartLine line) {
    setState(() {
      _items.remove(line);
      _formError = null;
    });
  }

  Future<void> _createClient() async {
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(builder: (_) => const ClientFormScreen()),
    );
    if (id == null || !mounted) return;
    setState(() {
      _clientId = id;
      _clientError = null;
      _formError = null;
    });
  }

  Future<void> _syncRate() async {
    final settings = context.read<SettingsController>();
    final ok = await settings.syncFromBcv();
    if (!mounted) return;
    if (ok) {
      showAppSnack(
        context,
        'Tasa BCV actualizada: ${Money.rate(settings.rate)} Bs por USD.',
      );
    } else {
      showAppSnack(
        context,
        settings.errorMessage ?? 'No se pudo actualizar la tasa BCV.',
        isError: true,
      );
    }
  }

  void _onPaymentTypeChanged(String type) {
    if (_paymentType == type) return;
    setState(() {
      _paymentType = type;
      _clientError = null;
      _formError = null;
      if (type == PaymentTypes.contado) {
        _initialPaymentController.clear();
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();

    final sales = context.read<SalesController>();
    final catalog = context.read<CatalogController>();
    final clients = context.read<ClientsController>();
    final settings = context.read<SettingsController>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final rate = settings.rate;
    final selectedClientId =
        clients.activeClients.any((client) => client.id == _clientId)
        ? _clientId
        : null;
    final discount = _calculateDiscount();

    String? error;
    String? clientError;

    if (_items.isEmpty) {
      error = 'Agrega al menos un producto a la venta.';
    } else if (rate <= 0) {
      error = 'Actualiza la tasa BCV antes de registrar la venta.';
    } else if (_paymentType == PaymentTypes.credito &&
        selectedClientId == null) {
      clientError = 'Selecciona un cliente para la venta a crédito.';
      error = clientError;
    } else if (discount.hasError) {
      error = discount.empty
          ? 'Ingresa el valor del descuento o selecciona Sin descuento.'
          : discount.error;
    }

    final formValid = _formKey.currentState?.validate() ?? false;

    if (error != null || !formValid) {
      setState(() {
        _clientError = clientError;
        _formError = error;
      });
      if (error != null) showAppSnack(context, error, isError: true);
      return;
    }

    final initialPayment = _paymentType == PaymentTypes.credito
        ? (parseUsdToCents(_initialPaymentController.text) ?? 0)
        : 0;

    if (initialPayment > _totalUsdCents) {
      const message = 'El abono inicial no puede superar el total de la venta.';
      setState(() => _formError = message);
      showAppSnack(context, message, isError: true);
      return;
    }

    setState(() {
      _saving = true;
      _clientError = null;
      _formError = null;
    });

    try {
      final saleId = await sales.createSale(
        clientId: selectedClientId,
        paymentType: _paymentType,
        exchangeRate: rate,
        items: _items
            .map(
              (line) => SaleDraftItem(
                productId: line.product.id!,
                quantity: line.quantity,
              ),
            )
            .toList(),
        note: _noteController.text,
        initialPaymentUsdCents: initialPayment,
        paymentMethod: _paymentMethod,
        discountType: discount.type,
        discountValue: discount.value,
        deductsInventory: _deductInventory,
      );
      await catalog.load();
      if (!mounted) return;
      maybeAutoBackup(context);
      navigator.pop();
      showSnackOn(messenger, 'Venta #$saleId registrada correctamente.');
    } catch (error) {
      if (!mounted) return;
      final message = friendlyError(error);
      setState(() {
        _saving = false;
        _formError = message;
      });
      showAppSnack(context, message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final clients = context.watch<ClientsController>();
    final rate = settings.rate;
    final activeClients = clients.activeClients;
    final subtotalUsdCents = _subtotalUsdCents;
    final discount = _calculateDiscount();
    final discountCents = discount.hasError ? 0 : discount.cents;
    final totalUsdCents = _totalUsdCents;
    final initialUsdCents = _initialPaymentUsdCents;
    final balanceUsdCents = _balanceUsdCents;
    final overLimit = initialUsdCents > totalUsdCents;
    final isCredit = _paymentType == PaymentTypes.credito;

    final selectedClientId =
        activeClients.any((client) => client.id == _clientId)
        ? _clientId
        : null;

    final initialHelper = isCredit
        ? overLimit
              ? 'El abono no puede superar el total de la venta.'
              : initialUsdCents > 0
              ? 'Saldo a crédito: ${Money.usd(balanceUsdCents)} · ${Money.vesFromUsd(balanceUsdCents, rate)}'
              : 'Sin abono: queda pendiente el total (${Money.vesFromUsd(totalUsdCents, rate)})'
        : '';

    return Scaffold(
      appBar: AppBar(title: const Text('Nueva venta')),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    if (rate <= 0) ...[
                      _RateWarningCard(
                        syncing: settings.syncing,
                        onSync: _syncRate,
                      ),
                      const SizedBox(height: 14),
                    ],
                    _SaleSection(
                      title: 'Cliente',
                      icon: Icons.people_outline_rounded,
                      children: [
                        if (isCredit) ...[
                          if (activeClients.isEmpty)
                            _NoClientsNotice(onCreate: _createClient)
                          else ...[
                            DropdownButtonFormField<int>(
                              key: ValueKey(
                                'credit-client-${selectedClientId ?? 0}-${activeClients.length}-$_paymentType',
                              ),
                              initialValue: selectedClientId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Cliente *',
                                prefixIcon: const Icon(
                                  Icons.person_outline_rounded,
                                ),
                                errorText: _clientError,
                              ),
                              hint: const Text('Selecciona un cliente'),
                              items: activeClients
                                  .map(
                                    (client) => DropdownMenuItem<int>(
                                      value: client.id,
                                      child: Text(
                                        client.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _saving
                                  ? null
                                  : (value) => setState(() {
                                      _clientId = value;
                                      _clientError = null;
                                      _formError = null;
                                    }),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: _saving ? null : _createClient,
                                icon: const Icon(
                                  Icons.person_add_alt_1_rounded,
                                  size: 18,
                                ),
                                label: const Text('Crear nuevo cliente'),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(0, 38),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ] else ...[
                          DropdownButtonFormField<int>(
                            key: ValueKey(
                              'cash-client-${selectedClientId ?? 0}-${activeClients.length}-$_paymentType',
                            ),
                            initialValue: selectedClientId ?? 0,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Cliente (opcional)',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                            items: [
                              const DropdownMenuItem<int>(
                                value: 0,
                                child: Text('Consumidor final'),
                              ),
                              ...activeClients.map(
                                (client) => DropdownMenuItem<int>(
                                  value: client.id,
                                  child: Text(
                                    client.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: _saving
                                ? null
                                : (value) => setState(() {
                                    _clientId = value == null || value == 0
                                        ? null
                                        : value;
                                    _formError = null;
                                  }),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: _saving ? null : _createClient,
                              icon: const Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 18,
                              ),
                              label: const Text('Crear nuevo cliente'),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 38),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    _SaleSection(
                      title: 'Productos',
                      icon: Icons.shopping_bag_outlined,
                      children: [
                        if (_items.isEmpty)
                          _EmptyCart(
                            onScan: _saving ? null : _scanAndAddProduct,
                            onAdd: _saving ? null : _addProduct,
                          )
                        else ...[
                          for (
                            var index = 0;
                            index < _items.length;
                            index++
                          ) ...[
                            _CartItemTile(
                              line: _items[index],
                              rate: rate,
                              enforceStock: _deductInventory,
                              onIncrement: _saving
                                  ? null
                                  : () => _increment(_items[index]),
                              onDecrement: _saving
                                  ? null
                                  : () => _decrement(_items[index]),
                              onRemove: _saving
                                  ? null
                                  : () => _removeLine(_items[index]),
                            ),
                            if (index < _items.length - 1)
                              const SizedBox(height: 9),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _saving
                                      ? null
                                      : _scanAndAddProduct,
                                  icon: const Icon(
                                    Icons.qr_code_scanner_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Escanear'),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 46),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _saving ? null : _addProduct,
                                  icon: const Icon(Icons.add_rounded, size: 19),
                                  label: const Text('Agregar'),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 46),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        Container(
                          decoration: BoxDecoration(
                            color: _deductInventory
                                ? const Color(0xFFF4F7F7)
                                : const Color(0xFFFFF7EA),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _deductInventory
                                  ? AppColors.border
                                  : const Color(0xFFF6DDB7),
                            ),
                          ),
                          child: SwitchListTile(
                            value: _deductInventory,
                            onChanged: _saving
                                ? null
                                : (value) => setState(() {
                                    _deductInventory = value;
                                    _formError = null;
                                  }),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                            dense: true,
                            secondary: Icon(
                              _deductInventory
                                  ? Icons.inventory_2_outlined
                                  : Icons.history_rounded,
                              size: 20,
                              color: _deductInventory
                                  ? AppColors.brand
                                  : const Color(0xFF9A5400),
                            ),
                            title: const Text(
                              'Descontar inventario',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              _deductInventory
                                  ? 'La venta rebaja el stock de los productos.'
                                  : 'Venta histórica: no rebaja stock ni valida existencias.',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ),
                        if (!_deductInventory) ...[
                          const SizedBox(height: 8),
                          const _InfoBox(
                            icon: Icons.history_rounded,
                            color: Color(0xFF7A4300),
                            background: Color(0xFFFFF7EA),
                            border: Color(0xFFF6DDB7),
                            text:
                                'Modo venta histórica activo: el inventario no cambiará al registrar esta venta.',
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    _SaleSection(
                      title: 'Forma de pago',
                      icon: Icons.payments_outlined,
                      children: [
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          expandedInsets: EdgeInsets.zero,
                          segments: const [
                            ButtonSegment<String>(
                              value: PaymentTypes.credito,
                              icon: Icon(Icons.schedule_rounded, size: 18),
                              label: Text('Crédito'),
                            ),
                            ButtonSegment<String>(
                              value: PaymentTypes.contado,
                              icon: Icon(Icons.payments_outlined, size: 18),
                              label: Text('Contado'),
                            ),
                          ],
                          selected: {_paymentType},
                          onSelectionChanged: _saving
                              ? null
                              : (selection) =>
                                    _onPaymentTypeChanged(selection.first),
                        ),
                        const SizedBox(height: 14),
                        if (isCredit) ...[
                          const _InfoBox(
                            icon: Icons.info_outline_rounded,
                            color: Color(0xFF9A5400),
                            background: Color(0xFFFFF7EA),
                            border: Color(0xFFF6DDB7),
                            text:
                                'La venta quedará como cuenta por cobrar. Puedes dejar un abono inicial o registrar el pago después.',
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _initialPaymentController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.,]'),
                              ),
                            ],
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            onChanged: (_) => setState(() => _formError = null),
                            decoration: InputDecoration(
                              labelText: 'Abono inicial (opcional)',
                              prefixText: '\$ ',
                              prefixIcon: const Icon(Icons.savings_outlined),
                              hintText: '0,00',
                              helperText: initialHelper,
                              helperMaxLines: 2,
                            ),
                            validator: (value) {
                              if (_paymentType != PaymentTypes.credito) {
                                return null;
                              }
                              final text = (value ?? '').trim();
                              if (text.isEmpty) return null;
                              final cents = parseUsdToCents(text);
                              if (cents == null || cents < 0) {
                                return 'Ingresa un monto válido.';
                              }
                              if (cents > _totalUsdCents) {
                                return 'El abono no puede superar el total (${Money.usd(_totalUsdCents)}).';
                              }
                              return null;
                            },
                          ),
                          if (initialUsdCents > 0 && !overLimit) ...[
                            const SizedBox(height: 12),
                            PaymentMethodField(
                              value: _paymentMethod,
                              label: 'Método del abono',
                              onChanged: (value) =>
                                  setState(() => _paymentMethod = value),
                            ),
                          ],
                        ] else ...[
                          const _InfoBox(
                            icon: Icons.check_circle_outline_rounded,
                            color: Color(0xFF166534),
                            background: Color(0xFFF0FDF3),
                            border: Color(0xFFC8EBCF),
                            text:
                                'Se registrará como pagada en su totalidad. El pago completo se guarda automáticamente.',
                          ),
                          const SizedBox(height: 14),
                          PaymentMethodField(
                            value: _paymentMethod,
                            onChanged: (value) =>
                                setState(() => _paymentMethod = value),
                          ),
                        ],
                        const SizedBox(height: 14),
                        const Divider(height: 1),
                        const SizedBox(height: 14),
                        const Row(
                          children: [
                            Icon(
                              Icons.local_offer_outlined,
                              size: 18,
                              color: AppColors.brand,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Descuento',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('Sin descuento'),
                              selected: _discountType == null,
                              onSelected: _saving
                                  ? null
                                  : (selected) {
                                      if (selected) {
                                        _onDiscountTypeChanged(null);
                                      }
                                    },
                            ),
                            ChoiceChip(
                              label: const Text('Porcentaje (%)'),
                              selected:
                                  _discountType == DiscountTypes.porcentaje,
                              onSelected: _saving
                                  ? null
                                  : (selected) {
                                      if (selected) {
                                        _onDiscountTypeChanged(
                                          DiscountTypes.porcentaje,
                                        );
                                      }
                                    },
                            ),
                            ChoiceChip(
                              label: const Text('Monto (USD)'),
                              selected: _discountType == DiscountTypes.monto,
                              onSelected: _saving
                                  ? null
                                  : (selected) {
                                      if (selected) {
                                        _onDiscountTypeChanged(
                                          DiscountTypes.monto,
                                        );
                                      }
                                    },
                            ),
                          ],
                        ),
                        if (_discountType != null) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _discountController,
                            enabled: !_saving,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.,]'),
                              ),
                            ],
                            onChanged: (_) => setState(() => _formError = null),
                            decoration: InputDecoration(
                              labelText:
                                  _discountType == DiscountTypes.porcentaje
                                  ? 'Descuento (%)'
                                  : 'Descuento (USD)',
                              prefixIcon: Icon(
                                _discountType == DiscountTypes.porcentaje
                                    ? Icons.percent_rounded
                                    : Icons.attach_money_rounded,
                              ),
                              prefixText: _discountType == DiscountTypes.monto
                                  ? '\$ '
                                  : null,
                              suffixText:
                                  _discountType == DiscountTypes.porcentaje
                                  ? '%'
                                  : null,
                              helperText: discount.empty
                                  ? 'Ingresa el valor o elige Sin descuento.'
                                  : discount.hasError
                                  ? null
                                  : discountCents > 0
                                  ? 'Descuento aplicado: -${Money.usd(discountCents)}'
                                  : 'Subtotal actual: ${Money.usd(subtotalUsdCents)}',
                              errorText: discount.empty ? null : discount.error,
                              helperMaxLines: 2,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _noteController,
                          textCapitalization: TextCapitalization.sentences,
                          minLines: 1,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Nota (opcional)',
                            prefixIcon: Icon(Icons.notes_rounded),
                            hintText: 'Ej.: entrega hoy, pedido por WhatsApp',
                          ),
                        ),
                        if (_formError != null && _items.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _ErrorBox(message: _formError!),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            _CheckoutBar(
              subtotalUsdCents: subtotalUsdCents,
              discountUsdCents: discountCents,
              totalUsdCents: totalUsdCents,
              balanceUsdCents: balanceUsdCents,
              rate: rate,
              isCredit: isCredit,
              saving: _saving,
              onSave: _save,
            ),
          ],
        ),
      ),
    );
  }
}

class _RateWarningCard extends StatelessWidget {
  const _RateWarningCard({required this.syncing, required this.onSync});

  final bool syncing;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: const Color(0xFFFFF7EA),
      borderColor: const Color(0xFFF6DDB7),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: AppColors.amber,
                size: 22,
              ),
              SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Tasa BCV no disponible',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF7A4300),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Necesitas la tasa del BCV para calcular los montos en bolívares y registrar la venta.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: Color(0xFF7A4300),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: syncing ? null : onSync,
            icon: syncing
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded, size: 18),
            label: Text(syncing ? 'Consultando BCV…' : 'Actualizar tasa BCV'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _SaleSection extends StatelessWidget {
  const _SaleSection({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.brand),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _NoClientsNotice extends StatelessWidget {
  const _NoClientsNotice({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7EA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF6DDB7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Para vender a crédito necesitas registrar al menos un cliente.',
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: Color(0xFF7A4300),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: const Text('Crear cliente'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
          ),
        ],
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart({required this.onScan, required this.onAdd});

  final VoidCallback? onScan;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F9F9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              color: Color(0xFFDCEFEC),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.add_shopping_cart_rounded,
              color: AppColors.brand,
              size: 22,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Aún no has agregado productos',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Escanea el código de barras o selecciona los productos del catálogo.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onScan,
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text('Escanear'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: const Text('Agregar'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CartItemTile extends StatelessWidget {
  const _CartItemTile({
    required this.line,
    required this.rate,
    required this.enforceStock,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
  });

  final _CartLine line;
  final double rate;
  final bool enforceStock;
  final VoidCallback? onIncrement;
  final VoidCallback? onDecrement;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final product = line.product;
    final atMax = enforceStock && line.quantity >= product.stock;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FAFA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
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
                      const SizedBox(height: 3),
                      Text(
                        '${Money.usd(product.priceUsdCents)} c/u · ${Money.vesFromUsd(product.priceUsdCents, rate)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: 32,
                height: 32,
                child: IconButton(
                  onPressed: onRemove,
                  tooltip: 'Quitar producto',
                  padding: EdgeInsets.zero,
                  iconSize: 19,
                  color: scheme.onSurfaceVariant,
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFD5DEDF)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: IconButton(
                        onPressed: line.quantity > 1 ? onDecrement : null,
                        tooltip: 'Quitar una unidad',
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        icon: const Icon(Icons.remove_rounded),
                      ),
                    ),
                    SizedBox(
                      width: 28,
                      child: Text(
                        '${line.quantity}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: IconButton(
                        onPressed: atMax ? null : onIncrement,
                        tooltip: 'Agregar una unidad',
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ),
                  ],
                ),
              ),
              if (atMax) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Máx. ${product.stock}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF9A5400),
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Subtotal',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    Money.usd(line.subtotalUsdCents),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.brandDark,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({
    required this.icon,
    required this.color,
    required this.background,
    required this.border,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final Color border;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.danger,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: AppColors.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckoutBar extends StatelessWidget {
  const _CheckoutBar({
    required this.subtotalUsdCents,
    required this.discountUsdCents,
    required this.totalUsdCents,
    required this.balanceUsdCents,
    required this.rate,
    required this.isCredit,
    required this.saving,
    required this.onSave,
  });

  final int subtotalUsdCents;
  final int discountUsdCents;
  final int totalUsdCents;
  final int balanceUsdCents;
  final double rate;
  final bool isCredit;
  final bool saving;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final secondaryCents = isCredit ? balanceUsdCents : totalUsdCents;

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
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total de la venta',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        if (discountUsdCents > 0)
                          Text(
                            'Subtotal ${Money.usd(subtotalUsdCents)} · Desc. -${Money.usd(discountUsdCents)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF166534),
                            ),
                          ),
                        const SizedBox(height: 1),
                        Text(
                          Money.usd(totalUsdCents),
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            height: 1.15,
                          ),
                        ),
                        Text(
                          Money.vesFromUsd(totalUsdCents, rate),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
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
                        isCredit ? 'Saldo a crédito' : 'Pago de contado',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        Money.usd(secondaryCents),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: isCredit
                              ? const Color(0xFF9A5400)
                              : AppColors.success,
                        ),
                      ),
                      Text(
                        Money.vesFromUsd(secondaryCents, rate),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 11),
              FilledButton.icon(
                onPressed: saving ? null : onSave,
                icon: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline_rounded),
                label: Text(
                  saving
                      ? 'Registrando venta…'
                      : isCredit
                      ? 'Registrar venta a crédito'
                      : 'Registrar venta de contado',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
