/// Error de validación con un mensaje pensado para mostrarse al usuario.
class ValidationException implements Exception {
  const ValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Error cuando no se encuentra un registro solicitado.
class NotFoundException implements Exception {
  const NotFoundException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Devuelve el mensaje adecuado para mostrar en pantalla.
String friendlyError(Object error) {
  if (error is ValidationException) return error.message;
  if (error is NotFoundException) return error.message;
  return 'Ocurrió un error inesperado. Intenta nuevamente.';
}
