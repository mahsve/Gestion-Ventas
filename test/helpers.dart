import 'package:inventario_app/data/bcv_rate_service.dart';

/// Servicio BCV falso para pruebas: no hace peticiones de red.
class FakeBcvRateService extends BcvRateService {
  FakeBcvRateService({this.rate = 949.2226, this.valueDate, this.error});

  double rate;
  DateTime? valueDate;
  BcvRateException? error;
  int callCount = 0;

  @override
  Future<BcvRateResult> fetchRate() async {
    callCount += 1;
    final currentError = error;
    if (currentError != null) throw currentError;
    return BcvRateResult(
      rate: rate,
      fetchedAt: DateTime.now(),
      valueDate: valueDate,
    );
  }
}
