import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Abre el PDF ya generado desde un gesto del usuario, sin servidor ni PDF.js.
void openBrowserPdf(Uint8List bytes) {
  final blob = web.Blob([bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'application/pdf'));
  final url = web.URL.createObjectURL(blob);
  final link = web.document.createElement('a') as web.HTMLAnchorElement;
  link.href = url;
  link.target = '_blank';
  link.rel = 'noopener';
  web.document.body?.appendChild(link);
  link.click();
  link.remove();
  // El visor debe tener tiempo de leer el Blob antes de liberar la memoria.
  Timer(const Duration(minutes: 5), () => web.URL.revokeObjectURL(url));
}
