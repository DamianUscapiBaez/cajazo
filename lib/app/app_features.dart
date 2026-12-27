import 'package:flutter/foundation.dart';

/// Igual que en pubspec.yaml; tool/check_structure.py avisa si no coinciden.
const appVersion = '1.34.1';
const appBuild = 63;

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

  static void requirePdf() {
    if (!pdfAvailable) throw StateError(pdfUnavailable);
  }
}
