// Voz de Cajito. Usa la del celular: no necesita Internet ni cuesta nada.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('cajazo/voice');

/// Solo Android trae la voz conectada; en la web queda el texto.
bool get hasVoice => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

void speak(String text) => unawaited(_send('say', text));
void hush() => unawaited(_send('stop'));

/// Si el celular no tiene voz en español, el tutorial sigue igual con su texto.
Future<void> _send(String method, [String? text]) async {
  if (!hasVoice) return;
  try {
    await _channel.invokeMethod<void>(method, text);
  } catch (_) {}
}
