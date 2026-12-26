import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_app/core/formatters.dart';
import 'package:inventario_app/core/money.dart';

void main() {
  group('parseUsdToCents', () {
    test('acepta punto o coma como separador decimal', () {
      expect(parseUsdToCents('12.50'), 1250);
      expect(parseUsdToCents('12,50'), 1250);
      expect(parseUsdToCents('10'), 1000);
      expect(parseUsdToCents(r'$ 10.25'), 1025);
    });

    test('acepta separadores de miles', () {
      expect(parseUsdToCents('1.234,56'), 123456);
      expect(parseUsdToCents('1,234.56'), 123456);
      expect(parseUsdToCents('1.234.567'), 123456700);
    });

    test('rechaza textos inválidos', () {
      expect(parseUsdToCents(''), isNull);
      expect(parseUsdToCents('abc'), isNull);
      expect(parseUsdToCents('.'), isNull);
      expect(parseUsdToCents('12.3.4'), isNull);
    });

    test('convierte centavos a texto editable', () {
      expect(centsToPlainInput(123456), '1234.56');
      expect(centsToPlainInput(500), '5.00');
    });
  });

  group('vesCentsFromUsd', () {
    test('convierte a bolívares redondeando a centavos', () {
      expect(vesCentsFromUsd(1000, 949.2226), 949223);
      expect(vesCentsFromUsd(3650, 100), 365000);
      expect(vesCentsFromUsd(1234, 36.5432), 45094);
    });

    test('devuelve cero si no hay monto o tasa', () {
      expect(vesCentsFromUsd(0, 949.22), 0);
      expect(vesCentsFromUsd(1000, 0), 0);
      expect(vesCentsFromUsd(-100, 949.22), 0);
    });
  });

  group('formatos', () {
    test('formatea dólares y bolívares en formato venezolano', () {
      expect(Money.usd(123456), r'$ 1.234,56');
      expect(Money.ves(949223), 'Bs 9.492,23');
      expect(Money.rate(949.2226), '949,2226');
      expect(Money.rate(36.5), '36,50');
      expect(Money.vesFromUsd(1000, 949.2226), 'Bs 9.492,23');
      expect(Money.vesFromUsd(1000, 0), 'Bs —');
    });
  });
}
