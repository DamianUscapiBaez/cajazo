import 'package:flutter/foundation.dart';

/// Funciones que se pueden apagar al compilar.
abstract final class AppFeatures {
  /// El visor (pdf.js) viaja en web/pdfjs: funciona sin conexión. Se apaga con
  /// --dart-define=ENABLE_PDF_WEB=false.
  static const enablePdfWeb = bool.fromEnvironment('ENABLE_PDF_WEB', defaultValue: true);
  static bool get pdfAvailable => !kIsWeb || enablePdfWeb;
  static const pdfUnavailable = 'PDF desactivado en esta compilación Web. '
      'Puedes consultar tus datos y seguir registrando operaciones.';

  /// Publicar el catálogo en Internet requiere un dominio propio. Mientras no
  /// exista queda oculto; se activa con --dart-define=ENABLE_WEB_CATALOG=true.
  static const webCatalog = bool.fromEnvironment('ENABLE_WEB_CATALOG', defaultValue: false);

  /// Planes de pago con precios de muestra: ocultos hasta que se puedan comprar.
  /// Se ven con --dart-define=ENABLE_PLANS=true.
  static const plans = bool.fromEnvironment('ENABLE_PLANS', defaultValue: false);

  static void requirePdf() {
    if (!pdfAvailable) throw StateError(pdfUnavailable);
  }
}
