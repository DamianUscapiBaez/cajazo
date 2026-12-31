// GUÍA DE MANTENIMIENTO: Implementación del servicio photo run native. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Cajita | Ejecuta el procesamiento en un isolate de Dart fuera de la interfaz.
import 'dart:async';
import 'dart:isolate';

import 'package:pos_pro/services/photos/photo_engine.dart';
import 'package:pos_pro/services/photos/photo_execution.dart';

void _work(List<Object> args) {
  final port = args[0] as SendPort;
  try {
    final spec = args[1] as PhotoSpec;
    port.send({'result': renderPhoto(spec)});
  } catch (e) {
    port.send({'error': e.toString()});
  }
}

/// Inicia una tarea fotográfica en el ejecutor específico de la plataforma.
PhotoExecution launch(PhotoSpec spec) {
  final result = Completer<String>();
  final receive = ReceivePort();
  Isolate? isolate;
  void finish() {
    receive.close();
    isolate?.kill(priority: Isolate.immediate);
  }

  receive.listen((message) {
    if (result.isCompleted) return;
    if (message is Map && message['result'] is String) {
      result.complete(message['result'] as String);
    } else {
      result.completeError(
        StateError(
          message is Map
              ? message['error'].toString()
              : 'El proceso fotográfico terminó.',
        ),
      );
    }
    finish();
  });
  Future<void> start() async {
    try {
      final args = <Object>[receive.sendPort, Map<String, dynamic>.of(spec)];
      if (result.isCompleted) return;
      await Isolate.spawn(
        _work,
        args,
        onError: receive.sendPort,
        onExit: receive.sendPort,
      ).then(
        (value) {
          isolate = value;
          if (result.isCompleted) finish();
        },
        onError: (Object e, StackTrace st) {
          if (!result.isCompleted) result.completeError(e, st);
          finish();
        },
      );
    } catch (e, st) {
      if (!result.isCompleted) result.completeError(e, st);
      finish();
    }
  }

  unawaited(start());
  return PhotoExecution(result.future, () {
    if (!result.isCompleted) result.completeError(const PhotoCancelled());
    finish();
  });
}
