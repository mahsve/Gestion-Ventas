import 'formatters.dart';
import '../data/models.dart';

/// Construye el texto del recordatorio de pago para un cliente.
///
/// Incluye el total pendiente en USD, su equivalente en bolívares y la tasa
/// aplicada (BCV o manual) con su fecha valor cuando existe.
String buildReminderMessage({
  required String businessName,
  required String clientName,
  required List<Sale> pendingSales,
  required double rate,
  DateTime? rateValueDate,
  bool rateIsManual = false,
}) {
  final totalUsdCents = pendingSales.fold<int>(
    0,
    (sum, sale) => sum + sale.balanceUsdCents,
  );
  final sorted = [...pendingSales]
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  final lines = <String>[
    'Hola *${clientName.trim()}* 👋',
    'Te escribe *${businessName.trim()}* para recordarte tu saldo pendiente:',
    '',
    '*Total pendiente:* ${Money.usd(totalUsdCents)}',
    '*Equivalente en bolívares:* ${Money.vesFromUsd(totalUsdCents, rate)}',
    '*${rateIsManual ? 'Tasa aplicada' : 'Tasa BCV vigente'}:* '
        'Bs ${Money.rate(rate)} por USD'
        '${rateValueDate != null ? ' (valor ${Fmt.date(rateValueDate)})' : ''}',
  ];

  if (sorted.isNotEmpty) {
    lines.add('');
    lines.add('Detalle de ventas pendientes:');
    const maxListed = 6;
    for (final sale in sorted.take(maxListed)) {
      lines.add(
        '• Venta #${sale.id} del ${Fmt.date(sale.createdAt)}: '
        '${Money.usd(sale.balanceUsdCents)}',
      );
    }
    if (sorted.length > maxListed) {
      lines.add('• y ${sorted.length - maxListed} ventas más');
    }
  }

  lines.add('');
  lines.add(
    'Si ya realizaste el pago, por favor ignora este mensaje. ¡Gracias!',
  );
  return lines.join('\n');
}
