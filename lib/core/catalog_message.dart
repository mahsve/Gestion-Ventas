import '../data/models.dart';
import 'formatters.dart';

/// Construye el texto del catálogo para compartir por WhatsApp.
///
/// Incluye cada producto con su precio en USD y, si hay tasa disponible, su
/// equivalente en Bs; al final indica la tasa aplicada y su fecha valor.
String buildCatalogMessage({
  required String businessName,
  required List<Product> products,
  required double rate,
  DateTime? rateValueDate,
  bool rateIsManual = false,
}) {
  final name = businessName.trim().isEmpty ? 'Catálogo' : businessName.trim();
  final lines = <String>['*$name*', '_Catálogo de productos_', ''];

  for (var index = 0; index < products.length; index++) {
    final product = products[index];
    lines.add('*${product.name.trim()}*');
    final category = (product.category ?? '').trim();
    if (category.isNotEmpty) lines.add('_${category}_');
    if (rate > 0) {
      lines.add(
        '${Money.usd(product.priceUsdCents)} · '
        '${Money.vesFromUsd(product.priceUsdCents, rate)}',
      );
    } else {
      lines.add(Money.usd(product.priceUsdCents));
    }
    if (index < products.length - 1) lines.add('');
  }

  lines.add('');
  if (rate > 0) {
    lines.add(
      '*Tasa ${rateIsManual ? 'aplicada' : 'BCV'}:* '
      'Bs ${Money.rate(rate)} por USD'
      '${rateValueDate != null ? ' (valor ${Fmt.date(rateValueDate)})' : ''}',
    );
    if (!rateIsManual) {
      lines.add('Precios en Bs referenciales según la tasa del día.');
    }
  } else {
    lines.add('Tasa BCV no disponible: precios mostrados solo en dólares.');
  }

  return lines.join('\n').trim();
}
