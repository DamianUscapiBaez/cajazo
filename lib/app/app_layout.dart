// Qué formato usa la app. No depende solo del ancho: una tablet con el APK debe
// verse y manejarse como el celular; las tablas y el menú lateral son de la web.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

abstract final class AppLayout {
  /// App instalada en celular o tablet. Las pruebas lo cambian para revisar
  /// ambos formatos en el mismo equipo.
  static bool touchApp = !kIsWeb && (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS);

  /// Formato de escritorio según el ancho de la ventana.
  static bool desk(BuildContext context, [double from = 640]) =>
      fits(MediaQuery.sizeOf(context).width, from);

  /// Igual, según el ancho disponible para una parte de la pantalla.
  static bool fits(double width, double from) => !touchApp && width >= from;
}
