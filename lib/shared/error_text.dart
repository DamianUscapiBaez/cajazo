import 'package:pos_pro/app/app_features.dart';
import 'package:flutter/foundation.dart';

/// Convierte un error interno en un mensaje claro para el usuario.
/// Las reglas de negocio usan StateError/FormatException con texto en español;
/// cualquier otro error muestra un mensaje general y conserva el detalle en consola.
String errorText(Object error) {
  if (error is StateError) return error.message;
  if (error is FormatException && error.message.isNotEmpty) return error.message;
  debugPrint('$appName: $error');
  return 'Ocurrió un error inesperado. Tus datos guardados no cambiaron.';
}
