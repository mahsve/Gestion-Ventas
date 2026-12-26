import 'package:intl/intl.dart';

import 'money.dart';

/// Formato de montos para toda la aplicación.
///
/// Los montos se muestran en formato venezolano: `$ 1.234,56` y `Bs 1.234,56`.
class Money {
  Money._();

  static final NumberFormat _decimal = NumberFormat('#,##0.00', 'es_VE');
  static final NumberFormat _rateFormat = NumberFormat('#,##0.00####', 'es_VE');

  static String usd(int cents) => '\$ ${_decimal.format(cents / 100)}';

  static String ves(int cents) => 'Bs ${_decimal.format(cents / 100)}';

  /// Muestra la tasa con 2 decimales como mínimo y hasta 6 si la fuente los trae.
  static String rate(double rate) => _rateFormat.format(rate);

  /// Equivalente en bolívares a la tasa indicada, o `Bs —` si no hay tasa.
  static String vesFromUsd(int usdCents, double rate) {
    if (rate <= 0) return 'Bs —';
    return ves(vesCentsFromUsd(usdCents, rate));
  }
}

/// Formatos de fecha en español sin depender de datos de locale externos.
class Fmt {
  Fmt._();

  static const List<String> _weekdays = [
    'lunes',
    'martes',
    'miércoles',
    'jueves',
    'viernes',
    'sábado',
    'domingo',
  ];

  static const List<String> _months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  static String _two(int value) => value.toString().padLeft(2, '0');

  static String date(DateTime value) {
    final local = value.toLocal();
    return '${_two(local.day)}/${_two(local.month)}/${local.year}';
  }

  static String time(DateTime value) {
    final local = value.toLocal();
    return '${_two(local.hour)}:${_two(local.minute)}';
  }

  static String dateTime(DateTime value) => '${date(value)} ${time(value)}';

  /// Ejemplo: `Sábado, 26 de diciembre de 2026`.
  static String longDate(DateTime value) {
    final local = value.toLocal();
    final weekday = _weekdays[local.weekday - 1];
    final capitalized = weekday[0].toUpperCase() + weekday.substring(1);
    return '$capitalized, ${local.day} de ${_months[local.month - 1]} de ${local.year}';
  }

  /// Etiqueta amigable para listados: Hoy / Ayer / fecha corta.
  static String relativeDay(DateTime value, {DateTime? now}) {
    final local = value.toLocal();
    final current = (now ?? DateTime.now()).toLocal();
    final today = DateTime(current.year, current.month, current.day);
    final day = DateTime(local.year, local.month, local.day);
    final difference = today.difference(day).inDays;
    if (difference == 0) return 'Hoy, ${time(local)}';
    if (difference == 1) return 'Ayer, ${time(local)}';
    return date(local);
  }

  static bool isSameLocalDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }
}
