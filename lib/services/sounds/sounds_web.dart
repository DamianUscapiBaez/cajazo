import 'dart:js_interop';

import 'package:web/web.dart' as web;

// Tres reproductores por sonido: agregar rápido varias veces no se corta.
final _players = <String, List<web.HTMLAudioElement>>{};

web.HTMLAudioElement _create(String name) {
  final audio = web.document.createElement('audio') as web.HTMLAudioElement;
  audio.preload = 'auto';
  audio.src = 'assets/assets/sounds/$name.wav';
  return audio;
}

void playSound(String name) {
  try {
    final pool = _players.putIfAbsent(name, () => [for (var i = 0; i < 3; i++) _create(name)]);
    final audio = pool.removeAt(0);
    pool.add(audio);
    audio.currentTime = 0;
    // El navegador puede negarse si aún no hubo un toque; no es un error.
    audio.play().toDart.then<void>((_) {}, onError: (_) {});
  } catch (_) {}
}
