// Utilidad de desarrollo: comprueba la consulta real a www.bcv.org.ve.
// Uso: dart run tool/check_bcv.dart
// ignore_for_file: avoid_print

import 'package:inventario_app/data/bcv_rate_service.dart';

Future<void> main() async {
  try {
    final result = await BcvRateService().fetchRate();
    print('Tasa BCV: ${result.rate} VES por USD');
    print('Fecha valor: ${result.valueDate ?? "no disponible"}');
    print('Consultado: ${result.fetchedAt}');
  } on BcvRateException catch (error) {
    print('Error: ${error.message}');
  }
}
