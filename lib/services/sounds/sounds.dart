// Sonidos cortos de la venta. Sin paquetes extra: Android usa su reproductor de
// efectos (MainActivity) y la web un elemento de audio. En otros equipos no suena.
import 'sounds_native.dart'
    if (dart.library.js_interop) 'sounds_web.dart';

/// Cada nombre corresponde a un archivo de `assets/sounds`.
enum AppSound { add, scan, sale, error }

abstract final class Sounds {
  /// Lo decide el usuario en Ajustes, Preferencias.
  static bool enabled = true;

  static void play(AppSound sound) {
    if (enabled) playSound(sound.name);
  }
}
