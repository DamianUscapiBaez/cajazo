import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('cajazo/sound');

void playSound(String name) {
  if (defaultTargetPlatform == TargetPlatform.android) unawaited(_send(name));
}

/// Un sonido que falla nunca debe interrumpir una venta.
Future<void> _send(String name) async {
  try {
    await _channel.invokeMethod<void>('play', name);
  } catch (_) {}
}
