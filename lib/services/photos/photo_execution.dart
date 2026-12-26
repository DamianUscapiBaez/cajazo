// GUÍA DE MANTENIMIENTO: Implementación del servicio photo execution. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Contrato común sin dependencias de plataforma.

class PhotoCancelled implements Exception {
  const PhotoCancelled();
}

class PhotoExecution {
  final Future<String> result;
  final void Function() cancel;
  PhotoExecution(this.result, this.cancel);
}
