/// Utilidades puras para manejar montos sin errores de punto flotante.
///
/// Todos los importes monetarios se guardan en centavos (USD y VES).
/// La tasa BCV se expresa como bolívares por 1 dólar.
int vesCentsFromUsd(int usdCents, double rate) {
  if (usdCents <= 0 || rate <= 0) return 0;
  return (usdCents * rate).round();
}

/// Convierte un texto escrito por el usuario a centavos de dólar.
///
/// Acepta formatos como `12.50`, `12,50`, `1.234,56` o `$ 10`.
/// Devuelve `null` si el texto no representa un número válido.
int? parseUsdToCents(String raw) {
  var text = raw.trim().replaceAll(RegExp(r'[^0-9.,\-]'), '');
  if (text.isEmpty || text == '-') return null;

  final negative = text.startsWith('-');
  text = text.replaceAll('-', '');
  if (text.isEmpty) return null;

  final hasComma = text.contains(',');
  final hasDot = text.contains('.');
  final whole = RegExp(r'^\d+$');
  final groupedDots = RegExp(r'^\d{1,3}(\.\d{3})+$');
  final groupedCommas = RegExp(r'^\d{1,3}(,\d{3})+$');

  if (hasComma && hasDot) {
    if (text.lastIndexOf(',') > text.lastIndexOf('.')) {
      // Formato 1.234,56: puntos de miles y coma decimal.
      final parts = text.split(',');
      if (parts.length != 2 || !whole.hasMatch(parts[1])) return null;
      final integerPart = parts[0];
      if (integerPart.contains('.') && !groupedDots.hasMatch(integerPart)) {
        return null;
      }
      if (!integerPart.contains('.') && !whole.hasMatch(integerPart)) {
        return null;
      }
      text = '${integerPart.replaceAll('.', '')}.${parts[1]}';
    } else {
      // Formato 1,234.56: comas de miles y punto decimal.
      final parts = text.split('.');
      if (parts.length != 2 || !whole.hasMatch(parts[1])) return null;
      final integerPart = parts[0];
      if (integerPart.contains(',') && !groupedCommas.hasMatch(integerPart)) {
        return null;
      }
      if (!integerPart.contains(',') && !whole.hasMatch(integerPart)) {
        return null;
      }
      text = '${integerPart.replaceAll(',', '')}.${parts[1]}';
    }
  } else if (hasComma) {
    final count = ','.allMatches(text).length;
    if (count > 1) {
      // Varias comas solo son válidas como separadores de miles.
      if (!groupedCommas.hasMatch(text)) return null;
      text = text.replaceAll(',', '');
    } else {
      if (!RegExp(r'^\d+,\d+$').hasMatch(text)) return null;
      text = text.replaceAll(',', '.');
    }
  } else if (hasDot) {
    final count = '.'.allMatches(text).length;
    if (count > 1) {
      // Varios puntos solo son válidos como separadores de miles.
      if (!groupedDots.hasMatch(text)) return null;
      text = text.replaceAll('.', '');
    } else {
      if (!RegExp(r'^\d+\.\d+$').hasMatch(text)) return null;
    }
  } else if (!whole.hasMatch(text)) {
    return null;
  }

  final value = double.tryParse(text);
  if (value == null || !value.isFinite) return null;

  final cents = (value * 100).round();
  return negative ? -cents : cents;
}

/// Convierte centavos a un texto editable, por ejemplo `1234.50`.
String centsToPlainInput(int cents) => (cents / 100).toStringAsFixed(2);

/// Convierte un texto a entero no negativo. Devuelve `null` si no es válido.
int? parseWholeNumber(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  return int.tryParse(text);
}
