// Quitar el fondo en el propio celular con ML Kit de Google. La foto no sale
// del equipo. Solo Android; en la web la herramienta no se muestra.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('cajita/photo');

bool get cutoutAvailable => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Devuelve la misma foto, en JPEG, con el fondo blanco.
Future<Uint8List> cutoutPhoto(Uint8List photo) async {
  try {
    final result = await _channel.invokeMethod<Uint8List>('cutout', photo)
        .timeout(const Duration(seconds: 40));
    if (result != null) return result;
  } on PlatformException catch (e) {
    throw StateError(e.code == 'EMPTY'
        ? 'No se distingue el producto. Prueba con más luz o un fondo liso.'
        : 'Tu celular está preparando esta herramienta. Conéctate a Internet e inténtalo en unos minutos.');
  }
  throw StateError('No se pudo quitar el fondo.');
}
